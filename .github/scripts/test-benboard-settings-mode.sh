#!/usr/bin/env bash
set -u

SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK_ROOT" ]; then
  echo "ANDROID_HOME/ANDROID_SDK_ROOT is not set" >&2
  exit 1
fi

ADB="$SDK_ROOT/platform-tools/adb"
export ADB
EMULATOR="$SDK_ROOT/emulator/emulator"
AVDMANAGER="$SDK_ROOT/cmdline-tools/latest/bin/avdmanager"

PACKAGE="io.github.benstream.benboard"
IME_ID="$PACKAGE/org.futo.inputmethod.latin.LatinIME"
SETTINGS="$PACKAGE/org.futo.inputmethod.latin.uix.settings.SettingsActivity"

APK="${BENBOARD_APK:-dist/benboard-x86_64.apk}"
OUT="${BENBOARD_OUT:-screenshots-space-below/settings-mode}"
UI=".github/scripts/ui_helper.py"
AVD_NAME="benboard-settings-mode"

mkdir -p "$OUT"

export ANDROID_USER_HOME="$HOME/.android"
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"

EMULATOR_PID=""
save_logs() {
  "$ADB" logcat -d -v threadtime > "$OUT/logcat.txt" 2>&1 || true
  "$ADB" shell dumpsys window windows > "$OUT/window-windows.txt" 2>&1 || true
}
cleanup() {
  save_logs
  "$ADB" emu kill >/dev/null 2>&1 || true
  if [ -n "$EMULATOR_PID" ]; then
    kill "$EMULATOR_PID" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

fail() {
  echo "$1" >&2
  save_logs
  exit 1
}

screenshot() {
  "$ADB" exec-out screencap -p > "$OUT/$1.png"
}

if [ -e /dev/kvm ]; then
  sudo chmod 666 /dev/kvm || true
fi

for i in $(seq 1 60); do
  if [ "$("$ADB" devices | tail -n +2 | grep -c .)" = "0" ]; then
    break
  fi
  sleep 1
done

if ! printf 'no\n' | "$AVDMANAGER" create avd -n "$AVD_NAME" -k "system-images;android-33;google_apis;x86_64" --force > "$OUT/avd-create.log" 2>&1; then
  echo "avdmanager failed to create the Android 13 AVD" >&2
  cat "$OUT/avd-create.log" >&2
  exit 1
fi
CONFIG="$ANDROID_AVD_HOME/$AVD_NAME.avd/config.ini"
if [ -f "$CONFIG" ]; then
  sed -i -E 's/^hw\.lcd\.width=.*/hw.lcd.width=1440/; s/^hw\.lcd\.height=.*/hw.lcd.height=3120/; s/^hw\.lcd\.density=.*/hw.lcd.density=560/; s/^skin\.name=.*/skin.name=1440x3120/; s/^skin\.path=.*/skin.path=_no_skin/; s/^hw\.mainKeys=.*/hw.mainKeys=no/' "$CONFIG"
  grep -q '^hw\.lcd\.width=' "$CONFIG" || echo 'hw.lcd.width=1440' >> "$CONFIG"
  grep -q '^hw\.lcd\.height=' "$CONFIG" || echo 'hw.lcd.height=3120' >> "$CONFIG"
  grep -q '^hw\.lcd\.density=' "$CONFIG" || echo 'hw.lcd.density=560' >> "$CONFIG"
  grep -q '^skin\.name=' "$CONFIG" || echo 'skin.name=1440x3120' >> "$CONFIG"
  grep -q '^skin\.path=' "$CONFIG" || echo 'skin.path=_no_skin' >> "$CONFIG"
  grep -q '^hw\.mainKeys=' "$CONFIG" || echo 'hw.mainKeys=no' >> "$CONFIG"
fi

"$EMULATOR" -avd "$AVD_NAME" -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot -wipe-data -accel on -memory 4096 -partition-size 4096 > "$OUT/emulator.log" 2>&1 &
EMULATOR_PID=$!

DEVICE_READY=0
for i in $(seq 1 180); do
  if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
    echo "emulator exited before adb device appeared" >&2
    exit 1
  fi
  if [ "$("$ADB" get-state 2>/dev/null | tr -d '\r')" = "device" ]; then
    DEVICE_READY=1
    break
  fi
  sleep 1
done
[ "$DEVICE_READY" = "1" ] || fail "adb device did not appear"

BOOTED=0
for i in $(seq 1 180); do
  BOOT=$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  if [ "$BOOT" = "1" ]; then
    BOOTED=1
    break
  fi
  sleep 2
done
[ "$BOOTED" = "1" ] || fail "emulator did not finish booting"
sleep 5

"$ADB" shell wm size 1440x3120 > "$OUT/wm-size-set.log" 2>&1 || true
"$ADB" shell wm density 560 > "$OUT/wm-density-set.log" 2>&1 || true
"$ADB" shell settings put global window_animation_scale 0
"$ADB" shell settings put global transition_animation_scale 0
"$ADB" shell settings put global animator_duration_scale 0
"$ADB" shell settings put secure navigation_mode 2
"$ADB" shell settings put secure show_ime_with_hard_keyboard 1
"$ADB" shell svc power stayon true >/dev/null 2>&1 || true
"$ADB" shell input keyevent 82 >/dev/null 2>&1 || true
"$ADB" shell wm dismiss-keyguard >/dev/null 2>&1 || true

"$ADB" install -r "$APK" > "$OUT/install.log" 2>&1 || fail "APK install failed"

for i in $(seq 1 30); do
  if "$ADB" shell ime list -a -s 2>/dev/null | tr -d '\r' | grep -qx "$IME_ID"; then
    break
  fi
  sleep 1
done
"$ADB" shell ime enable "$IME_ID" >/dev/null 2>&1 || true
"$ADB" shell ime set "$IME_ID" >/dev/null 2>&1 || true
"$ADB" shell settings put secure enabled_input_methods "$IME_ID" >/dev/null 2>&1 || true
"$ADB" shell settings put secure default_input_method "$IME_ID" >/dev/null 2>&1 || true
"$ADB" shell settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1 || true

scroll_top() {
  for i in 1 2 3 4; do
    "$ADB" shell input swipe 720 1000 720 2600 200
    sleep 0.3
  done
}

scroll_tap() {
  local text="$1" coords
  for i in $(seq 1 24); do
    if coords=$(python3 "$UI" wait_text "$text" 2); then
      "$ADB" shell input tap $coords
      sleep 1
      return 0
    fi
    "$ADB" shell input swipe 720 2400 720 900 300
    sleep 1
  done
  echo "UI text not found after scrolling: $text" >&2
  return 1
}

"$ADB" shell cmd uimode night no > "$OUT/uimode-light.log" 2>&1 || true
sleep 1
"$ADB" shell am start -S -W -n "$SETTINGS" > "$OUT/start-settings.log" 2>&1 || true
sleep 3
scroll_top
scroll_tap "Theme" || fail "Theme screen not found"
sleep 1
screenshot "theme-picker"
scroll_tap "Dynamic Auto" || fail "Dynamic Auto theme not found"
sleep 1
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
scroll_top
sleep 1
screenshot "dynamic-settings-light"
"$ADB" shell cmd uimode night yes > "$OUT/uimode-dark.log" 2>&1 || true
sleep 3
screenshot "dynamic-settings-dark"
"$ADB" shell cmd uimode night no > "$OUT/uimode-light-again.log" 2>&1 || true
sleep 3
screenshot "dynamic-settings-light-again"

for shot in dynamic-settings-light.png dynamic-settings-dark.png dynamic-settings-light-again.png; do
  [ -s "$OUT/$shot" ] || fail "missing screenshot $shot"
done
cmp -s "$OUT/dynamic-settings-light.png" "$OUT/dynamic-settings-dark.png" && fail "settings did not change between light and dark mode"
cmp -s "$OUT/dynamic-settings-dark.png" "$OUT/dynamic-settings-light-again.png" && fail "settings did not change back to light mode"

echo "settings mode test passed"
