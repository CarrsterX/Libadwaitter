package com.carrster.libadwaitter.core

import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream

internal object UriCacheHelper {
    fun resolveDisplayPath(
        context: Context,
        uri: Uri,
        displayName: String? = null,
    ): String? {
        if (uri.scheme.equals("file", ignoreCase = true)) {
            return uri.path
        }

        if (!DocumentsContract.isDocumentUri(context, uri)) {
            return null
        }

        val docId = DocumentsContract.getDocumentId(uri)
        when (uri.authority) {
            "com.android.externalstorage.documents" -> {
                val parts = docId.split(":", limit = 2)
                if (parts.size == 2) {
                    val type = parts[0]
                    val rel = parts[1]
                    val candidate = if (type.equals("primary", ignoreCase = true)) {
                        File(Environment.getExternalStorageDirectory(), rel)
                    } else {
                        File("/storage/$type", rel)
                    }
                    return candidate.absolutePath
                }
            }
            "com.android.providers.downloads.documents" -> {
                if (docId.startsWith("raw:")) {
                    return docId.removePrefix("raw:")
                }
                if (displayName != null) {
                    @Suppress("DEPRECATION")
                    val downloadsDir = Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_DOWNLOADS,
                    )
                    return File(downloadsDir, displayName).absolutePath
                }
            }
        }
        return null
    }

    fun resolveDisplayName(context: Context, uri: Uri): String {
        var displayName = "picked_file"
        try {
            context.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) {
                            val sanitized = name
                                .replace(Regex("[/\\\\\\x00-\\x1F]"), "_")
                                .trim()
                            if (sanitized.isNotEmpty()) {
                                displayName = sanitized
                            }
                        }
                    }
                }
            }
        } catch (_: Exception) {
            // Fall back to default displayName
        }
        return displayName
    }

    private fun resolveDirectPath(context: Context, uri: Uri): String? {
        val candidatePath = resolveDisplayPath(context, uri) ?: return null
        val file = File(candidatePath)
        return if (file.exists() && file.canRead()) file.absolutePath else null
    }

    fun copyUriToCache(context: Context, uri: Uri): String? {
        resolveDirectPath(context, uri)?.let { return it }

        return try {
            val displayName = resolveDisplayName(context, uri)
            val sessionDir = File(
                context.cacheDir,
                "adw_portal/${System.currentTimeMillis()}",
            ).apply { mkdirs() }
            val target = File(sessionDir, displayName)
            context.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(target).use { output ->
                    input.copyTo(output)
                }
            }
            target.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
