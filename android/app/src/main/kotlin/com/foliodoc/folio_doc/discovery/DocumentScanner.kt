package com.foliodoc.folio_doc.discovery

import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Discovers PDF, DOCX, and DOC files across device storage via MediaStore and direct folder traversal.
 */
class DocumentScanner {

    suspend fun scanDocuments(context: Context): List<Map<String, Any>> = withContext(Dispatchers.IO) {
        val discovered = LinkedHashMap<String, Map<String, Any>>()

        scanMediaStore(context, discovered)
        scanCommonDirectories(discovered)

        discovered.values
            .sortedByDescending { (it["lastModifiedMs"] as? Long) ?: 0L }
    }

    private fun scanMediaStore(
        context: Context,
        out: MutableMap<String, Map<String, Any>>,
    ) {
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Files.getContentUri("external")
        }

        val projection = arrayOf(
            MediaStore.Files.FileColumns.DATA,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Files.FileColumns.SIZE,
            MediaStore.Files.FileColumns.DATE_MODIFIED,
            MediaStore.Files.FileColumns.MIME_TYPE,
        )

        val selection = "${MediaStore.Files.FileColumns.MIME_TYPE} IN (?, ?, ?) OR " +
            "LOWER(${MediaStore.Files.FileColumns.DATA}) LIKE '%.pdf' OR " +
            "LOWER(${MediaStore.Files.FileColumns.DATA}) LIKE '%.docx' OR " +
            "LOWER(${MediaStore.Files.FileColumns.DATA}) LIKE '%.doc'"

        val selectionArgs = arrayOf(
            "application/pdf",
            "application/msword",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        )

        try {
            context.contentResolver.query(
                collection,
                projection,
                selection,
                selectionArgs,
                "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC",
            )?.use { cursor ->
                val dataCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATA)
                val sizeCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.SIZE)
                val modCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATE_MODIFIED)

                while (cursor.moveToNext()) {
                    val rawPath = if (dataCol >= 0) cursor.getString(dataCol) else null
                    if (rawPath.isNullOrBlank()) continue

                    val file = File(rawPath)
                    if (!file.exists() || !file.isFile || !file.canRead()) continue

                    val ext = file.extension.lowercase()
                    if (ext !in UriFileResolver.SUPPORTED_EXTENSIONS) continue

                    val canonical = safeCanonicalPath(file)
                    if (out.containsKey(canonical)) continue

                    val size = if (sizeCol >= 0) cursor.getLong(sizeCol).takeIf { it > 0 } ?: file.length() else file.length()
                    val modifiedMs = if (modCol >= 0) {
                        cursor.getLong(modCol).takeIf { it > 0 }?.times(1000L) ?: file.lastModified()
                    } else {
                        file.lastModified()
                    }

                    out[canonical] = toDocumentMap(file, canonical, ext, size, modifiedMs)
                }
            }
        } catch (_: Exception) {
            // MediaStore may reject queries when storage permissions are not granted yet.
        }
    }

    private fun scanCommonDirectories(out: MutableMap<String, Map<String, Any>>) {
        val root = Environment.getExternalStorageDirectory() ?: return
        val candidateDirs = listOf(
            File(root, "Download"),
            File(root, "Downloads"),
            File(root, "Documents"),
            File(root, "WhatsApp/Media/WhatsApp Documents"),
            File(root, "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents"),
            File(root, "Telegram/Telegram Documents"),
        )

        for (dir in candidateDirs) {
            if (!dir.exists() || !dir.isDirectory || !dir.canRead()) continue
            walkBounded(dir, depth = 0, maxDepth = 3, out = out)
        }
    }

    private fun walkBounded(
        dir: File,
        depth: Int,
        maxDepth: Int,
        out: MutableMap<String, Map<String, Any>>,
    ) {
        if (depth > maxDepth) return
        val children = dir.listFiles() ?: return
        for (child in children) {
            if (child.name.startsWith(".")) continue
            if (child.isDirectory) {
                if (child.name.equals("Android", ignoreCase = true) && depth == 0) continue
                walkBounded(child, depth + 1, maxDepth, out)
            } else if (child.isFile && child.canRead()) {
                val ext = child.extension.lowercase()
                if (ext !in UriFileResolver.SUPPORTED_EXTENSIONS) continue
                if (child.length() <= 0L) continue

                val canonical = safeCanonicalPath(child)
                if (!out.containsKey(canonical)) {
                    out[canonical] = toDocumentMap(
                        file = child,
                        canonicalPath = canonical,
                        ext = ext,
                        sizeBytes = child.length(),
                        lastModifiedMs = child.lastModified(),
                    )
                }
            }
        }
    }

    private fun toDocumentMap(
        file: File,
        canonicalPath: String,
        ext: String,
        sizeBytes: Long,
        lastModifiedMs: Long,
    ): Map<String, Any> = mapOf(
        "id" to canonicalPath,
        "name" to file.name,
        "path" to file.absolutePath,
        "extension" to ext,
        "sizeBytes" to sizeBytes,
        "lastModifiedMs" to lastModifiedMs,
        "folderName" to (file.parentFile?.name ?: "Storage"),
        "source" to "device",
    )

    private fun safeCanonicalPath(file: File): String = try {
        file.canonicalPath
    } catch (_: Exception) {
        file.absolutePath
    }
}

