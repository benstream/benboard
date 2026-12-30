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
STOCK_IME="com.google.android.inputmethod.latin/com.android.inputmethod.latin.LatinIME"
ACTIVITY="$PACKAGE/org.futo.inputmethod.latin.uix.TextEditPopupActivity"

OUT="${BENBOARD_OUT:-screenshots-space-below}"
mkdir -p "$OUT"
UI=".github/scripts/ui_helper.py"

export ANDROID_USER_HOME="$HOME/.android"
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"

# Coordinates for 1440x3120 at density 560 on the Android 13 emulator.
# The gesture navigation bar is 48dp (168px) and the IME draws its buttons inside its window.
SCREEN_W=1440
SCREEN_H=3120
NAV_BAR_HEIGHT=168
KEYBOARD_BOTTOM=$((SCREEN_H - NAV_BAR_HEIGHT))
BOTTOM_ROW_Y=$((KEYBOARD_BOTTOM - 92))
GAP_Y=$((KEYBOARD_BOTTOM - 9))
STRIP_Y=$((KEYBOARD_BOTTOM + NAV_BAR_HEIGHT / 2))
LEFT_KEY_X=72
EMOJI_X=216
COMMA_X=360
SPACE_X=756
PERIOD_X=1152
ENTER_X=1332
NAV_LEFT_X=150
NAV_RIGHT_X=1290
LETTER_X=360
LETTER_Y=$((BOTTOM_ROW_Y - 507))

EMULATOR_PID=""
mark_step() {
  "$ADB" shell log -t BENBOARD_STEP "$1" >/dev/null 2>&1 || true
}
save_logs() {
  "$ADB" logcat -d -v threadtime > "$OUT/logcat.txt" 2>&1 || true
  "$ADB" shell dumpsys input_method > "$OUT/input_method.txt" 2>&1 || true
  "$ADB" shell dumpsys window windows > "$OUT/window-windows.txt" 2>&1 || true
  "$ADB" shell dumpsys activity activities > "$OUT/activities.txt" 2>&1 || true
  "$ADB" shell wm size > "$OUT/wm-size.txt" 2>&1 || true
  "$ADB" shell wm density > "$OUT/wm-density.txt" 2>&1 || true
}
cleanup() {
  save_logs
  "$ADB" emu kill >/dev/null 2>&1 || true
  if [ -n "$EMULATOR_PID" ]; then
    kill "$EMULATOR_PID" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

if [ -e /dev/kvm ]; then
  sudo chmod 666 /dev/kvm || true
  ls -l /dev/kvm > "$OUT/kvm.txt" 2>&1 || true
else
  echo "/dev/kvm not present" > "$OUT/kvm.txt"
fi

if ! printf 'no\n' | "$AVDMANAGER" create avd -n benboard-space -k "system-images;android-33;google_apis;x86_64" --force > "$OUT/avd-create.log" 2>&1; then
  echo "avdmanager failed to create the Android 13 AVD" >&2
  cat "$OUT/avd-create.log" >&2
  exit 1
fi
"$AVDMANAGER" list avd > "$OUT/avd-list.txt" 2>&1 || true
CONFIG="$ANDROID_AVD_HOME/benboard-space.avd/config.ini"
if [ -f "$CONFIG" ]; then
  sed -i -E 's/^hw\.lcd\.width=.*/hw.lcd.width=1440/; s/^hw\.lcd\.height=.*/hw.lcd.height=3120/; s/^hw\.lcd\.density=.*/hw.lcd.density=560/; s/^skin\.name=.*/skin.name=1440x3120/; s/^skin\.path=.*/skin.path=_no_skin/; s/^hw\.mainKeys=.*/hw.mainKeys=no/' "$CONFIG"
  grep -q '^hw\.lcd\.width=' "$CONFIG" || echo 'hw.lcd.width=1440' >> "$CONFIG"
  grep -q '^hw\.lcd\.height=' "$CONFIG" || echo 'hw.lcd.height=3120' >> "$CONFIG"
  grep -q '^hw\.lcd\.density=' "$CONFIG" || echo 'hw.lcd.density=560' >> "$CONFIG"
  grep -q '^skin\.name=' "$CONFIG" || echo 'skin.name=1440x3120' >> "$CONFIG"
  grep -q '^skin\.path=' "$CONFIG" || echo 'skin.path=_no_skin' >> "$CONFIG"
  grep -q '^hw\.mainKeys=' "$CONFIG" || echo 'hw.mainKeys=no' >> "$CONFIG"
fi
if [ ! -f "$ANDROID_AVD_HOME/benboard-space.ini" ]; then
  echo "AVD ini was not created in $ANDROID_AVD_HOME" >&2
  cat "$OUT/avd-create.log" >&2
  cat "$OUT/avd-list.txt" >&2
  exit 1
fi

"$EMULATOR" -avd benboard-space -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot -wipe-data -accel on -memory 4096 -partition-size 4096 > "$OUT/emulator.log" 2>&1 &
EMULATOR_PID=$!

DEVICE_READY=0
for i in $(seq 1 180); do
  if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
    echo "emulator exited before adb device appeared" >&2
    cat "$OUT/emulator.log" >&2
    exit 1
  fi
  if [ "$("$ADB" get-state 2>/dev/null | tr -d '\r')" = "device" ]; then
    DEVICE_READY=1
    break
  fi
  sleep 1
done
if [ "$DEVICE_READY" != "1" ]; then
  echo "adb device did not appear" >&2
  cat "$OUT/emulator.log" >&2
  exit 1
fi

BOOTED=0
for i in $(seq 1 180); do
  BOOT=$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  if [ "$BOOT" = "1" ]; then
    BOOTED=1
    break
  fi
  if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
    echo "emulator exited before boot" >&2
    exit 1
  fi
  sleep 2
done
if [ "$BOOTED" != "1" ]; then
  echo "emulator did not finish booting" >&2
  exit 1
fi
sleep 5
"$ADB" logcat -G 16M >/dev/null 2>&1 || true

"$ADB" shell wm size 1440x3120 > "$OUT/wm-size-set.log" 2>&1 || true
"$ADB" shell wm density 560 > "$OUT/wm-density-set.log" 2>&1 || true
WM_SIZE_OUTPUT=$("$ADB" shell wm size | tr -d '\r')
if ! echo "$WM_SIZE_OUTPUT" | grep -q '1440x3120'; then
  echo "wm size did not report 1440x3120: $WM_SIZE_OUTPUT" >&2
  exit 1
fi
WM_DENSITY_OUTPUT=$("$ADB" shell wm density | tr -d '\r')
if ! echo "$WM_DENSITY_OUTPUT" | grep -q '560'; then
  echo "wm density did not report 560: $WM_DENSITY_OUTPUT" >&2
  exit 1
fi
"$ADB" shell settings put global window_animation_scale 0
"$ADB" shell settings put global transition_animation_scale 0
"$ADB" shell settings put global animator_duration_scale 0
"$ADB" shell settings put secure navigation_mode 2
"$ADB" shell settings put secure show_ime_with_hard_keyboard 1
"$ADB" shell cmd overlay enable com.android.internal.systemui.navbar.gestural >/dev/null 2>&1 || true
"$ADB" shell cmd overlay disable com.android.internal.systemui.navbar.threebutton >/dev/null 2>&1 || true
"$ADB" shell cmd overlay disable com.android.internal.systemui.navbar.twobutton >/dev/null 2>&1 || true
"$ADB" shell svc power stayon true >/dev/null 2>&1 || true
"$ADB" shell input keyevent 82 >/dev/null 2>&1 || true
"$ADB" shell wm dismiss-keyguard >/dev/null 2>&1 || true
sleep 3

{
  echo "wm size: $("$ADB" shell wm size | tr -d '\r')"
  echo "wm density: $("$ADB" shell wm density | tr -d '\r')"
  echo "navigation_mode: $("$ADB" shell settings get secure navigation_mode | tr -d '\r')"
  echo "default_input_method: $("$ADB" shell settings get secure default_input_method | tr -d '\r')"
  echo "enabled_input_methods: $("$ADB" shell settings get secure enabled_input_methods | tr -d '\r')"
} > "$OUT/device-info.txt"

enable_ime() {
  for i in $(seq 1 30); do
    if "$ADB" shell ime list -a -s 2>/dev/null | tr -d '\r' | grep -qx "$IME_ID"; then
      break
    fi
    sleep 1
  done
  for i in $(seq 1 10); do
    "$ADB" shell ime enable "$IME_ID" >/dev/null 2>&1 || true
    "$ADB" shell ime enable "$STOCK_IME" >/dev/null 2>&1 || true
    "$ADB" shell ime set "$IME_ID" >/dev/null 2>&1 || true
    if "$ADB" shell settings get secure default_input_method 2>/dev/null | tr -d '\r' | grep -qx "$IME_ID"; then
      break
    fi
    sleep 1
  done
  "$ADB" shell settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1 || true
}

wait_keyboard_visible() {
  local label="$1"
  for i in $(seq 1 30); do
    IME_DUMP=$("$ADB" shell dumpsys input_method 2>/dev/null || true)
    if echo "$IME_DUMP" | grep -Eq 'mInputShown=true'; then
      if echo "$IME_DUMP" | grep -q "$PACKAGE"; then
        echo "Keyboard visible for $label"
        return 0
      fi
    fi
    sleep 1
  done
  return 1
}

dismiss_launcher_anr() {
  local xml title coords
  "$ADB" shell uiautomator dump /sdcard/benboard-anr.xml >/dev/null 2>&1 || true
  xml=$("$ADB" shell cat /sdcard/benboard-anr.xml 2>/dev/null | tr -d '\r')
  if ! printf '%s' "$xml" | grep -Eq "isn.t responding"; then
    return 1
  fi
  title=$(printf '%s' "$xml" | grep -o 'text="[^"]*isn.t responding"' | head -n 1 | sed 's/^text="//; s/"$//')
  if printf '%s' "$title" | grep -qi 'benboard'; then
    echo "Android reported $title before the keyboard opened" >&2
    save_failure "initial-benboard-anr"
    exit 1
  fi
  coords=$(ADB="$ADB" python3 "$UI" wait_exact "Wait" 2 2>/dev/null) || true
  if [ -z "$coords" ]; then
    echo "Android reported $title but the Wait button was not found" >&2
    save_failure "initial-anr"
    exit 1
  fi
  "$ADB" shell input tap $coords
  echo "Closed Android's '$title' dialog before the first keyboard opening"
  sleep 1
  return 0
}

wait_initial_keyboard_visible() {
  local label="$1" i
  for i in $(seq 1 40); do
    IME_DUMP=$("$ADB" shell dumpsys input_method 2>/dev/null || true)
    if echo "$IME_DUMP" | grep -Eq 'mInputShown=true' && echo "$IME_DUMP" | grep -q "$PACKAGE"; then
      echo "Keyboard visible for $label"
      return 0
    fi
    if dismiss_launcher_anr; then
      continue
    fi
    sleep 1
  done
  return 1
}

wait_keyboard_hidden() {
  local label="$1"
  for i in $(seq 1 20); do
    IME_DUMP=$("$ADB" shell dumpsys input_method 2>/dev/null || true)
    if echo "$IME_DUMP" | grep -q 'mInputShown=false'; then
      echo "Keyboard hidden for $label"
      return 0
    fi
    sleep 0.5
  done
  return 1
}

read_text_box() {
  local xml=""
  for i in 1 2 3; do
    "$ADB" shell uiautomator dump /sdcard/benboard-window.xml >/dev/null 2>&1 || true
    xml=$("$ADB" shell cat /sdcard/benboard-window.xml 2>/dev/null | tr -d '\r')
    if [ -n "$xml" ]; then
      break
    fi
    sleep 0.5
  done
  printf '%s' "$xml" | python3 -c '
import sys, xml.etree.ElementTree as ET
try:
    root = ET.fromstring(sys.stdin.read())
except Exception:
    print("")
    sys.exit(0)
for node in root.iter("node"):
    if node.attrib.get("class") == "android.widget.EditText":
        print(node.attrib.get("text", ""))
        sys.exit(0)
print("")
'
}

clear_text_box() {
  "$ADB" shell input keyevent KEYCODE_MOVE_END $(printf 'KEYCODE_DEL %.0s' $(seq 1 50))
  sleep 0.5
}

tap_text_box() {
  local coords
  coords=$(python3 "$UI" class "android.widget.EditText" 10) || return 1
  "$ADB" shell input tap $coords
  sleep 1
}

save_failure() {
  local label="$1"
  "$ADB" logcat -d -v threadtime > "$OUT/failure-$label-logcat.txt" 2>&1 || true
  "$ADB" exec-out screencap -p > "$OUT/failure-$label.png" 2>/dev/null || true
  "$ADB" shell dumpsys input_method > "$OUT/failure-$label-input_method.txt" 2>&1 || true
  "$ADB" shell dumpsys activity activities > "$OUT/failure-$label-activities.txt" 2>&1 || true
  "$ADB" shell dumpsys window > "$OUT/failure-$label-window.txt" 2>&1 || true
  "$ADB" shell uiautomator dump /sdcard/failure-window.xml >/dev/null 2>&1 || true
  "$ADB" shell cat /sdcard/failure-window.xml > "$OUT/failure-$label-window.xml" 2>&1 || true
}

new_log_marker() {
  local marker="BENBOARD_MARK_$$_${RANDOM}"
  "$ADB" shell log -t BENBOARD_LOG "$marker" >/dev/null 2>&1 || true
  printf '%s' "$marker"
}
log_since() {
  local marker="$1" out
  if ! out=$("$ADB" logcat -d -v threadtime 2>/dev/null | awk -v marker="$marker" '
      index($0, marker) > 0 { found = 1; buf = ""; next }
      found { buf = buf $0 "\n" }
      END { if (!found) exit 2; printf "%s", buf }'); then
    echo "The log was incomplete: marker $marker missing" >&2
    save_failure "log-incomplete"
    exit 1
  fi
  printf '%s' "$out"
}

APK="${BENBOARD_APK:-dist/benboard.apk}"
"$ADB" uninstall "$PACKAGE" >/dev/null 2>&1 || true
if ! "$ADB" install -r "$APK" > "$OUT/install.log" 2>&1; then
  echo "Install failed" >&2
  cat "$OUT/install.log" >&2
  exit 1
fi
enable_ime
"$ADB" logcat -c >/dev/null 2>&1 || true
"$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/start.log" 2>&1 || true
if ! wait_initial_keyboard_visible "initial"; then
  echo "Keyboard did not become visible" >&2
  save_failure "initial"
  exit 1
fi
sleep 2

"$ADB" exec-out screencap -p > "$OUT/01-keyboard-with-strip.png"
"$ADB" shell dumpsys input_method > "$OUT/01-input-method.txt" 2>&1 || true
"$ADB" shell dumpsys window windows > "$OUT/01-window-windows.txt" 2>&1 || true
"$ADB" shell uiautomator dump /sdcard/initial-window.xml >/dev/null 2>&1 || true
"$ADB" shell cat /sdcard/initial-window.xml > "$OUT/01-window.xml" 2>&1 || true

if ! grep -q 'mImeDrawsImeNavBar=true' "$OUT/01-input-method.txt"; then
  echo "The IME is not drawing the navigation bar on this emulator; the strip is system-owned" >&2
  save_failure "ime-draws-navbar"
  exit 1
fi
if ! grep -q 'mShouldShowImeSwitcherWhenImeIsShown=true' "$OUT/01-input-method.txt"; then
  echo "The IME switcher button is not enabled on this emulator" >&2
  save_failure "ime-switcher-flag"
  exit 1
fi

TOUCH_DEVICE=$("$ADB" shell 'for d in /dev/input/event*; do if getevent -pl "$d" 2>/dev/null | grep -q "ABS_MT_POSITION_X"; then echo "$d"; break; fi; done' | tr -d '\r')
echo "touch device: $TOUCH_DEVICE" > "$OUT/touch-device.txt"
"$ADB" shell getevent -pl > "$OUT/getevent.txt" 2>&1 || true

type_letter() {
  "$ADB" shell input tap "$LETTER_X" "$LETTER_Y"
  sleep 0.5
}

expect_space() {
  local label="$1" x="$2" y="$3"
  clear_text_box
  type_letter
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  "$ADB" shell input tap "$x" "$y"
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if ! grep -q 'KeyboardState: onPressKey' <<< "$tap_log"; then
    echo "Expected a key press after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if ! grep -q 'KeyboardState: onReleaseKey' <<< "$tap_log"; then
    echo "Expected a key release after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "$after" = "$before" ]; then
    echo "Text box did not change after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "${#after}" -ne "$(( ${#before} + 1 ))" ]; then
    echo "Text box did not grow by one character after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "${after: -1}" != " " ]; then
    echo "Text box did not end with a space after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  echo "$label: space typed (before=[$before] after=[$after])"
}

expect_char() {
  local label="$1" x="$2" y="$3" expected="$4"
  clear_text_box
  type_letter
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  "$ADB" shell input tap "$x" "$y"
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "$after" != "${before}${expected}" ]; then
    echo "Expected [$expected] after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  echo "$label: typed [$expected] (before=[$before] after=[$after])"
}

expect_no_space() {
  local label="$1" x="$2" y="$3"
  clear_text_box
  type_letter
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  "$ADB" shell input tap "$x" "$y"
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if grep -q 'KeyboardState: onPressKey' <<< "$tap_log"; then
    echo "Unexpected key press after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "$after" != "$before" ]; then
    echo "Text box changed after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  echo "$label: no space typed (text=[$after])"
}

expect_123_key() {
  local label="$1" x="$2" y="$3"
  clear_text_box
  type_letter
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  "$ADB" shell input tap "$x" "$y"
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  if ! grep -q 'kind=Symbols' <<< "$tap_log"; then
    echo "Expected the 123 key to switch to Symbols after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "$after" != "$before" ]; then
    echo "Text box changed after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  "$ADB" shell input tap 72 2860
  sleep 1
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after returning from Symbols for $label" >&2
    save_failure "$label"
    exit 1
  fi
  echo "$label: 123 key pressed, no space typed (text=[$after])"
}

expect_not_space() {
  local label="$1" x="$2" y="$3"
  clear_text_box
  type_letter
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  "$ADB" shell input tap "$x" "$y"
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "${after: -1}" = " " ]; then
    echo "Text box ended with a space after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  echo "$label: no space typed (text=[$after])"
}

# The strip below the bottom row, between the comma and period edges.
expect_space "02-strip-middle" "$SPACE_X" "$STRIP_Y"
expect_space "03-strip-below-comma" "$COMMA_X" "$STRIP_Y"
expect_space "04-strip-below-period" "$PERIOD_X" "$STRIP_Y"
expect_no_space "05-strip-left-of-comma" 285 "$STRIP_Y"

# The gap inside the keyboard view, just above the strip, keeps the key above it.
expect_char "07-gap-below-comma" "$COMMA_X" "$GAP_Y" ", "
expect_char "08-gap-below-period" "$PERIOD_X" "$GAP_Y" ". "
expect_space "09-gap-below-space" "$SPACE_X" "$GAP_Y"
expect_123_key "10-gap-below-123" "$LEFT_KEY_X" "$GAP_Y"
expect_not_space "11-gap-below-enter" "$ENTER_X" "$GAP_Y"

# A panel that covers the keys (the emoji panel) must not let the strip type a space.
clear_text_box
type_letter
BEFORE_EMOJI=$(read_text_box)
START_EMOJI_OPEN=$(new_log_marker)
mark_step "12-emoji-panel-open"
"$ADB" shell input tap "$EMOJI_X" "$BOTTOM_ROW_Y"
sleep 1
EMOJI_OPEN_LOG=$(log_since "$START_EMOJI_OPEN") || exit 1
echo "$EMOJI_OPEN_LOG" > "$OUT/12-emoji-panel-open-logcat.txt"
if ! grep -q 'KeyboardState: onPressKey' <<< "$EMOJI_OPEN_LOG"; then
  echo "Emoji key was not pressed" >&2
  save_failure "emoji-panel-open"
  exit 1
fi
"$ADB" exec-out screencap -p > "$OUT/12-emoji-panel-open.png"
START_EMOJI_STRIP=$(new_log_marker)
mark_step "12-emoji-panel-strip"
"$ADB" shell input tap "$SPACE_X" "$STRIP_Y"
sleep 1
AFTER_EMOJI=$(read_text_box)
EMOJI_STRIP_LOG=$(log_since "$START_EMOJI_STRIP") || exit 1
echo "$EMOJI_STRIP_LOG" > "$OUT/12-emoji-panel-strip-logcat.txt"
"$ADB" exec-out screencap -p > "$OUT/12-emoji-panel-strip.png"
if grep -q 'KeyboardState: onPressKey' <<< "$EMOJI_STRIP_LOG"; then
  echo "Strip tap under the emoji panel pressed a key" >&2
  save_failure "emoji-panel-strip"
  exit 1
fi
if [ "$AFTER_EMOJI" != "$BEFORE_EMOJI" ]; then
  echo "Text box changed after the strip tap under the emoji panel: before=[$BEFORE_EMOJI] after=[$AFTER_EMOJI]" >&2
  save_failure "emoji-panel-strip"
  exit 1
fi
# Close the emoji panel with the back button at the left of its header bar.
mark_step "12-emoji-panel-close"
"$ADB" shell input tap 84 2073
sleep 1
"$ADB" shell input tap "$LETTER_X" "$LETTER_Y"
sleep 0.5
AFTER_EMOJI_CLOSE=$(read_text_box)
if [ "${#AFTER_EMOJI_CLOSE}" -ne "$(( ${#AFTER_EMOJI} + 1 ))" ] || [ "${AFTER_EMOJI_CLOSE: -1}" != "e" ]; then
  echo "Keyboard did not come back after closing the emoji panel: before=[$AFTER_EMOJI] after=[$AFTER_EMOJI_CLOSE]" >&2
  save_failure "emoji-panel-close"
  exit 1
fi
"$ADB" exec-out screencap -p > "$OUT/12-emoji-panel-closed.png"
echo "12-emoji-panel-strip: no space typed under the emoji panel (text=[$AFTER_EMOJI])"

expect_held_letter_then_space() {
  local label="$1"
  clear_text_box
  type_letter
  clear_text_box
  local before after start_lines tap_log
  before=$(read_text_box)
  start_lines=$(new_log_marker)
  mark_step "$label"
  local x1=$((LETTER_X * 32767 / SCREEN_W))
  local y1=$((LETTER_Y * 32767 / SCREEN_H))
  local x2=$((SPACE_X * 32767 / SCREEN_W))
  local y2=$((STRIP_Y * 32767 / SCREEN_H))
  # Finger 1 holds the 'e' key (slot 0); finger 2 taps the middle of the strip (slot 1) and
  # lifts before finger 1 lifts. Pressure and touch size match the emulator's own finger
  # events; all events go in one console command so the hold stays under the long-press
  # timeout.
  local out
  out=$("$ADB" emu event send \
    "3:47:0" "3:57:0" "3:58:1024" "3:53:$x1" "3:54:$y1" "3:48:1280" "3:49:1280" "3:55:0" "0:0:0" \
    "3:47:1" "3:57:1" "3:58:1024" "3:53:$x2" "3:54:$y2" "3:48:1280" "3:49:1280" "3:55:0" "0:0:0" \
    "3:47:1" "3:58:0" "3:57:-1" "0:0:0" \
    "3:47:0" "3:58:0" "3:57:-1" "0:0:0" 2>&1 | tr -d '\r')
  echo "$out" > "$OUT/$label-event-send.log"
  if ! grep -q 'OK' <<< "$out"; then
    echo "Emulator event send failed for $label: $out" >&2
    save_failure "$label"
    exit 1
  fi
  sleep 1
  after=$(read_text_box)
  tap_log=$(log_since "$start_lines") || exit 1
  echo "$tap_log" > "$OUT/$label-logcat.txt"
  "$ADB" exec-out screencap -p > "$OUT/$label.png"
  if ! "$ADB" shell dumpsys input_method 2>/dev/null | grep -Eq 'mInputShown=true'; then
    echo "Keyboard hidden after $label" >&2
    save_failure "$label"
    exit 1
  fi
  if [ "$after" != "e " ] && [ "$after" != "E " ]; then
    echo "Expected the held letter before the space after $label: before=[$before] after=[$after]" >&2
    save_failure "$label"
    exit 1
  fi
  echo "$label: held letter typed before the space (before=[$before] after=[$after])"
}

expect_held_letter_then_space "12-two-finger-held-letter"

# The system's own hide-keyboard button at the left of the strip still works.
mark_step "13-hide-keyboard-button"
"$ADB" shell input tap "$NAV_LEFT_X" "$STRIP_Y"
if ! wait_keyboard_hidden "hide-keyboard-button"; then
  echo "Hide-keyboard button did not hide the keyboard" >&2
  save_failure "hide-keyboard-button"
  exit 1
fi
"$ADB" exec-out screencap -p > "$OUT/13-hide-keyboard-button.png"
if ! tap_text_box; then
  echo "Could not tap the text box to reopen the keyboard" >&2
  save_failure "reopen-after-hide"
  exit 1
fi
if ! wait_keyboard_visible "reopen-after-hide"; then
  echo "Keyboard did not reopen after tapping the text box" >&2
  save_failure "reopen-after-hide"
  exit 1
fi

# The system's own IME switcher button at the right of the strip still works.
mark_step "14-ime-switcher-button"
"$ADB" shell input tap "$NAV_RIGHT_X" "$STRIP_Y"
sleep 1
"$ADB" exec-out screencap -p > "$OUT/14-ime-switcher-button.png"
"$ADB" shell uiautomator dump /sdcard/switcher-window.xml >/dev/null 2>&1 || true
"$ADB" shell cat /sdcard/switcher-window.xml > "$OUT/14-switcher-window.xml" 2>&1 || true
if ! python3 "$UI" has "Gboard" 5 && ! python3 "$UI" has "FUTO Keyboard" 5; then
  echo "IME switcher button did not open the keyboard picker" >&2
  save_failure "ime-switcher-button"
  exit 1
fi
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
if ! wait_keyboard_visible "after-ime-switcher"; then
  echo "Keyboard did not stay visible after closing the IME switcher" >&2
  save_failure "after-ime-switcher"
  exit 1
fi

# Swipes from the bottom edge go to the system and type nothing. A fast swipe goes
# home and resumes the launcher. A swipe up and hold opens the recents overview,
# which sits over the app while its activity stays resumed, so accept either.
wait_launcher_resumed() {
  local label="$1"
  for i in $(seq 1 20); do
    if "$ADB" shell dumpsys activity activities 2>/dev/null | grep -Eq '(mResumedActivity|topResumedActivity|ResumedActivity).*(nexuslauncher|launcher)'; then
      echo "Launcher resumed for $label"
      return 0
    fi
    sleep 0.5
  done
  return 1
}

wait_system_took_swipe() {
  local label="$1" activity_dump window_dump
  for i in $(seq 1 20); do
    activity_dump=$("$ADB" shell dumpsys activity activities 2>/dev/null)
    if grep -Eq '(mResumedActivity|topResumedActivity|ResumedActivity).*(nexuslauncher|launcher)' <<< "$activity_dump"; then
      echo "Launcher resumed for $label"
      return 0
    fi
    window_dump=$("$ADB" shell dumpsys window windows 2>/dev/null)
    if grep -q 'mRecentsAnimationController=' <<< "$window_dump"; then
      echo "Recents overview is showing for $label"
      return 0
    fi
    sleep 0.5
  done
  return 1
}

wait_activity_resumed() {
  local label="$1"
  for i in $(seq 1 20); do
    if "$ADB" shell dumpsys activity activities 2>/dev/null | grep -Eq "(mResumedActivity|topResumedActivity|ResumedActivity).*${ACTIVITY}"; then
      echo "Activity resumed for $label"
      return 0
    fi
    sleep 0.5
  done
  return 1
}

launcher_settled() {
  local activity_dump window_dump
  activity_dump=$("$ADB" shell dumpsys activity activities 2>/dev/null)
  if ! grep -Eq '(mResumedActivity|topResumedActivity|ResumedActivity).*(nexuslauncher|launcher)' <<< "$activity_dump"; then
    return 1
  fi
  window_dump=$("$ADB" shell dumpsys window windows 2>/dev/null)
  if grep -q 'mRecentsAnimationController=' <<< "$window_dump"; then
    return 1
  fi
  return 0
}

go_home_and_settle() {
  local label="$1" i
  if launcher_settled; then
    echo "Launcher settled for $label"
    return 0
  fi
  "$ADB" shell input keyevent KEYCODE_HOME
  for i in $(seq 1 20); do
    if launcher_settled; then
      echo "Launcher settled for $label"
      return 0
    fi
    sleep 0.5
  done
  return 1
}

reopen_text_box_after_swipe() {
  local label="$1" attempt detail
  for attempt in 1 2; do
    "$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/$label-reopen$attempt.log" 2>&1 || true
    if wait_activity_resumed "$label-reopen$attempt" && wait_keyboard_visible "$label-reopen$attempt"; then
      return 0
    fi
    detail=$("$ADB" shell dumpsys activity activities 2>/dev/null)
    if [ "$attempt" = "1" ] && grep -Eq '(mResumedActivity|topResumedActivity|ResumedActivity).*(nexuslauncher|launcher)' <<< "$detail"; then
      echo "Keyboard did not come back after $label with the launcher in front; starting the text box again" >&2
      if ! go_home_and_settle "$label-retry"; then
        echo "Launcher did not settle after $label" >&2
        save_failure "$label-retry"
        exit 1
      fi
      continue
    fi
    break
  done
  echo "Keyboard did not come back after $label" >&2
  save_failure "$label-reopen"
  exit 1
}

check_swipe_types_nothing() {
  local label="$1" x1="$2" y1="$3" x2="$4" y2="$5" duration="$6" allow_recents="$7"
  local attempt before after start_lines swipe_log window_dump
  for attempt in 1 2 3; do
    clear_text_box
    type_letter
    before=$(read_text_box)
    start_lines=$(new_log_marker)
    mark_step "$label"
    "$ADB" shell input swipe "$x1" "$y1" "$x2" "$y2" "$duration"
    sleep 2
    swipe_log=$(log_since "$start_lines") || exit 1
    echo "$swipe_log" > "$OUT/$label-logcat.txt"
    "$ADB" exec-out screencap -p > "$OUT/$label.png"
    if grep -q 'KeyboardState: onPressKey' <<< "$swipe_log"; then
      echo "Bottom swipe $label pressed a key" >&2
      save_failure "$label"
      exit 1
    fi
    if ! grep -q 'is stealing touch from' <<< "$swipe_log"; then
      echo "Bottom swipe $label did not reach the system gesture monitor" >&2
      save_failure "$label"
      exit 1
    fi
    if [ "$allow_recents" = "1" ]; then
      if ! wait_system_took_swipe "$label"; then
        echo "Bottom swipe $label did not leave the activity" >&2
        save_failure "$label"
        exit 1
      fi
    elif ! wait_launcher_resumed "$label"; then
      window_dump=$("$ADB" shell dumpsys window windows 2>/dev/null)
      if [ "$attempt" -lt 3 ] && grep -q 'mRecentsAnimationController=' <<< "$window_dump"; then
        echo "::warning::Home swipe $label attempt $attempt opened the recents overview instead of going home; retrying the gesture" >&2
        cp "$OUT/$label-logcat.txt" "$OUT/$label-attempt$attempt-logcat.txt"
        cp "$OUT/$label.png" "$OUT/$label-attempt$attempt.png"
        if ! go_home_and_settle "$label-retry$attempt"; then
          echo "Launcher did not settle after home swipe retry for $label" >&2
          save_failure "$label-retry"
          exit 1
        fi
        reopen_text_box_after_swipe "$label-retry$attempt"
        continue
      fi
      echo "Bottom swipe $label did not go home" >&2
      save_failure "$label"
      exit 1
    fi
    # The recents overview can sit over the app after a swipe up and hold; go home and
    # wait for the launcher and recents animation to settle before reopening the text box.
    if ! go_home_and_settle "$label"; then
      echo "Launcher did not settle after $label" >&2
      save_failure "$label"
      exit 1
    fi
    reopen_text_box_after_swipe "$label"
    after=$(read_text_box)
    if [ "${after: -1}" = " " ]; then
      echo "Bottom swipe $label typed a space: before=[$before] after=[$after]" >&2
      save_failure "$label"
      exit 1
    fi
    echo "$label: no space typed (before=[$before] after=[$after])"
    return 0
  done
}

check_swipe_types_nothing "15-home-swipe" 720 3100 720 1000 200 0
check_swipe_types_nothing "16-app-switch-swipe" 720 3100 720 1700 1500 1

# Three-button navigation: the system buttons stay below the keyboard and the gap inside the
# keyboard view still types the key above it.
mark_step "17-three-button-mode"
"$ADB" shell settings put secure navigation_mode 0
"$ADB" shell cmd overlay enable com.android.internal.systemui.navbar.threebutton >/dev/null 2>&1 || true
"$ADB" shell cmd overlay disable com.android.internal.systemui.navbar.gestural >/dev/null 2>&1 || true
"$ADB" shell cmd overlay disable com.android.internal.systemui.navbar.twobutton >/dev/null 2>&1 || true
sleep 3
"$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/17-reopen.log" 2>&1 || true
if ! wait_keyboard_visible "three-button-mode"; then
  echo "Keyboard did not become visible in three-button mode" >&2
  save_failure "three-button-mode"
  exit 1
fi
sleep 1
"$ADB" exec-out screencap -p > "$OUT/17-three-button-mode.png"
"$ADB" shell dumpsys input_method > "$OUT/17-input-method.txt" 2>&1 || true
"$ADB" shell dumpsys window windows > "$OUT/17-window-windows.txt" 2>&1 || true

# In three-button mode the keyboard sits above the system navigation bar; the gap above it
# is still inside the keyboard view.
expect_char "18-three-button-gap-below-comma" "$COMMA_X" "$GAP_Y" ", "
expect_char "19-three-button-gap-below-period" "$PERIOD_X" "$GAP_Y" ". "

# The system's three buttons still work and type nothing.
clear_text_box
type_letter
BEFORE_3BUTTON=$(read_text_box)
START_3BUTTON=$(new_log_marker)
mark_step "20-three-button-home"
"$ADB" shell input tap 720 3036
sleep 2
LOG_3BUTTON=$(log_since "$START_3BUTTON") || exit 1
echo "$LOG_3BUTTON" > "$OUT/20-three-button-home-logcat.txt"
"$ADB" exec-out screencap -p > "$OUT/20-three-button-home.png"
if grep -q 'KeyboardState: onPressKey' <<< "$LOG_3BUTTON"; then
  echo "Three-button home tap pressed a key" >&2
  save_failure "three-button-home"
  exit 1
fi
if ! wait_launcher_resumed "three-button-home"; then
  echo "Three-button home tap did not go home" >&2
  save_failure "three-button-home"
  exit 1
fi
"$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/20-reopen.log" 2>&1 || true
if ! wait_keyboard_visible "three-button-reopen"; then
  echo "Keyboard did not come back after three-button home" >&2
  save_failure "three-button-reopen"
  exit 1
fi
AFTER_3BUTTON=$(read_text_box)
if [ "${AFTER_3BUTTON: -1}" = " " ]; then
  echo "Three-button home tap typed a space: before=[$BEFORE_3BUTTON] after=[$AFTER_3BUTTON]" >&2
  save_failure "three-button-home"
  exit 1
fi

mark_step "END"
save_logs
if grep -q 'Failed to load element' "$OUT/logcat.txt"; then
  echo "FUTO layout error detected in logcat:" >&2
  grep 'Failed to load element' "$OUT/logcat.txt" >&2 || true
  exit 1
fi

echo "space below the space bar checks passed"
ls -lh "$OUT"
