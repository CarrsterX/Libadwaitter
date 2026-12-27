package com.carrster.libadwaitter.core

import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.atomic.AtomicLong

internal object UriCacheHelper {
    private val cacheSeq = AtomicLong(0L)
    private const val MAX_CACHE_SESSIONS = 48
    private const val MAX_CACHE_BYTES = 100L * 1024L * 1024L

    fun resolveTreeDisplayPath(uri: Uri): String? {
        if (uri.scheme.equals("file", ignoreCase = true)) {
            return uri.path
        }
        val treeId = try {
            DocumentsContract.getTreeDocumentId(uri)
        } catch (_: Exception) {
            return null
        }
        if (uri.authority == "com.android.externalstorage.documents") {
            val parts = treeId.split(":", limit = 2)
            if (parts.size == 2) {
                val type = parts[0]
                val rel = parts[1]
                val candidate = if (type.equals("primary", ignoreCase = true)) {
                    if (rel.isEmpty()) {
                        Environment.getExternalStorageDirectory()
                    } else {
                        File(Environment.getExternalStorageDirectory(), rel)
                    }
                } else {
                    if (rel.isEmpty()) File("/storage/$type") else File("/storage/$type", rel)
                }
                return candidate.absolutePath
            }
        }
        return null
    }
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
                            if (sanitized.isNotEmpty() &&
                                sanitized != "." &&
                                sanitized != ".."
                            ) {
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
        // Require both read and write permission before returning a direct
        // filesystem path; under Scoped Storage a read-only path would break
        // subsequent saves that depend on the content:// URI metadata.
        return if (file.exists() && file.isFile && file.canRead() && file.canWrite()) {
            file.absolutePath
        } else {
            null
        }
    }

    private fun directorySize(dir: File): Long {
        var total = 0L
        dir.listFiles()?.forEach { child ->
            total += if (child.isDirectory) directorySize(child) else child.length()
        }
        return total
    }

    private fun pruneCache(cacheRoot: File, keepDir: File) {
        try {
            val sessions = cacheRoot.listFiles()
                ?.filter { it != keepDir }
                ?.sortedBy { it.lastModified() }
                ?.toMutableList()
                ?: return
            var totalBytes = directorySize(keepDir) + sessions.sumOf {
                if (it.isDirectory) directorySize(it) else it.length()
            }
            while (sessions.isNotEmpty() &&
                (sessions.size + 1 > MAX_CACHE_SESSIONS || totalBytes > MAX_CACHE_BYTES)
            ) {
                val oldest = sessions.removeAt(0)
                val size = if (oldest.isDirectory) directorySize(oldest) else oldest.length()
                oldest.deleteRecursively()
                totalBytes = (totalBytes - size).coerceAtLeast(0L)
            }
        } catch (_: Exception) {
        }
    }

    fun copyUriToCache(context: Context, uri: Uri): String? {
        resolveDirectPath(context, uri)?.let { return it }

        var sessionDir: File? = null
        return try {
            val input = context.contentResolver.openInputStream(uri) ?: return null
            val displayName = resolveDisplayName(context, uri)
            val cacheRoot = File(context.cacheDir, "adw_portal")
            val dir = File(
                cacheRoot,
                "${System.currentTimeMillis()}_${cacheSeq.incrementAndGet()}",
            ).apply { mkdirs() }
            sessionDir = dir
            val target = File(dir, displayName)
            input.use { stream ->
                FileOutputStream(target).use { output ->
                    stream.copyTo(output)
                }
            }
            pruneCache(cacheRoot, dir)
            target.absolutePath
        } catch (_: Exception) {
            sessionDir?.deleteRecursively()
            null
        }
    }
}
