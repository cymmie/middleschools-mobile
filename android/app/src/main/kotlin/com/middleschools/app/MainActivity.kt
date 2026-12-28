package com.middleschools.app

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.Ringtone
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native incoming-call behaviour (Zenas 2026-12-27): the phone must
 * ring like a phone call, not show a quiet notification. Dart calls
 * startRinging when the incoming call screen opens; the system
 * ringtone loops and the phone vibrates until answer, decline or
 * the 45s ring timeout. While ringing the activity shows over the
 * lock screen and turns the screen on; clearCallUi restores normal
 * lock-screen behaviour when the call screen closes.
 * Also owns the runtime mic/camera permission prompt (no extra
 * plugin) and the Android 14+ full-screen-intent settings route.
 */
class MainActivity : FlutterActivity() {
    private var ringtone: Ringtone? = null
    private var ringback: ToneGenerator? = null
    private val ringbackHandler = Handler(Looper.getMainLooper())
    private var ringbackPing: Runnable? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var permissionResult: MethodChannel.Result? = null
    private var permissionVideo: Boolean = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/calls")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRinging" -> { startRinging(); result.success(true) }
                    "stopRinging" -> { stopRinging(); result.success(true) }
                    "startRingback" -> { startRingback(); result.success(true) }
                    "stopRingback" -> { stopRingback(); result.success(true) }
                    "clearCallUi" -> { clearCallUi(); result.success(true) }
                    "requestCallPermissions" -> {
                        permissionVideo = call.argument<Boolean>("video") == true
                        requestCallPermissions(result)
                    }
                    "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
                    "openFullScreenIntentSettings" -> {
                        openFullScreenIntentSettings(); result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startRinging() {
        // Show over the lock screen and wake the display, like a
        // normal incoming phone call.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock?.release()
            wakeLock = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "middleschools:incoming-call"
            ).apply { acquire(50_000L) }
        } catch (_: Exception) { }
        // Looping system ringtone on the ring stream.
        try {
            stopRingtoneOnly()
            val uri: Uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            ringtone = RingtoneManager.getRingtone(this, uri)?.apply {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) isLooping = true
                play()
            }
        } catch (_: Exception) { }
        // Repeating vibration until answered/declined/timeout.
        try {
            val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            val pattern = longArrayOf(0, 700, 400, 700, 1200)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
            } else {
                @Suppress("DEPRECATION") vibrator.vibrate(pattern, 0)
            }
        } catch (_: Exception) { }
    }

    // Outgoing ringback: the caller hears the phone-style
    // ring-ring tone while the other phone rings (Zenas
    // 2026-12-28: outgoing call was silent, no ringing sound).
    private fun startRingback() {
        try {
            stopRingback()
            // STREAM_MUSIC, not STREAM_VOICE_CALL: before the call
            // audio mode is set the voice-call stream is routed to
            // the earpiece at call volume, so the caller heard no
            // ringback at all (2026-12-28). Media stream plays on
            // the speaker the call screen defaults to, and the
            // volume keys control it while ringing.
            // Ping-ping ringback (Zenas 2026-12-28): a repeating
            // ring tone burst every 3s. The continuous
            // TONE_SUP_RINGTONE was silent on his phone once
            // WebRTC took the audio mode; scheduled bursts on the
            // music stream keep sounding until answer/decline/end.
            val tone = ToneGenerator(AudioManager.STREAM_MUSIC, 100)
            ringback = tone
            val ping = object : Runnable {
                override fun run() {
                    try { tone.startTone(ToneGenerator.TONE_SUP_RINGTONE, 1400) }
                    catch (_: Exception) { }
                    ringbackHandler.postDelayed(this, 3000)
                }
            }
            ringbackPing = ping
            ringbackHandler.post(ping)
        } catch (_: Exception) { }
    }

    private fun stopRingback() {
        ringbackPing?.let { ringbackHandler.removeCallbacks(it) }
        ringbackPing = null
        try { ringback?.stopTone() } catch (_: Exception) { }
        try { ringback?.release() } catch (_: Exception) { }
        ringback = null
    }

    private fun stopRingtoneOnly() {
        try { ringtone?.stop() } catch (_: Exception) { }
        ringtone = null
    }

    private fun stopRinging() {
        stopRingtoneOnly()
        try {
            (getSystemService(Context.VIBRATOR_SERVICE) as Vibrator).cancel()
        } catch (_: Exception) { }
        try { if (wakeLock?.isHeld == true) wakeLock?.release() } catch (_: Exception) { }
        wakeLock = null
    }

    private fun clearCallUi() {
        stopRinging()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        } else {
            @Suppress("DEPRECATION")
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
    }

    private fun requestCallPermissions(result: MethodChannel.Result) {
        val wanted = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (permissionVideo) wanted.add(Manifest.permission.CAMERA)
        val missing = wanted.filter {
            checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(mapOf("mic" to true, "camera" to true))
            return
        }
        permissionResult?.success(mapOf("mic" to false, "camera" to false))
        permissionResult = result
        requestPermissions(missing.toTypedArray(), 7710)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 7710) return
        fun granted(permission: String): Boolean {
            if (checkSelfPermission(permission) ==
                PackageManager.PERMISSION_GRANTED) return true
            val i = permissions.indexOf(permission)
            return i >= 0 && grantResults.getOrNull(i) == PackageManager.PERMISSION_GRANTED
        }
        permissionResult?.success(
            mapOf(
                "mic" to granted(Manifest.permission.RECORD_AUDIO),
                "camera" to granted(Manifest.permission.CAMERA)
            )
        )
        permissionResult = null
    }

    private fun canUseFullScreenIntent(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.canUseFullScreenIntent()
    }

    private fun openFullScreenIntentSettings() {
        if (Build.VERSION.SDK_INT < 34) return
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                    Uri.parse("package:$packageName")
                )
            )
        } catch (_: Exception) { }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    override fun onDestroy() {
        stopRinging()
        stopRingback()
        super.onDestroy()
    }
}
