package io.github.uigleki.nazuna

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ImageDecoder
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.edit
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

/**
 * The widget on the home screen.
 * What it shows is kept on disk, as Android draws it again long after the app is gone.
 */
class HomeWidget(context: Context, messenger: BinaryMessenger) {
    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "nazuna/home_widget")
    private val main = Handler(Looper.getMainLooper())

    /** Reads and draws the cover, which takes longer than a frame of the interface has. */
    private val worker = Executors.newSingleThreadExecutor()

    /** Commands from before Dart had its queue back. */
    private val waiting = linkedSetOf<String>()
    private val onListening = mutableListOf<() -> Unit>()
    private var listening = false

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun send(command: String) {
        if (listening) channel.invokeMethod(command, null) else waiting.add(command)
    }

    fun whenListening(action: () -> Unit) {
        if (listening) action() else onListening.add(action)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listen" -> {
                listening = true
                result.success(waiting.toList())
                waiting.clear()
                onListening.forEach { it() }
                onListening.clear()
            }
            "show" -> {
                val cover = call.argument<String>("cover")
                val needsCover = cover != null && ids(app).isNotEmpty() &&
                    !(coverFile(app).exists() && prefs(app).getString("saved", null) == cover)
                prefs(app).edit {
                    putString("title", call.argument("title"))
                    putString("artist", call.argument("artist"))
                    putString("cover", cover)
                    putBoolean("playing", call.argument<Boolean>("playing") == true)
                }
                // The last cover stays for the moment until the new one is here
                worker.execute { runCatching { update(app, anyCover = needsCover) } }
                result.success(needsCover)
            }
            "cover" -> {
                val cover = call.argument<String>("cover")!!
                val bytes = call.argument<ByteArray>("bytes")
                val missing = call.argument<Boolean>("missing")!!
                val colors = call.argument<List<Number>>("colors")!!
                worker.execute {
                    // A full disk must not take the music down with it
                    runCatching {
                        save(cover, bytes, missing, colors.map { it.toInt() }.toIntArray())
                    }
                    if (prefs(app).getString("cover", null) == cover) {
                        update(app)
                    } else {
                        // Back to a song whose cover this one just replaced
                        main.post { send("refresh") }
                    }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun save(cover: String, bytes: ByteArray?, missing: Boolean, colors: IntArray) {
        if (prefs(app).getString("cover", null) != cover) return
        val side = coverSide(app)
        val decoded = bytes?.let { runCatching { decode(it, side) }.getOrNull() }
        val bitmap = decoded ?: placeholder(app, side, colors)
        val file = coverFile(app)
        val part = File(file.path + ".part")
        val written = part.outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.JPEG, 92, it)
        }
        if (!written || !part.renameTo(file)) return
        // Another song may have the same cover in a file that can be read
        val failed = decoded == null && !missing
        prefs(app).edit { putString("saved", if (failed) UNREADABLE + cover else cover) }
    }

    companion object {
        private const val UNREADABLE = "unreadable:"

        const val TOGGLE = "toggle"
        const val PREVIOUS = "previous"
        const val NEXT = "next"

        /** Asks the activity to open the player. */
        const val OPEN = "open"

        private fun prefs(context: Context) =
            context.getSharedPreferences("home_widget", Context.MODE_PRIVATE)

        private fun coverFile(context: Context) = File(context.noBackupFilesDir, "home_widget.jpg")

        private fun manager(context: Context) = AppWidgetManager.getInstance(context)

        private fun ids(context: Context) =
            manager(context).getAppWidgetIds(ComponentName(context, HomeWidgetProvider::class.java))

        /** Android refuses widgets whose bitmaps add up to more than one and a half screens. */
        private fun coverSide(context: Context) =
            context.resources.displayMetrics.let { min(it.widthPixels, it.heightPixels) * 3 / 4 }

        private fun decode(bytes: ByteArray, side: Int): Bitmap =
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                val (width, height) = info.size.run { width to height }
                val scale = min(1f, side.toFloat() / min(width, height))
                val scaledWidth = max(1, (width * scale).toInt())
                val scaledHeight = max(1, (height * scale).toInt())
                val square = min(scaledWidth, scaledHeight)
                val left = (scaledWidth - square) / 2
                val top = (scaledHeight - square) / 2
                decoder.setTargetSize(scaledWidth, scaledHeight)
                decoder.crop = Rect(left, top, left + square, top + square)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }

        private fun placeholder(context: Context, side: Int, colors: IntArray): Bitmap {
            val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val end = side.toFloat()
            canvas.drawPaint(
                Paint().apply {
                    shader = LinearGradient(
                        0f, 0f, end, end, colors[0], colors[1], Shader.TileMode.CLAMP,
                    )
                },
            )
            context.getDrawable(R.drawable.ic_widget_note)!!.run {
                val inset = (side * 0.29f).toInt()
                setBounds(inset, inset, side - inset, side - inset)
                draw(canvas)
            }
            return bitmap
        }

        fun update(context: Context, only: IntArray? = null, anyCover: Boolean = false) {
            val ids = only ?: ids(context)
            if (ids.isEmpty()) return
            val draw = Drawing(context, anyCover)
            for (id in ids) {
                val views = if (Build.VERSION.SDK_INT >= 31) {
                    RemoteViews(Shape.entries.associate { SizeF(it.width, it.height) to draw.views(it) })
                } else {
                    val options = manager(context).getAppWidgetOptions(id)
                    val portrait = context.resources.configuration.orientation !=
                        Configuration.ORIENTATION_LANDSCAPE
                    val (width, height) = if (portrait) {
                        AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH to
                            AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT
                    } else {
                        AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH to
                            AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
                    }
                    draw.views(Shape.fitting(options.getInt(width), options.getInt(height)))
                }
                manager(context).updateAppWidget(id, views)
            }
        }

        /** Nothing plays in a process that has only just started. */
        fun forgetPlaying(context: Context) = prefs(context).edit { putBoolean("playing", false) }
    }

    /** The layouts, each with the smallest size in dp that it fits. */
    private enum class Shape(
        val width: Float,
        val height: Float,
        val layout: Int,
        val text: Boolean = true,
        val previous: Boolean = false,
        val next: Boolean = false,
    ) {
        TILE(40f, 40f, R.layout.widget_tile, text = false),
        SHORT_ROW(110f, 40f, R.layout.widget_row, text = false),
        ROW(190f, 40f, R.layout.widget_row),
        LONG_ROW(250f, 40f, R.layout.widget_row, next = true),
        COVER(110f, 110f, R.layout.widget_cover, text = false),
        WIDE(250f, 110f, R.layout.widget_wide, previous = true, next = true),
        TALL(250f, 220f, R.layout.widget_tall, previous = true, next = true);

        companion object {
            fun fitting(width: Int, height: Int) =
                entries.lastOrNull { it.width <= width && it.height <= height } ?: TILE
        }
    }

    private class Drawing(private val context: Context, anyCover: Boolean) {
        private val prefs = prefs(context)
        private val title = prefs.getString("title", null)
        private val playing = title != null && prefs.getBoolean("playing", false)
        private val large = run {
            val cover = prefs.getString("cover", null)
            val saved = prefs.getString("saved", null)
            if (title == null) null
            else if (!anyCover && saved != cover && saved != UNREADABLE + cover) null
            else BitmapFactory.decodeFile(coverFile(context).path)
        }
        private val small = large?.let {
            val side = (72 * context.resources.displayMetrics.density).toInt()
            Bitmap.createScaledBitmap(it, side, side, true)
        }
        private val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).setAction(OPEN)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        // Without the permission there is nothing to play, and only a window can ask for it
        private val allowed = PlatformChannel.allowed(context)

        private fun command(name: String) =
            if (!allowed) open
            else PendingIntent.getForegroundService(
                context,
                0,
                Intent(context, HomeWidgetService::class.java).setAction(name),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )

        fun views(shape: Shape) = RemoteViews(context.packageName, shape.layout).apply {
            val toggle = command(TOGGLE)
            setOnClickPendingIntent(android.R.id.background, if (title == null) toggle else open)

            val cover = if (shape.layout == R.layout.widget_row) small else large
            if (cover == null) {
                setImageViewResource(R.id.cover, R.drawable.widget_no_cover)
            } else {
                setImageViewBitmap(R.id.cover, cover)
            }

            if (shape.layout == R.layout.widget_row) {
                setViewVisibility(R.id.text, if (shape.text) View.VISIBLE else View.GONE)
                setViewVisibility(R.id.gap, if (shape.text) View.GONE else View.VISIBLE)
            }
            if (shape.text) {
                setTextViewText(R.id.title, title ?: context.getString(R.string.widget_shuffle))
                val artist = if (title == null) "Nazuna" else prefs.getString("artist", null)
                setTextViewText(R.id.artist, artist)
                setViewVisibility(
                    R.id.artist,
                    if (artist.isNullOrEmpty()) View.GONE else View.VISIBLE,
                )
            }

            setOnClickPendingIntent(R.id.toggle, toggle)
            setImageViewResource(
                R.id.toggle,
                when {
                    title == null -> R.drawable.ic_widget_shuffle
                    playing -> R.drawable.ic_floating_pause
                    else -> R.drawable.ic_floating_play
                },
            )
            setInt(
                R.id.toggle,
                "setBackgroundResource",
                if (playing) R.drawable.widget_button_playing else R.drawable.widget_button,
            )
            setContentDescription(
                R.id.toggle,
                context.getString(
                    when {
                        title == null -> R.string.widget_shuffle
                        playing -> R.string.pause
                        else -> R.string.play
                    },
                ),
            )

            fun button(id: Int, shown: Boolean, name: String) {
                setViewVisibility(id, if (shown) View.VISIBLE else View.GONE)
                setOnClickPendingIntent(id, command(name))
            }
            if (shape.layout != R.layout.widget_tile && shape.layout != R.layout.widget_cover) {
                button(R.id.next, shape.next && title != null, NEXT)
            }
            if (shape.previous) button(R.id.previous, title != null, PREVIOUS)
        }
    }
}

class HomeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val widget = AppEngine.widget
        if (widget == null) HomeWidget.forgetPlaying(context)
        HomeWidget.update(context, ids)
        // The cover of the song is only kept once there is a widget to show it
        widget?.send("refresh")
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        if (Build.VERSION.SDK_INT < 31) HomeWidget.update(context, intArrayOf(id))
    }
}

/**
 * Carries a tap on the widget to the app, starting it without a window if it is gone.
 * Its place in the foreground lets the media session take one as well, which Android refuses to an app in the background.
 */
class HomeWidgetService : Service() {
    private companion object {
        const val NOTIFICATION = 2
        const val NOTIFICATION_CHANNEL = "home_widget"

        /** Long enough for the media session to be in the foreground. */
        const val HAND_OVER = 5_000L
        const val GIVE_UP = 30_000L
    }

    private val main = Handler(Looper.getMainLooper())
    private val stop = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        enterForeground()
        AppEngine.start(this)
        val widget = AppEngine.widget!!
        intent?.action?.let(widget::send)
        stopIn(GIVE_UP)
        widget.whenListening { stopIn(HAND_OVER) }
        return START_NOT_STICKY
    }

    private fun stopIn(delay: Long) {
        main.removeCallbacks(stop)
        main.postDelayed(stop, delay)
    }

    override fun onDestroy() {
        main.removeCallbacks(stop)
        super.onDestroy()
    }

    private fun enterForeground() {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(
                NOTIFICATION_CHANNEL,
                getString(R.string.widget_starting),
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        val notification = Notification.Builder(this, NOTIFICATION_CHANNEL)
            .setSmallIcon(R.drawable.ic_widget_note)
            .setContentTitle(getString(R.string.widget_starting))
            .setShowWhen(false)
            .apply {
                // Over before Android would show it
                if (Build.VERSION.SDK_INT >= 31) {
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_DEFERRED)
                }
            }
            .build()
        startForeground(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
    }
}
