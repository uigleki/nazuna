package io.github.uigleki.nazuna

import android.Manifest
import android.app.LocaleManager
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.LocaleList
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import kotlin.concurrent.thread

/** What Dart asks of Android, with or without a window. */
class PlatformChannel(context: Context, messenger: BinaryMessenger) {
    companion object {
        val permission =
            if (Build.VERSION.SDK_INT >= 33) Manifest.permission.READ_MEDIA_AUDIO
            else Manifest.permission.READ_EXTERNAL_STORAGE

        fun allowed(context: Context) =
            context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
    }

    private val app = context.applicationContext
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "nazuna/platform")
        .apply { setMethodCallHandler(::onCall) }
    private var opened: Uri? = null

    var activity: MainActivity? = null

    // Outlives the activity like the engine that asked for it, so a new window keeps the screen on as well.
    var keepScreenOn = false
        private set

    fun open(uri: Uri?) {
        opened = uri
        // Unheard while Dart starts, which then asks by itself
        channel.invokeMethod("opened", null)
    }

    fun musicChanged() = channel.invokeMethod("musicChanged", null)

    fun languageChanged() = channel.invokeMethod("languageChanged", null)

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "music" ->
                if (!allowed(app)) result.success(null)
                else background(result) { music() }
            "takeOpened" -> {
                val uri = opened
                opened = null
                if (uri == null) result.success(null) else background(result) { describe(uri) }
            }
            "askPermission" -> {
                activity?.askPermission()
                result.success(null)
            }
            "appLanguage" -> result.success(
                if (Build.VERSION.SDK_INT < 33) null
                else app.getSystemService(LocaleManager::class.java)
                    .applicationLocales.toLanguageTags(),
            )
            "setAppLanguage" -> {
                if (Build.VERSION.SDK_INT >= 33) {
                    app.getSystemService(LocaleManager::class.java).applicationLocales =
                        LocaleList.forLanguageTags(call.argument<String>("tag") ?: "")
                }
                result.success(null)
            }
            "pickLyricsFolder" ->
                activity?.pickLyricsFolder(result) ?: result.success(null)
            "lyricsFile" -> {
                val tree = Uri.parse(call.argument<String>("tree")!!)
                val path = call.argument<String>("path")!!
                background(result) { lyricsFile(tree, path) }
            }
            "share" -> {
                val path = call.argument<String>("path")!!
                background(result) { share(path) }
            }
            "keepScreenOn" -> {
                keepScreenOn = call.argument<Boolean>("on")!!
                activity?.applyKeepScreenOn()
                result.success(null)
            }
            else -> result.notImplemented()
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
        app.contentResolver.query(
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

    /** Lets the user send the song at [path] to another app, and returns whether it is still there. */
    private fun share(path: String): Boolean {
        val music = MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        val uri = app.contentResolver.query(
            music,
            arrayOf(MediaStore.Audio.Media._ID),
            "${MediaStore.Audio.Media.DATA} = ?",
            arrayOf(path),
            null,
        )?.use { if (it.moveToFirst()) ContentUris.withAppendedId(music, it.getLong(0)) else null }
        if (uri == null || !File(path).exists()) return false
        val send = Intent(Intent.ACTION_SEND)
            .setType(app.contentResolver.getType(uri) ?: "audio/*")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        main.post { activity?.startActivity(Intent.createChooser(send, null)) }
        return true
    }

    private fun describe(uri: Uri): Map<String, Any?> {
        if (uri.scheme == "file") {
            return File(uri.path!!).let { mapOf("name" to it.name, "size" to it.length()) }
        }
        val described = runCatching { query(uri) }.getOrNull()
        return described ?: mapOf(
            "name" to (uri.lastPathSegment ?: uri.toString()).substringAfterLast('/'),
        )
    }

    private fun query(uri: Uri): Map<String, Any?>? =
        app.contentResolver.query(
            uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null,
        )?.use {
            if (!it.moveToFirst() || it.isNull(0)) return@use null
            mapOf(
                "name" to it.getString(0),
                "size" to if (it.isNull(1)) null else it.getLong(1),
            )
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
            app.contentResolver.openInputStream(
                DocumentsContract.buildDocumentUriUsingTree(tree, id),
            )?.use { it.readBytes() }
        } catch (_: FileNotFoundException) {
            null
        } catch (_: IllegalArgumentException) {
            null
        }
    }
}
