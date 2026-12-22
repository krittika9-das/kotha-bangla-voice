package com.krittika.kotha

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.krittika.kotha.system.KothaSystemPlugin

class MediaPlaybackService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null
    private val timeoutHandler = Handler(Looper.getMainLooper())
    private val timeoutRunnable = Runnable {
        emitStopEvent()
        releaseAndStop()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            KothaSystemPlugin.ACTION_STOP_PLAYBACK -> {
                emitStopEvent()
                releaseAndStop()
                return START_NOT_STICKY
            }
            KothaSystemPlugin.ACTION_EXTEND_PLAYBACK -> {
                resetSafetyTimer()
                return START_NOT_STICKY
            }
            else -> {
                val title = intent?.getStringExtra(KothaSystemPlugin.EXTRA_TITLE)
                    ?: "কথা ভয়েস প্লেব্যাক চলছে"
                ensureServiceChannel()
                val notification = buildNotification(title)
                val serviceType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                } else {
                    0
                }
                ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, serviceType)
                acquireWakeLock()
                resetSafetyTimer()
                return START_NOT_STICKY
            }
        }
    }

    private fun ensureServiceChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Kotha Voice Playback",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                    description = "Active while Kotha speaks a reminder or rain alert"
                }
                nm.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(title: String) = NotificationCompat.Builder(this, CHANNEL_ID)
        .setSmallIcon(R.drawable.ic_stat_kotha)
        .setContentTitle("কথা")
        .setContentText(title)
        .setOngoing(true)
        .setSilent(true)
        .setPriority(NotificationCompat.PRIORITY_LOW)
        .addAction(
            R.drawable.ic_stat_kotha,
            "Stop",
            PendingIntent.getService(
                this,
                STOP_REQUEST_CODE,
                Intent(this, MediaPlaybackService::class.java).apply {
                    action = KothaSystemPlugin.ACTION_STOP_PLAYBACK
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        )
        .build()

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
            setReferenceCounted(false)
            acquire(LEASE_TIMEOUT_MS + 5_000L)
        }
    }

    private fun resetSafetyTimer() {
        timeoutHandler.removeCallbacks(timeoutRunnable)
        timeoutHandler.postDelayed(timeoutRunnable, LEASE_TIMEOUT_MS)
        wakeLock?.let {
            if (it.isHeld) {
                it.release()
            }
            it.acquire(LEASE_TIMEOUT_MS + 5_000L)
        }
    }

    private fun emitStopEvent() {
        val stopIntent = Intent(KothaSystemPlugin.ACTION_STOP_PLAYBACK_EVENT).apply {
            setPackage(packageName)
        }
        sendBroadcast(stopIntent)
    }

    private fun releaseAndStop() {
        timeoutHandler.removeCallbacks(timeoutRunnable)
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        timeoutHandler.removeCallbacks(timeoutRunnable)
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
        super.onDestroy()
    }

    companion object {
        const val CHANNEL_ID = "kotha_service"
        const val NOTIFICATION_ID = 9000
        const val STOP_REQUEST_CODE = 9010
        const val WAKE_LOCK_TAG = "kotha:MediaPlaybackWakeLock"
        const val LEASE_TIMEOUT_MS = 60_000L
    }
}
