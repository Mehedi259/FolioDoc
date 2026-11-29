package com.foliodoc.folio_doc.permission

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat

/**
 * Manages storage access permissions across Android 7–15+, including Android 11+ All Files Access.
 */
class StorageAccessManager {

    companion object {
        const val REQUEST_CODE_READ_STORAGE = 4102
    }

    fun getPermissionState(context: Context): Map<String, Any> {
        val requiresAllFiles = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
        val granted = hasDocumentDiscoveryAccess(context)
        return mapOf(
            "granted" to granted,
            "requiresAllFilesPermission" to requiresAllFiles,
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }

    fun hasDocumentDiscoveryAccess(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.READ_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
        }
    }

    fun requestStorageAccess(activity: Activity): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (Environment.isExternalStorageManager()) {
                true
            } else {
                try {
                    val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                        data = Uri.parse("package:${activity.packageName}")
                    }
                    activity.startActivity(intent)
                } catch (_: Exception) {
                    val fallbackIntent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                    activity.startActivity(fallbackIntent)
                }
                false
            }
        } else {
            if (hasDocumentDiscoveryAccess(activity)) {
                true
            } else {
                ActivityCompat.requestPermissions(
                    activity,
                    arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE),
                    REQUEST_CODE_READ_STORAGE,
                )
                false
            }
        }
    }
}

