package com.middleschools.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.os.IBinder
import android.os.VibratorManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.Ringtone
import android.media.AudioManager
import android.media.RingtoneManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import com.otaliastudios.transcoder.Transcoder
import com.otaliastudios.transcoder.TranscoderListener
import com.otaliastudios.transcoder.strategy.DefaultAudioStrategy
import com.otaliastudios.transcoder.strategy.DefaultVideoStrategy
import com.otaliastudios.transcoder.validator.WriteAlwaysValidator
import java.io.File
import java.io.FileOutputStream
import android.media.ToneGenerator
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.provider.CalendarContract
import android.net.Uri
import android.os.Build
import android.os.Process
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
    private var ringbackFocus: AudioFocusRequest? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var permissionResult: MethodChannel.Result? = null
    private val permissionQueue = ArrayDeque<Pair<MethodChannel.Result, Boolean>>()
    private var deepLinkChannel: MethodChannel? = null
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent); setIntent(intent)
        intent.data?.toString()?.let { deepLinkChannel?.invokeMethod("onLink", it) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        deepLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/deep_links")
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") result.success(intent?.data?.toString())
            else result.notImplemented()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/calls")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startRinging" -> { startRinging(); result.success(true) }
                    "stopRinging" -> { stopRinging(); result.success(true) }
                    "startRingback" -> { startRingback(); result.success(true) }
                    "stopRingback" -> { stopRingback(); result.success(true) }
                    "clearCallUi" -> { clearCallUi(); result.success(true) }
                    "startCallService" -> {
                        result.success(startCallService(
                            call.argument<Boolean>("video") == true))
                    }
                    "stopCallService" -> {
                        result.success(stopCallService())
                    }
                    "callServiceState" -> {
                        result.success(CallForegroundService.state())
                    }
                    "checkCallPermissions" -> {
                        // Check only, never prompt: ringing
                        // pre-connect must not cover the
                        // incoming screen with a dialog.
                        result.success(
                            mapOf(
                                "mic" to (checkSelfPermission(
                                    Manifest.permission.RECORD_AUDIO) ==
                                    PackageManager.PERMISSION_GRANTED),
                                "camera" to (checkSelfPermission(
                                    Manifest.permission.CAMERA) ==
                                    PackageManager.PERMISSION_GRANTED),
                                "bluetooth" to bluetoothGranted()
                            )
                        )
                    }
                    "requestCallPermissions" -> {
                        // Video flag travels with THIS request;
                        // a shared mutable field let a racing
                        // request rewrite another caller's ask.
                        requestCallPermissions(
                            result,
                            call.argument<Boolean>("video") == true
                        )
                    }
                    "canUseFullScreenIntent" -> result.success(canUseFullScreenIntent())
                    "openFullScreenIntentSettings" -> {
                        openFullScreenIntentSettings(); result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // Lite media companions generated on the phone:
        // encodeLow200 makes the exact 200kbps rendition
        // (168kbps video + 32kbps mono audio, 360p class,
        // 24fps) the backend stores as low200, and stillFrame
        // makes the Data Saver still for an animated GIF/WebP.
        // The video_compress plugin cannot set a bitrate, so
        // this uses the same transcoder library it ships.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/lite_media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "encodeLow200" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error("bad_path", "No video path", null)
                        } else {
                            encodeLow200(path, result)
                        }
                    }
                    "stillFrame" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrEmpty()) {
                            result.error("bad_path", "No image path", null)
                        } else {
                            Thread {
                                try {
                                    val out = stillFrame(path)
                                    runOnUiThread { result.success(out) }
                                } catch (e: Exception) {
                                    runOnUiThread {
                                        result.error("still_failed", e.message, null)
                                    }
                                }
                            }.start()
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // Real per-app data meter: TrafficStats UID rx/tx counts
        // every byte this app moves (photos, streamed video,
        // calls, raw chat), not only what Dart code can see.
        // Dart captures a baseline at startup and shows the delta.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/data")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "uidTraffic" -> {
                        val uid = Process.myUid()
                        result.success(
                            mapOf(
                                "uid" to uid,
                                "rx" to TrafficStats.getUidRxBytes(uid),
                                "tx" to TrafficStats.getUidTxBytes(uid)
                            )
                        )
                    }
                    else -> result.notImplemented()
                }
            }
        // Device facts the Lite settings need without extra
        // plugins: current network transport (Wi-Fi vs mobile
        // data gates video autoplay and chat auto-download)
        // and the Android calendar insert intent for school
        // events (replaces android_intent_plus).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "middleschools/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "networkType" -> result.success(networkType())
                    "addCalendarEvent" -> {
                        try {
                            addCalendarEvent(call)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("calendar_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // "wifi" for Wi-Fi/ethernet (unmetered), "mobile" for
    // cellular or a metered hotspot, "none" offline,
    // "other" for anything else Android reports.
    private fun networkType(): String {
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE)
                as ConnectivityManager
            val network = cm.activeNetwork ?: return "none"
            val caps = cm.getNetworkCapabilities(network)
                ?: return "other"
            val metered = cm.isActiveNetworkMetered
            when {
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ->
                    "mobile"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ->
                    if (metered) "mobile" else "wifi"
                else -> "other"
            }
        } catch (_: Exception) {
            "other"
        }
    }

    private fun addCalendarEvent(
        call: io.flutter.plugin.common.MethodCall
    ) {
        val begin = call.argument<Number>("beginTime")?.toLong() ?: 0L
        val end = call.argument<Number>("endTime")?.toLong()
            ?: (begin + 2 * 60 * 60 * 1000L)
        val intent = Intent(Intent.ACTION_INSERT)
            .setData(CalendarContract.Events.CONTENT_URI)
            .putExtra(CalendarContract.Events.TITLE,
                call.argument<String>("title") ?: "")
            .putExtra(CalendarContract.Events.DESCRIPTION,
                call.argument<String>("description") ?: "")
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
            .putExtra(CalendarContract.Events.EVENT_LOCATION,
                call.argument<String>("eventLocation") ?: "")
            .putExtra(CalendarContract.Events.HAS_ALARM, true)
            .putExtra(CalendarContract.Events.AVAILABILITY,
                call.argument<Number>("availability")?.toInt() ?: 1)
        startActivity(intent)
    }

    private fun bluetoothGranted(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) ==
                PackageManager.PERMISSION_GRANTED

    private fun vibrator(): Vibrator =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE)
                as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

    // Foreground service (audit 3): Android 14+ can mute or
    // kill mic/camera for a backgrounded/locked call without
    // one. Started on join/ringing pre-connect, stopped on
    // call dispose. Class lives in this file because CI
    // preserves only MainActivity.kt + the manifest.
    // Permission-aware (v0.3.53): never claim success on a
    // swallowed exception. Mic denied cannot start a
    // microphone-type service; camera denied on a video call
    // starts microphone-only (degraded) so Flutter can retry
    // once the camera grant arrives.
    private fun startCallService(video: Boolean): Map<String, Any?> {
        val mic = checkSelfPermission(
            Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED
        val camera = checkSelfPermission(
            Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        if (!mic) {
            return mapOf("started" to false, "mic" to false,
                "camera" to camera, "video" to video,
                "degraded" to true,
                "error" to "microphone-permission-denied")
        }
        return try {
            val intent = Intent(this, CallForegroundService::class.java)
                .putExtra("video", video && camera)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            mapOf("started" to true, "mic" to true,
                "camera" to camera, "video" to video,
                "degraded" to (video && !camera),
                "error" to if (video && !camera)
                    "camera-permission-denied" else null)
        } catch (e: Exception) {
            mapOf("started" to false, "mic" to mic,
                "camera" to camera, "video" to video,
                "degraded" to true,
                "error" to (e.javaClass.simpleName + ": " +
                    (e.message ?: "start failed")))
        }
    }

    private fun stopCallService(): Boolean = try {
        stopService(Intent(this, CallForegroundService::class.java))
    } catch (_: Exception) { false }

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
            window.addFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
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
            val vibrator = vibrator()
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
            // Respect silent/vibrate and the student's media
            // volume, capped below maximum: ringback at a flat
            // 100 blasted over silent mode.
            val audio = getSystemService(Context.AUDIO_SERVICE)
                as AudioManager
            if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
                return
            }
            val maxVol = audio.getStreamMaxVolume(
                AudioManager.STREAM_MUSIC)
            val curVol = audio.getStreamVolume(
                AudioManager.STREAM_MUSIC)
            if (maxVol <= 0 || curVol <= 0) return
            val volume = (curVol * 70 / maxVol).coerceIn(0, 70)
            if (volume <= 0) return
            // Audio focus with voice-communication signalling
            // usage so ringback cooperates with WebRTC's
            // MODE_IN_COMMUNICATION route instead of fighting it.
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    val req = AudioFocusRequest.Builder(
                        AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                        .setAudioAttributes(AudioAttributes.Builder()
                            .setUsage(AudioAttributes
                                .USAGE_VOICE_COMMUNICATION_SIGNALLING)
                            .setContentType(
                                AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build())
                        .build()
                    ringbackFocus = req
                    audio.requestAudioFocus(req)
                }
            } catch (_: Exception) { }
            val tone = ToneGenerator(AudioManager.STREAM_MUSIC, volume)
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
        try {
            val audio = getSystemService(Context.AUDIO_SERVICE)
                as AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ringbackFocus?.let { audio.abandonAudioFocusRequest(it) }
            }
        } catch (_: Exception) { }
        ringbackFocus = null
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
        try { vibrator().cancel() } catch (_: Exception) { }
        try {
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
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

    private fun requestCallPermissions(
        result: MethodChannel.Result,
        video: Boolean
    ) {
        // Serialize: a second request (toggle video racing the
        // join-time request) queues with its own video flag
        // instead of resolving the first caller as a
        // manufactured false/false denial.
        if (permissionResult != null) {
            permissionQueue.addLast(result to video)
            return
        }
        val wanted = mutableListOf(Manifest.permission.RECORD_AUDIO)
        if (video) wanted.add(Manifest.permission.CAMERA)
        // Android 12+ Bluetooth audio routing silently fails
        // without BLUETOOTH_CONNECT (audit 12).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            wanted.add(Manifest.permission.BLUETOOTH_CONNECT)
        }
        val missing = wanted.filter {
            checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            // Report the ACTUAL camera grant, never a blanket true.
            result.success(
                mapOf(
                    "mic" to true,
                    "camera" to (checkSelfPermission(Manifest.permission.CAMERA) ==
                        PackageManager.PERMISSION_GRANTED),
                    "bluetooth" to bluetoothGranted()
                )
            )
            return
        }
        permissionResult = result
        try {
            requestPermissions(missing.toTypedArray(), 7710)
        } catch (e: Exception) {
            // Never leave a stale result blocking the queue.
            permissionResult = null
            result.error("permission_failed", e.message, null)
            drainPermissionQueue()
        }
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
        // Clear BEFORE completing: a re-entrant request from
        // the Dart continuation must queue behind a clean
        // state, never resolve against this stale result.
        val pending = permissionResult
        permissionResult = null
        pending?.success(
            mapOf(
                "mic" to granted(Manifest.permission.RECORD_AUDIO),
                "camera" to granted(Manifest.permission.CAMERA),
                "bluetooth" to bluetoothGranted()
            )
        )
        drainPermissionQueue()
    }

    private fun drainPermissionQueue() {
        if (permissionResult != null || permissionQueue.isEmpty()) return
        val (nextResult, nextVideo) = permissionQueue.removeFirst()
        requestCallPermissions(nextResult, nextVideo)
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


    private fun mediaInfoMap(path: String): Map<String, Any?> {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            fun meta(key: Int): Long =
                retriever.extractMetadata(key)?.toLongOrNull() ?: 0L
            val rotation = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
            var width = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            var height = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            if (rotation == 90L || rotation == 270L) {
                val tmp = width; width = height; height = tmp
            }
            mapOf(
                "path" to path,
                "durationMs" to meta(MediaMetadataRetriever.METADATA_KEY_DURATION),
                "width" to width,
                "height" to height,
                "bytes" to File(path).length()
            )
        } finally {
            try { retriever.release() } catch (_: Exception) { }
        }
    }

    // Exact low200 encode: 168kbps AVC video (360p class,
    // 24fps) + 32kbps mono AAC audio = 200kbps total, the
    // rendition every student downloads under Data Saver.
    // WriteAlwaysValidator forces a real encode even when the
    // source is already small, so the output is always a
    // genuine 200kbps file, never a passthrough original
    // mislabelled as low200. Dart measures the finished file
    // and only declares low200 when the rate proves out.
    private fun encodeLow200(path: String, result: MethodChannel.Result) {
        try {
            val dir = File(cacheDir, "ms-lite").apply { mkdirs() }
            val out = File(
                dir,
                "low200-" + System.currentTimeMillis() + "-" +
                    (path.hashCode() and 0x7fffffff) + ".mp4"
            )
            Transcoder.into(out.absolutePath)
                .addDataSource(path)
                .setVideoTrackStrategy(
                    DefaultVideoStrategy.atMost(360, 640)
                        .bitRate(168_000L)
                        .frameRate(24)
                        .keyFrameInterval(3f)
                        .build()
                )
                .setAudioTrackStrategy(
                    DefaultAudioStrategy.builder()
                        .channels(1)
                        .sampleRate(32_000)
                        .bitRate(32_000L)
                        .build()
                )
                .setValidator(WriteAlwaysValidator())
                .setListener(object : TranscoderListener {
                    // Transcoder callbacks arrive on a background
                    // thread; MethodChannel results must be
                    // delivered on the main UI thread or Android
                    // can crash the app. Compute the info map
                    // first, then post success/error to the UI
                    // thread, exactly like stillFrame does.
                    override fun onTranscodeProgress(progress: Double) { }
                    override fun onTranscodeCompleted(successCode: Int) {
                        if (out.exists() && out.length() > 0) {
                            try {
                                val info = mediaInfoMap(out.absolutePath)
                                runOnUiThread { result.success(info) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("encode_failed", e.message, null)
                                }
                            }
                        } else {
                            runOnUiThread {
                                result.error("encode_empty", "Low200 encode produced no file", null)
                            }
                        }
                    }
                    override fun onTranscodeCanceled() {
                        runOnUiThread {
                            result.error("encode_canceled", "Low200 encode canceled", null)
                        }
                    }
                    override fun onTranscodeFailed(exception: Throwable) {
                        runOnUiThread {
                            result.error("encode_failed", exception.message, null)
                        }
                    }
                })
                .transcode()
        } catch (e: Exception) {
            runOnUiThread { result.error("encode_failed", e.message, null) }
        }
    }

    // Data Saver still for an animated picture: first frame,
    // longest side at most 540px, JPEG stepped down until it
    // fits the backend still cap (192KB). BitmapFactory
    // decodes the first frame of a GIF and of an animated
    // WebP, which is exactly the still a saver student sees.
    private fun stillFrame(path: String): Map<String, Any?> {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) {
            throw IllegalArgumentException("Could not read that picture")
        }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= 540) {
            sample *= 2
        }
        val decoded = BitmapFactory.decodeFile(
            path,
            BitmapFactory.Options().apply { inSampleSize = sample }
        ) ?: throw IllegalArgumentException("Could not read that picture")
        var bitmap = decoded
        val longest = maxOf(bitmap.width, bitmap.height)
        if (longest > 540) {
            val scale = 540f / longest
            bitmap = Bitmap.createScaledBitmap(
                bitmap,
                maxOf(1, (bitmap.width * scale).toInt()),
                maxOf(1, (bitmap.height * scale).toInt()),
                true
            )
        }
        val dir = File(cacheDir, "ms-lite").apply { mkdirs() }
        val out = File(
            dir,
            "still-" + System.currentTimeMillis() + "-" +
                (path.hashCode() and 0x7fffffff) + ".jpg"
        )
        var quality = 68
        while (true) {
            FileOutputStream(out).use { stream ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream)
            }
            if (out.length() <= 192 * 1024 || quality <= 30) break
            quality -= 12
        }
        return mapOf(
            "path" to out.absolutePath,
            "width" to bitmap.width,
            "height" to bitmap.height,
            "bytes" to out.length()
        )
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


/**
 * Call foreground service (audit 3): keeps mic/camera alive
 * when the phone locks or the app backgrounds mid-call.
 * Declared microphone|camera in the manifest; started from
 * Dart on join/pre-connect, stopped on call dispose.
 */
class CallForegroundService : Service() {
    companion object {
        @Volatile var running = false
        @Volatile var videoType = false
        @Volatile var lastError: String? = null
        fun state(): Map<String, Any?> = mapOf(
            "started" to running, "video" to videoType,
            "degraded" to !videoType, "error" to lastError)
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        running = false; videoType = false
        super.onDestroy()
    }

    override fun onStartCommand(
        intent: Intent?, flags: Int, startId: Int
    ): Int {
        val channelId = "middleschools_calls"
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val nm = getSystemService(NotificationManager::class.java)
                if (nm.getNotificationChannel(channelId) == null) {
                    nm.createNotificationChannel(
                        NotificationChannel(
                            channelId, "MiddleSchools calls",
                            NotificationManager.IMPORTANCE_LOW))
                }
            }
            val builder = if (Build.VERSION.SDK_INT >=
                    Build.VERSION_CODES.O) {
                Notification.Builder(this, channelId)
            } else {
                @Suppress("DEPRECATION") Notification.Builder(this)
            }
            val notification = builder
                .setContentTitle("MiddleSchools call")
                .setContentText("Call in progress")
                .setSmallIcon(android.R.drawable.sym_call_outgoing)
                .setOngoing(true)
                .build()
            val mic = checkSelfPermission(
                Manifest.permission.RECORD_AUDIO) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
            if (!mic) {
                lastError = "microphone-permission-denied"
                running = false; stopSelf()
                return START_NOT_STICKY
            }
            val camera = checkSelfPermission(
                Manifest.permission.CAMERA) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
            val video = intent?.getBooleanExtra("video", false) == true &&
                camera
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                var type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                if (video) {
                    type = type or
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
                }
                startForeground(7711, notification, type)
            } else {
                startForeground(7711, notification)
            }
            running = true; videoType = video; lastError =
                if (intent?.getBooleanExtra("video", false) == true &&
                    !camera) "camera-permission-denied" else null
        } catch (e: Exception) {
            running = false; videoType = false
            lastError = e.javaClass.simpleName + ": " +
                (e.message ?: "startForeground failed")
            stopSelf()
        }
        return START_NOT_STICKY
    }
}
