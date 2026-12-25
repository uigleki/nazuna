package io.github.uigleki.nazuna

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
import android.content.res.Configuration
import android.content.res.Resources
import android.graphics.Color
import android.hardware.display.DisplayManager
import android.net.Uri
import android.os.Build
import android.os.LocaleList
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.view.Display
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * One timed line.
 * [text] holds its translation after a newline.
 */
class LyricLine(val time: Long, val text: String, val words: List<LyricMark>) {
    val end get() = words.lastOrNull()?.time ?: time
}

/** Everything in a line before [at] has been sung by [time]. */
class LyricMark(val time: Long, val at: Int)

/**
 * Decides when the floating lyrics window shows, and keeps the state it is drawn from, so the window can come and go without Dart's help.
 */
class FloatingLyrics(context: Context, messenger: BinaryMessenger) {
    companion object {
        const val ASK_NOTIFICATIONS = 3
        private const val NOTIFICATION_CHANNEL = "floating_lyrics"
        const val NOTIFICATION = 1
        var instance: FloatingLyrics? = null
            private set
    }

    private val app = context.applicationContext
    private val channel = MethodChannel(messenger, "nazuna/floating_lyrics")
    private val notifications = app.getSystemService(NotificationManager::class.java)
    private val windowContext = app
        .createDisplayContext(
            app.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY),
        )
        .createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
    private val windows = windowContext.getSystemService(WindowManager::class.java)
    private val prefs = app.getSharedPreferences("floating_lyrics", Context.MODE_PRIVATE)

    private var on = false
    var locked = false
        private set
    var x = 0.5
        private set
    var y = 0.2
        private set

    /** While a finger moves the window, the app only knows where it was before. */
    private var moving = false

    var size = 20f
        private set
    var color = Color.WHITE
        private set
    private var language: String? = null
    private var localized: Pair<String, Resources>? = null

    /** Null while no song is loaded. */
    var title: String? = null
        private set
    var lines: List<LyricLine> = emptyList()
        private set
    var duration = 0L
        private set

    var playing = false
        private set
    var speed = 1.0
        private set
    private var anchor = 0L
    private var anchorAt = 0L

    var activity: Activity? = null
    private var foreground = false
    private var screenOn = app.getSystemService(PowerManager::class.java).isInteractive
    private var asking: MethodChannel.Result? = null
    private var resumed = false
    private var askNotificationsLater = false
    private var view: FloatingLyricsView? = null

    init {
        instance = this
        channel.setMethodCallHandler(::onCall)
        val screen = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                screenOn = intent.action == Intent.ACTION_SCREEN_ON
                sync()
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            app.registerReceiver(screen, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            app.registerReceiver(screen, filter)
        }
    }

    /** Milliseconds into the song, on the window's own clock. */
    fun position() =
        if (playing) anchor + ((SystemClock.elapsedRealtime() - anchorAt) * speed).toLong() else anchor

    /** Resources in the language the app shows. */
    fun strings(): Resources {
        val tag = language ?: return app.resources
        localized?.let { if (it.first == tag) return it.second }
        val config = Configuration(app.resources.configuration)
        config.setLocales(LocaleList.forLanguageTags(tag))
        return app.createConfigurationContext(config).resources.also { localized = Pair(tag, it) }
    }

    fun setForeground(value: Boolean) {
        foreground = value
        if (value) {
            asking?.success(Settings.canDrawOverlays(app))
            asking = null
            showNotification()
        }
        sync()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "configure" -> {
                on = call.argument<Boolean>("on")!!
                if (!moving) {
                    x = call.argument<Double>("x")!!
                    y = call.argument<Double>("y")!!
                }
                size = call.argument<Double>("size")!!.toFloat()
                color = call.argument<Number>("color")!!.toInt()
                language = call.argument<String>("language")
                applyLock(call.argument<Boolean>("locked")!!)
                view?.restyle()
                view?.place()
                sync()
                result.success(null)
            }
            "lyrics" -> {
                title = call.argument<String>("title")
                duration = call.argument<Number>("duration")?.toLong() ?: 0L
                lines = call.argument<List<List<Any>>>("lines").orEmpty().map {
                    val words = it.drop(2).chunked(2) { (time, at) ->
                        LyricMark((time as Number).toLong(), (at as Number).toInt())
                    }
                    LyricLine((it[0] as Number).toLong(), it[1] as String, words)
                }
                view?.retime()
                sync()
                result.success(null)
            }
            "playback" -> {
                anchor = call.argument<Number>("position")!!.toLong()
                anchorAt = SystemClock.elapsedRealtime()
                playing = call.argument<Boolean>("playing")!!
                speed = call.argument<Double>("speed")!!
                view?.retime()
                result.success(null)
            }
            "askOverlay" -> {
                val activity = activity
                if (Settings.canDrawOverlays(app) || activity == null) {
                    result.success(Settings.canDrawOverlays(app))
                } else {
                    asking?.success(false)
                    asking = result
                    activity.startActivity(
                        Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.fromParts("package", app.packageName, null),
                        ),
                    )
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun sync() {
        val show = on && title != null && !foreground && screenOn && Settings.canDrawOverlays(app)
        val shown = view
        if (show && shown == null) {
            view = FloatingLyricsView(windowContext, windows, this).also { it.show() }
        } else if (!show && shown != null) {
            shown.hide()
            view = null
            moving = false
        }
        showNotification()
    }

    // --- From the window and the notification -----------------------------

    fun moved(x: Double, y: Double, save: Boolean) {
        this.x = x
        this.y = y
        moving = !save
        if (save) channel.invokeMethod("moved", mapOf("x" to x, "y" to y))
    }

    fun lock(value: Boolean) {
        if (value == locked) return
        applyLock(value)
        channel.invokeMethod("locked", mapOf("value" to value))
    }

    fun close() {
        on = false
        sync()
        channel.invokeMethod("closed", null)
    }

    fun command(name: String) = channel.invokeMethod(name, null)

    private fun applyLock(value: Boolean) {
        val was = locked
        locked = value
        view?.relock()
        if (value && !was) askNotifications()
        showNotification()
    }

    // --- The notification that unlocks ------------------------------------

    /** The system aborts a permission request made before the activity resumes. */
    fun setResumed(value: Boolean) {
        resumed = value
        if (value && askNotificationsLater) askNotifications()
    }

    fun notificationsAnswered(results: IntArray) {
        if (results.isNotEmpty()) prefs.edit().putBoolean("askedNotifications", true).apply()
        showNotification()
    }

    private fun askNotifications() {
        if (Build.VERSION.SDK_INT < 33) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (app.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) return
        if (prefs.getBoolean("askedNotifications", false)) return
        val activity = activity
        if (!resumed || activity == null) {
            askNotificationsLater = true
            return
        }
        askNotificationsLater = false
        activity.requestPermissions(arrayOf(permission), ASK_NOTIFICATIONS)
    }

    fun showNotification() {
        if (!on || !locked) {
            notifications.cancel(NOTIFICATION)
            return
        }
        val strings = strings()
        notifications.createNotificationChannel(
            NotificationChannel(
                NOTIFICATION_CHANNEL,
                strings.getString(R.string.floating_lyrics),
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        val unlock = PendingIntent.getBroadcast(
            app,
            0,
            Intent(app, FloatingLyricsUnlock::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        notifications.notify(
            NOTIFICATION,
            Notification.Builder(app, NOTIFICATION_CHANNEL)
                .setSmallIcon(R.drawable.ic_floating_lock)
                .setContentTitle(strings.getString(R.string.floating_lyrics_locked))
                .setContentText(strings.getString(R.string.floating_lyrics_unlock))
                .setContentIntent(unlock)
                .setOngoing(true)
                .setShowWhen(false)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .build(),
        )
    }
}

class FloatingLyricsUnlock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val floating = FloatingLyrics.instance
        if (floating != null) {
            floating.lock(false)
        } else {
            // The process was restarted without the app, so nothing is locked.
            context.getSystemService(NotificationManager::class.java).cancel(FloatingLyrics.NOTIFICATION)
        }
    }
}
