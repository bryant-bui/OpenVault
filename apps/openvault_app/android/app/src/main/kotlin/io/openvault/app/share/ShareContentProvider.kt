package io.openvault.app.share

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.provider.OpenableColumns
import android.system.Os
import android.system.OsConstants
import java.io.FileNotFoundException
import java.io.IOException
import java.security.MessageDigest
import java.security.SecureRandom

/**
 * Single RAM-only slot for a decrypted Vault+ document being shared.
 *
 * Plaintext is never written to a temp file, gallery, or public
 * storage: the receiving app reads it through [ShareContentProvider]
 * from an anonymous memfd. The slot holds exactly one export; a new
 * share/print, Vault+ lock/sign-out (clearDocumentExport), or expiry
 * zeroes the bytes and revokes the URI grant. The URI carries a
 * 128-bit random token, expires after 15 minutes idle (sliding on
 * query/openFile) and never lives longer than 60 minutes.
 */
object ShareExportStore {
    const val AUTHORITY = "io.openvault.app.shareprovider"

    private const val IDLE_TIMEOUT_MS = 15L * 60L * 1000L
    private const val HARD_TIMEOUT_MS = 60L * 60L * 1000L

    private class Slot(
        val token: String,
        val bytes: ByteArray,
        val mimeType: String,
        val displayName: String,
        val createdAtMs: Long,
        var expiresAtMs: Long,
        val uri: Uri,
    )

    private val lock = Any()
    private val handler = Handler(Looper.getMainLooper())
    private var slot: Slot? = null
    private var appContext: Context? = null

    private val expiryRunnable: Runnable = object : Runnable {
        override fun run() {
            synchronized(lock) {
                val current = slot ?: return
                val remaining =
                    current.expiresAtMs - SystemClock.elapsedRealtime()
                if (remaining > 0) {
                    handler.postDelayed(this, remaining)
                } else {
                    clearLocked()
                }
            }
        }
    }

    /**
     * Replaces any previous export (zeroing it) and returns the
     * content URI for the new one. [bytes] is copied; the caller
     * keeps ownership of (and must wipe) its own array.
     */
    fun install(
        context: Context,
        bytes: ByteArray,
        mimeType: String,
        displayName: String,
    ): Uri {
        val tokenBytes = ByteArray(16)
        SecureRandom().nextBytes(tokenBytes)
        val token = tokenBytes.joinToString("") { "%02x".format(it) }
        tokenBytes.fill(0)
        val uri = Uri.Builder()
            .scheme("content")
            .authority(AUTHORITY)
            .appendPath("share")
            .appendPath(token)
            .appendPath(displayName)
            .build()
        val now = SystemClock.elapsedRealtime()
        synchronized(lock) {
            appContext = context.applicationContext
            clearLocked()
            slot = Slot(
                token = token,
                bytes = bytes.copyOf(),
                mimeType = mimeType,
                displayName = displayName,
                createdAtMs = now,
                expiresAtMs = now + IDLE_TIMEOUT_MS,
                uri = uri,
            )
            handler.removeCallbacks(expiryRunnable)
            handler.postDelayed(expiryRunnable, IDLE_TIMEOUT_MS)
        }
        return uri
    }

    /** Zeroes the slot (if any) and revokes its URI grant. */
    fun clear(context: Context? = null) {
        synchronized(lock) {
            if (context != null) appContext = context.applicationContext
            clearLocked()
        }
    }

    private fun clearLocked() {
        handler.removeCallbacks(expiryRunnable)
        val current = slot ?: return
        slot = null
        current.bytes.fill(0)
        runCatching {
            appContext?.revokeUriPermission(
                current.uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        }
    }

    /**
     * Returns the live slot for [uri], or null when the token does
     * not match or the export expired (which also zeroes it). With
     * [slide] the idle expiry moves out, capped by the hard limit.
     * Callers must hold no reference to the bytes beyond [lock] use;
     * provider entry points below do their work inside the lock so a
     * concurrent clear cannot zero bytes mid-read.
     */
    private fun validatedLocked(uri: Uri, slide: Boolean): Slot? {
        val current = slot ?: return null
        val segments = uri.pathSegments
        if (segments.size != 3 || segments[0] != "share") return null
        val tokenOk = MessageDigest.isEqual(
            segments[1].toByteArray(Charsets.UTF_8),
            current.token.toByteArray(Charsets.UTF_8),
        )
        if (!tokenOk) return null
        val now = SystemClock.elapsedRealtime()
        if (now >= current.expiresAtMs) {
            clearLocked()
            return null
        }
        if (slide) {
            current.expiresAtMs = minOf(
                now + IDLE_TIMEOUT_MS,
                current.createdAtMs + HARD_TIMEOUT_MS,
            )
            handler.removeCallbacks(expiryRunnable)
            handler.postDelayed(
                expiryRunnable,
                (current.expiresAtMs - now).coerceAtLeast(1L),
            )
        }
        return current
    }

    fun mimeType(uri: Uri): String? = synchronized(lock) {
        validatedLocked(uri, slide = false)?.mimeType
    }

    fun query(uri: Uri, projection: Array<out String>?): Cursor {
        val columns = projection?.toList()?.takeIf { it.isNotEmpty() }
            ?: listOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val cursor = MatrixCursor(columns.toTypedArray())
        synchronized(lock) {
            val current = validatedLocked(uri, slide = true)
                ?: return cursor
            val row = columns.map { column ->
                when (column) {
                    OpenableColumns.DISPLAY_NAME -> current.displayName
                    OpenableColumns.SIZE -> current.bytes.size.toLong()
                    else -> null
                }
            }
            cursor.addRow(row)
        }
        return cursor
    }

    /**
     * Writes the export into an anonymous memfd (RAM only, no
     * filesystem entry) and returns a dup of it. API 28-29 have no
     * memfd_create, so sharing is refused there instead of falling
     * back to a plaintext temp file.
     */
    @android.annotation.SuppressLint("NewApi")
    fun openFile(uri: Uri): ParcelFileDescriptor {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            throw FileNotFoundException("share_unsupported_api")
        }
        synchronized(lock) {
            val current = validatedLocked(uri, slide = true)
                ?: throw FileNotFoundException("share_expired")
            val fd = Os.memfd_create("ov-share", 0)
            try {
                var offset = 0
                while (offset < current.bytes.size) {
                    val written = Os.write(
                        fd,
                        current.bytes,
                        offset,
                        current.bytes.size - offset,
                    )
                    if (written <= 0) throw IOException("memfd write failed")
                    offset += written
                }
                Os.lseek(fd, 0, OsConstants.SEEK_SET)
                return ParcelFileDescriptor.dup(fd)
            } finally {
                runCatching { Os.close(fd) }
            }
        }
    }
}

/**
 * Serves the single RAM-held share export. Not exported: other apps
 * can only read through the per-URI grant attached to the share
 * intent, and only while the token slot is alive.
 */
class ShareContentProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    override fun getType(uri: Uri): String? = ShareExportStore.mimeType(uri)

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor = ShareExportStore.query(uri, projection)

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw FileNotFoundException("read_only")
        return ShareExportStore.openFile(uri)
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? {
        throw UnsupportedOperationException("read_only")
    }

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = throw UnsupportedOperationException("read_only")

    override fun delete(
        uri: Uri,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = throw UnsupportedOperationException("read_only")
}
