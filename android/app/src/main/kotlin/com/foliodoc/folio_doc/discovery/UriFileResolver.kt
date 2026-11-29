package com.foliodoc.folio_doc.discovery

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest

data class ResolvedDocumentFile(
    val path: String,
    val name: String,
    val extension: String,
    val sizeBytes: Long,
    val lastModifiedMs: Long,
    val sourceUri: String,
)

/**
 * Resolves external content:// or file:// URIs into readable local files inside app cache,
 * inferring accurate document extensions from display name, MIME type, and file magic headers.
 */
class UriFileResolver {

    suspend fun resolveToLocalFile(context: Context, uri: Uri): ResolvedDocumentFile? =
        withContext(Dispatchers.IO) {
            if (uri.scheme == "file") {
                val path = uri.path ?: return@withContext null
                val file = File(path)
                if (!file.exists() || !file.canRead()) return@withContext null
                val ext = normalizeExtension(file.extension, detectMagicExtension(file))
                return@withContext ResolvedDocumentFile(
                    path = file.absolutePath,
                    name = file.name,
                    extension = ext,
                    sizeBytes = file.length(),
                    lastModifiedMs = file.lastModified(),
                    sourceUri = uri.toString(),
                )
            }

            val cr = context.contentResolver
            val rawName = queryDisplayName(context, uri)
            val mimeType = cr.getType(uri)

            val importDir = File(context.cacheDir, "imported_docs").apply { mkdirs() }
            val safeBase = sanitizeFilename(rawName ?: "document_${System.currentTimeMillis()}")
            val initialExt = inferExtension(safeBase, mimeType)

            // Hash URI string so repeated opens of the same content URI reuse a stable cache path.
            val hash = shortHash(uri.toString())
            val tempFile = File(importDir, "${hash}_$safeBase")

            try {
                cr.openInputStream(uri)?.use { input ->
                    tempFile.outputStream().use { output ->
                        input.copyTo(output)
                    }
                } ?: return@withContext null
            } catch (_: Exception) {
                return@withContext null
            }

            if (!tempFile.exists() || tempFile.length() == 0L) {
                return@withContext null
            }

            val magicExt = detectMagicExtension(tempFile)
            val finalExt = normalizeExtension(initialExt, magicExt)

            val finalName = if (safeBase.lowercase().endsWith(".$finalExt")) {
                safeBase
            } else {
                "$safeBase.$finalExt"
            }

            val finalFile = File(importDir, "${hash}_$finalName")
            if (finalFile.absolutePath != tempFile.absolutePath) {
                if (finalFile.exists()) finalFile.delete()
                tempFile.renameTo(finalFile)
            }

            ResolvedDocumentFile(
                path = finalFile.absolutePath,
                name = finalName,
                extension = finalExt,
                sizeBytes = finalFile.length(),
                lastModifiedMs = finalFile.lastModified(),
                sourceUri = uri.toString(),
            )
        }

    private fun queryDisplayName(context: Context, uri: Uri): String? {
        return try {
            context.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) cursor.getString(idx) else null
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun inferExtension(name: String, mimeType: String?): String {
        val ext = name.substringAfterLast('.', "").lowercase()
        if (ext in SUPPORTED_EXTENSIONS) return ext
        return when (mimeType?.lowercase()) {
            "application/pdf" -> "pdf"
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document" -> "docx"
            "application/msword" -> "doc"
            else -> "pdf"
        }
    }

    private fun normalizeExtension(currentExt: String, magicExt: String?): String {
        if (magicExt == "pdf") return "pdf"
        if (magicExt == "docx") return "docx"
        if (magicExt == "doc") return if (currentExt == "docx") "doc" else "doc"
        return if (currentExt.lowercase() in SUPPORTED_EXTENSIONS) currentExt.lowercase() else "pdf"
    }

    fun detectMagicExtension(file: File): String? {
        return try {
            val header = ByteArray(8)
            val read = file.inputStream().use { it.read(header) }
            if (read < 4) return null
            if (header[0] == 0x25.toByte() &&
                header[1] == 0x50.toByte() &&
                header[2] == 0x44.toByte() &&
                header[3] == 0x46.toByte()
            ) {
                return "pdf"
            }
            if (header[0] == 0x50.toByte() &&
                header[1] == 0x4B.toByte() &&
                header[2] == 0x03.toByte() &&
                header[3] == 0x04.toByte()
            ) {
                return "docx"
            }
            if (read >= 8 &&
                header[0] == 0xD0.toByte() &&
                header[1] == 0xCF.toByte() &&
                header[2] == 0x11.toByte() &&
                header[3] == 0xE0.toByte()
            ) {
                return "doc"
            }
            if (header[0] == '{'.code.toByte() &&
                header[1] == '\\'.code.toByte() &&
                header[2] == 'r'.code.toByte() &&
                header[3] == 't'.code.toByte()
            ) {
                return "doc"
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun sanitizeFilename(name: String): String =
        name.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim().ifEmpty { "document" }

    private fun shortHash(input: String): String {
        val digest = MessageDigest.getInstance("SHA-1").digest(input.toByteArray())
        return digest.take(6).joinToString("") { "%02x".format(it) }
    }

    companion object {
        val SUPPORTED_EXTENSIONS = setOf("pdf", "docx", "doc")
    }
}

