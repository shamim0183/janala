#!/usr/bin/env python3
"""Run in CI after `flutter create`: Android TV launcher entry, plain-http BDIX servers,
and the same Janala icon / TV banner as the current app."""
import pathlib
import re
import shutil

app = pathlib.Path(__file__).resolve().parents[1]          # apps/flutter
web_res = app.parents[1] / 'apps/web/android/app/src/main/res'
res = app / 'android/app/src/main/res'
man = app / 'android/app/src/main/AndroidManifest.xml'

s = man.read_text()
if 'LEANBACK_LAUNCHER' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.INTERNET"/>\n'
                  '    <uses-permission android:name="android.permission.CAMERA"/>\n'
                  '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n'
                  '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n'
                  '    <uses-feature android:name="android.hardware.camera" android:required="false"/>\n'
                  '    <application', 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="Janala Next"', s, count=1)
    s = s.replace('<application', '<application android:usesCleartextTraffic="true" android:banner="@drawable/banner"', 1)
    s = re.sub(r'(<category android:name="android.intent.category.LAUNCHER"\s*/>)',
               r'\1\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>', s, count=1)
    man.write_text(s)
s = man.read_text()
if 'android.permission.CAMERA' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.CAMERA"/>\n'
                  '    <uses-feature android:name="android.hardware.camera" android:required="false"/>\n'
                  '    <application', 1)
    man.write_text(s)
s = man.read_text()
if 'supportsPictureInPicture' not in s:
    s = re.sub(r'(<activity\b[^>]*android:name="\.MainActivity")', r'\1 android:supportsPictureInPicture="true"', s, count=1)
    man.write_text(s)
s = man.read_text()
if 'android:scheme="janala"' not in s:
    s = s.replace('</activity>', """            <intent-filter>
                <action android:name="android.intent.action.VIEW"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <category android:name="android.intent.category.BROWSABLE"/>
                <data android:scheme="janala" android:host="pair"/>
            </intent-filter>
        </activity>""", 1)
    man.write_text(s)

# launcher icons: made from the 1024px Janala artwork and kept in tool/res (the current app's
# res folder only has Capacitor's placeholder — its real icons are generated at build time)
for d in (app / 'tool/res').iterdir():
    shutil.copytree(d, res / d.name, dirs_exist_ok=True)
# TV banner from the current app
(res / 'drawable').mkdir(parents=True, exist_ok=True)
shutil.copy(web_res / 'drawable-xhdpi/banner.png', res / 'drawable/banner.png')

# "Update" inside the app: download the new APK, then Android's own install screen
# (MethodChannel net.janala.next/update: abi, install) + FileProvider + permission
s = man.read_text()
if 'REQUEST_INSTALL_PACKAGES' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application', 1)
    s = s.replace('</application>', """    <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.fileprovider"
            android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/update_paths"/>
        </provider>
        <receiver android:name=".MatchNotifyReceiver" android:exported="false"/>
    </application>""", 1)
    man.write_text(s)
(res / 'xml').mkdir(parents=True, exist_ok=True)
(res / 'xml/update_paths.xml').write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths><cache-path name="updates" path="."/></paths>\n')
kt = next((app / 'android/app/src/main/kotlin').rglob('MainActivity.kt'))
pkg = re.search(r'^package\s+([\w.]+)', kt.read_text(), re.M).group(1)
(kt.parent / 'MatchNotifyReceiver.kt').write_text(f"""package {pkg}

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

class MatchNotifyReceiver : BroadcastReceiver() {{
    override fun onReceive(ctx: Context, intent: Intent) {{
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body") ?: "Tap to watch live on Janala Next"
        val nid = intent.getIntExtra("nid", 5001)
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            val ch = NotificationChannel("janala_matches", "Match reminders", NotificationManager.IMPORTANCE_HIGH)
            ch.description = "Live football kickoff alerts"
            nm.createNotificationChannel(ch)
        }}
        val launch = Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        val openPi = PendingIntent.getActivity(ctx, nid, launch, flags)
        val n = NotificationCompat.Builder(ctx, "janala_matches")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(openPi)
            .build()
        nm.notify(nid, n)
    }}
}}
""")
kt.write_text(f"""package {pkg}

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.RecognizerIntent
import android.util.Rational
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {{
    private var ch: MethodChannel? = null
    private var audioFocusCh: MethodChannel? = null
    private var callWatchActive = false
    private var lastReportedOnCall = false
    private var focusLostByCall = false
    private var recordingSilenced = false
    private var ringtonePlaying = false
    private var audioFocusReq: Any? = null
    private var audioFocusListener: android.media.AudioManager.OnAudioFocusChangeListener? = null
    private var audioRecCb: Any? = null
    private var audioPlayCb: Any? = null
    private var audioModeListener: Any? = null
    private val callHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private var callPollRunnable: Runnable? = null
    private var callReleaseRunnable: Runnable? = null
    private var focusAttachRunnable: Runnable? = null
    private var pipAllowed = false
    private var pendingPairKey: String? = null

    private fun isSystemCallActive(): Boolean {{
        val am = getSystemService(AUDIO_SERVICE) as? android.media.AudioManager ?: return false
        val mode = am.mode
        if (mode == android.media.AudioManager.MODE_RINGTONE ||
            mode == android.media.AudioManager.MODE_IN_CALL) {{
            return true
        }}
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {{
            try {{
                if (am.activeRecordingConfigurations.any {{ it.isClientSilenced }}) return true
            }} catch (_: Exception) {{}}
        }}
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
            try {{
                if (am.activePlaybackConfigurations.any {{
                        it.audioAttributes.usage == android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE
                    }}) return true
            }} catch (_: Exception) {{}}
        }}
        return false
    }}

    private fun evaluateCallState(immediate: Boolean = false) {{
        if (!callWatchActive) return
        val active = isSystemCallActive() || recordingSilenced || ringtonePlaying ||
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q && focusLostByCall)
        if (active) {{
            callReleaseRunnable?.let {{ callHandler.removeCallbacks(it) }}
            callReleaseRunnable = null
            if (!lastReportedOnCall) {{
                lastReportedOnCall = true
                callHandler.post {{
                    audioFocusCh?.invokeMethod("callState", true)
                }}
            }}
        }} else if (lastReportedOnCall) {{
            if (immediate) {{
                callReleaseRunnable?.let {{ callHandler.removeCallbacks(it) }}
                callReleaseRunnable = null
                lastReportedOnCall = false
                callHandler.post {{
                    audioFocusCh?.invokeMethod("callState", false)
                }}
            }} else if (callReleaseRunnable == null) {{
                val r = Runnable {{
                    callReleaseRunnable = null
                    if (!callWatchActive) return@Runnable
                    val stillActive = isSystemCallActive() || recordingSilenced || ringtonePlaying ||
                        (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q && focusLostByCall)
                    if (!stillActive && lastReportedOnCall) {{
                        lastReportedOnCall = false
                        audioFocusCh?.invokeMethod("callState", false)
                    }}
                }}
                callReleaseRunnable = r
                callHandler.postDelayed(r, 750L)
            }}
        }}
    }}

    private fun attachLegacyAudioFocus(am: android.media.AudioManager) {{
        if (!callWatchActive || Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) return
        try {{
            val listener = android.media.AudioManager.OnAudioFocusChangeListener {{ focusChange ->
                if (!callWatchActive) return@OnAudioFocusChangeListener
                when (focusChange) {{
                    android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
                    android.media.AudioManager.AUDIOFOCUS_LOSS -> {{
                        focusLostByCall = true
                        evaluateCallState()
                    }}
                    android.media.AudioManager.AUDIOFOCUS_GAIN -> {{
                        focusLostByCall = false
                        evaluateCallState()
                    }}
                }}
            }}
            audioFocusListener = listener
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                val attrs = android.media.AudioAttributes.Builder()
                    .setUsage(android.media.AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
                val req = android.media.AudioFocusRequest.Builder(android.media.AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(attrs)
                    .setOnAudioFocusChangeListener(listener)
                    .build()
                audioFocusReq = req
                am.requestAudioFocus(req)
            }} else {{
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    listener,
                    android.media.AudioManager.STREAM_VOICE_CALL,
                    android.media.AudioManager.AUDIOFOCUS_GAIN
                )
            }}
        }} catch (_: Exception) {{}}
    }}

    private fun startAudioFocusWatch() {{
        try {{
            stopAudioFocusWatch()
            callWatchActive = true
            lastReportedOnCall = false
            focusLostByCall = false
            recordingSilenced = false
            ringtonePlaying = false
            val am = getSystemService(AUDIO_SERVICE) as android.media.AudioManager

            // 1) Android 10+ (API 29+): zero-conflict mic preemption detector (Direct, WhatsApp, Messenger, Telegram, Meet)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {{
                val recCb = object : android.media.AudioManager.AudioRecordingCallback() {{
                    override fun onRecordingConfigChanged(configs: List<android.media.AudioRecordingConfiguration>) {{
                        recordingSilenced = configs.any {{ it.isClientSilenced }}
                        evaluateCallState()
                    }}
                }}
                audioRecCb = recCb
                am.registerAudioRecordingCallback(recCb, callHandler)
            }}

            // 2) Android 8+ (API 26+): instant incoming ringtone detector (Direct & VoIP Telecom calls)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                val playCb = object : android.media.AudioManager.AudioPlaybackCallback() {{
                    override fun onPlaybackConfigChanged(configs: List<android.media.AudioPlaybackConfiguration>) {{
                        ringtonePlaying = configs.any {{
                            it.audioAttributes.usage == android.media.AudioAttributes.USAGE_NOTIFICATION_RINGTONE
                        }}
                        evaluateCallState()
                    }}
                }}
                audioPlayCb = playCb
                am.registerAudioPlaybackCallback(playCb, callHandler)
            }}

            // 3) Android 12+ (API 31+): instant zero-polling GSM mode listener (MODE_RINGTONE / MODE_IN_CALL)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {{
                val modeL = android.media.AudioManager.OnModeChangedListener {{ _ ->
                    evaluateCallState()
                }}
                audioModeListener = modeL
                am.addOnModeChangedListener(mainExecutor, modeL)
            }} else {{
                // Android 7-11 (API 24-30): light mode poll while Watch Party is active
                val poll = object : Runnable {{
                    override fun run() {{
                        if (!callWatchActive) return
                        evaluateCallState()
                        callHandler.postDelayed(this, 1200L)
                    }}
                }}
                callPollRunnable = poll
                callHandler.postDelayed(poll, 1200L)
            }}

            // 4) Android 7-9 (API 24-28): delayed AudioFocus fallback (attaches after WebRTC mic starts)
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {{
                val attach = Runnable {{
                    focusAttachRunnable = null
                    attachLegacyAudioFocus(am)
                }}
                focusAttachRunnable = attach
                callHandler.postDelayed(attach, 1500L)
            }}

            evaluateCallState()
        }} catch (_: Exception) {{}}
    }}

    private fun stopAudioFocusWatch() {{
        try {{
            callWatchActive = false
            lastReportedOnCall = false
            focusLostByCall = false
            recordingSilenced = false
            ringtonePlaying = false
            callPollRunnable?.let {{ callHandler.removeCallbacks(it) }}
            callPollRunnable = null
            callReleaseRunnable?.let {{ callHandler.removeCallbacks(it) }}
            callReleaseRunnable = null
            focusAttachRunnable?.let {{ callHandler.removeCallbacks(it) }}
            focusAttachRunnable = null
            val am = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {{
                (audioRecCb as? android.media.AudioManager.AudioRecordingCallback)?.let {{
                    am.unregisterAudioRecordingCallback(it)
                }}
                audioRecCb = null
            }}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                (audioPlayCb as? android.media.AudioManager.AudioPlaybackCallback)?.let {{
                    am.unregisterAudioPlaybackCallback(it)
                }}
                audioPlayCb = null
            }}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {{
                (audioModeListener as? android.media.AudioManager.OnModeChangedListener)?.let {{
                    am.removeOnModeChangedListener(it)
                }}
                audioModeListener = null
            }}
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {{
                (audioFocusReq as? android.media.AudioFocusRequest)?.let {{
                    am.abandonAudioFocusRequest(it)
                }}
                audioFocusReq = null
            }} else {{
                @Suppress("DEPRECATION")
                audioFocusListener?.let {{ am.abandonAudioFocus(it) }}
            }}
            audioFocusListener = null
        }} catch (_: Exception) {{}}
    }}

    override fun onDestroy() {{
        stopAudioFocusWatch()
        super.onDestroy()
    }}

    private fun capturePairIntent(i: Intent?) {{
        val d = i?.data ?: return
        if (d.scheme == "janala" && d.host == "pair") {{
            val k = d.getQueryParameter("k") ?: d.fragment
            if (!k.isNullOrEmpty()) {{
                pendingPairKey = k
                ch?.invokeMethod("pairIntent", k)
            }}
        }}
    }}

    override fun onNewIntent(intent: Intent) {{
        super.onNewIntent(intent)
        setIntent(intent)
        capturePairIntent(intent)
    }}

    private fun isTv(): Boolean {{
        val uiMode = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
        val hasTouch = packageManager.hasSystemFeature("android.hardware.touchscreen")
        val hasPhone = packageManager.hasSystemFeature("android.hardware.telephony")
        return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature("android.software.leanback") ||
            packageManager.hasSystemFeature("android.hardware.type.television") ||
            !hasTouch ||
            (resources.configuration.navigation == Configuration.NAVIGATION_DPAD && !hasPhone)
    }}

    private fun isLowRam(): Boolean {{
        return try {{
            val am = getSystemService(ACTIVITY_SERVICE) as android.app.ActivityManager
            val mi = android.app.ActivityManager.MemoryInfo()
            am.getMemoryInfo(mi)
            am.isLowRamDevice || (mi.totalMem in 1L..(2650L * 1024L * 1024L))
        }} catch (_: Exception) {{
            false
        }}
    }}

    private fun canPip(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !isTv() &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    private fun updateAutoPip() {{
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && canPip()) {{
            try {{
                setPictureInPictureParams(
                    PictureInPictureParams.Builder()
                        .setAspectRatio(Rational(16, 9))
                        .setAutoEnterEnabled(pipAllowed)
                        .build()
                )
            }} catch (_: Exception) {{}}
        }}
    }}

    private fun enterPip(): Boolean {{
        if (!canPip()) return false
        return try {{
            enterPictureInPictureMode(
                PictureInPictureParams.Builder()
                    .setAspectRatio(Rational(16, 9))
                    .build()
            )
        }} catch (_: Exception) {{
            false
        }}
    }}

    override fun onUserLeaveHint() {{
        super.onUserLeaveHint()
        val inPip = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isInPictureInPictureMode
        if (pipAllowed && !inPip && canPip()) enterPip()
    }}

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {{
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        ch?.invokeMethod("pipChanged", isInPictureInPictureMode)
    }}

    override fun onStop() {{
        super.onStop()
        if (pipAllowed) ch?.invokeMethod("pipClosed", null)
    }}

    // Google's speech dialog (live TV search): its guesses go back to the app, best first
    private var voiceResult: MethodChannel.Result? = null
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {{
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4711) return
        val r = voiceResult ?: return
        voiceResult = null
        r.success(if (resultCode == RESULT_OK) data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS) ?: arrayListOf<String>() else arrayListOf<String>())
    }}

    override fun configureFlutterEngine(engine: FlutterEngine) {{
        super.configureFlutterEngine(engine)
        capturePairIntent(intent)
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "net.janala.next/update")
        ch = channel
        channel.setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "pairKey" -> {{
                    val k = pendingPairKey
                    pendingPairKey = null
                    result.success(k)
                }}
                "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                "tv" -> result.success(isTv())
                "lowRam" -> result.success(isLowRam())
                "pipSupported" -> result.success(canPip())
                "pipAllow" -> {{
                    pipAllowed = call.argument<Boolean>("on") == true
                    updateAutoPip()
                    result.success(true)
                }}
                "pipEnter" -> result.success(enterPip())
                "scheduleMatch" -> {{
                    val id = call.argument<String>("id") ?: ""
                    val title = call.argument<String>("title") ?: "Match starting soon"
                    val body = call.argument<String>("body") ?: "Tap to watch live on Janala Next"
                    val atMs = (call.argument<Number>("atMs"))?.toLong() ?: 0L
                    if (id.isEmpty() || atMs <= System.currentTimeMillis()) {{ result.success(false); return@setMethodCallHandler }}
                    if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {{
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4722)
                    }}
                    val am = getSystemService(ALARM_SERVICE) as? AlarmManager
                    if (am == null) {{ result.success(false); return@setMethodCallHandler }}
                    val nid = Math.abs(id.hashCode() % 100000) + 5000
                    val i = Intent(this, MatchNotifyReceiver::class.java).putExtra("title", title).putExtra("body", body).putExtra("nid", nid)
                    val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
                    val pi = PendingIntent.getBroadcast(this, nid, i, flags)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi) else am.set(AlarmManager.RTC_WAKEUP, atMs, pi)
                    result.success(true)
                }}
                "cancelMatch" -> {{
                    val id = call.argument<String>("id") ?: ""
                    val am = getSystemService(ALARM_SERVICE) as? AlarmManager
                    if (id.isNotEmpty() && am != null) {{
                        val nid = Math.abs(id.hashCode() % 100000) + 5000
                        val i = Intent(this, MatchNotifyReceiver::class.java)
                        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
                        am.cancel(PendingIntent.getBroadcast(this, nid, i, flags))
                    }}
                    result.success(true)
                }}
                // player swipes (phones): screen brightness for this window, media volume
                "brightness" -> {{
                    val v = call.argument<Double>("v")
                    val lp = window.attributes
                    if (v != null) {{
                        lp.screenBrightness = v.toFloat()
                        window.attributes = lp
                        result.success(v)
                    }} else {{
                        val cur = if (lp.screenBrightness >= 0f) lp.screenBrightness
                            else try {{ Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS) / 255f }} catch (e: Exception) {{ 0.5f }}
                        result.success(cur.toDouble())
                    }}
                }}
                "volume" -> {{
                    val am = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
                    val max = am.getStreamMaxVolume(android.media.AudioManager.STREAM_MUSIC)
                    val v = call.argument<Double>("v")
                    if (v != null) am.setStreamVolume(android.media.AudioManager.STREAM_MUSIC, Math.round(v * max).toInt().coerceIn(0, max), 0)
                    result.success(am.getStreamVolume(android.media.AudioManager.STREAM_MUSIC).toDouble() / max)
                }}
                "voice" -> {{
                    voiceResult?.success(arrayListOf<String>())
                    val lang = call.argument<String>("lang") ?: "en-IN"
                    val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        .putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
                        .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
                        .putExtra(RecognizerIntent.EXTRA_PROMPT, "Say a channel name")
                    try {{
                        voiceResult = result
                        startActivityForResult(i, 4711)
                    }} catch (e: Exception) {{
                        voiceResult = null
                        result.success(arrayListOf<String>())
                    }}
                }}
                "model" -> {{
                    val brand = Build.MANUFACTURER.replaceFirstChar {{ it.uppercase() }}
                    val name = if (Build.MODEL.startsWith(Build.MANUFACTURER, true)) Build.MODEL else "$brand ${{Build.MODEL}}"
                    result.success("$name (Android ${{Build.VERSION.RELEASE}})")
                }}
                "install" -> {{
                    val f = File(call.argument<String>("path") ?: "")
                    if (!f.exists()) {{ result.error("missing", "no file", null); return@setMethodCallHandler }}
                    if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {{
                        startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                        result.success("permission")
                        return@setMethodCallHandler
                    }}
                    val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", f)
                    startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success("ok")
                }}
                else -> result.notImplemented()
            }}
        }}
        audioFocusCh = MethodChannel(engine.dartExecutor.binaryMessenger, "net.janala.next/audio_focus")
        audioFocusCh?.setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "startWatch" -> {{
                    startAudioFocusWatch()
                    result.success(true)
                }}
                "stopWatch" -> {{
                    stopAudioFocusWatch()
                    result.success(true)
                }}
                "resetState" -> {{
                    focusLostByCall = false
                    lastReportedOnCall = false
                    callReleaseRunnable?.let {{ callHandler.removeCallbacks(it) }}
                    callReleaseRunnable = null
                    result.success(true)
                }}
                "isInCall" -> {{
                    val inCall = try {{
                        isSystemCallActive()
                    }} catch (_: Exception) {{
                        false
                    }}
                    if (!inCall) {{
                        focusLostByCall = false
                        lastReportedOnCall = false
                    }}
                    result.success(inCall)
                }}
                else -> result.notImplemented()
            }}
        }}
    }}
}}
""")

(app / 'test/widget_test.dart').unlink(missing_ok=True)   # flutter create's sample test (ours stay)
print(man.read_text())
