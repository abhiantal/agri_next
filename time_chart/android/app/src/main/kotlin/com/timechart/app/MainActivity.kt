package com.timechart.app

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.WindowManager
import com.gdelataillade.alarm.alarm.AlarmService
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.sqrt

class MainActivity : FlutterFragmentActivity() {
    @Volatile
    private var forceAlarmLockscreen: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleLockscreenVisibility(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleLockscreenVisibility(intent)
    }

    override fun onResume() {
        super.onResume()
        handleLockscreenVisibility(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.timechart.app/alarm_permissions").setMethodCallHandler { call, result ->
            when (call.method) {
                "canUseFullScreenIntent" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        result.success(nm?.canUseFullScreenIntent() ?: true)
                    } else {
                        result.success(true)
                    }
                }
                "openFullScreenIntentSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "bringAppToForeground" -> {
                    try {
                        val ringIntent = Intent(this@MainActivity, MainActivity::class.java).apply {
                            action = AlarmService.ACTION_RING
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                                    Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or
                                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                        }
                        val canStartFromBackground =
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
                            Settings.canDrawOverlays(this@MainActivity) ||
                            hasWindowFocus()
                        forceAlarmLockscreen = true
                        setIntent(ringIntent)
                        handleLockscreenVisibility(ringIntent)
                        if (Settings.canDrawOverlays(this@MainActivity)) {
                            applicationContext.startActivity(ringIntent)
                        } else {
                            startActivity(ringIntent)
                        }
                        result.success(canStartFromBackground)
                    } catch (e: Exception) {
                        result.error("LAUNCH_FAILED", e.message, null)
                    }
                }
                "setLockscreenVisibility" -> {
                    try {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val unlock = call.argument<Boolean>("unlock") ?: false
                        forceAlarmLockscreen = enabled
                        if (!enabled) {
                            clearAlarmIntentExtras(intent)
                        }
                        handleLockscreenVisibility(intent)
                        if (!enabled && unlock && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
                            if (keyguardManager?.isKeyguardLocked == true) {
                                keyguardManager.requestDismissKeyguard(this@MainActivity, null)
                            }
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("LOCKSCREEN_UPDATE_FAILED", e.message, null)
                    }
                }
                "canDrawOverlays" -> {
                    result.success(Settings.canDrawOverlays(this))
                }
                "canScheduleExactAlarms" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
                        result.success(alarmManager?.canScheduleExactAlarms() ?: true)
                    } else {
                        result.success(true)
                    }
                }
                "openExactAlarmSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        try {
                            val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("ACTIVITY_NOT_FOUND", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "areNotificationsEnabled" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                        result.success(nm?.areNotificationsEnabled() ?: true)
                    } else {
                        result.success(true)
                    }
                }
                "openOverlaySettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        ).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ACTIVITY_NOT_FOUND", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Safe no-op stubs for ringtone and manual audio mode (handled by flutter_callkit_incoming & flutter_webrtc)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.timechart.app/ringtone").setMethodCallHandler { call, result ->
            when (call.method) {
                "playIncomingRingtone", "stopRingtone", "setCallAudioMode", "resetAudioMode" -> {
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // Accelerometer shake detector stream for Timekeeper wake-up shake challenge
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.timechart.app/shake_sensor")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var sensorManager: SensorManager? = null
                private var listener: SensorEventListener? = null
                private var lastShakeTimeMs: Long = 0L

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val manager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
                    val accelerometer = manager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    if (manager == null || accelerometer == null) {
                        return
                    }
                    sensorManager = manager
                    val sensorListener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            val x = event.values[0]
                            val y = event.values[1]
                            val z = event.values[2]
                            val gForce = sqrt(x * x + y * y + z * z) / SensorManager.GRAVITY_EARTH
                            if (gForce >= 2.15f) {
                                val nowMs = System.currentTimeMillis()
                                if (nowMs - lastShakeTimeMs >= 260L) {
                                    lastShakeTimeMs = nowMs
                                    events?.success(true)
                                }
                            }
                        }

                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }
                    listener = sensorListener
                    manager.registerListener(
                        sensorListener,
                        accelerometer,
                        SensorManager.SENSOR_DELAY_UI
                    )
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { l -> sensorManager?.unregisterListener(l) }
                    listener = null
                    sensorManager = null
                }
            })
    }

    private fun clearAlarmIntentExtras(targetIntent: Intent?) {
        if (targetIntent == null) return
        if (targetIntent.action == AlarmService.ACTION_RING) {
            targetIntent.action = Intent.ACTION_MAIN
        }
        targetIntent.removeExtra(AlarmService.EXTRA_ALARM_ID)
        targetIntent.removeExtra("alarm_id")
        targetIntent.removeExtra("is_alarm")
    }

    private fun isAlarmOrCallIntent(intent: Intent?): Boolean {
        if (forceAlarmLockscreen) return true
        if (AlarmService.ringingAlarmIds.isNotEmpty()) return true
        if (intent == null) return false
        val action = intent.action
        if (action == AlarmService.ACTION_RING) return true
        if (action == "ACTION_CALL_INCOMING" || action == "com.timechart.app.INCOMING_CALL") return true
        if (intent.hasExtra(AlarmService.EXTRA_ALARM_ID) ||
            intent.hasExtra("alarm_id") ||
            intent.hasExtra("is_alarm")
        ) return true
        if (intent.hasExtra("callId") || intent.hasExtra("is_call")) return true
        return false
    }

    private fun handleLockscreenVisibility(intent: Intent?) {
        val shouldShowOverLockscreen = isAlarmOrCallIntent(intent)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(shouldShowOverLockscreen)
            setTurnScreenOn(shouldShowOverLockscreen)
            if (shouldShowOverLockscreen) {
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                )
            } else {
                window.clearFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                )
            }
        } else {
            if (shouldShowOverLockscreen) {
                @Suppress("DEPRECATION")
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
                )
            } else {
                @Suppress("DEPRECATION")
                window.clearFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                )
            }
        }
    }
}
