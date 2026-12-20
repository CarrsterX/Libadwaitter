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
import android.os.Build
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

internal class DndChannel(
    messenger: BinaryMessenger,
) : MethodCallHandler {
    private val channel = MethodChannel(messenger, "libadwaitter/dnd")
    private var attachedActivity: Activity? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        attachedActivity = null
    }

    private var clipboardPaths: List<String> = emptyList()
    private var clipboardIsCut: Boolean = false

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "startDrag" -> result.success(startOutgoingDrag(call))
            "setClipboardFiles" -> result.success(setClipboardFiles(call))
            "getClipboardFiles" -> result.success(getClipboardFiles())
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
                val clip = ClipData(
                    ClipDescription(
                        if (isCut) "libadwaitter:cut" else "libadwaitter:copy",
                        mimeTypes.toTypedArray(),
                    ),
                    items.first(),
                )
                for (i in 1 until items.size) {
                    clip.addItem(items[i])
                }
                cm.setPrimaryClip(clip)
            }
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun getClipboardFiles(): Map<String, Any> {
        val act = attachedActivity
        val resolved = mutableListOf<String>()
        var isCut = false
        if (act != null) {
            try {
                val cm = act.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                val clip = cm?.primaryClip
                if (clip != null && clip.itemCount > 0) {
                    val label = clip.description?.label?.toString() ?: ""
                    if (label == "libadwaitter:cut" || label == "libadwaitter:copy") {
                        isCut = label == "libadwaitter:cut"
                        resolved.addAll(clipboardPaths)
                    } else {
                        for (i in 0 until clip.itemCount) {
                            val uri = clip.getItemAt(i)?.uri ?: continue
                            val cached = UriCacheHelper.copyUriToCache(act, uri)
                            if (cached != null) resolved.add(cached)
                        }
                    }
                }
            } catch (_: Throwable) {
            }
        }
        return mapOf("files" to resolved, "isCut" to isCut)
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
        val density = act.resources.displayMetrics.density.coerceAtLeast(1f)
        act.window.decorView.setOnDragListener { _, event ->
            when (event.action) {
                DragEvent.ACTION_DRAG_STARTED -> true
                DragEvent.ACTION_DRAG_ENTERED -> {
                    channel.invokeMethod(
                        "onDropEvent",
                        mapOf(
                            "type" to "enter",
                            "x" to (event.x / density).toDouble(),
                            "y" to (event.y / density).toDouble(),
                        ),
                    )
                    true
                }
                DragEvent.ACTION_DRAG_LOCATION -> {
                    channel.invokeMethod(
                        "onDropEvent",
                        mapOf(
                            "type" to "update",
                            "x" to (event.x / density).toDouble(),
                            "y" to (event.y / density).toDouble(),
                        ),
                    )
                    true
                }
                DragEvent.ACTION_DRAG_EXITED, DragEvent.ACTION_DRAG_ENDED -> {
                    channel.invokeMethod("onDropEvent", mapOf("type" to "leave"))
                    true
                }
                DragEvent.ACTION_DROP -> {
                    val localPaths = (event.localState as? List<*>)
                        ?.filterIsInstance<String>()
                        ?.filter { it.isNotEmpty() }
                    if (!localPaths.isNullOrEmpty()) {
                        val payload = mutableMapOf<String, Any>(
                            "type" to "drop",
                            "x" to (event.x / density).toDouble(),
                            "y" to (event.y / density).toDouble(),
                            "files" to localPaths,
                        )
                        channel.invokeMethod("onDropEvent", payload)
                        return@setOnDragListener true
                    }
                    val perms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        act.requestDragAndDropPermissions(event)
                    } else {
                        null
                    }
                    try {
                        val files = mutableListOf<String>()
                        val texts = mutableListOf<String>()
                        val clip = event.clipData
                        if (clip != null) {
                            for (i in 0 until clip.itemCount) {
                                val item = clip.getItemAt(i)
                                item.uri?.let { uri ->
                                    UriCacheHelper.copyUriToCache(act, uri)?.let { files.add(it) }
                                }
                                item.text?.toString()?.takeIf { it.isNotBlank() }?.let {
                                    texts.add(it)
                                }
                            }
                        }
                        val payload = mutableMapOf<String, Any>(
                            "type" to "drop",
                            "x" to (event.x / density).toDouble(),
                            "y" to (event.y / density).toDouble(),
                        )
                        if (files.isNotEmpty()) {
                            payload["files"] = files
                        }
                        if (texts.isNotEmpty()) {
                            payload["text"] = texts.joinToString("\n")
                        }
                        channel.invokeMethod("onDropEvent", payload)
                    } finally {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            perms?.release()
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
