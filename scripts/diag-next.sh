#!/usr/bin/env bash
# a real incoming call on the emulator while Janala Next plays a video file
set -uo pipefail
SDK="$ANDROID_HOME"; IMG='system-images;android-34;default;x86_64'; PKG=net.janala.janala_next
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"
sudo chmod 666 /dev/kvm; (yes || true) | sdkmanager --install emulator platform-tools "$IMG" >/dev/null 2>&1
sudo apt-get install -y -q ffmpeg >/dev/null 2>&1
ffmpeg -v error -f lavfi -i testsrc=s=640x360:r=25 -f lavfi -i sine=440 -t 400 -c:v libx264 -preset ultrafast -c:a aac film.mp4
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd --force -n live -k "$IMG" >/dev/null
printf 'hw.ramSize=3072\nhw.cpu.ncore=2\nhw.lcd.width=1280\nhw.lcd.height=720\nhw.lcd.density=160\n' >> "$ANDROID_AVD_HOME/live.avd/config.ini"
emulator -avd live -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.log 2>&1 &
timeout 300 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done' || exit 1
adb shell locksettings set-disabled true; adb shell input keyevent KEYCODE_WAKEUP; adb shell wm dismiss-keyguard
adb install -r -t apps/flutter/build/app/outputs/flutter-apk/app-debug.apk
PKG=$(adb shell pm list packages | grep -i janala | sed 's/package://' | tr -d '\r'); echo "DIAG $PKG"
adb push film.mp4 /sdcard/Movies/film.mp4 >/dev/null
adb shell content call --uri content://media --method scan_volume --arg external_primary >/dev/null; sleep 4
ID=$(adb shell content query --uri content://media/external/video/media --projection _id | grep -oE '_id=[0-9]+' | tail -1 | cut -d= -f2)
adb shell am start -W -a android.intent.action.VIEW -d content://media/external/video/media/$ID -t video/mp4 --grant-read-uri-permission $PKG
st() { echo "DIAG $1: focus=[$(adb shell dumpsys audio | grep -A4 'Audio Focus stack' | grep -c "pack: $PKG")] players: $(adb shell dumpsys audio | grep -E 'AudioPlaybackConfiguration' | grep "$(adb shell dumpsys package $PKG | grep -m1 -oE 'userId=[0-9]+' | sed 's/userId=/u\/pid:/')" | grep -oE 'state:[a-z]+' | sort | uniq -c | tr '\n' ' ')"; adb shell dumpsys audio | grep -A6 'Audio Focus stack' | head -8; }
# does the picture move? two screenshots 2 s apart, without the status bar, compared pixel by pixel
sudo apt-get install -y -q imagemagick >/dev/null 2>&1
pos() { echo "DIAG $1: $(adb logcat -d | grep -oE "POS .*" | tail -4 | tr "\n" "|")"; }
moves() { pos "$1"; adb exec-out screencap -p >a.png; sleep 2; adb exec-out screencap -p >b.png; cp b.png "shot-$n.png"; n=$((n+1)); echo "DIAG $1: $(compare -metric AE -fuzz 5% -extract 1280x400+0+250 a.png b.png null: 2>&1) pixels changed"; }
n=1; sleep 45
moves "before the call"; moves "before the call"
adb emu gsm call 5551234; sleep 5; adb shell cmd statusbar collapse; sleep 1; moves "it rings"; moves "it rings"
adb emu gsm cancel 5551234; sleep 5; moves "after the ring"; moves "after the ring"
adb shell dumpsys activity activities | grep -m1 topResumedActivity
adb logcat -d | grep -E "FATAL|AndroidRuntime: |E flutter" | head -20
adb emu gsm call 5551234; sleep 4; adb emu gsm accept 5551234; sleep 6; pos "in the call"; adb emu gsm cancel 5551234; sleep 6; pos "after the call"
convert shot-1.png -resize 480 -quality 40 s.jpg; echo "PIC $(base64 -w0 s.jpg)"
convert shot-3.png -resize 480 -quality 40 s.jpg; echo "PIC $(base64 -w0 s.jpg)"
