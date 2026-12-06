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

(app / 'test/widget_test.dart').unlink(missing_ok=True)   # flutter create's sample test (ours stay)
print(man.read_text())
