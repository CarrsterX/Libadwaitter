package com.carrster.libadwaitter.portal

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.carrster.libadwaitter.LibadwaitterFileProvider
import com.carrster.libadwaitter.core.UriCacheHelper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.util.concurrent.Executors

internal class PortalChannel(
    messenger: BinaryMessenger,
    private val contextProvider: () -> Context?,
    private val activityProvider: () -> Activity?,
) : MethodCallHandler {
    private companion object {
        const val REQ_OPEN_FILES = 41001
        const val REQ_SAVE_FILE = 41002
        const val REQ_POST_NOTIFICATIONS = 41003
        const val REQ_OPEN_DIRECTORY = 41005
        const val REQ_LEGACY_STORAGE = 41006
        const val MAX_CACHED_PATH_INFO = 256
        const val MAX_PENDING_NOTIFICATIONS = 32
        const val EXTRA_NOTIF_ID = "libadwaitter_notif_id"
        const val EXTRA_NOTIF_ACTION = "libadwaitter_notif_action"
        const val EXTRA_NOTIF_PAYLOAD = "libadwaitter_notif_payload"
    }

    private val channel = MethodChannel(messenger, "libadwaitter/portal")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    @Volatile
    private var disposed: Boolean = false
    private var dartReady: Boolean = false
    private val pendingNotificationEvents = mutableListOf<Map<String, String>>()
    private var pendingPortalResult: Result? = null
    private var pendingPortalRequestCode: Int = 0
    private var pendingNotificationPermissionResult: Result? = null
    private var pendingLegacyStorageResult: Result? = null
    private val cacheLock = Any()
    private val cachedPathInfo = object : LinkedHashMap<String, Map<String, String>>(32, 0.75f, false) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Map<String, String>>?): Boolean {
            return size > MAX_CACHED_PATH_INFO
        }
    }

    init {
        channel.setMethodCallHandler(this)
    }

    fun onActivityDetached() {
        cancelPendingRequests()
    }

    fun dispose() {
        disposed = true
        cancelPendingRequests()
        ioExecutor.shutdownNow()
        channel.setMethodCallHandler(null)
    }

    private fun cancelPendingRequests() {
        pendingPortalResult?.let { res ->
            pendingPortalResult = null
            pendingPortalRequestCode = 0
            res.success(mapOf("status" to "cancelled"))
        }
        pendingNotificationPermissionResult?.let { res ->
            pendingNotificationPermissionResult = null
            res.success(mapOf("status" to "cancelled", "value" to false))
        }
        pendingLegacyStorageResult?.let { res ->
            pendingLegacyStorageResult = null
            res.success(false)
        }
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "openUri" -> openUri(call, result)
            "share" -> shareContent(call, result)
            "requestNotificationPermission" -> requestNotificationPermission(result)
            "sendNotification" -> sendNotification(call, result)
            "withdrawNotification" -> withdrawNotification(call, result)
            "flushNotificationEvents" -> flushNotificationEvents(result)
            "openFiles" -> openFiles(call, result)
            "saveFile" -> saveFile(call, result)
            "writeUriBytes" -> writeUriBytes(call, result)
            "getFileInfo" -> getFileInfo(call, result)
            "hasAllFilesAccess" -> hasAllFilesAccess(result)
            "requestAllFilesAccess" -> requestAllFilesAccess(result)
            else -> result.notImplemented()
        }
    }

    private fun flushNotificationEvents(result: Result) {
        dartReady = true
        val events = ArrayList(pendingNotificationEvents)
        pendingNotificationEvents.clear()
        result.success(events)
    }

    private fun hasAllFilesAccess(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            result.success(android.os.Environment.isExternalStorageManager())
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val ctx = activityProvider() ?: contextProvider()
            if (ctx == null) {
                result.success(false)
                return
            }
            val readOk = ctx.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            val writeOk = ctx.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            result.success(readOk && writeOk)
        } else {
            result.success(true)
        }
    }

    private fun requestAllFilesAccess(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            val act = activityProvider()
            val ctx = act ?: contextProvider()
            if (ctx == null) {
                result.success(false)
                return
            }
            val readOk = ctx.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            val writeOk = ctx.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
            if (readOk && writeOk) {
                result.success(true)
                return
            }
            if (act == null || pendingLegacyStorageResult != null) {
                result.success(false)
                return
            }
            try {
                pendingLegacyStorageResult = result
                act.requestPermissions(
                    arrayOf(
                        Manifest.permission.READ_EXTERNAL_STORAGE,
                        Manifest.permission.WRITE_EXTERNAL_STORAGE,
                    ),
                    REQ_LEGACY_STORAGE,
                )
            } catch (_: Exception) {
                pendingLegacyStorageResult = null
                result.success(false)
            }
            return
        }
        val ctx = activityProvider() ?: contextProvider()
            ?: return result.success(false)
        try {
            val intent = Intent(
                android.provider.Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                android.net.Uri.parse("package:${ctx.packageName}"),
            )
            if (ctx !is Activity) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            ctx.startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            try {
                val fallback = Intent(
                    android.provider.Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION,
                )
                if (ctx !is Activity) {
                    fallback.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                ctx.startActivity(fallback)
                result.success(true)
            } catch (e: Exception) {
                result.error("ALL_FILES_SETTINGS_ERROR", e.message, null)
            }
        }
    }

    private fun takePersistablePermissionBestEffort(ctx: Context, uri: Uri, dataFlags: Int) {
        val flags = dataFlags and (
            Intent.FLAG_GRANT_READ_URI_PERMISSION or
                Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            )
        if (flags == 0) return
        try {
            ctx.contentResolver.takePersistableUriPermission(uri, flags)
        } catch (_: SecurityException) {
            // Provider does not support persistable permissions; continue with temporary grant.
        } catch (_: Exception) {
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != pendingPortalRequestCode || pendingPortalResult == null) {
            return false
        }
        val result = pendingPortalResult!!
        pendingPortalResult = null
        pendingPortalRequestCode = 0

        if (requestCode == REQ_OPEN_DIRECTORY) {
            val treeUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (treeUri == null) {
                result.success(mapOf("status" to "cancelled"))
                return true
            }
            val ctx = activityProvider() ?: contextProvider()
            if (ctx != null) {
                takePersistablePermissionBestEffort(ctx, treeUri, data?.flags ?: 0)
            }
            val resolvedPath = UriCacheHelper.resolveTreeDisplayPath(treeUri)
                ?: treeUri.toString()
            synchronized(cacheLock) {
                cachedPathInfo[resolvedPath] = mapOf(
                    "uri" to treeUri.toString(),
                    "displayName" to File(resolvedPath).name.ifEmpty { resolvedPath },
                    "displayPath" to resolvedPath,
                )
            }
            result.success(mapOf("status" to "granted", "value" to listOf(resolvedPath)))
            return true
        }

        if (requestCode == REQ_OPEN_FILES) {
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.success(mapOf("status" to "cancelled"))
                return true
            }
            val ctx = (activityProvider() ?: contextProvider())?.applicationContext
            if (ctx == null) {
                result.success(
                    mapOf("status" to "error", "errorMessage" to "No active Android context."),
                )
                return true
            }
            val uris = mutableListOf<Uri>()
            val clipData = data.clipData
            if (clipData != null) {
                for (i in 0 until clipData.itemCount) {
                    clipData.getItemAt(i).uri?.let { uris.add(it) }
                }
            } else {
                data.data?.let { uris.add(it) }
            }
            if (uris.isEmpty()) {
                result.success(mapOf("status" to "cancelled"))
                return true
            }
            val dataFlags = data.flags
            for (uri in uris) {
                takePersistablePermissionBestEffort(ctx, uri, dataFlags)
            }
            ioExecutor.execute {
                val paths = mutableListOf<String>()
                val infoUpdates = mutableMapOf<String, Map<String, String>>()
                for (uri in uris) {
                    val localPath = UriCacheHelper.copyUriToCache(ctx, uri) ?: continue
                    paths.add(localPath)
                    val displayName = UriCacheHelper.resolveDisplayName(ctx, uri)
                    val displayPath = UriCacheHelper.resolveDisplayPath(ctx, uri, displayName)
                        ?: displayName
                    infoUpdates[localPath] = mapOf(
                        "uri" to uri.toString(),
                        "displayName" to displayName,
                        "displayPath" to displayPath,
                    )
                }
                synchronized(cacheLock) {
                    cachedPathInfo.putAll(infoUpdates)
                }
                mainHandler.post {
                    if (disposed) return@post
                    if (paths.isEmpty()) {
                        result.success(
                            mapOf(
                                "status" to "error",
                                "errorMessage" to "Failed to read selected file(s).",
                            ),
                        )
                    } else {
                        result.success(mapOf("status" to "granted", "value" to paths))
                    }
                }
            }
            return true
        }

        if (requestCode == REQ_SAVE_FILE) {
            val saveUri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (saveUri == null) {
                result.success(mapOf("status" to "cancelled"))
                return true
            }
            val ctx = activityProvider() ?: contextProvider()
            if (ctx != null) {
                takePersistablePermissionBestEffort(ctx, saveUri, data?.flags ?: 0)
            }
            result.success(mapOf("status" to "granted", "value" to saveUri.toString()))
            return true
        }

        return false
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode == REQ_LEGACY_STORAGE && pendingLegacyStorageResult != null) {
            val res = pendingLegacyStorageResult!!
            pendingLegacyStorageResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            res.success(granted)
            return true
        }
        if (requestCode != REQ_POST_NOTIFICATIONS || pendingNotificationPermissionResult == null) {
            return false
        }
        val result = pendingNotificationPermissionResult!!
        pendingNotificationPermissionResult = null
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(mapOf("status" to "granted", "value" to true))
        } else {
            result.success(
                mapOf(
                    "status" to "denied",
                    "value" to false,
                    "errorMessage" to "User denied POST_NOTIFICATIONS permission.",
                ),
            )
        }
        return true
    }

    fun handleNotificationIntent(intent: Intent?): Boolean {
        if (intent == null || !intent.hasExtra(EXTRA_NOTIF_ID)) {
            return false
        }
        val id = intent.getStringExtra(EXTRA_NOTIF_ID) ?: return false
        val actionId = intent.getStringExtra(EXTRA_NOTIF_ACTION) ?: ""
        val payload = intent.getStringExtra(EXTRA_NOTIF_PAYLOAD) ?: ""

        intent.removeExtra(EXTRA_NOTIF_ID)
        intent.removeExtra(EXTRA_NOTIF_ACTION)
        intent.removeExtra(EXTRA_NOTIF_PAYLOAD)

        val ctx = activityProvider() ?: contextProvider()
        val nm = ctx?.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(id.hashCode())

        val event = mapOf(
            "id" to id,
            "actionId" to actionId,
            "payload" to payload,
        )
        if (dartReady && !disposed) {
            channel.invokeMethod("onNotificationAction", event)
        } else {
            if (pendingNotificationEvents.size >= MAX_PENDING_NOTIFICATIONS) {
                pendingNotificationEvents.removeAt(0)
            }
            pendingNotificationEvents.add(event)
        }
        return true
    }

    private fun openUri(call: MethodCall, result: Result) {
        val uriStr = call.argument<String>("uri")
        if (uriStr.isNullOrBlank()) {
            result.success(mapOf("status" to "error", "errorMessage" to "Missing URI."))
            return
        }
        val act = activityProvider()
        val ctx = act ?: contextProvider()
        if (ctx == null) {
            result.success(mapOf("status" to "error", "errorMessage" to "No active Android context."))
            return
        }
        try {
            val parsed = Uri.parse(uriStr)
            val intent = if (parsed.scheme == "file" || (parsed.scheme == null && uriStr.startsWith("/"))) {
                val file = java.io.File(parsed.path ?: uriStr)
                val contentUri = com.carrster.libadwaitter.LibadwaitterFileProvider.registerFile(
                    "${ctx.packageName}.libadwaitter.fileprovider",
                    file,
                )
                val ext = file.extension.lowercase()
                val mimeType = if (ext == "apk") {
                    "application/vnd.android.package-archive"
                } else {
                    android.webkit.MimeTypeMap.getSingleton()
                        .getMimeTypeFromExtension(ext) ?: "*/*"
                }
                if (ext == "apk" &&
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                    !ctx.packageManager.canRequestPackageInstalls()
                ) {
                    val settingsIntent = Intent(
                        android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${ctx.packageName}"),
                    ).apply {
                        if (act == null) {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                    }
                    ctx.startActivity(settingsIntent)
                    result.success(
                        mapOf(
                            "status" to "denied",
                            "errorMessage" to "Permission required to install unknown apps.",
                        ),
                    )
                    return
                }
                Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(contentUri, mimeType)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    if (act == null || ext == "apk") {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                }
            } else {
                Intent(Intent.ACTION_VIEW, parsed).apply {
                    if (act == null) {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                }
            }
            ctx.startActivity(intent)
            result.success(mapOf("status" to "granted"))
        } catch (_: ActivityNotFoundException) {
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to "No application found to open URI: $uriStr",
                ),
            )
        } catch (e: Exception) {
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to (e.message ?: "Failed to open URI."),
                ),
            )
        }
    }

    private fun requestNotificationPermission(result: Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(mapOf("status" to "granted", "value" to true))
            return
        }
        val act = activityProvider()
        val ctx = act ?: contextProvider()
        if (ctx == null) {
            result.success(mapOf("status" to "error", "errorMessage" to "No active Android context."))
            return
        }
        if (ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(mapOf("status" to "granted", "value" to true))
            return
        }
        if (act == null) {
            result.success(
                mapOf(
                    "status" to "denied",
                    "value" to false,
                    "errorMessage" to "No active Android activity to request permission.",
                ),
            )
            return
        }
        if (pendingNotificationPermissionResult != null) {
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to "A notification permission request is already in progress.",
                ),
            )
            return
        }
        pendingNotificationPermissionResult = result
        try {
            act.requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_POST_NOTIFICATIONS,
            )
        } catch (e: Exception) {
            pendingNotificationPermissionResult = null
            result.success(
                mapOf(
                    "status" to "error",
                    "value" to false,
                    "errorMessage" to (e.message ?: "Failed to request notification permission."),
                ),
            )
        }
    }

    private fun withdrawNotification(call: MethodCall, result: Result) {
        val id = call.argument<String>("id") ?: "default"
        val ctx = activityProvider() ?: contextProvider()
        if (ctx == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "No active Android context."),
            )
            return
        }
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (nm == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "NotificationManager unavailable."),
            )
            return
        }
        nm.cancel(id.hashCode())
        result.success(mapOf("status" to "granted"))
    }

    private fun openFiles(call: MethodCall, result: Result) {
        val act = activityProvider()
        if (act == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "No active Android activity."),
            )
            return
        }
        if (pendingPortalResult != null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "Another file dialog is already open."),
            )
            return
        }
        val multiple = call.argument<Boolean>("multiple") ?: false
        val directory = call.argument<Boolean>("directory") ?: false
        val reqCode: Int
        val intent: Intent
        if (directory) {
            reqCode = REQ_OPEN_DIRECTORY
            intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                )
            }
        } else {
            reqCode = REQ_OPEN_FILES
            intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                )
                type = "*/*"
                if (multiple) {
                    putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                }
            }
        }
        pendingPortalResult = result
        pendingPortalRequestCode = reqCode
        try {
            act.startActivityForResult(intent, reqCode)
        } catch (e: Exception) {
            pendingPortalResult = null
            pendingPortalRequestCode = 0
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to (e.message ?: "Failed to open file chooser."),
                ),
            )
        }
    }

    private fun saveFile(call: MethodCall, result: Result) {
        val act = activityProvider()
        if (act == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "No active Android activity."),
            )
            return
        }
        if (pendingPortalResult != null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "Another file dialog is already open."),
            )
            return
        }
        val currentName = call.argument<String>("currentName") ?: "file"
        val lower = currentName.lowercase()
        val mime = when {
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".txt") ||
                lower.endsWith(".md") ||
                lower.endsWith(".json") ||
                lower.endsWith(".dart") ||
                lower.endsWith(".yaml") ||
                lower.endsWith(".yml") ||
                lower.endsWith(".xml") ||
                lower.endsWith(".csv") ||
                lower.endsWith(".log") -> "text/plain"
            else -> "application/octet-stream"
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
            )
            type = mime
            putExtra(Intent.EXTRA_TITLE, currentName)
        }
        pendingPortalResult = result
        pendingPortalRequestCode = REQ_SAVE_FILE
        try {
            act.startActivityForResult(intent, REQ_SAVE_FILE)
        } catch (e: Exception) {
            pendingPortalResult = null
            pendingPortalRequestCode = 0
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to (e.message ?: "Failed to open save dialog."),
                ),
            )
        }
    }

    private fun getFileInfo(call: MethodCall, result: Result) {
        val path = call.argument<String>("path")
        val info = if (path != null) synchronized(cacheLock) { cachedPathInfo[path] } else null
        result.success(mapOf("status" to "granted", "value" to info))
    }

    private fun writeUriBytes(call: MethodCall, result: Result) {
        val ctx = (activityProvider() ?: contextProvider())?.applicationContext
        if (ctx == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "No active Android context."),
            )
            return
        }
        val uriStr = call.argument<String>("uri")
        val bytes = call.argument<ByteArray>("bytes")
        if (uriStr == null || bytes == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "Missing URI or bytes payload."),
            )
            return
        }
        val payload = bytes.copyOf()
        ioExecutor.execute {
            try {
                val uri = Uri.parse(uriStr)
                val stream = try {
                    ctx.contentResolver.openOutputStream(uri, "wt")
                } catch (_: Exception) {
                    ctx.contentResolver.openOutputStream(uri, "rwt")
                }
                if (stream == null) {
                    mainHandler.post {
                        if (!disposed) {
                            result.success(
                                mapOf(
                                    "status" to "error",
                                    "errorMessage" to "Unable to open output stream for URI.",
                                ),
                            )
                        }
                    }
                    return@execute
                }
                stream.use { out ->
                    out.write(payload)
                    out.flush()
                }
                mainHandler.post {
                    if (!disposed) {
                        result.success(mapOf("status" to "granted", "value" to true))
                    }
                }
            } catch (e: Exception) {
                mainHandler.post {
                    if (!disposed) {
                        result.success(
                            mapOf(
                                "status" to "error",
                                "errorMessage" to (e.message ?: "Failed to write URI bytes."),
                            ),
                        )
                    }
                }
            }
        }
    }

    private fun shareContent(call: MethodCall, result: Result) {
        val act = activityProvider()
        val ctx = act ?: contextProvider()
        if (ctx == null) {
            result.success(mapOf("status" to "error", "errorMessage" to "No active Android context."))
            return
        }
        val text = call.argument<String>("text")
        val subject = call.argument<String>("subject")
        val title = call.argument<String>("title") ?: "Share"
        val filePaths = call.argument<List<String>>("filePaths") ?: emptyList()

        try {
            val authority = "${ctx.packageName}.libadwaitter.fileprovider"
            val uris = ArrayList<Uri>()
            for (path in filePaths) {
                val file = File(path)
                if (file.exists() && file.isFile && file.canRead()) {
                    uris.add(LibadwaitterFileProvider.registerFile(authority, file))
                }
            }

            val shareIntent = when {
                uris.size > 1 -> Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                    type = "*/*"
                    putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                uris.size == 1 -> Intent(Intent.ACTION_SEND).apply {
                    type = ctx.contentResolver.getType(uris[0]) ?: "*/*"
                    putExtra(Intent.EXTRA_STREAM, uris[0])
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                else -> Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                }
            }

            if (!text.isNullOrEmpty()) {
                shareIntent.putExtra(Intent.EXTRA_TEXT, text)
            }
            if (!subject.isNullOrEmpty()) {
                shareIntent.putExtra(Intent.EXTRA_SUBJECT, subject)
            }

            val chooser = Intent.createChooser(shareIntent, title).apply {
                if (act == null) {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
            }
            ctx.startActivity(chooser)
            result.success(mapOf("status" to "granted"))
        } catch (e: Exception) {
            result.success(
                mapOf(
                    "status" to "error",
                    "errorMessage" to (e.message ?: "Failed to open share sheet."),
                ),
            )
        }
    }

    private fun sendNotification(call: MethodCall, result: Result) {
        val ctx = activityProvider() ?: contextProvider()
        if (ctx == null) {
            result.success(mapOf("status" to "error", "errorMessage" to "No active Android context."))
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(
                mapOf(
                    "status" to "denied",
                    "errorMessage" to "POST_NOTIFICATIONS permission not granted.",
                ),
            )
            return
        }

        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (nm == null) {
            result.success(
                mapOf("status" to "error", "errorMessage" to "NotificationManager unavailable."),
            )
            return
        }

        val id = call.argument<String>("id") ?: "default"
        val title = call.argument<String>("title") ?: ""
        val body = call.argument<String>("body")
        val priority = call.argument<String>("priority") ?: "normal"
        val payload = call.argument<String>("payload") ?: ""
        val actions = call.argument<List<Map<String, Any?>>>("actions") ?: emptyList()

        val channelId = when (priority) {
            "low" -> "libadwaitter_low"
            "high" -> "libadwaitter_high"
            "urgent" -> "libadwaitter_urgent"
            else -> "libadwaitter_default"
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val importance = when (priority) {
                "low" -> NotificationManager.IMPORTANCE_LOW
                "high", "urgent" -> NotificationManager.IMPORTANCE_HIGH
                else -> NotificationManager.IMPORTANCE_DEFAULT
            }
            val channelName = when (priority) {
                "low" -> "Background Notifications"
                "high" -> "Important Notifications"
                "urgent" -> "Urgent Notifications"
                else -> "General Notifications"
            }
            if (nm.getNotificationChannel(channelId) == null) {
                nm.createNotificationChannel(NotificationChannel(channelId, channelName, importance))
            }
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(ctx, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(ctx)
        }

        val metaStatIcon = try {
            val appInfo = ctx.packageManager.getApplicationInfo(
                ctx.packageName,
                PackageManager.GET_META_DATA,
            )
            appInfo.metaData?.getInt("com.carrster.libadwaitter.notification_icon", 0) ?: 0
        } catch (_: Throwable) {
            0
        }
        val customStatIcon = if (metaStatIcon != 0) {
            metaStatIcon
        } else {
            ctx.resources.getIdentifier(
                "ic_stat_notification",
                "drawable",
                ctx.packageName,
            )
        }
        val smallIcon = when {
            customStatIcon != 0 -> customStatIcon
            ctx.applicationInfo.icon != 0 -> ctx.applicationInfo.icon
            else -> android.R.drawable.ic_dialog_info
        }

        builder
            .setSmallIcon(smallIcon)
            .setContentTitle(title)
            .setAutoCancel(true)

        if (!body.isNullOrEmpty()) {
            builder.setContentText(body)
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            val legacyPriority = when (priority) {
                "low" -> Notification.PRIORITY_LOW
                "high" -> Notification.PRIORITY_HIGH
                "urgent" -> Notification.PRIORITY_MAX
                else -> Notification.PRIORITY_DEFAULT
            }
            @Suppress("DEPRECATION")
            builder.setPriority(legacyPriority)
        }

        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0

        val launchIntent = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
        if (launchIntent != null) {
            val contentIntent = Intent(launchIntent).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                putExtra(EXTRA_NOTIF_ID, id)
                putExtra(EXTRA_NOTIF_ACTION, "")
                putExtra(EXTRA_NOTIF_PAYLOAD, payload)
            }
            val contentPending = PendingIntent.getActivity(
                ctx,
                id.hashCode(),
                contentIntent,
                pendingFlags,
            )
            builder.setContentIntent(contentPending)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                actions.take(3).forEachIndexed { index, actionMap ->
                    val actionId = actionMap["id"] as? String ?: return@forEachIndexed
                    val label = actionMap["label"] as? String ?: return@forEachIndexed
                    val actionIntent = Intent(launchIntent).apply {
                        addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                        putExtra(EXTRA_NOTIF_ID, id)
                        putExtra(EXTRA_NOTIF_ACTION, actionId)
                        putExtra(EXTRA_NOTIF_PAYLOAD, payload)
                    }
                    val reqCode = (id.hashCode() * 31) + index + 1
                    val actionPending = PendingIntent.getActivity(
                        ctx,
                        reqCode,
                        actionIntent,
                        pendingFlags,
                    )
                    @Suppress("DEPRECATION")
                    builder.addAction(Notification.Action.Builder(0, label, actionPending).build())
                }
            }
        }

        nm.notify(id.hashCode(), builder.build())
        result.success(mapOf("status" to "granted"))
    }
}
