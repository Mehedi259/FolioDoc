package com.foliodoc.folio_doc

import android.content.Intent
import com.foliodoc.folio_doc.channel.DocumentChannelCoordinator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {

    private var channelCoordinator: DocumentChannelCoordinator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channelCoordinator = DocumentChannelCoordinator(this).also {
            it.attach(flutterEngine, intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channelCoordinator?.handleIncomingIntent(intent, emitToStream = true)
    }

    override fun onDestroy() {
        channelCoordinator?.dispose()
        channelCoordinator = null
        super.onDestroy()
    }
}
