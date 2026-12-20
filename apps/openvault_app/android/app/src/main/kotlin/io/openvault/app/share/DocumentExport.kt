package io.openvault.app.share

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.graphics.pdf.PdfRenderer
import android.os.Build
import android.os.ParcelFileDescriptor
import android.print.PrintAttributes
import android.print.PrintManager
import android.system.Os
import android.system.OsConstants
import java.io.IOException

/**
 * Native entry points for Vault+ Share + Print.
 *
 * Both actions receive a channel copy of the decrypted bytes; the
 * caller (MainActivity) wipes that copy, and everything kept here
 * is a further RAM-only copy with a defined wipe: the share slot
 * (see [ShareExportStore]) or the print adapter's [onFinish].
 * Filenames/bytes are never logged. Validation is defence in
 * depth behind the Dart viewer: empty/oversized payloads, bad
 * MIME types and unknown print kinds get clean error codes.
 */
object DocumentExport {
    /** Vault+ per-file cap (5 MiB), applied uniformly, quick notes
     * included: no headroom, so an over-cap note fails cleanly. */
    const val MAX_EXPORT_BYTES = 5 * 1024 * 1024

    private val MIME_REGEX = Regex(
        "^[a-z0-9][a-z0-9!#\$&^_.+-]*/[a-z0-9][a-z0-9!#\$&^_.+-]*$",
    )

    @Volatile
    private var activePrintAdapter: DocumentPrintAdapter? = null

    /**
     * Starts the system share chooser for [bytes]. Returns null on
     * success or an error code. No title/note text is attached:
     * only the stream URI, its MIME type and the read grant.
     */
    fun share(
        activity: Activity,
        bytes: ByteArray?,
        fileName: String?,
        mimeType: String?,
    ): String? {
        validateBytes(bytes)?.let { return it }
        val mime = validateMime(mimeType) ?: return "export_invalid_mime"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            // No memfd on API 28-29; refuse rather than write a
            // plaintext temp file for a FileProvider.
            return "share_unsupported_api"
        }
        val safeName = sanitizeFileName(fileName, mime)
        // A new export replaces the previous one.
        wipeActivePrint()
        val uri = ShareExportStore.install(activity, bytes!!, mime, safeName)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newUri(
                activity.contentResolver,
                DocumentPrintAdapter.JOB_NAME,
                uri,
            )
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return try {
            activity.startActivity(Intent.createChooser(intent, null))
            null
        } catch (e: Exception) {
            ShareExportStore.clear(activity)
            "share_failed"
        }
    }

    /**
     * Validates and starts a print job. Runs validation (PDF page
     * count/password, image decode) on the calling background
     * thread, then posts the PrintManager call to the UI thread.
     * [onResult] receives null on success or an error code.
     * [fileName] is deliberately unused: the job name is generic
     * and the document title never reaches the spooler.
     */
    fun print(
        activity: Activity,
        bytes: ByteArray?,
        mimeType: String?,
        kind: String?,
        onResult: (String?) -> Unit,
    ) {
        validateBytes(bytes)?.let {
            onResult(it)
            return
        }
        validateMime(mimeType) ?: run {
            onResult("export_invalid_mime")
            return
        }
        val printKind = when (kind) {
            "pdf" -> DocumentPrintKind.PDF
            "image" -> DocumentPrintKind.IMAGE
            "text" -> DocumentPrintKind.TEXT
            else -> {
                onResult("print_unsupported_kind")
                return
            }
        }
        val copy = bytes!!.copyOf()
        var pdfPageCount: Int? = null
        val validationError = when (printKind) {
            DocumentPrintKind.PDF -> {
                val (count, error) = pdfPageCount(copy)
                pdfPageCount = count
                error
            }
            DocumentPrintKind.IMAGE -> {
                val bitmap = DocumentPrintAdapter.decodeImage(copy)
                if (bitmap == null) {
                    "print_decode_failed"
                } else {
                    bitmap.recycle()
                    null
                }
            }
            DocumentPrintKind.TEXT -> null
        }
        if (validationError != null) {
            copy.fill(0)
            onResult(validationError)
            return
        }
        activity.runOnUiThread {
            if (activity.isFinishing || activity.isDestroyed) {
                copy.fill(0)
                onResult("print_failed")
                return@runOnUiThread
            }
            // A new export replaces the previous share slot and
            // any still-held print adapter.
            ShareExportStore.clear(activity)
            wipeActivePrint()
            val adapter = DocumentPrintAdapter(copy, printKind, pdfPageCount)
            activePrintAdapter = adapter
            try {
                val manager = activity.getSystemService(
                    Context.PRINT_SERVICE,
                ) as? PrintManager
                if (manager == null) {
                    adapter.wipe()
                    if (activePrintAdapter === adapter) {
                        activePrintAdapter = null
                    }
                    onResult("print_unsupported")
                    return@runOnUiThread
                }
                manager.print(
                    DocumentPrintAdapter.JOB_NAME,
                    adapter,
                    PrintAttributes.Builder()
                        .setMediaSize(PrintAttributes.MediaSize.ISO_A4)
                        .setMinMargins(
                            PrintAttributes.Margins(500, 500, 500, 500),
                        )
                        .build(),
                )
                onResult(null)
            } catch (e: Exception) {
                adapter.wipe()
                if (activePrintAdapter === adapter) {
                    activePrintAdapter = null
                }
                onResult("print_failed")
            }
        }
    }

    /**
     * Vault+ lock / sign-out: zero the share slot, revoke its
     * grant, and zero any print adapter still held. Pages already
     * handed to the spooler are outside OpenVault's control.
     */
    fun clearAll(context: Context) {
        ShareExportStore.clear(context)
        wipeActivePrint()
    }

    fun onPrintFinished(adapter: DocumentPrintAdapter) {
        if (activePrintAdapter === adapter) activePrintAdapter = null
    }

    private fun wipeActivePrint() {
        val adapter = activePrintAdapter
        activePrintAdapter = null
        adapter?.wipe()
    }

    private fun validateBytes(bytes: ByteArray?): String? = when {
        bytes == null || bytes.isEmpty() -> "export_empty"
        bytes.size > MAX_EXPORT_BYTES -> "export_too_large"
        else -> null
    }

    private fun validateMime(mimeType: String?): String? {
        val mime = mimeType?.trim()?.lowercase() ?: return null
        if (mime.length > 127 || !MIME_REGEX.matches(mime)) return null
        return mime
    }

    /**
     * Strips path separators/control characters, caps the length
     * (keeping the extension) and falls back to a generic name.
     * The Dart side already sends an effective name; this is the
     * native backstop so a hostile title cannot traverse paths in
     * the receiving app.
     */
    internal fun sanitizeFileName(fileName: String?, mimeType: String): String {
        var name = (fileName ?: "")
            .substringAfterLast('/')
            .substringAfterLast('\\')
            .map { ch ->
                if (ch.code < 0x20 || ch.code == 0x7F ||
                    ch in "\\/:*?\"<>|"
                ) {
                    '_'
                } else {
                    ch
                }
            }
            .joinToString("")
            .trim()
            .trimStart('.', ' ')
        if (name.isEmpty()) {
            name = "document" + extensionForMime(mimeType)
        }
        if (name.length > 120) {
            val dot = name.lastIndexOf('.')
            val ext = if (dot > 0 && name.length - dot <= 10) {
                name.substring(dot)
            } else {
                ""
            }
            name = name.take(120 - ext.length).trimEnd('.', ' ') + ext
            if (name.isEmpty() || name.startsWith(".")) {
                name = "document" + extensionForMime(mimeType)
            }
        }
        return name
    }

    private fun extensionForMime(mimeType: String): String = when (mimeType) {
        "application/pdf" -> ".pdf"
        "image/jpeg" -> ".jpg"
        "image/png" -> ".png"
        "image/webp" -> ".webp"
        "image/gif" -> ".gif"
        "image/heic", "image/heif" -> ".heic"
        "application/json" -> ".json"
        "text/plain" -> ".txt"
        else -> ""
    }

    /**
     * Page count via PdfRenderer over an anonymous memfd (same
     * pattern as MainActivity.renderPdfPage). On API 28-29 there
     * is no memfd: printing still streams the bytes, with an
     * unknown page count, instead of using a temp file.
     * Returns (count, errorCode).
     */
    @android.annotation.SuppressLint("NewApi")
    private fun pdfPageCount(bytes: ByteArray): Pair<Int?, String?> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return Pair(null, null)
        }
        val fd = Os.memfd_create("ov-print", 0)
        try {
            var offset = 0
            while (offset < bytes.size) {
                val written = Os.write(fd, bytes, offset, bytes.size - offset)
                if (written <= 0) return Pair(null, "print_invalid_pdf")
                offset += written
            }
            Os.lseek(fd, 0, OsConstants.SEEK_SET)
            val pfd = ParcelFileDescriptor.dup(fd)
            val renderer = try {
                PdfRenderer(pfd)
            } catch (e: SecurityException) {
                runCatching { pfd.close() }
                return Pair(null, "print_password")
            } catch (e: IOException) {
                runCatching { pfd.close() }
                return Pair(null, "print_invalid_pdf")
            }
            renderer.use {
                val count = it.pageCount
                return if (count > 0) {
                    Pair(count, null)
                } else {
                    Pair(null, "print_invalid_pdf")
                }
            }
        } catch (e: Exception) {
            return Pair(null, "print_invalid_pdf")
        } finally {
            runCatching { Os.close(fd) }
        }
    }
}
