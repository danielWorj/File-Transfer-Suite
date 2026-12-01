package com.fts.transfer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Service de premier plan du partage entre téléphones (côté hôte).
 *
 * Le serveur HTTP tourne dans le code Dart ; ce service garde le processus
 * prioritaire quand l'application passe en arrière-plan, avec une
 * notification « Partage actif » (et son bouton « Arrêter »), et maintient
 * le WiFi et le processeur éveillés pendant les transferts écran éteint.
 */
class ShareService : Service() {

    companion object {
        const val ACTION_START = "com.fts.transfer.share.START"
        const val ACTION_UPDATE = "com.fts.transfer.share.UPDATE"
        const val ACTION_STOP = "com.fts.transfer.share.STOP"
        private const val CHANNEL = "share"
        private const val NOTIF_ID = 4201

        /** Prévient Dart quand l'utilisateur arrête depuis la notification. */
        var onStoppedByUser: (() -> Unit)? = null
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val title = intent?.getStringExtra("title") ?: "SenIci · Partage actif"
        val text = intent?.getStringExtra("text") ?: "En attente de l'autre téléphone"
        when (intent?.action) {
            ACTION_STOP -> {
                onStoppedByUser?.invoke()
                shutdown()
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                getSystemService(NotificationManager::class.java).notify(NOTIF_ID, build(title, text))
            }
            else -> {
                ensureChannel()
                val n = build(title, text)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
                } else {
                    startForeground(NOTIF_ID, n)
                }
                acquireLocks()
            }
        }
        // Si Android tue le processus, le serveur Dart disparaît aussi :
        // inutile de relancer le service seul.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        releaseLocks()
        super.onDestroy()
    }

    /** L'application est fermée depuis les applications récentes. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        shutdown()
        super.onTaskRemoved(rootIntent)
    }

    private fun shutdown() {
        releaseLocks()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL) == null) {
            val ch = NotificationChannel(CHANNEL, "Partage entre téléphones", NotificationManager.IMPORTANCE_LOW)
            ch.description = "Indique que SenIci partage des fichiers avec un autre téléphone."
            ch.setShowBadge(false)
            nm.createNotificationChannel(ch)
        }
    }

    private fun build(title: String, text: String): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).apply {
                this.flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("open", "share")
            },
            flags,
        )
        val stop = PendingIntent.getService(
            this, 1, Intent(this, ShareService::class.java).setAction(ACTION_STOP), flags,
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        b.setSmallIcon(R.drawable.ic_stat_share)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .addAction(Notification.Action.Builder(null, "Arrêter", stop).build())
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return b.build()
    }

    private fun acquireLocks() {
        if (wakeLock == null) {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "SenIci:share").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        if (wifiLock == null) {
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            @Suppress("DEPRECATION")
            wifiLock = wm.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "SenIci:share").apply {
                setReferenceCounted(false)
                acquire()
            }
        }
    }

    private fun releaseLocks() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        wifiLock?.let { if (it.isHeld) it.release() }
        wifiLock = null
    }
}
