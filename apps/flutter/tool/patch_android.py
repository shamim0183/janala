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

# icons + TV banner from the current app
for d in web_res.iterdir():
    if d.name.startswith('mipmap'):
        shutil.copytree(d, res / d.name, dirs_exist_ok=True)
(res / 'drawable').mkdir(parents=True, exist_ok=True)
shutil.copy(web_res / 'drawable-xhdpi/banner.png', res / 'drawable/banner.png')
bgc = web_res / 'values/ic_launcher_background.xml'
if bgc.exists():
    (res / 'values').mkdir(parents=True, exist_ok=True)
    shutil.copy(bgc, res / 'values/ic_launcher_background.xml')

# drawables the adaptive icon points at (foreground layers)
for x in (web_res / 'mipmap-anydpi-v26').glob('*.xml'):
    for ref in re.findall(r'@drawable/([\w_]+)', x.read_text()):
        for src in web_res.glob(f'drawable*/{ref}.*'):
            (res / src.parent.name).mkdir(parents=True, exist_ok=True)
            shutil.copy(src, res / src.parent.name / src.name)

(app / 'test/widget_test.dart').unlink(missing_ok=True)   # flutter create's sample test (ours stay)
print(man.read_text())
