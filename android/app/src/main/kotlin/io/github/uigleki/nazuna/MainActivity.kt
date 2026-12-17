package io.github.uigleki.nazuna

import android.Manifest
import android.app.LocaleManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.LocaleList
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    companion object {
        // Playback runs in this engine, so it must outlive the activity.
        private var engine: FlutterEngine? = null

        // Outlives the activity like the engine that asked for it, so a new
        // window keeps the screen on as well.
        private var keepScreenOn = false
        private const val ASK_PERMISSION = 1
        private const val PICK_LYRICS = 2
        private const val OPEN_PLAYLIST = 3
        private const val SAVE_PLAYLIST = 4
        private val permission =
            if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
            else Manifest.permission.READ_EXTERNAL_STORAGE
    }

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var picking: MethodChannel.Result? = null
    private var saving: String? = null
    private var asked = false
    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) = musicChanged()
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine =
        engine ?: FlutterEngine(context.applicationContext).also {
            // Dart calls the floating lyrics as soon as it starts.
            FloatingLyrics(context, it.dartExecutor.binaryMessenger)
            it.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            engine = it
        }

    override fun shouldDestroyEngineWithHost() = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nazuna/platform")
            .apply { setMethodCallHandler(::onCall) }
        contentResolver.registerContentObserver(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, observer,
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyKeepScreenOn()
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
        contentResolver.unregisterContentObserver(observer)
        picking?.success(null)
        picking = null
        super.onDestroy()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // Android's own settings may have changed the app's language.
        channel?.invokeMethod("languageChanged", null)
    }

    override fun onResume() {
        super.onResume()
        FloatingLyrics.instance?.setResumed(true)
        // The permission may have changed in the system settings.
        musicChanged()
    }

    private fun musicChanged() {
        channel?.invokeMethod("musicChanged", null)
    }

    private fun allowed() = checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "dirs" -> result.success(mapOf("data" to filesDir.path, "cache" to cacheDir.path))
            "music" ->
                if (!allowed()) result.success(null)
                else background(result) { music() }
            "askPermission" -> {
                // Android reports no rationale both before the first request
                // and after a final refusal.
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
                result.success(null)
            }
            "appLanguage" -> result.success(
                if (Build.VERSION.SDK_INT < 33) null
                else getSystemService(LocaleManager::class.java).applicationLocales.toLanguageTags(),
            )
            "setAppLanguage" -> {
                if (Build.VERSION.SDK_INT >= 33) {
                    getSystemService(LocaleManager::class.java).applicationLocales =
                        LocaleList.forLanguageTags(call.argument<String>("tag") ?: "")
                }
                result.success(null)
            }
            "openPlaylist" -> {
                picking?.success(null)
                picking = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*")
                startActivityForResult(intent, OPEN_PLAYLIST)
            }
            "savePlaylist" -> {
                picking?.success(null)
                picking = result
                saving = call.argument<String>("text")!!
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("audio/x-mpegurl")
                    .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")!!)
                startActivityForResult(intent, SAVE_PLAYLIST)
            }
            "pickLyricsFolder" -> {
                picking?.success(null)
                picking = result
                startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_LYRICS)
            }
            "lyricsFile" -> {
                val tree = Uri.parse(call.argument<String>("tree")!!)
                val path = call.argument<String>("path")!!
                background(result) { lyricsFile(tree, path) }
            }
            "keepScreenOn" -> {
                keepScreenOn = call.argument<Boolean>("on")!!
                applyKeepScreenOn()
                result.success(null)
            }
            "openUrl" -> {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.argument<String>("url")!!)))
                } catch (_: ActivityNotFoundException) {
                    // Nothing on the phone opens web pages.
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun applyKeepScreenOn() {
        if (keepScreenOn) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val value = runCatching(work)
            main.post {
                value.fold(result::success) { result.error("failed", it.message, null) }
            }
        }
    }

    private fun music(): List<String> {
        val paths = mutableListOf<String>()
        contentResolver.query(
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL),
            arrayOf(MediaStore.Audio.Media.DATA),
            "${MediaStore.Audio.Media.IS_MUSIC} != 0",
            null,
            null,
        )?.use {
            while (it.moveToNext()) it.getString(0)?.let(paths::add)
        }
        return paths
    }

    /** Finds [path] inside a folder the user shared, as `.lrc` files are not media. */
    private fun lyricsFile(tree: Uri, path: String): ByteArray? {
        val primary = Environment.getExternalStorageDirectory().path
        val id = when {
            path.startsWith("$primary/") -> "primary:" + path.removePrefix("$primary/")
            path.startsWith("/storage/") ->
                path.removePrefix("/storage/").replaceFirst('/', ':')
            else -> return null
        }
        val root = DocumentsContract.getTreeDocumentId(tree)
        if (!id.startsWith(if (root.endsWith(":")) root else "$root/")) return null
        return try {
            contentResolver.openInputStream(
                DocumentsContract.buildDocumentUriUsingTree(tree, id),
            )?.use { it.readBytes() }
        } catch (_: FileNotFoundException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code == FloatingLyrics.ASK_NOTIFICATIONS) {
            FloatingLyrics.instance?.notificationsAnswered(results)
        }
        if (code != ASK_PERMISSION) return
        asked = true
        musicChanged()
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
            OPEN_PLAYLIST -> if (uri == null) result.success(null) else background(result) {
                val text = contentResolver.openInputStream(uri)!!.use {
                    it.readBytes().toString(Charsets.UTF_8)
                }
                mapOf("name" to displayName(uri), "text" to text)
            }
            SAVE_PLAYLIST -> {
                val text = saving!!
                saving = null
                if (uri == null) result.success(false) else background(result) {
                    contentResolver.openOutputStream(uri, "wt")!!.use {
                        it.write(text.toByteArray(Charsets.UTF_8))
                    }
                    true
                }
            }
            else -> return
        }
        picking = null
    }

    private fun displayName(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
}
