package com.fts.transfer

import android.content.Intent
import android.os.Build
import android.provider.Settings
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
        // Réglages réseau (fenêtre « pas de WiFi ») : une app ne peut pas
        // activer le point d'accès elle-même, on ouvre le bon écran.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "senici/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "openHotspotSettings" -> result.success(openFirst(hotspotIntents()))
                "openWifiSettings" -> result.success(openFirst(listOf(Intent(Settings.ACTION_WIFI_SETTINGS))))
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

    /**
     * Écran « Point d'accès » : il n'a pas d'action publique, son nom varie
     * selon les fabricants. On tente les plus courants, puis les réglages
     * réseau généraux (d'où le point d'accès est à un clic).
     */
    private fun hotspotIntents(): List<Intent> = listOf(
        Intent().setClassName("com.android.settings", "com.android.settings.TetherSettings"),
        Intent().setClassName("com.android.settings", "com.android.settings.Settings\$TetherSettingsActivity"),
        Intent().setClassName("com.android.settings", "com.android.settings.Settings\$WifiTetherSettingsActivity"),
        Intent(Settings.ACTION_WIRELESS_SETTINGS),
        Intent(Settings.ACTION_SETTINGS),
    )

    /** Ouvre le premier écran disponible ; false si aucun. */
    private fun openFirst(intents: List<Intent>): Boolean {
        for (i in intents) {
            try {
                startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: Exception) {
                // Activité absente ou non exportée sur ce modèle : suivante.
            }
        }
        return false
    }

    override fun onDestroy() {
        ShareService.onStoppedByUser = null
        super.onDestroy()
    }
}
