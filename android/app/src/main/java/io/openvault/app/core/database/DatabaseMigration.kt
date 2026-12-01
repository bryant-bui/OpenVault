package io.openvault.app.core.database

import android.content.Context
import androidx.room.Room
import io.openvault.app.core.security.DatabaseKeyManager
import io.openvault.app.core.security.EncryptedPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import java.io.File
import java.io.RandomAccessFile

/**
 * Plaintext → SQLCipher migration for the Room database (audit M-AN-4, follow-up).
 *
 * How it works:
 * 1. The pre-follow-up database file (`openvault_encrypted.db`) is a PLAIN SQLite
 *    file — its first 16 bytes are the literal header `SQLite format 3\0`. A
 *    SQLCipher file starts with random salt instead, so the header tells the
 *    two apart without opening the file.
 * 2. If a plaintext file exists, it is opened with plain Room, all rows are read
 *    ([PlaintextSnapshot]), the instance is closed, and the file is RENAMED
 *    aside (`*.plaintext-backup`) — never deleted yet. Only then is the
 *    encrypted database created (SQLCipher refuses to open a plaintext file
 *    under the same name) and the snapshot written into it.
 * 3. The copy is VERIFIED by row counts before the plaintext backup is
 *    shredded (overwritten with zeroes, then deleted). A mismatch aborts the
 *    migration and keeps the backup: no data is ever deleted before a proven
 *    copy exists.
 *
 * Crash safety: a `db_migration_pending` flag in the encrypted prefs is set
 * before the rename and cleared only after the backup is shredded. If the
 * app dies mid-migration, the next launch restores the backup to the main
 * name and retries from scratch.
 *
 * Key-loss recovery: if the sealed database passphrase cannot be unsealed
 * ([DatabaseKeyManager.DatabaseKeyUnrecoverableException]), the encrypted
 * database file is quarantined aside (`*.unreadable-<epochMs>`, never
 * deleted) so a fresh passphrase + empty database can be created; the user
 * re-syncs from the server after signing in. The quarantined file is kept
 * for manual recovery (e.g. if the Keystore key comes back after a restore).
 *
 * Known limit: overwriting a file with zeroes before deleting is best-effort
 * on flash storage (wear-levelling may keep the old blocks). Deletion is
 * guaranteed; unrecoverability of the old plaintext bytes is not.
 */
object DatabaseMigration {

    const val DATABASE_NAME = "openvault_encrypted.db"

    private const val KEY_MIGRATION_PENDING = "db_migration_pending"
    private const val PLAINTEXT_BACKUP_SUFFIX = ".plaintext-backup"

    private val SQLITE_HEADER = "SQLite format 3\u0000".toByteArray(Charsets.UTF_8)

    data class PlaintextSnapshot(
        val folders: List<EncryptedFolderEntity>,
        val ciphers: List<EncryptedCipherEntity>,
        val config: EncryptedSafeConfigEntity?,
        val items: List<EncryptedSafeItemEntity>,
    )

    private fun prefs(context: Context) = EncryptedPrefs.create(context.applicationContext)

    private fun dbFile(context: Context): File =
        context.applicationContext.getDatabasePath(DATABASE_NAME)

    private fun sidecarFiles(main: File): List<File> = listOf(
        File("${main.path}-wal"),
        File("${main.path}-shm"),
        File("${main.path}-journal"),
    )

    /** True when [file] exists and starts with the plain-SQLite header. */
    fun isPlaintextDatabase(file: File): Boolean {
        if (!file.exists() || file.length() < SQLITE_HEADER.size) return false
        val head = ByteArray(SQLITE_HEADER.size)
        return runCatching {
            file.inputStream().use { it.read(head) }
            head.contentEquals(SQLITE_HEADER)
        }.getOrDefault(false)
    }

    /**
     * Recovers from an interrupted migration (previous launch died between the
     * rename-aside and the shred). Restores the plaintext backup to the main
     * name so the normal migration can retry; if the backup is gone too,
     * fails loudly — deleting data silently is never an option.
     */
    fun recoverInterruptedMigrationIfNeeded(context: Context) {
        val appContext = context.applicationContext
        if (!prefs(appContext).getBoolean(KEY_MIGRATION_PENDING, false)) return
        val main = dbFile(appContext)
        val backup = File(main.path + PLAINTEXT_BACKUP_SUFFIX)
        if (backup.exists()) {
            runCatching { main.delete() }
            sidecarFiles(main).forEach { runCatching { it.delete() } }
            backup.renameTo(main)
            sidecarFiles(backup).forEach { sidecar ->
                if (sidecar.exists()) {
                    sidecar.renameTo(File(main.path + sidecar.name.removePrefix(backup.name)))
                }
            }
            prefs(appContext).edit().putBoolean(KEY_MIGRATION_PENDING, false).commit()
        } else {
            throw IllegalStateException(
                "Di chuyển cơ sở dữ liệu bị gián đoạn và không còn bản sao lưu plaintext. " +
                    "Không xóa dữ liệu — hãy xóa dữ liệu ứng dụng và đăng nhập lại để đồng bộ từ máy chủ.",
            )
        }
    }

    /**
     * Quarantines an encrypted database whose passphrase is unrecoverable.
     * Only called when the main file exists and is NOT plaintext (a plaintext
     * file needs no passphrase and is handled by the normal migration).
     */
    fun quarantineUnreadableDatabase(context: Context) {
        val main = dbFile(context.applicationContext)
        if (!main.exists() || isPlaintextDatabase(main)) return
        val target = File("${main.path}.unreadable-${System.currentTimeMillis()}")
        main.renameTo(target)
        sidecarFiles(main).forEach { runCatching { it.delete() } }
    }

    /**
     * Reads the plaintext database (if one exists at the main path) into a
     * snapshot and renames the file aside. Returns null when there is no
     * plaintext database to migrate (fresh install, or already encrypted).
     * Must be called BEFORE the encrypted Room instance is built.
     */
    fun beginPlaintextMigration(context: Context): PlaintextSnapshot? {
        val appContext = context.applicationContext
        val main = dbFile(appContext)
        if (!isPlaintextDatabase(main)) return null
        val snapshot = runBlocking(Dispatchers.IO) {
            val plainDb = Room.databaseBuilder(
                appContext,
                OpenVaultDatabase::class.java,
                DATABASE_NAME,
            ).addMigrations(OpenVaultDatabase.MIGRATION_1_2, OpenVaultDatabase.MIGRATION_2_3).build()
            try {
                PlaintextSnapshot(
                    folders = plainDb.vaultDao().getAllFoldersOnce(),
                    ciphers = plainDb.vaultDao().getAllCiphersOnce(),
                    config = plainDb.safeDao().getConfigOnce(),
                    items = plainDb.safeDao().getAllItemsOnce(),
                )
            } finally {
                plainDb.close()
            }
        }
        // Mark pending BEFORE the rename, so a crash here is recoverable.
        prefs(appContext).edit().putBoolean(KEY_MIGRATION_PENDING, true).commit()
        val backup = File(main.path + PLAINTEXT_BACKUP_SUFFIX)
        runCatching { backup.delete() }
        sidecarFiles(backup).forEach { runCatching { it.delete() } }
        main.renameTo(backup)
        sidecarFiles(main).forEach { sidecar ->
            if (sidecar.exists()) {
                sidecar.renameTo(File(backup.path + sidecar.name.removePrefix(main.name)))
            }
        }
        return snapshot
    }

    /**
     * Writes a snapshot into the already-built encrypted database, verifies
     * row counts, then shreds the plaintext backup and clears the pending
     * flag. Must be called AFTER the encrypted instance is built.
     */
    fun finishPlaintextMigration(context: Context, db: OpenVaultDatabase, snapshot: PlaintextSnapshot) {
        runBlocking(Dispatchers.IO) {
            db.vaultDao().replaceAllSyncData(snapshot.folders, snapshot.ciphers)
            if (snapshot.config != null) db.safeDao().upsertConfig(snapshot.config)
            db.safeDao().replaceAllSafeItems(snapshot.items)
            // Verify before anything is deleted.
            val foldersOk = db.vaultDao().getAllFoldersOnce().size == snapshot.folders.size
            val ciphersOk = db.vaultDao().getAllCiphersOnce().size == snapshot.ciphers.size
            val itemsOk = db.safeDao().getAllItemsOnce().size == snapshot.items.size
            val configOk = snapshot.config == null ||
                db.safeDao().getConfigOnce()?.id == snapshot.config.id
            check(foldersOk && ciphersOk && itemsOk && configOk) {
                "Di chuyển cơ sở dữ liệu thất bại: số dòng sau khi sao chép không khớp bản gốc."
            }
        }
        val backup = File(dbFile(context.applicationContext).path + PLAINTEXT_BACKUP_SUFFIX)
        shredFile(backup)
        sidecarFiles(backup).forEach { shredFile(it) }
        prefs(context.applicationContext).edit().putBoolean(KEY_MIGRATION_PENDING, false).commit()
    }

    /**
     * Best-effort secure delete: overwrite with zeroes, fsync, then delete.
     * No-op for missing files. See the class KDoc for the flash caveat.
     */
    fun shredFile(file: File) {
        if (!file.exists()) return
        runCatching {
            RandomAccessFile(file, "rw").use { raf ->
                val zeros = ByteArray(8192)
                var remaining = raf.length()
                raf.seek(0)
                while (remaining > 0) {
                    val n = minOf(zeros.size.toLong(), remaining).toInt()
                    raf.write(zeros, 0, n)
                    remaining -= n
                }
                raf.fd.sync()
            }
        }
        runCatching { file.delete() }
    }
}
