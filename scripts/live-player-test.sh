#!/usr/bin/env bash
# Runs LivePlayerTest on an Android 14 emulator (CI). The results also show as notes on the run's page.
set -euo pipefail
SDK="${ANDROID_HOME:?}"
IMG='system-images;android-34;default;x86_64'
PKG=net.janala.app
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"

if [ -e /dev/kvm ]; then sudo chmod 666 /dev/kvm; fi
(yes || true) | sdkmanager --install emulator platform-tools "$IMG" >/dev/null 2>&1
export ANDROID_AVD_HOME="$HOME/.android/avd" # avdmanager and emulator otherwise look in different places
mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd --force -n live -k "$IMG" >/dev/null
printf 'hw.ramSize=3072\nhw.cpu.ncore=2\nhw.lcd.width=1280\nhw.lcd.height=720\nhw.lcd.density=160\n' >> "$ANDROID_AVD_HOME/live.avd/config.ini"
emulator -avd live -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.log 2>&1 &

(cd apps/web/android && ./gradlew assembleDebug assembleDebugAndroidTest -PtestAbi=x86_64 --no-daemon -q)

timeout 300 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done' || { cat emulator.log; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell locksettings set-disabled true || true
OUT=apps/web/android/app/build/outputs/apk
adb install -r -t "$OUT/debug/app-debug.apk"
adb install -r -t "$OUT/androidTest/debug/app-debug-androidTest.apk"
adb logcat -G 16M; adb logcat -c
adb shell am instrument -w -r -e class $PKG.LivePlayerTest#thePageBehindThePlayer_goesOn $PKG.test/androidx.test.runner.AndroidJUnitRunner | tee live-test.log
adb logcat -d >live-logcat.log
adb logcat -b all -d | grep -iE 'sandboxed|lowmemory|lmkd|render process|chromium|crashpad|am_kill|am_proc_died|am_crash|SIGTRAP|SIGABRT|SIGSEGV|Janala.*(error|gone)|Capacitor/Console.*(rror)' | grep -v 'I LiveTest' | tail -70 | cut -c1-260

grep -h 'RESULT' live-logcat.log | sed 's/.*RESULT /::notice::/' || true
if ! grep -q '^OK (' live-test.log; then
  awk -F'test=' '/STATUS: test=/{t=$2} /STATUS: stack=/{sub(/.*stack=/,"");print "::error::" t ": " $0}' live-test.log
  grep -h 'LiveTest' live-logcat.log | tail -40
  grep -hE 'FATAL|ANR in|AndroidRuntime' live-logcat.log | head -20
  exit 1
fi
