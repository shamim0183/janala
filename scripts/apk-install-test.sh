#!/usr/bin/env bash
# Installs released APKs and then this one over each other on an Android 14 emulator (CI), and opens it.
# usage: apk-install-test.sh NEW.apk RELEASE_TAG...   (oldest first)
set -euo pipefail
NEW=$1; shift
SDK="${ANDROID_HOME:?}"
IMG='system-images;android-34;google_apis;x86_64' # this image also runs ARM apps, as the released APK is
PKG=net.janala.app
export PATH="$SDK/cmdline-tools/latest/bin:$SDK/platform-tools:$SDK/emulator:$PATH"

if [ -e /dev/kvm ]; then sudo chmod 666 /dev/kvm; fi
(yes || true) | sdkmanager --install emulator platform-tools "$IMG" >/dev/null 2>&1
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"
echo no | avdmanager create avd --force -n apk -k "$IMG" >/dev/null
printf 'hw.ramSize=3072\nhw.cpu.ncore=2\ndisk.dataPartition.size=4G\n' >> "$ANDROID_AVD_HOME/apk.avd/config.ini"
emulator -avd apk -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect >emulator.log 2>&1 &
timeout 420 adb wait-for-device shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done' || { cat emulator.log; exit 1; }

version() { adb shell dumpsys package $PKG | grep -m1 versionName= | tr -d ' \r'; }
put() {
  if ! adb install -r "$1" >out.txt 2>&1; then echo "::error::$2 does not install: $(tr '\n' ' ' <out.txt)"; exit 1; fi
  echo "::notice::installed $2: $(version)"
}
for tag in "$@"; do
  curl -sfL -o "$tag.apk" "https://github.com/shamim0183/janala/releases/download/$tag/Janala-Android.apk"
  put "$tag.apk" "$tag"
done
put "$NEW" 'this build'
adb logcat -c
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 20
if [ -z "$(adb shell pidof $PKG)" ]; then echo '::error::the app does not stay open'; adb logcat -d | grep -E 'FATAL|AndroidRuntime' | head -20; exit 1; fi
