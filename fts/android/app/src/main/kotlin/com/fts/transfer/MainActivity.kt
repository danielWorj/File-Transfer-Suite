package com.fts.transfer

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "senici/share")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "start", "update" -> {
                    val i = Intent(this, ShareService::class.java)
                        .setAction(if (call.method == "start") ShareService.ACTION_START else ShareService.ACTION_UPDATE)
                        .putExtra("title", call.argument<String>("title"))
                        .putExtra("text", call.argument<String>("text"))
                    try {
                        if (call.method == "start" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            startForegroundService(i)
                        } else {
                            startService(i)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("service", e.message, null)
                    }
                }
                "stop" -> {
                    stopService(Intent(this, ShareService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        ShareService.onStoppedByUser = {
            runOnUiThread { channel?.invokeMethod("stoppedByUser", null) }
        }
        handleOpen(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleOpen(intent)
    }

    /** Toucher la notification rouvre l'écran de partage. */
    private fun handleOpen(intent: Intent?) {
        if (intent?.getStringExtra("open") == "share") {
            intent.removeExtra("open")
            channel?.invokeMethod("openShare", null)
        }
    }

    override fun onDestroy() {
        ShareService.onStoppedByUser = null
        super.onDestroy()
    }
}
