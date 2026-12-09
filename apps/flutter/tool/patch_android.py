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

gradle_kts = app / 'android/app/build.gradle.kts'
if gradle_kts.exists():
    gs = gradle_kts.read_text()
    if 'zxing-android-embedded' not in gs:
        gs += '\ndependencies {\n    implementation("com.journeyapps:zxing-android-embedded:4.3.0")\n}\n'
        gradle_kts.write_text(gs)
else:
    gradle = app / 'android/app/build.gradle'
    if gradle.exists():
        gs = gradle.read_text()
        if 'zxing-android-embedded' not in gs:
            gs += "\ndependencies {\n    implementation 'com.journeyapps:zxing-android-embedded:4.3.0'\n}\n"
            gradle.write_text(gs)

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
s = man.read_text()
if 'PortraitCaptureActivity' not in s:
    s = s.replace('</application>', """        <activity android:name=".PortraitCaptureActivity" android:screenOrientation="portrait" android:stateNotNeeded="true" android:theme="@style/zxing_CaptureTheme" android:windowSoftInputMode="stateAlwaysHidden" android:exported="false"/>
    </application>""", 1)
    man.write_text(s)
(res / 'xml').mkdir(parents=True, exist_ok=True)
(res / 'xml/update_paths.xml').write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths><cache-path name="updates" path="."/></paths>\n')
kt = next((app / 'android/app/src/main/kotlin').rglob('MainActivity.kt'))
pkg = re.search(r'^package\s+([\w.]+)', kt.read_text(), re.M).group(1)
(kt.parent / 'PortraitCaptureActivity.kt').write_text(f"""package {pkg}

import com.journeyapps.barcodescanner.CaptureActivity

class PortraitCaptureActivity : CaptureActivity()
""")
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
import com.google.zxing.integration.android.IntentIntegrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {{
    private var ch: MethodChannel? = null
    private var pipAllowed = false
    private var pendingPairKey: String? = null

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
        return uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature("android.software.leanback")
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
    private var qrResult: MethodChannel.Result? = null

    private fun launchQrScanner() {{
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {{
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CAMERA), 4733)
            return
        }}
        try {{
            IntentIntegrator(this).apply {{
                setCaptureActivity(PortraitCaptureActivity::class.java)
                setDesiredBarcodeFormats(IntentIntegrator.QR_CODE)
                setPrompt("Point camera at Janala QR Code")
                setBeepEnabled(true)
                setOrientationLocked(true)
                setBarcodeImageEnabled(false)
                initiateScan()
            }}
        }} catch (_: Exception) {{
            val r = qrResult
            qrResult = null
            r?.success(null)
        }}
    }}

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {{
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4733) {{
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {{
                launchQrScanner()
            }} else {{
                val r = qrResult
                qrResult = null
                r?.success(null)
            }}
        }}
    }}

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {{
        super.onActivityResult(requestCode, resultCode, data)
        val scan = IntentIntegrator.parseActivityResult(requestCode, resultCode, data)
        if (scan != null) {{
            val r = qrResult
            qrResult = null
            r?.success(scan.contents)
            return
        }}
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
                "scanQr" -> {{
                    qrResult?.success(null)
                    qrResult = result
                    launchQrScanner()
                }}
                "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                "tv" -> result.success(packageManager.hasSystemFeature("android.software.leanback"))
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
    }}
}}
""")

(app / 'test/widget_test.dart').unlink(missing_ok=True)   # flutter create's sample test (ours stay)
print(man.read_text())
