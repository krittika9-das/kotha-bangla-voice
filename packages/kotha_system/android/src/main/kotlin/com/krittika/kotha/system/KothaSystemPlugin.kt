package com.krittika.kotha.system

import android.app.Activity
import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.location.Geocoder
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executors

class KothaSystemPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware {

    private lateinit var context: Context
    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private var activity: Activity? = null
    private var eventSink: EventChannel.EventSink? = null
    private var isStopReceiverRegistered = false
    private var isDetached = false
    private val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()

    private val stopReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action == ACTION_STOP_PLAYBACK_EVENT) {
                mainHandler.post {
                    if (!isDetached) {
                        eventSink?.success(true)
                    }
                }
            }
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        isDetached = false
        context = binding.applicationContext
        methodChannel = MethodChannel(binding.binaryMessenger, "com.krittika.kotha/system")
        methodChannel.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, "com.krittika.kotha/playback_stop")
        eventChannel.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        isDetached = true
        unregisterStopReceiverSafely()
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        executor.shutdown()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        if (!isStopReceiverRegistered) {
            val filter = IntentFilter(ACTION_STOP_PLAYBACK_EVENT)
            ContextCompat.registerReceiver(
                context,
                stopReceiver,
                filter,
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
            isStopReceiverRegistered = true
        }
    }

    override fun onCancel(arguments: Any?) {
        unregisterStopReceiverSafely()
        eventSink = null
    }

    private fun unregisterStopReceiverSafely() {
        if (!isStopReceiverRegistered) return
        try {
            context.unregisterReceiver(stopReceiver)
        } catch (_: IllegalArgumentException) {
            // Already unregistered.
        }
        isStopReceiverRegistered = false
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    private fun launchIntent(intent: Intent): Boolean {
        return try {
            val host = activity
            if (host != null) {
                host.startActivity(intent)
            } else {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "openTtsSettings" -> {
                val ok = launchIntent(Intent("com.android.settings.TTS_SETTINGS"))
                result.success(ok)
            }
            "openExactAlarmSettings" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val intent = Intent(
                        Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                        Uri.parse("package:${context.packageName}"),
                    )
                    result.success(launchIntent(intent))
                } else {
                    result.success(true)
                }
            }
            "requestIgnoreBatteryOptimizations" -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                if (pm.isIgnoringBatteryOptimizations(context.packageName)) {
                    result.success(true)
                } else {
                    val intent = Intent(
                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                        Uri.parse("package:${context.packageName}"),
                    )
                    result.success(launchIntent(intent))
                }
            }
            "isIgnoringBatteryOptimizations" -> {
                val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
                result.success(pm.isIgnoringBatteryOptimizations(context.packageName))
            }
            "openAppSettings" -> {
                val intent = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${context.packageName}"),
                )
                result.success(launchIntent(intent))
            }
            "getAlarmAudioStatus" -> {
                val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val dnd = nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_NONE ||
                    nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALARMS
                result.success(
                    mapOf(
                        "alarmVolume" to audio.getStreamVolume(AudioManager.STREAM_ALARM),
                        "maxAlarmVolume" to audio.getStreamMaxVolume(AudioManager.STREAM_ALARM),
                        "isDndActive" to dnd,
                    ),
                )
            }
            "reverseGeocode" -> {
                val lat = call.argument<Double>("lat")
                val lon = call.argument<Double>("lon")
                if (lat == null || lon == null) {
                    result.success(null)
                    return
                }
                executor.execute {
                    var label: String? = null
                    try {
                        @Suppress("DEPRECATION")
                        val addresses = Geocoder(context, Locale.getDefault()).getFromLocation(lat, lon, 1)
                        val addr = addresses?.firstOrNull()
                        if (addr != null) {
                            val parts = listOfNotNull(
                                addr.locality?.takeIf { it.isNotBlank() },
                                addr.adminArea?.takeIf { it.isNotBlank() },
                            )
                            if (parts.isNotEmpty()) {
                                label = parts.joinToString(", ")
                            }
                        }
                    } catch (_: Exception) {
                        label = null
                    }
                    mainHandler.post {
                        if (!isDetached) {
                            result.success(label)
                        }
                    }
                }
            }
            "startMediaService" -> {
                val title = call.argument<String>("title") ?: "কথা ভয়েস প্লেব্যাক চলছে"
                val ok = try {
                    val intent = Intent().apply {
                        component = ComponentName(context.packageName, MEDIA_SERVICE_CLASS)
                        action = ACTION_START_PLAYBACK
                        putExtra(EXTRA_TITLE, title)
                    }
                    ContextCompat.startForegroundService(context, intent)
                    true
                } catch (_: Exception) {
                    false
                }
                result.success(ok)
            }
            "extendMediaService" -> {
                val ok = try {
                    val intent = Intent().apply {
                        component = ComponentName(context.packageName, MEDIA_SERVICE_CLASS)
                        action = ACTION_EXTEND_PLAYBACK
                    }
                    context.startService(intent)
                    true
                } catch (_: Exception) {
                    false
                }
                result.success(ok)
            }
            "stopMediaService" -> {
                val ok = try {
                    val intent = Intent().apply {
                        component = ComponentName(context.packageName, MEDIA_SERVICE_CLASS)
                        action = ACTION_STOP_PLAYBACK
                    }
                    context.startService(intent)
                    true
                } catch (_: Exception) {
                    false
                }
                result.success(ok)
            }
            "markAppInitialized" -> {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putBoolean(KEY_INITIALIZED, true)
                    .apply()
                result.success(null)
            }
            "isAppInitialized" -> {
                val initialized = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .getBoolean(KEY_INITIALIZED, false)
                result.success(initialized)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val MEDIA_SERVICE_CLASS = "com.krittika.kotha.MediaPlaybackService"
        const val ACTION_START_PLAYBACK = "com.krittika.kotha.ACTION_START_PLAYBACK"
        const val ACTION_EXTEND_PLAYBACK = "com.krittika.kotha.ACTION_EXTEND_PLAYBACK"
        const val ACTION_STOP_PLAYBACK = "com.krittika.kotha.ACTION_STOP_PLAYBACK"
        const val ACTION_STOP_PLAYBACK_EVENT = "com.krittika.kotha.ACTION_STOP_PLAYBACK_EVENT"
        const val EXTRA_TITLE = "extra_title"
        const val PREFS_NAME = "kotha_native_prefs"
        const val KEY_INITIALIZED = "app_initialized"
    }
}
