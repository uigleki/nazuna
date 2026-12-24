package io.github.uigleki.nazuna

import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.database.ContentObserver
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val ASK_PERMISSION = 1
        private const val PICK_LYRICS = 2
    }

    private lateinit var platform: PlatformChannel
    private var picking: MethodChannel.Result? = null
    private var asked = false
    private var allowed = false
    private val observer = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean) = platform.musicChanged()
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine = AppEngine.start(context)

    override fun shouldDestroyEngineWithHost() = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        platform = AppEngine.platform!!
        platform.activity = this
        contentResolver.registerContentObserver(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, observer,
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyKeepScreenOn()
        allowed = PlatformChannel.allowed(this)
        // Android hands a window it brings back the file it was once opened with
        if (savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        ) {
            open(intent)
        }
        // Some phones hold an app at 60 Hz until it asks for more.
        val screen = display ?: return
        val now = screen.mode
        val best = screen.supportedModes
            .filter {
                it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        open(intent)
    }

    private fun open(intent: Intent) {
        when (intent.action) {
            Intent.ACTION_VIEW -> platform.open(intent.data)
            HomeWidget.OPEN -> AppEngine.widget?.send(HomeWidget.OPEN)
        }
    }

    override fun onStart() {
        super.onStart()
        FloatingLyrics.instance?.let {
            it.activity = this
            it.setForeground(true)
        }
    }

    override fun onPause() {
        FloatingLyrics.instance?.setResumed(false)
        super.onPause()
    }

    override fun onStop() {
        FloatingLyrics.instance?.setForeground(false)
        super.onStop()
    }

    override fun onDestroy() {
        FloatingLyrics.instance?.let { if (it.activity === this) it.activity = null }
        if (platform.activity === this) platform.activity = null
        contentResolver.unregisterContentObserver(observer)
        picking?.success(null)
        picking = null
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // Android's own settings may have changed the app's language
        platform.languageChanged()
    }

    override fun onResume() {
        super.onResume()
        FloatingLyrics.instance?.setResumed(true)
        // The permission may have changed in the system settings
        platform.musicChanged()
        if (allowed != PlatformChannel.allowed(this)) {
            allowed = !allowed
            HomeWidget.update(this)
        }
    }

    fun applyKeepScreenOn() {
        if (platform.keepScreenOn) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    fun askPermission() {
        val permission = PlatformChannel.permission
        // Android reports no rationale both before the first request and after a final refusal.
        if (asked && !shouldShowRequestPermissionRationale(permission)) {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null),
                ),
            )
        } else {
            requestPermissions(arrayOf(permission), ASK_PERMISSION)
        }
    }

    fun pickLyricsFolder(result: MethodChannel.Result) {
        picking?.success(null)
        picking = result
        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_LYRICS)
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code == FloatingLyrics.ASK_NOTIFICATIONS) {
            FloatingLyrics.instance?.notificationsAnswered(results)
        }
        if (code != ASK_PERMISSION) return
        asked = true
        platform.musicChanged()
    }

    @Deprecated("FlutterActivity is not a ComponentActivity, so there is no newer API to use")
    override fun onActivityResult(code: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(code, resultCode, data)
        val result = picking ?: return
        val uri = data?.data
        when (code) {
            PICK_LYRICS -> {
                if (uri != null) {
                    contentResolver.takePersistableUriPermission(
                        uri, Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    )
                }
                result.success(uri?.toString())
            }
            else -> return
        }
        picking = null
    }
}
