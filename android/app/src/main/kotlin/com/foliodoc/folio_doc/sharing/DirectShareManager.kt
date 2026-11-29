package com.foliodoc.folio_doc.sharing

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import com.foliodoc.folio_doc.discovery.UriFileResolver
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Result of a native share dispatch operation.
 */
sealed class ShareDispatchResult {
    data class Launched(val targetId: String, val packageName: String?) : ShareDispatchResult()
    data class NotInstalled(val targetId: String, val displayName: String) : ShareDispatchResult()
    data class Failed(val message: String) : ShareDispatchResult()
}

/**
 * Shares actual PDF/Word files directly to WhatsApp, Messenger, Telegram, or the system share sheet
 * using Android FileProvider content URIs with read grant permissions.
 */
class DirectShareManager(
    private val uriFileResolver: UriFileResolver,
) {
    /**
     * Checks which direct messaging targets are currently installed and accept document shares.
     */
    fun getAvailableTargets(context: Context): Map<String, Boolean> {
        val pm = context.packageManager
        return mapOf(
            ShareTarget.WHATSAPP.id to (resolveTargetPackage(pm, ShareTarget.WHATSAPP, "application/pdf") != null),
            ShareTarget.MESSENGER.id to (resolveTargetPackage(pm, ShareTarget.MESSENGER, "application/pdf") != null),
            ShareTarget.TELEGRAM.id to (resolveTargetPackage(pm, ShareTarget.TELEGRAM, "application/pdf") != null),
            ShareTarget.SYSTEM.id to true,
        )
    }

    /**
     * Dispatches the actual document file to the requested [target].
     */
    suspend fun shareDocument(
        activity: Activity,
        rawPathOrUri: String,
        target: ShareTarget,
        fallbackToChooserIfMissing: Boolean = false,
    ): ShareDispatchResult = withContext(Dispatchers.IO) {
        val shareableFile = prepareShareableFile(activity, rawPathOrUri)
            ?: return@withContext ShareDispatchResult.Failed("Document file is no longer accessible.")

        val mimeType = inferMimeType(shareableFile.name)
        val contentUri = createShareableUri(activity, shareableFile)
            ?: return@withContext ShareDispatchResult.Failed("Could not prepare secure share URI.")

        val pm = activity.packageManager
        if (target != ShareTarget.SYSTEM) {
            val resolvedPackage = resolveTargetPackage(pm, target, mimeType)
                ?: resolveTargetPackage(pm, target, "*/*")

            if (resolvedPackage == null) {
                if (!fallbackToChooserIfMissing) {
                    return@withContext ShareDispatchResult.NotInstalled(
                        targetId = target.id,
                        displayName = target.displayName,
                    )
                }
            } else {
                val targetedIntent = buildSendIntent(
                    contentUri = contentUri,
                    mimeType = mimeType,
                    fileName = shareableFile.name,
                ).apply {
                    setPackage(resolvedPackage)
                }

                // Grant explicit URI read permission for the target package on older & Android 11+ devices.
                activity.grantUriPermission(
                    resolvedPackage,
                    contentUri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )

                return@withContext withContext(Dispatchers.Main) {
                    try {
                        activity.startActivity(targetedIntent)
                        ShareDispatchResult.Launched(target.id, resolvedPackage)
                    } catch (e: Exception) {
                        ShareDispatchResult.Failed(e.localizedMessage ?: "Failed to open ${target.displayName}")
                    }
                }
            }
        }

        val baseIntent = buildSendIntent(
            contentUri = contentUri,
            mimeType = mimeType,
            fileName = shareableFile.name,
        )
        val chooserIntent = Intent.createChooser(baseIntent, "Share ${shareableFile.name}").apply {
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        withContext(Dispatchers.Main) {
            try {
                activity.startActivity(chooserIntent)
                ShareDispatchResult.Launched(ShareTarget.SYSTEM.id, null)
            } catch (e: Exception) {
                ShareDispatchResult.Failed(e.localizedMessage ?: "No compatible app found to share this document.")
            }
        }
    }

    private suspend fun prepareShareableFile(context: Context, rawPathOrUri: String): File? {
        if (rawPathOrUri.startsWith("content://")) {
            val resolved = uriFileResolver.resolveToLocalFile(context, Uri.parse(rawPathOrUri))
            return resolved?.let { File(it.path) }
        }
        val cleanPath = rawPathOrUri.removePrefix("file://")
        val sourceFile = File(cleanPath)
        if (!sourceFile.exists() || !sourceFile.canRead()) {
            return null
        }
        return sourceFile
    }

    private fun createShareableUri(context: Context, file: File): Uri? {
        val authority = "${context.packageName}.fileprovider"
        return try {
            FileProvider.getUriForFile(context, authority, file)
        } catch (_: IllegalArgumentException) {
            // Fallback: stage inside internal cache/shared_docs which is guaranteed under <cache-path>.
            val shareDir = File(context.cacheDir, "shared_docs").apply { mkdirs() }
            val stagedFile = File(shareDir, file.name)
            file.inputStream().use { input ->
                stagedFile.outputStream().use { output -> input.copyTo(output) }
            }
            FileProvider.getUriForFile(context, authority, stagedFile)
        }
    }

    private fun buildSendIntent(
        contentUri: Uri,
        mimeType: String,
        fileName: String,
    ): Intent = Intent(Intent.ACTION_SEND).apply {
        type = mimeType
        putExtra(Intent.EXTRA_STREAM, contentUri)
        putExtra(Intent.EXTRA_SUBJECT, fileName)
        clipData = ClipData.newRawUri(fileName, contentUri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    private fun resolveTargetPackage(
        pm: PackageManager,
        target: ShareTarget,
        mimeType: String,
    ): String? {
        for (pkg in target.packageCandidates) {
            if (!isPackageInstalled(pm, pkg)) continue
            val probe = Intent(Intent.ACTION_SEND).apply {
                type = mimeType
                setPackage(pkg)
            }
            val activities = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.queryIntentActivities(probe, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
            } else {
                @Suppress("DEPRECATION")
                pm.queryIntentActivities(probe, PackageManager.MATCH_DEFAULT_ONLY)
            }
            if (activities.isNotEmpty()) {
                return pkg
            }
        }
        return null
    }

    private fun isPackageInstalled(pm: PackageManager, packageName: String): Boolean = try {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pm.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(packageName, 0)
        }
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    companion object {
        fun inferMimeType(fileName: String): String {
            val ext = fileName.substringAfterLast('.', "").lowercase()
            return when (ext) {
                "pdf" -> "application/pdf"
                "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                "doc" -> "application/msword"
                else -> "*/*"
            }
        }
    }
}

