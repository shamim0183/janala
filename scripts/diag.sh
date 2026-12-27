#!/usr/bin/env bash
set -uo pipefail
SDK="$ANDROID_HOME"; IMG='system-images;android-34;default;x86_64'; PKG=net.janala.app
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"
sudo chmod 666 /dev/kvm
(yes || true) | sdkmanager --install emulator platform-tools "$IMG" >/dev/null 2>&1
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd --force -n live -k "$IMG" >/dev/null
printf 'hw.ramSize=3072\nhw.cpu.ncore=2\nhw.lcd.width=1280\nhw.lcd.height=720\nhw.lcd.density=160\n' >> "$ANDROID_AVD_HOME/live.avd/config.ini"
emulator -avd live -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.log 2>&1 &
timeout 300 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done' || exit 1
adb shell settings put global window_animation_scale 0; adb shell locksettings set-disabled true
adb install -r -t app-debug.apk; adb install -r -t app-debug-androidTest.apk
adb shell dumpsys package com.google.android.webview com.android.webview | grep -m2 versionName
adb logcat -G 16M
run() { # what
  adb logcat -c; adb logcat -b crash -c
  timeout 700 adb shell am instrument -w -r -e class "$1" $PKG.test/androidx.test.runner.AndroidJUnitRunner >t.log
  if grep -q '^OK (' t.log; then echo "DIAG ok $1"; return 0; fi
  echo "DIAG CRASH $1"; grep -E 'test=|stack=|shortMsg' t.log | tail -4
  echo "--- crash buffer"; adb logcat -b crash -d | tail -150
  echo "--- exit info"; adb shell dumpsys activity exit-info $PKG | head -60
  echo "--- last lines"; adb logcat -d >l.log; n=$(grep -nE 'CrashpadMain|AwBrowserTerminator|Killing [0-9]+:'$PKG'|'$PKG'.*has died' l.log | tail -1 | cut -d: -f1); n=${n:-$(wc -l <l.log)}
  sed -n "$((n>250?n-250:1)),$((n+60))p" l.log | cut -c1-300
  return 1
}
if [ "$MODE" = gone ]; then run $PKG.LivePlayerTest#zKill; run $PKG.LivePlayerTest#zCrash; exit 0; fi
T=$(sed -nE 's/.*@Test public void ([a-zA-Z_]+)\(.*/\1/p' apps/web/android/app/src/androidTest/java/net/janala/app/LivePlayerTest.java | grep -vE '^z(Kill|Crash)$' | sed "s/^/$PKG.LivePlayerTest#/" | paste -sd,)
bad=0; for i in 1 2 3 4 5; do run "$T" || { bad=$((bad+1)); [ $bad -ge 2 ] && break; }; done
echo "DIAG rounds $i bad $bad"
