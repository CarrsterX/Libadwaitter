package com.carrster.libadwaitter.dnd

import android.app.Activity
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Point
import android.graphics.RectF
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.view.DragEvent
import android.view.View
import com.carrster.libadwaitter.LibadwaitterFileProvider
import com.carrster.libadwaitter.core.UriCacheHelper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.util.concurrent.Executors

internal class DndChannel(
    messenger: BinaryMessenger,
) : MethodCallHandler {
    private companion object {
        const val PREFS_NAME = "libadwaitter_dnd_clipboard"
        const val KEY_PATHS = "clipboard_paths"
        const val EXTRA_PATHS = "libadwaitter_paths"
    }

    private val channel = MethodChannel(messenger, "libadwaitter/dnd")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    @Volatile
    private var disposed: Boolean = false
    private var attachedActivity: Activity? = null
    private var hasSentEnter: Boolean = false

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        disposed = true
        detach(attachedActivity)
        ioExecutor.shutdownNow()
        channel.setMethodCallHandler(null)
    }

    private var clipboardPaths: List<String> = emptyList()
    private var clipboardIsCut: Boolean = false

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "startDrag" -> result.success(startOutgoingDrag(call))
            "setClipboardFiles" -> result.success(setClipboardFiles(call))
            "getClipboardFiles" -> getClipboardFiles(result)
            else -> result.notImplemented()
        }
    }

    private fun setClipboardFiles(call: MethodCall): Boolean {
        val act = attachedActivity ?: return false
        val filePaths = call.argument<List<String>>("files") ?: emptyList()
        val isCut = call.argument<Boolean>("isCut") ?: false
        if (filePaths.isEmpty()) return false
        clipboardPaths = filePaths
        clipboardIsCut = isCut
        return try {
            val cm = act.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                ?: return false
            val authority = "${act.packageName}.libadwaitter.fileprovider"
            val items = mutableListOf<ClipData.Item>()
            val mimeTypes = mutableSetOf<String>()
            for (path in filePaths) {
                val file = File(path)
                if (file.exists() && file.canRead()) {
                    val uri = LibadwaitterFileProvider.registerFile(authority, file)
                    items.add(ClipData.Item(uri))
                    mimeTypes.add(if (file.isDirectory) "resource/folder" else "*/*")
                }
            }
            if (items.isNotEmpty()) {
                val description = ClipDescription(
                    if (isCut) "libadwaitter:cut" else "libadwaitter:copy",
                    mimeTypes.toTypedArray(),
                )
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    val extras = PersistableBundle()
                    extras.putStringArray(EXTRA_PATHS, filePaths.toTypedArray())
                    description.extras = extras
                }
                val clip = ClipData(description, items.first())
                for (i in 1 until items.size) {
                    clip.addItem(items[i])
                }
                cm.setPrimaryClip(clip)
                act.applicationContext
                    .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putString(KEY_PATHS, filePaths.joinToString("\u0000"))
                    .apply()
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun getClipboardFiles(result: Result) {
        val act = attachedActivity
        if (act == null) {
            result.success(mapOf("files" to emptyList<String>(), "isCut" to false))
            return
        }
        try {
            val cm = act.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            val clip = cm?.primaryClip
            if (clip == null || clip.itemCount == 0) {
                result.success(mapOf("files" to emptyList<String>(), "isCut" to false))
                return
            }
            val label = clip.description?.label?.toString() ?: ""
            if (label == "libadwaitter:cut" || label == "libadwaitter:copy") {
                val isCut = label == "libadwaitter:cut"
                var paths = clipboardPaths
                if (paths.isEmpty() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    paths = clip.description?.extras?.getStringArray(EXTRA_PATHS)?.toList()
                        ?: emptyList()
                }
                if (paths.isEmpty()) {
                    val saved = act.applicationContext
                        .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                        .getString(KEY_PATHS, null)
                    if (!saved.isNullOrEmpty()) {
                        paths = saved.split("\u0000").filter { it.isNotEmpty() }
                    }
                }
                result.success(mapOf("files" to paths, "isCut" to isCut))
                return
            }
            val uris = mutableListOf<Uri>()
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i)?.uri?.let { uris.add(it) }
            }
            if (uris.isEmpty()) {
                result.success(mapOf("files" to emptyList<String>(), "isCut" to false))
                return
            }
            val appCtx = act.applicationContext
            ioExecutor.execute {
                val resolved = mutableListOf<String>()
                for (uri in uris) {
                    UriCacheHelper.copyUriToCache(appCtx, uri)?.let { resolved.add(it) }
                }
                mainHandler.post {
                    if (!disposed) {
                        result.success(mapOf("files" to resolved, "isCut" to false))
                    }
                }
            }
        } catch (_: Throwable) {
            result.success(mapOf("files" to emptyList<String>(), "isCut" to false))
        }
    }

    private fun startOutgoingDrag(call: MethodCall): Boolean {
        val act = attachedActivity ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return false

        val filePaths = call.argument<List<String>>("files") ?: emptyList()
        val text = call.argument<String>("text")

        val authority = "${act.packageName}.libadwaitter.fileprovider"
        val items = mutableListOf<ClipData.Item>()
        val mimeTypes = mutableSetOf<String>()

        for (path in filePaths) {
            val file = File(path)
            if (file.exists() && file.canRead()) {
                val uri = LibadwaitterFileProvider.registerFile(authority, file)
                items.add(ClipData.Item(uri))
                mimeTypes.add(act.contentResolver.getType(uri) ?: "*/*")
            }
        }
        if (!text.isNullOrEmpty()) {
            items.add(ClipData.Item(text))
            mimeTypes.add(ClipDescription.MIMETYPE_TEXT_PLAIN)
        }
        if (items.isEmpty()) return false

        val label = when {
            filePaths.size > 1 -> "${filePaths.size} items"
            filePaths.size == 1 -> File(filePaths.first()).name
            else -> "Text"
        }
        val clipData = ClipData(
            ClipDescription(label, mimeTypes.toTypedArray()),
            items.first(),
        )
        for (i in 1 until items.size) {
            clipData.addItem(items[i])
        }

        val decorView = act.window.decorView
        val density = act.resources.displayMetrics.density.coerceAtLeast(1f)
        val isDirectory = filePaths.size == 1 && File(filePaths.first()).isDirectory
        val localState = if (filePaths.isNotEmpty()) ArrayList(filePaths) else null
        val flags = View.DRAG_FLAG_GLOBAL or View.DRAG_FLAG_GLOBAL_URI_READ
        return try {
            decorView.startDragAndDrop(
                clipData,
                _PillDragShadowBuilder(label, density, isDirectory, filePaths.size),
                localState,
                flags,
            )
        } catch (_: Throwable) {
            false
        }
    }

    fun attach(act: Activity) {
        attachedActivity = act
        hasSentEnter = false
        act.window.decorView.setOnDragListener { _, event ->
            val density = act.resources.displayMetrics.density.coerceAtLeast(1f)
            when (event.action) {
                DragEvent.ACTION_DRAG_STARTED, DragEvent.ACTION_DRAG_ENTERED -> {
                    // Android reports (0, 0) for ACTION_DRAG_ENTERED; defer
                    // emitting "enter" until the first ACTION_DRAG_LOCATION
                    // provides valid pointer coordinates.
                    hasSentEnter = false
                    true
                }
                DragEvent.ACTION_DRAG_LOCATION -> {
                    val eventType = if (!hasSentEnter) {
                        hasSentEnter = true
                        "enter"
                    } else {
                        "update"
                    }
                    if (!disposed) {
                        channel.invokeMethod(
                            "onDropEvent",
                            mapOf(
                                "type" to eventType,
                                "x" to (event.x / density).toDouble(),
                                "y" to (event.y / density).toDouble(),
                            ),
                        )
                    }
                    true
                }
                DragEvent.ACTION_DRAG_EXITED, DragEvent.ACTION_DRAG_ENDED -> {
                    hasSentEnter = false
                    if (!disposed) {
                        channel.invokeMethod("onDropEvent", mapOf("type" to "leave"))
                    }
                    true
                }
                DragEvent.ACTION_DROP -> {
                    hasSentEnter = false
                    val dropX = (event.x / density).toDouble()
                    val dropY = (event.y / density).toDouble()
                    val clip = event.clipData
                    val texts = mutableListOf<String>()
                    val uris = mutableListOf<Uri>()
                    if (clip != null) {
                        for (i in 0 until clip.itemCount) {
                            val item = clip.getItemAt(i)
                            item.uri?.let { uris.add(it) }
                            item.text?.toString()?.takeIf { it.isNotBlank() }?.let {
                                texts.add(it)
                            }
                        }
                    }
                    val localPaths = (event.localState as? List<*>)
                        ?.filterIsInstance<String>()
                        ?.filter { it.isNotEmpty() }
                    if (!localPaths.isNullOrEmpty()) {
                        val payload = mutableMapOf<String, Any>(
                            "type" to "drop",
                            "x" to dropX,
                            "y" to dropY,
                            "files" to localPaths,
                        )
                        if (texts.isNotEmpty()) {
                            payload["text"] = texts.joinToString("\n")
                        }
                        if (!disposed) {
                            channel.invokeMethod("onDropEvent", payload)
                        }
                        return@setOnDragListener true
                    }
                    if (uris.isEmpty()) {
                        val payload = mutableMapOf<String, Any>(
                            "type" to "drop",
                            "x" to dropX,
                            "y" to dropY,
                        )
                        if (texts.isNotEmpty()) {
                            payload["text"] = texts.joinToString("\n")
                        }
                        if (!disposed) {
                            channel.invokeMethod("onDropEvent", payload)
                        }
                        return@setOnDragListener true
                    }
                    val perms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        act.requestDragAndDropPermissions(event)
                    } else {
                        null
                    }
                    val appCtx = act.applicationContext
                    ioExecutor.execute {
                        val files = mutableListOf<String>()
                        try {
                            for (uri in uris) {
                                UriCacheHelper.copyUriToCache(appCtx, uri)?.let { files.add(it) }
                            }
                        } finally {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                perms?.release()
                            }
                        }
                        val payload = mutableMapOf<String, Any>(
                            "type" to "drop",
                            "x" to dropX,
                            "y" to dropY,
                        )
                        if (files.isNotEmpty()) {
                            payload["files"] = files
                        }
                        if (texts.isNotEmpty()) {
                            payload["text"] = texts.joinToString("\n")
                        }
                        mainHandler.post {
                            if (!disposed) {
                                channel.invokeMethod("onDropEvent", payload)
                            }
                        }
                    }
                    true
                }
                else -> false
            }
        }
    }

    fun detach(act: Activity?) {
        act?.window?.decorView?.setOnDragListener(null)
        if (attachedActivity == act) {
            attachedActivity = null
        }
    }

    private class _PillDragShadowBuilder(
        label: String,
        private val density: Float,
        private val isDirectory: Boolean,
        private val itemCount: Int,
    ) : View.DragShadowBuilder() {
        private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 13f * density
        }
        private val badgeTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 11f * density
            isFakeBoldText = true
            textAlign = Paint.Align.CENTER
        }
        private val badgeBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(53, 132, 228)
        }
        private val glyphPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(230, 255, 255, 255)
            style = Paint.Style.STROKE
            strokeWidth = 1.5f * density
            strokeJoin = Paint.Join.ROUND
            strokeCap = Paint.Cap.ROUND
        }
        private val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(230, 42, 42, 46)
        }
        private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.argb(90, 255, 255, 255)
            style = Paint.Style.STROKE
            strokeWidth = 1f * density
        }

        private val widthPx: Int
        private val heightPx: Int
        private val displayLabel: String
        private val leadingSpace = 24f * density

        init {
            val maxW = (204f * density).toInt()
            val minW = (84f * density).toInt()
            val padH = 14f * density
            heightPx = (36f * density).toInt().coerceAtLeast(1)
            val measured = textPaint.measureText(label)
            val desiredW = (measured + padH * 2f + leadingSpace).toInt()
            widthPx = desiredW.coerceIn(minW, maxW).coerceAtLeast(1)
            displayLabel = if (desiredW > maxW && label.length > 3) {
                var cut = label
                while (cut.length > 3 &&
                    textPaint.measureText("$cut…") + padH * 2f + leadingSpace > maxW
                ) {
                    cut = cut.dropLast(1)
                }
                "$cut…"
            } else {
                label
            }
        }

        override fun onProvideShadowMetrics(outShadowSize: Point, outShadowTouchPoint: Point) {
            outShadowSize.set(widthPx, heightPx)
            outShadowTouchPoint.set(widthPx / 2, heightPx / 2)
        }

        override fun onDrawShadow(canvas: Canvas) {
            val rect = RectF(
                0.5f * density,
                0.5f * density,
                widthPx.toFloat() - 0.5f * density,
                heightPx.toFloat() - 0.5f * density,
            )
            val radius = heightPx / 2f
            canvas.drawRoundRect(rect, radius, radius, bgPaint)
            canvas.drawRoundRect(rect, radius, radius, borderPaint)

            val cy = heightPx / 2f
            val glyphCx = 18f * density
            if (itemCount > 1) {
                val badgeR = 9f * density
                canvas.drawCircle(glyphCx, cy, badgeR, badgeBgPaint)
                val countText = if (itemCount > 99) "99+" else itemCount.toString()
                val bfm = badgeTextPaint.fontMetrics
                val by = cy - (bfm.ascent + bfm.descent) / 2f
                canvas.drawText(countText, glyphCx, by, badgeTextPaint)
            } else if (isDirectory) {
                val l = glyphCx - 6.5f * density
                val t = cy - 5f * density
                val r = glyphCx + 6.5f * density
                val b = cy + 5f * density
                val folderRect = RectF(l, t + 2f * density, r, b)
                canvas.drawRoundRect(folderRect, 1.5f * density, 1.5f * density, glyphPaint)
                canvas.drawLine(l + 1f * density, t + 2f * density, l + 5f * density, t, glyphPaint)
            } else {
                val l = glyphCx - 5f * density
                val t = cy - 6.5f * density
                val r = glyphCx + 5f * density
                val b = cy + 6.5f * density
                canvas.drawRoundRect(RectF(l, t, r, b), 1.5f * density, 1.5f * density, glyphPaint)
            }

            val textX = 32f * density
            val fm = textPaint.fontMetrics
            val y = cy - (fm.ascent + fm.descent) / 2f
            canvas.drawText(displayLabel, textX, y, textPaint)
        }
    }
}
