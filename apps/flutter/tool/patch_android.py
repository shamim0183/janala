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
                  '    <uses-feature android:name="android.software.leanback" android:required="false"/>\n'
                  '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>\n'
                  '    <application', 1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="Janala Next"', s, count=1)
    s = s.replace('<application', '<application android:usesCleartextTraffic="true" android:banner="@drawable/banner"', 1)
    s = re.sub(r'(<category android:name="android.intent.category.LAUNCHER"\s*/>)',
               r'\1\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>', s, count=1)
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
    s = s.replace('<application', '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <application', 1)
    s = s.replace('</application>', """    <provider android:name="androidx.core.content.FileProvider" android:authorities="${applicationId}.fileprovider"
            android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/update_paths"/>
        </provider>
    </application>""", 1)
    man.write_text(s)
(res / 'xml').mkdir(parents=True, exist_ok=True)
(res / 'xml/update_paths.xml').write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths><cache-path name="updates" path="."/></paths>\n')
kt = next((app / 'android/app/src/main/kotlin').rglob('MainActivity.kt'))
pkg = re.search(r'^package\s+([\w.]+)', kt.read_text(), re.M).group(1)
kt.write_text(f"""package {pkg}

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {{
    override fun configureFlutterEngine(engine: FlutterEngine) {{
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "net.janala.next/update").setMethodCallHandler {{ call, result ->
            when (call.method) {{
                "abi" -> result.success(Build.SUPPORTED_ABIS.firstOrNull() ?: "")
                "tv" -> result.success(packageManager.hasSystemFeature("android.software.leanback"))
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
