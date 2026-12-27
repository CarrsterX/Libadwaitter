package com.carrster.libadwaitter.media

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

internal class MediaChannel(
    messenger: BinaryMessenger,
    private val contextProvider: () -> Context?,
    private val activityProvider: () -> Activity?,
) : MethodCallHandler {
    private companion object {
        const val CUSTOM_ACTION_SHUFFLE = "com.carrster.libadwaitter.ACTION_SHUFFLE"
        const val CUSTOM_ACTION_LOOP = "com.carrster.libadwaitter.ACTION_LOOP"
        const val EXTRA_MEDIA_COMMAND = "libadwaitter_media_command"
        const val MEDIA_NOTIFICATION_ID = 41999
        const val MEDIA_CHANNEL_ID = "libadwaitter_media"
        const val MAX_ARTWORK_DIM = 512
    }

    private val channel = MethodChannel(messenger, "libadwaitter/media")
    private val mainHandler = Handler(Looper.getMainLooper())
    private val artExecutor = Executors.newSingleThreadExecutor()
    private val artGeneration = AtomicLong(0L)
    private var mediaSession: MediaSession? = null
    private var mediaReceiver: BroadcastReceiver? = null
    private var receiverContext: Context? = null
    @Volatile
    private var disposed: Boolean = false
    private var mediaTitle: String = ""
    private var mediaArtist: String = ""
    private var mediaAlbum: String = ""
    private var mediaArtUrl: String? = null
    private var mediaArtBitmap: Bitmap? = null
    private var mediaDurationMs: Long = 0L
    private var mediaStatus: String = "stopped"
    private var mediaPositionMs: Long = 0L
    private var mediaRate: Float = 1.0f
    private var mediaLoopMode: String = "none"
    private var mediaShuffle: Boolean = false
    private var mediaCanGoNext: Boolean = true
    private var mediaCanGoPrevious: Boolean = true
    private var mediaCanPlay: Boolean = true
    private var mediaCanPause: Boolean = true
    private var mediaCanSeek: Boolean = true

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        disposed = true
        artGeneration.incrementAndGet()
        releaseMediaSession()
        artExecutor.shutdownNow()
        channel.setMethodCallHandler(null)
    }

    private fun mediaControlAction(ctx: Context): String =
        "${ctx.packageName}.libadwaitter.MEDIA_CONTROL"

    private fun appContext(): Context? {
        return contextProvider()?.applicationContext
            ?: activityProvider()?.applicationContext
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "setMetadata" -> {
                ensureMediaSession()
                mediaTitle = call.argument<String>("title") ?: ""
                mediaArtist = call.argument<String>("artist") ?: ""
                mediaAlbum = call.argument<String>("album") ?: ""
                val nextArtUrl = call.argument<String>("artUrl")?.takeIf { it.isNotBlank() }
                val durationUs = (call.argument<Number>("durationUs"))?.toLong() ?: 0L
                mediaDurationMs = if (durationUs > 0) durationUs / 1000L else 0L
                if (nextArtUrl != mediaArtUrl) {
                    mediaArtUrl = nextArtUrl
                    mediaArtBitmap = null
                    loadArtworkAsync(nextArtUrl)
                }
                updateAndroidMediaMetadata()
                updateAndroidMediaNotification()
                result.success(null)
            }
            "setPlaybackState" -> {
                ensureMediaSession()
                mediaStatus = call.argument<String>("status") ?: "stopped"
                val posUs = (call.argument<Number>("positionUs"))?.toLong() ?: 0L
                mediaPositionMs = if (posUs > 0) posUs / 1000L else 0L
                mediaRate = (call.argument<Number>("rate"))?.toFloat() ?: 1.0f
                mediaLoopMode = call.argument<String>("loopMode") ?: "none"
                mediaShuffle = call.argument<Boolean>("shuffle") ?: false
                mediaCanGoNext = call.argument<Boolean>("canGoNext") ?: true
                mediaCanGoPrevious = call.argument<Boolean>("canGoPrevious") ?: true
                mediaCanPlay = call.argument<Boolean>("canPlay") ?: true
                mediaCanPause = call.argument<Boolean>("canPause") ?: true
                mediaCanSeek = call.argument<Boolean>("canSeek") ?: true
                updateAndroidPlaybackState()
                updateAndroidMediaNotification()
                result.success(null)
            }
            "setPosition" -> {
                val posUs = (call.argument<Number>("positionUs"))?.toLong() ?: 0L
                mediaPositionMs = if (posUs > 0) posUs / 1000L else 0L
                updateAndroidPlaybackState()
                result.success(null)
            }
            "dispose" -> {
                releaseMediaSession()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun dispatchMediaCommand(
        command: String,
        positionUs: Long? = null,
        loopMode: String? = null,
        shuffle: Boolean? = null,
    ) {
        val args = mutableMapOf<String, Any>("command" to command)
        if (positionUs != null) {
            args["positionUs"] = positionUs
        }
        if (loopMode != null) {
            args["loopMode"] = loopMode
        }
        if (shuffle != null) {
            args["shuffle"] = shuffle
        }
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (!disposed) {
                channel.invokeMethod("onMediaCommand", args)
            }
        } else {
            mainHandler.post {
                if (!disposed) {
                    channel.invokeMethod("onMediaCommand", args)
                }
            }
        }
    }

    private fun toggleShuffleFromSystem() {
        mediaShuffle = !mediaShuffle
        dispatchMediaCommand("setShuffle", shuffle = mediaShuffle)
        updateAndroidPlaybackState()
        updateAndroidMediaNotification()
    }

    private fun cycleLoopFromSystem() {
        mediaLoopMode = when (mediaLoopMode) {
            "none" -> "playlist"
            "playlist" -> "track"
            else -> "none"
        }
        dispatchMediaCommand("setLoopMode", loopMode = mediaLoopMode)
        updateAndroidPlaybackState()
        updateAndroidMediaNotification()
    }

    private fun loadArtworkAsync(artUrl: String?) {
        val gen = artGeneration.incrementAndGet()
        if (artUrl.isNullOrBlank()) return
        val localPath = when {
            artUrl.startsWith("file://", ignoreCase = true) -> Uri.parse(artUrl).path
            artUrl.startsWith("/") -> artUrl
            else -> null
        } ?: return
        artExecutor.execute {
            val bmp = try {
                val file = File(localPath)
                if (!file.exists() || !file.isFile || !file.canRead()) {
                    null
                } else {
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeFile(file.absolutePath, bounds)
                    val maxSide = maxOf(bounds.outWidth, bounds.outHeight)
                    var sample = 1
                    while (maxSide / (sample * 2) >= MAX_ARTWORK_DIM) {
                        sample *= 2
                    }
                    val opts = BitmapFactory.Options().apply { inSampleSize = sample }
                    BitmapFactory.decodeFile(file.absolutePath, opts)
                }
            } catch (_: Throwable) {
                null
            }
            mainHandler.post {
                if (disposed || artGeneration.get() != gen) {
                    bmp?.recycle()
                    return@post
                }
                mediaArtBitmap = bmp
                updateAndroidMediaMetadata()
                updateAndroidMediaNotification()
            }
        }
    }

    private fun ensureMediaSession() {
        val ctx = appContext() ?: return
        if (mediaSession == null) {
            val session = MediaSession(ctx, "LibadwaitterMediaSession")
            session.setCallback(
                object : MediaSession.Callback() {
                    override fun onPlay() = dispatchMediaCommand("play")
                    override fun onPause() = dispatchMediaCommand("pause")
                    override fun onStop() = dispatchMediaCommand("stop")
                    override fun onSkipToNext() = dispatchMediaCommand("next")
                    override fun onSkipToPrevious() = dispatchMediaCommand("previous")
                    override fun onSeekTo(pos: Long) = dispatchMediaCommand("setPosition", pos * 1000L)
                    override fun onCustomAction(action: String?, extras: Bundle?) {
                        when (action) {
                            CUSTOM_ACTION_SHUFFLE -> toggleShuffleFromSystem()
                            CUSTOM_ACTION_LOOP -> cycleLoopFromSystem()
                        }
                    }
                },
            )
            session.isActive = true
            mediaSession = session
        }
        if (mediaReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val cmd = intent?.getStringExtra(EXTRA_MEDIA_COMMAND) ?: return
                    when (cmd) {
                        "toggleShuffle" -> toggleShuffleFromSystem()
                        "cycleLoop" -> cycleLoopFromSystem()
                        else -> dispatchMediaCommand(cmd)
                    }
                }
            }
            val filter = IntentFilter(mediaControlAction(ctx))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ctx.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                ctx.registerReceiver(receiver, filter)
            }
            mediaReceiver = receiver
            receiverContext = ctx
        }
    }

    private fun updateAndroidMediaMetadata() {
        val session = mediaSession ?: return
        val metaBuilder = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, mediaTitle)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, mediaArtist)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, mediaAlbum)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, mediaDurationMs)
        val art = mediaArtBitmap
        if (art != null && !art.isRecycled) {
            metaBuilder.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, art)
        } else {
            val artUrl = mediaArtUrl
            if (!artUrl.isNullOrBlank() &&
                (artUrl.startsWith("http://", ignoreCase = true) ||
                    artUrl.startsWith("https://", ignoreCase = true))
            ) {
                metaBuilder.putString(MediaMetadata.METADATA_KEY_ALBUM_ART_URI, artUrl)
            }
        }
        session.setMetadata(metaBuilder.build())
    }

    private fun updateAndroidPlaybackState() {
        val session = mediaSession ?: return
        val state = when (mediaStatus) {
            "playing" -> PlaybackState.STATE_PLAYING
            "paused" -> PlaybackState.STATE_PAUSED
            else -> PlaybackState.STATE_STOPPED
        }
        var actions = PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_STOP
        if (mediaCanPlay) actions = actions or PlaybackState.ACTION_PLAY
        if (mediaCanPause) actions = actions or PlaybackState.ACTION_PAUSE
        if (mediaCanGoNext) actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT
        if (mediaCanGoPrevious) actions = actions or PlaybackState.ACTION_SKIP_TO_PREVIOUS
        if (mediaCanSeek) actions = actions or PlaybackState.ACTION_SEEK_TO

        val loopLabel = when (mediaLoopMode) {
            "track" -> "Repeat Track"
            "playlist" -> "Repeat All"
            else -> "Repeat Off"
        }
        val pb = PlaybackState.Builder()
            .setActions(actions)
            .setState(state, mediaPositionMs, if (state == PlaybackState.STATE_PLAYING) mediaRate else 0f)
            .addCustomAction(
                PlaybackState.CustomAction.Builder(
                    CUSTOM_ACTION_SHUFFLE,
                    if (mediaShuffle) "Shuffle On" else "Shuffle",
                    android.R.drawable.ic_menu_sort_by_size,
                ).build(),
            )
            .addCustomAction(
                PlaybackState.CustomAction.Builder(
                    CUSTOM_ACTION_LOOP,
                    loopLabel,
                    android.R.drawable.ic_menu_rotate,
                ).build(),
            )
            .build()
        session.setPlaybackState(pb)
    }

    private fun updateAndroidMediaNotification() {
        val ctx = appContext() ?: return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (mediaStatus == "stopped") {
            nm.cancel(MEDIA_NOTIFICATION_ID)
            return
        }
        val session = mediaSession ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            nm.getNotificationChannel(MEDIA_CHANNEL_ID) == null
        ) {
            val ch = NotificationChannel(
                MEDIA_CHANNEL_ID,
                "Media Playback",
                NotificationManager.IMPORTANCE_LOW,
            )
            nm.createNotificationChannel(ch)
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(ctx, MEDIA_CHANNEL_ID)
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
            else -> android.R.drawable.ic_media_play
        }
        val isPlaying = mediaStatus == "playing"
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val actionName = mediaControlAction(ctx)

        fun mediaActionIntent(command: String, reqCode: Int): PendingIntent {
            val intent = Intent(actionName).apply {
                setPackage(ctx.packageName)
                putExtra(EXTRA_MEDIA_COMMAND, command)
            }
            return PendingIntent.getBroadcast(ctx, reqCode, intent, pendingFlags)
        }

        builder
            .setSmallIcon(smallIcon)
            .setContentTitle(mediaTitle.ifEmpty { "Media Player" })
            .setContentText(mediaArtist)
            .setOngoing(isPlaying)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        val art = mediaArtBitmap
        if (art != null && !art.isRecycled) {
            builder.setLargeIcon(art)
        }

        ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.let { launch ->
            val openIntent = Intent(launch).apply {
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            builder.setContentIntent(
                PendingIntent.getActivity(ctx, MEDIA_NOTIFICATION_ID, openIntent, pendingFlags),
            )
        }

        var actionCount = 0
        val compactIndices = mutableListOf<Int>()
        fun addMediaAction(iconRes: Int, title: String, intent: PendingIntent, compact: Boolean = false) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                @Suppress("DEPRECATION")
                builder.addAction(
                    Notification.Action.Builder(iconRes, title, intent).build(),
                )
            } else {
                @Suppress("DEPRECATION")
                builder.addAction(iconRes, title, intent)
            }
            if (compact && compactIndices.size < 3) {
                compactIndices.add(actionCount)
            }
            actionCount++
        }

        addMediaAction(
            android.R.drawable.ic_menu_sort_by_size,
            if (mediaShuffle) "Shuffle On" else "Shuffle",
            mediaActionIntent("toggleShuffle", MEDIA_NOTIFICATION_ID + 4),
        )
        if (mediaCanGoPrevious) {
            addMediaAction(
                android.R.drawable.ic_media_previous,
                "Previous",
                mediaActionIntent("previous", MEDIA_NOTIFICATION_ID + 1),
                compact = true,
            )
        }
        if ((isPlaying && mediaCanPause) || (!isPlaying && mediaCanPlay)) {
            addMediaAction(
                if (isPlaying) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
                if (isPlaying) "Pause" else "Play",
                mediaActionIntent("playPause", MEDIA_NOTIFICATION_ID + 2),
                compact = true,
            )
        }
        if (mediaCanGoNext) {
            addMediaAction(
                android.R.drawable.ic_media_next,
                "Next",
                mediaActionIntent("next", MEDIA_NOTIFICATION_ID + 3),
                compact = true,
            )
        }
        val loopLabel = when (mediaLoopMode) {
            "track" -> "Repeat Track"
            "playlist" -> "Repeat All"
            else -> "Repeat Off"
        }
        addMediaAction(
            android.R.drawable.ic_menu_rotate,
            loopLabel,
            mediaActionIntent("cycleLoop", MEDIA_NOTIFICATION_ID + 5),
        )

        val mediaStyle = Notification.MediaStyle()
            .setMediaSession(session.sessionToken)
        if (compactIndices.isNotEmpty()) {
            mediaStyle.setShowActionsInCompactView(*compactIndices.toIntArray())
        }
        builder.setStyle(mediaStyle)

        nm.notify(MEDIA_NOTIFICATION_ID, builder.build())
    }

    private fun releaseMediaSession() {
        artGeneration.incrementAndGet()
        mediaArtBitmap = null
        mediaArtUrl = null
        val regCtx = receiverContext ?: appContext()
        mediaReceiver?.let { receiver ->
            try {
                regCtx?.unregisterReceiver(receiver)
            } catch (_: Exception) {
            }
        }
        mediaReceiver = null
        receiverContext = null
        mediaSession?.let { session ->
            session.isActive = false
            session.release()
        }
        mediaSession = null
        val nm = appContext()?.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        nm?.cancel(MEDIA_NOTIFICATION_ID)
    }
}
