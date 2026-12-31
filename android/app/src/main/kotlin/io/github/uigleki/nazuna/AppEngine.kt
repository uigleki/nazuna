package io.github.uigleki.nazuna

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** The engine that plays, which outlives the activity and can start without one. */
object AppEngine {
    private var engine: FlutterEngine? = null
    var platform: PlatformChannel? = null
        private set
    var floatingLyrics: FloatingLyrics? = null
        private set
    var widget: HomeWidget? = null
        private set

    fun start(context: Context): FlutterEngine =
        engine ?: FlutterEngine(context.applicationContext).also {
            val messenger = it.dartExecutor.binaryMessenger
            // Dart calls these as soon as it starts
            platform = PlatformChannel(context, messenger)
            floatingLyrics = FloatingLyrics(context, messenger)
            widget = HomeWidget(context, messenger)
            it.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
            engine = it
        }
}
