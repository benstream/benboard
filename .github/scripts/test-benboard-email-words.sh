#!/usr/bin/env bash
set -u

SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK_ROOT" ]; then
  echo "ANDROID_HOME/ANDROID_SDK_ROOT is not set" >&2
  exit 1
fi

ADB="$SDK_ROOT/platform-tools/adb"
EMULATOR="$SDK_ROOT/emulator/emulator"
AVDMANAGER="$SDK_ROOT/cmdline-tools/latest/bin/avdmanager"
export ADB

PACKAGE="io.github.benstream.benboard"
IME_ID="$PACKAGE/org.futo.inputmethod.latin.LatinIME"
ACTIVITY="$PACKAGE/org.futo.inputmethod.latin.uix.TextEditPopupActivity"
SETTINGS="$PACKAGE/org.futo.inputmethod.latin.uix.settings.SettingsActivity"

DEBUG_APK="${BENBOARD_DEBUG_APK:-dist/benboard-debug-x86_64.apk}"
OUT="email-words-test"
UI=".github/scripts/ui_helper.py"
AVD_NAME="benboard-email"
FILES="$OUT/files"

mkdir -p "$OUT" "$FILES"

export ANDROID_USER_HOME="$HOME/.android"
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"

EMULATOR_PID=""
save_logs() {
  "$ADB" logcat -d -v threadtime > "$OUT/logcat.txt" 2>&1 || true
  "$ADB" shell dumpsys input_method > "$OUT/input_method.txt" 2>&1 || true
  "$ADB" shell dumpsys window windows > "$OUT/window-windows.txt" 2>&1 || true
  "$ADB" shell dumpsys activity activities > "$OUT/activities.txt" 2>&1 || true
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
fi

for i in $(seq 1 60); do
  LEFT=$("$ADB" devices 2>/dev/null | tr -d '\r' | awk 'NR>1 && $1 ~ /^emulator-/ {print $1}')
  if [ -z "$LEFT" ]; then
    break
  fi
  for d in $LEFT; do
    "$ADB" -s "$d" emu kill >/dev/null 2>&1 || true
  done
  sleep 1
done

if ! printf 'no\n' | "$AVDMANAGER" create avd -n "$AVD_NAME" -k "system-images;android-30;google_apis;x86_64" --force > "$OUT/avd-create.log" 2>&1; then
  echo "avdmanager failed to create the AVD" >&2
  cat "$OUT/avd-create.log" >&2
  exit 1
fi
CONFIG="$ANDROID_AVD_HOME/$AVD_NAME.avd/config.ini"
if [ -f "$CONFIG" ]; then
  sed -i -E 's/^hw\.lcd\.width=.*/hw.lcd.width=1440/; s/^hw\.lcd\.height=.*/hw.lcd.height=3120/; s/^hw\.lcd\.density=.*/hw.lcd.density=560/; s/^skin\.name=.*/skin.name=1440x3120/; s/^skin\.path=.*/skin.path=_no_skin/' "$CONFIG"
  grep -q '^hw\.lcd\.width=' "$CONFIG" || echo 'hw.lcd.width=1440' >> "$CONFIG"
  grep -q '^hw\.lcd\.height=' "$CONFIG" || echo 'hw.lcd.height=3120' >> "$CONFIG"
  grep -q '^hw\.lcd\.density=' "$CONFIG" || echo 'hw.lcd.density=560' >> "$CONFIG"
  grep -q '^skin\.name=' "$CONFIG" || echo 'skin.name=1440x3120' >> "$CONFIG"
  grep -q '^skin\.path=' "$CONFIG" || echo 'skin.path=_no_skin' >> "$CONFIG"
fi

"$EMULATOR" -avd "$AVD_NAME" -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -no-snapshot -wipe-data -accel on -memory 4096 -partition-size 4096 > "$OUT/emulator.log" 2>&1 &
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
sleep 3

screenshot() {
  "$ADB" exec-out screencap -p > "$OUT/$1.png"
}

dump_ui() {
  "$ADB" shell uiautomator dump /sdcard/window.xml >/dev/null 2>&1 || true
  "$ADB" shell cat /sdcard/window.xml > "$OUT/$1.xml" 2>/dev/null || true
}

enable_ime() {
  for i in $(seq 1 30); do
    if "$ADB" shell ime list -a -s 2>/dev/null | tr -d '\r' | grep -qx "$IME_ID"; then
      break
    fi
    sleep 1
  done
  for i in $(seq 1 10); do
    "$ADB" shell ime enable "$IME_ID" >/dev/null 2>&1 || true
    "$ADB" shell ime set "$IME_ID" >/dev/null 2>&1 || true
    if "$ADB" shell settings get secure default_input_method 2>/dev/null | tr -d '\r' | grep -qx "$IME_ID"; then
      break
    fi
    sleep 1
  done
  "$ADB" shell settings put secure enabled_input_methods "$IME_ID" >/dev/null 2>&1 || true
  "$ADB" shell settings put secure default_input_method "$IME_ID" >/dev/null 2>&1 || true
  "$ADB" shell settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1 || true
}

wait_keyboard() {
  for i in $(seq 1 30); do
    IME_DUMP=$("$ADB" shell dumpsys input_method 2>/dev/null || true)
    if echo "$IME_DUMP" | grep -Eq 'mInputShown=true|mIsInputViewShown=true' && echo "$IME_DUMP" | grep -q "$PACKAGE"; then
      return 0
    fi
    sleep 1
  done
  echo "keyboard did not become visible" >&2
  return 1
}

tap_text() {
  local text="$1" timeout="${2:-20}" coords
  if ! coords=$(python3 "$UI" wait "$text" "$timeout"); then
    echo "UI text not found: $text" >&2
    dump_ui "ui-fail-$(echo "$text" | tr ' /' '__')"
    screenshot "fail-$(echo "$text" | tr ' /' '__')"
    return 1
  fi
  "$ADB" shell input tap $coords
  sleep 1
}

tap_exact() {
  local text="$1" timeout="${2:-20}" coords
  if ! coords=$(python3 "$UI" wait_exact "$text" "$timeout"); then
    echo "UI exact text not found: $text" >&2
    dump_ui "ui-fail-$(echo "$text" | tr ' /' '__')"
    screenshot "fail-$(echo "$text" | tr ' /' '__')"
    return 1
  fi
  "$ADB" shell input tap $coords
  sleep 1
}

tap_low() {
  local text="$1" timeout="${2:-20}" coords
  if ! coords=$(python3 "$UI" wait_low "$text" "$timeout"); then
    echo "UI text not found: $text" >&2
    dump_ui "ui-fail-$(echo "$text" | tr ' /' '__')"
    screenshot "fail-$(echo "$text" | tr ' /' '__')"
    return 1
  fi
  "$ADB" shell input tap $coords
  sleep 1
}

scroll_tap() {
  local text="$1" coords
  for i in $(seq 1 8); do
    if coords=$(python3 "$UI" wait "$text" 2); then
      "$ADB" shell input tap $coords
      sleep 1
      return 0
    fi
    "$ADB" shell input swipe 720 2400 720 900 300
    sleep 1
  done
  echo "UI text not found after scrolling: $text" >&2
  dump_ui "ui-fail-scroll-$(echo "$text" | tr ' /' '__')"
  screenshot "fail-scroll-$(echo "$text" | tr ' /' '__')"
  return 1
}

scroll_find() {
  local text="$1"
  for i in $(seq 1 20); do
    if python3 "$UI" has "$text" 2; then
      return 0
    fi
    "$ADB" shell input swipe 720 2400 720 900 300
    sleep 1
  done
  echo "UI text not found after scrolling: $text" >&2
  dump_ui "ui-fail-scroll-$(echo "$text" | tr ' /' '__')"
  screenshot "fail-scroll-$(echo "$text" | tr ' /' '__')"
  return 1
}

fail() {
  echo "$1" >&2
  dump_ui "failure"
  screenshot "failure"
  save_logs
  exit 1
}

warmup_keyboard() {
  "$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/start-warmup.log" 2>&1 || true
  if ! wait_keyboard; then
    enable_ime
    "$ADB" shell am force-stop "$PACKAGE" >/dev/null 2>&1 || true
    sleep 1
    "$ADB" shell am start -W -n "$ACTIVITY" > "$OUT/start-warmup.log" 2>&1 || true
    wait_keyboard || fail "keyboard not visible during warm-up"
  fi
  sleep 1
  "$ADB" shell input keyevent KEYCODE_BACK
  sleep 1
}

open_settings_home() {
  "$ADB" shell am start -S -W -n "$SETTINGS" > "$OUT/start-settings.log" 2>&1 || true
  sleep 2
}

open_personal_dictionary() {
  open_settings_home
  tap_text "Text Prediction" 10 || fail "Text Prediction not found"
  scroll_tap "Personal dictionary" || fail "Personal dictionary not found"
}

open_swiftkey_picker() {
  tap_text "Import SwiftKey words" 10 || fail "Import SwiftKey words button not found"
  sleep 2
}

open_resource_picker() {
  open_settings_home
  tap_text "Languages & Models" 10 || fail "Languages & Models not found"
  scroll_find "Import resource file" || fail "Import resource file not found"
  tap_text "Import resource file" 10 || fail "Import resource file button not found"
  sleep 2
}

file_uri() {
  echo "file://$APP_FILES/$1"
}

open_import_activity() {
  local uri1="$1" uri2="${2:-}"
  if [ -n "$uri2" ]; then
    "$ADB" shell am start -W -a android.intent.action.VIEW -d "$uri1" --grant-read-uri-permission --esa org.futo.inputmethod.latin.uix.IMPORT_URIS "$uri1,$uri2" -n "$PACKAGE/org.futo.inputmethod.latin.uix.ImportResourceActivity" > "$OUT/start-import.log" 2>&1 || true
  else
    "$ADB" shell am start -W -a android.intent.action.VIEW -d "$uri1" --grant-read-uri-permission -n "$PACKAGE/org.futo.inputmethod.latin.uix.ImportResourceActivity" > "$OUT/start-import.log" 2>&1 || true
  fi
  sleep 2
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
  "$ADB" shell input keyevent KEYCODE_MOVE_END $(printf 'KEYCODE_DEL %.0s' $(seq 1 60))
  sleep 0.5
}

key_x() {
  case "$1" in
    q) echo 62;; w) echo 206;; e) echo 350;; r) echo 494;; t) echo 638;; y) echo 782;; u) echo 926;; i) echo 1070;; o) echo 1214;; p) echo 1358;;
    a) echo 134;; s) echo 278;; d) echo 422;; f) echo 566;; g) echo 710;; h) echo 854;; j) echo 998;; k) echo 1142;; l) echo 1286;;
    z) echo 288;; x) echo 432;; c) echo 576;; v) echo 720;; b) echo 864;; n) echo 1008;; m) echo 1152;;
  esac
}

key_y() {
  case "$1" in
    q|w|e|r|t|y|u|i|o|p) echo 2522;;
    a|s|d|f|g|h|j|k|l) echo 2691;;
    z|x|c|v|b|n|m) echo 2859;;
  esac
}

type_word() {
  local word="$1"
  local i ch x y
  for ((i=0; i<${#word}; i++)); do
    ch="${word:$i:1}"
    x=$(key_x "$ch")
    y=$(key_y "$ch")
    "$ADB" shell input tap "$x" "$y"
    sleep 0.12
  done
}

press_space() {
  "$ADB" shell input tap 720 3028
  sleep 0.4
}

open_text_box() {
  "$ADB" shell am start -W --activity-clear-top -n "$ACTIVITY" > "$OUT/start-textedit.log" 2>&1 || true
  wait_keyboard || fail "keyboard not visible for the text box"
  sleep 1
}

tap_suggestion_slot() {
  local slot="$1" x
  case "$slot" in
    1) x=300;;
    2) x=720;;
    3) x=1140;;
  esac
  "$ADB" shell input tap "$x" 2160
  sleep 0.8
}

suggestion_slot_text() {
  local context="$1" slot="$2" word
  clear_text_box
  for word in $context; do
    type_word "$word"
    press_space
  done
  sleep 2
  tap_suggestion_slot "$slot"
  sleep 0.8
  read_text_box
}

assert_slot_contains() {
  local context="$1" slot="$2" word="$3" label="$4"
  local text
  text=$(suggestion_slot_text "$context" "$slot")
  echo "slot $slot after $context ($label): [$text]"
  if ! printf '%s' "$text" | grep -q "$word"; then
    screenshot "missing-$label-slot$slot"
    fail "expected $word in suggestion slot $slot after $context ($label), got [$text]"
  fi
}

assert_no_slot_contains() {
  local context="$1" slot="$2" word="$3" label="$4"
  local text
  text=$(suggestion_slot_text "$context" "$slot")
  echo "slot $slot after $context ($label): [$text]"
  if printf '%s' "$text" | grep -q "$word"; then
    screenshot "unexpected-$label-slot$slot"
    fail "unexpected $word in suggestion slot $slot after $context ($label), got [$text]"
  fi
}

assert_no_slot_any() {
  local context="$1" word="$2" label="$3" slot
  for slot in 1 2 3; do
    assert_no_slot_contains "$context" "$slot" "$word" "$label"
  done
}

assert_any_slot_contains() {
  local context="$1" word="$2" label="$3" slot text
  for slot in 1 2 3; do
    text=$(suggestion_slot_text "$context" "$slot")
    echo "slot $slot after $context ($label): [$text]"
    if printf '%s' "$text" | grep -q "$word"; then
      return 0
    fi
  done
  screenshot "missing-$label-any-slot"
  fail "expected $word in a suggestion slot after $context ($label)"
}

set_autocorrection() {
  local want="$1"
  open_settings_home
  tap_text "Text Prediction" 10 || fail "Text Prediction not found"
  local state
  state=$(python3 "$UI" checked "Auto-correction" 5) || state="unknown"
  echo "auto-correction before: $state"
  if [ "$state" != "$want" ]; then
    tap_text "Auto-correction" 5 || fail "Auto-correction toggle not found"
    sleep 1
  fi
  state=$(python3 "$UI" checked "Auto-correction" 5) || state="unknown"
  echo "auto-correction after: $state"
  [ "$state" = "$want" ] || fail "auto-correction did not turn to $want"
}

disable_autocorrection() {
  set_autocorrection false
}


# Install the debug build and warm up the keyboard.
"$ADB" uninstall "$PACKAGE" >/dev/null 2>&1 || true
"$ADB" install -r "$DEBUG_APK" > "$OUT/install-debug.log" 2>&1 || fail "debug APK install failed"
enable_ime
warmup_keyboard

tap_at() {
  "$ADB" shell input tap 62 3028
  sleep 0.5
  "$ADB" shell input tap 72 2691
  sleep 0.4
  "$ADB" shell input tap 62 3028
  sleep 0.5
}

tap_period() {
  "$ADB" shell input tap 1152 3028
  sleep 0.2
}

type_email_parts() {
  local localpart="$1" domain="$2" tld="$3"
  type_word "$localpart"
  tap_at
  type_word "$domain"
  tap_period
  type_word "$tld"
}

read_focused_text_box() {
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
focused = [n for n in root.iter("node") if n.attrib.get("class") == "android.widget.EditText" and n.attrib.get("focused") == "true"]
nodes = focused or [n for n in root.iter("node") if n.attrib.get("class") == "android.widget.EditText"]
for node in nodes[:1]:
    print(node.attrib.get("text", ""))
'
}

completion_slot_text() {
  local context="$1" slot="$2" first=1 word
  clear_text_box
  for word in $context; do
    if [ "$first" = "1" ]; then first=0; else press_space; fi
    type_word "$word"
  done
  sleep 2
  tap_suggestion_slot "$slot"
  sleep 0.8
  read_text_box
}

check_side_email() {
  local context="$1" target="$2" label="$3" slot text
  for slot in 1 2 3; do
    text=$(completion_slot_text "$context" "$slot")
    echo "slot $slot after $context ($label): [$text]"
    if printf '%s' "$text" | grep -Fq "$target"; then
      if [ "$slot" = "2" ]; then
        fail "$label: address is in the middle slot"
      fi
      echo "found $target in side slot $slot ($label): [$text]"
      return 0
    fi
  done
  fail "expected $target in a side suggestion slot after $context ($label)"
}

assert_no_completion_slot_any() {
  local context="$1" target="$2" label="$3" slot text
  for slot in 1 2 3; do
    text=$(completion_slot_text "$context" "$slot")
    echo "slot $slot after $context ($label): [$text]"
    if printf '%s' "$text" | grep -Fq "$target"; then
      fail "unexpected $target in suggestion after $context ($label)"
    fi
  done
}

assert_no_completion_slot_ci() {
  local context="$1" target="$2" label="$3" slot text
  for slot in 1 2 3; do
    text=$(completion_slot_text "$context" "$slot")
    echo "slot $slot after $context ($label): [$text]"
    if printf '%s' "$text" | grep -qi "$target"; then
      fail "unexpected $target in suggestion after $context ($label)"
    fi
  done
}

check_side_at_name() {
  local prefix="$1" target="$2" label="$3" slot text
  for slot in 1 2 3; do
    open_text_box
    clear_text_box
    tap_at
    type_word "$prefix"
    sleep 2
    tap_suggestion_slot "$slot"
    sleep 0.8
    text=$(read_text_box)
    echo "slot $slot after @$prefix ($label): [$text]"
    if printf '%s' "$text" | grep -Fq "$target"; then
      if [ "$slot" = "2" ]; then
        fail "$label: @name is in the middle slot"
      fi
      echo "found $target in side slot $slot ($label): [$text]"
      return 0
    fi
  done
  fail "expected $target in a side suggestion slot after @$prefix ($label)"
}

assert_no_side_at_name() {
  local prefix="$1" target="$2" label="$3" slot text
  for slot in 1 2 3; do
    open_text_box
    clear_text_box
    tap_at
    type_word "$prefix"
    sleep 2
    tap_suggestion_slot "$slot"
    sleep 0.8
    text=$(read_text_box)
    echo "slot $slot after @$prefix ($label): [$text]"
    if printf '%s' "$text" | grep -Fq "$target"; then
      fail "unexpected $target after @$prefix ($label): [$text]"
    fi
  done
}



# 1. Baseline autocorrect for i and im, before any address is remembered.
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "im"
press_space
sleep 0.5
BEFORE_IM=$(read_text_box)
echo "before remembered address, im: [$BEFORE_IM]"
clear_text_box
type_word "hi"
press_space
type_word "i"
press_space
sleep 0.5
BEFORE_I=$(read_text_box)
echo "before remembered address, i: [$BEFORE_I]"
clear_text_box
type_word "hi"
press_space
type_word "anna"
press_space
sleep 0.5
BEFORE_ANNA=$(read_text_box)
echo "before remembered address, anna: [$BEFORE_ANNA]"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 2. Password box: nothing typed there may be learned.
"$ADB" shell am start -S -W -n "$SETTINGS" --es navDest devtextedit > "$OUT/start-devtextedit-password.log" 2>&1 || true
sleep 2
scroll_find "password next" || fail "password field not found"
PASSWORD_COORDS=$(python3 "$UI" wait "password next" 10) || fail "password field coords not found"
"$ADB" shell input tap $PASSWORD_COORDS
wait_keyboard || fail "keyboard not visible for password field"
sleep 1
clear_text_box
type_email_parts "zqxsecret" "example" "com"
sleep 0.5
PASSWORD_TYPED=$(read_focused_text_box)
echo "password typed length: ${#PASSWORD_TYPED}"
screenshot "00-password-typed"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8

# 3. Type a whole address mid-sentence, then check what is suggested.
open_text_box
clear_text_box
type_word "hi"
press_space
type_email_parts "examplename" "example" "com"
press_space
TYPED_ADDRESS=$(read_text_box)
echo "normal typed address: [$TYPED_ADDRESS]"
printf '%s' "$TYPED_ADDRESS" | grep -Fq "examplename@example.com" || fail "normal address was not typed whole: [$TYPED_ADDRESS]"
screenshot "01-normal-typed-address"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "examplen"
sleep 2
screenshot "02-normal-suggest-side-slot"
check_side_email "hi examplen" "examplename@example.com" "normal"
# Remember a second address with a unique prefix so normal autocorrect cannot mask the space test.
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_email_parts "qzxemail" "example" "com"
press_space
QZX_TYPED=$(read_text_box)
echo "typed address with unique prefix: [$QZX_TYPED]"
printf '%s' "$QZX_TYPED" | grep -Fq "qzxemail@example.com" || fail "qzxemail address was not typed: [$QZX_TYPED]"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "qzxem"
sleep 2
screenshot "02a-normal-before-space"
press_space
sleep 0.5
AFTER_SPACE=$(read_text_box)
echo "after space with qzxem: [$AFTER_SPACE]"
printf '%s' "$AFTER_SPACE" | grep -Fq "qzxem" || fail "typed word lost after space: [$AFTER_SPACE]"
if printf '%s' "$AFTER_SPACE" | grep -Fq "qzxemail@example.com"; then
  fail "pressing space inserted the email address: [$AFTER_SPACE]"
fi
screenshot "02b-normal-after-space-keeps-typed"
clear_text_box
type_word "hi"
press_space
type_word "qzxem"
tap_period
sleep 0.5
AFTER_PERIOD=$(read_text_box)
echo "after full stop with qzxem: [$AFTER_PERIOD]"
printf '%s' "$AFTER_PERIOD" | grep -Fq "qzxem." || fail "typed word lost after full stop: [$AFTER_PERIOD]"
if printf '%s' "$AFTER_PERIOD" | grep -Fq "qzxemail@example.com"; then
  fail "pressing full stop inserted the email address: [$AFTER_PERIOD]"
fi
# The address only shows after at least 3 typed letters.
assert_no_completion_slot_any "hi ex" "examplename@example.com" "two-letters"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 4. Password address is not suggested.
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "zqxsecret"
sleep 2
screenshot "02c-password-not-suggested"
assert_no_completion_slot_any "hi zqxsecret" "zqxsecret@example.com" "password-not-learned"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 5. Email address field on the dev text edit screen.
open_dev_text_edit() {
  "$ADB" shell am start -S -W -n "$SETTINGS" --es navDest devtextedit > "$OUT/start-devtextedit.log" 2>&1 || true
  sleep 2
}

focus_email_box() {
  local expected="$1" label="$2" coords cx cy focused
  if [ -n "$expected" ]; then
    coords=$(python3 "$UI" wait_exact "$expected" 10) || fail "$label: email box with [$expected] not found"
  else
    coords=$(python3 "$UI" wait "email address done" 10) || fail "$label: email box hint not found"
  fi
  "$ADB" shell input tap $coords
  wait_keyboard || fail "$label: keyboard not visible for email field"
  sleep 0.5
  focused=$(read_focused_text_box)
  if [ -n "$expected" ]; then
    [ "$focused" = "$expected" ] || fail "$label: focused box shows [$focused], expected email [$expected]"
  else
    case "$focused" in
      ""|"email address done") ;;
      *) fail "$label: focused box shows [$focused], not the empty email box" ;;
    esac
  fi
}

ANNA_EMAIL="anna.quill@example.com"
open_dev_text_edit
focus_email_box "" "email-start"
clear_text_box
type_word "anna"
tap_period
type_word "quill"
tap_at
type_word "example"
tap_period
type_word "com"
sleep 1
EMAIL_TYPED=$(read_focused_text_box)
echo "email typed address: [$EMAIL_TYPED]"
[ "$EMAIL_TYPED" = "$ANNA_EMAIL" ] || fail "email address not typed exactly: [$EMAIL_TYPED]"
screenshot "03-email-typed-address"
# Press the Done key so the email is remembered when input finishes.
"$ADB" shell input tap 1332 3028
sleep 8
focus_email_box "$ANNA_EMAIL" "email-after-done"
EMAIL_SLOT_FOUND=0
for slot in 1 2 3; do
  clear_text_box
  focus_email_box "" "email-before-slot$slot"
  type_word "anna"
  sleep 2
  screenshot "04-email-suggest-anna-slot$slot"
  tap_suggestion_slot "$slot"
  sleep 0.8
  TEXT=$(read_focused_text_box)
  echo "email slot $slot after anna: [$TEXT]"
  if printf '%s' "$TEXT" | grep -Fq "$ANNA_EMAIL"; then
    [ "$TEXT" = "$ANNA_EMAIL" ] || fail "email tap inserted [$TEXT], expected exactly [$ANNA_EMAIL]"
    EMAIL_SLOT_FOUND=1
    screenshot "04a-email-tapped-whole-address"
    break
  fi
done
[ "$EMAIL_SLOT_FOUND" = "1" ] || fail "whole email not offered in the email field"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 5b. The address learned in the email box is offered in an ordinary text box too.
open_text_box
check_side_email "hi anna" "$ANNA_EMAIL" "email-box-address-in-normal"
check_side_email "hi ann" "$ANNA_EMAIL" "email-box-address-in-normal-3"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 5c. In the email box, pressing space keeps the typed letters.
open_dev_text_edit
focus_email_box "" "email-space-start"
clear_text_box
type_word "anna"
sleep 2
screenshot "04b-email-before-space"
press_space
sleep 0.5
EMAIL_SPACE_TEXT=$(read_focused_text_box)
echo "email after space with anna: [$EMAIL_SPACE_TEXT]"
printf '%s' "$EMAIL_SPACE_TEXT" | grep -Fq "anna" || fail "typed letters lost after space in email box: [$EMAIL_SPACE_TEXT]"
if printf '%s' "$EMAIL_SPACE_TEXT" | grep -Fq "$ANNA_EMAIL"; then
  fail "pressing space inserted the email address in the email box: [$EMAIL_SPACE_TEXT]"
fi
screenshot "04c-email-after-space-keeps-typed"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 6. A remembered address must not change autocorrect of i and im.
open_text_box
clear_text_box
type_word "hi"
press_space
type_email_parts "itest" "example" "com"
press_space
printf '%s' "$(read_text_box)" | grep -Fq "itest@example.com" || fail "itest address was not typed"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "im"
press_space
sleep 0.5
AFTER_IM=$(read_text_box)
echo "after remembered address, im: [$AFTER_IM]"
[ "$AFTER_IM" = "$BEFORE_IM" ] || fail "autocorrect of im changed: before [$BEFORE_IM], after [$AFTER_IM]"
clear_text_box
type_word "hi"
press_space
type_word "i"
press_space
sleep 0.5
AFTER_I=$(read_text_box)
echo "after remembered address, i: [$AFTER_I]"
[ "$AFTER_I" = "$BEFORE_I" ] || fail "autocorrect of i changed: before [$BEFORE_I], after [$AFTER_I]"
clear_text_box
type_word "hi"
press_space
type_word "anna"
press_space
sleep 0.5
AFTER_ANNA=$(read_text_box)
echo "after remembered address, anna: [$AFTER_ANNA]"
[ "$AFTER_ANNA" = "$BEFORE_ANNA" ] || fail "autocorrect of anna changed: before [$BEFORE_ANNA], after [$AFTER_ANNA]"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 7. first.last@example.com must never be learned as last@example.com.
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "first"
tap_period
type_word "last"
tap_at
type_word "example"
tap_period
type_word "com"
press_space
FIRST_LAST_TEXT=$(read_text_box)
echo "typed first.last text: [$FIRST_LAST_TEXT]"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "last"
sleep 2
assert_no_completion_slot_ci "hi last" "last@example.com" "first-last-partial"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 8. An address followed by a full stop and a space is learned without the dot.
open_text_box
clear_text_box
type_word "hi"
press_space
type_email_parts "dotname" "example" "com"
tap_period
press_space
DOT_TEXT=$(read_text_box)
echo "address with full stop: [$DOT_TEXT]"
printf '%s' "$DOT_TEXT" | grep -Fq "dotname@example.com." || fail "address with full stop not typed: [$DOT_TEXT]"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
open_text_box
clear_text_box
type_word "hi"
press_space
type_word "dotnam"
sleep 2
screenshot "04b-address-with-full-stop-suggests"
check_side_email "hi dotnam" "dotname@example.com" "address-with-full-stop"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 9. Normal sentences still behave as before.
open_text_box
clear_text_box
type_word "home"
tap_period
type_word "then"
press_space
sleep 0.5
HOME_THEN=$(read_text_box)
echo "home.then: [$HOME_THEN]"
printf '%s' "$HOME_THEN" | grep -Fq "Home. " || fail "missing space after a full stop: [$HOME_THEN]"
clear_text_box
type_word "hello"
"$ADB" shell 'input tap 720 3028; input tap 720 3028'
sleep 0.5
DOUBLE=$(read_text_box)
echo "double space: [$DOUBLE]"
printf '%s' "$DOUBLE" | grep -Fq "Hello. " || fail "double space did not make a full stop: [$DOUBLE]"
clear_text_box
type_word "teh"
press_space
sleep 0.5
AUTOCORRECT=$(read_text_box)
echo "autocorrect teh: [$AUTOCORRECT]"
printf '%s' "$AUTOCORRECT" | grep -Fq "The " || fail "autocorrect did not fix teh: [$AUTOCORRECT]"
screenshot "05-sentence-checks"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 10. Import whole email addresses from vocabulary.txt and dynamic.lm.
python3 - "$FILES" <<'PY'
import os
import struct
import sys

out = sys.argv[1]
with open(os.path.join(out, "vocabulary.txt"), "w", encoding="utf-8") as f:
    f.write("examplename@example.com\nzqxvocabword\nimp.common@example.com\n")
    for i in range(1, 61):
        f.write(f"impword{i:02d}\n")

u = lambda n: struct.pack("<I", n)

def varint(x):
    o = b""
    while x > 127:
        o += bytes([x & 127 | 128])
        x >>= 7
    return o + bytes([x])

def write_model(name, terms, tree):
    index = {term: i for i, term in enumerate(terms)}

    def mask(term, i):
        b = term.encode()
        base = ((i & 0xffff) ^ 0xff) + len(b)
        return bytes(x ^ (((p * i * 0xad) ^ base) & 0xff) for p, x in enumerate(b))

    txt = b"".join(mask(t, i) for i, t in enumerate(terms))
    lens = bytes(len(t.encode()) for t in terms)
    voca = b"fluevoca" + u(0) + u(0) + b"voca" + u(len(txt)) + txt + u(len(terms)) + lens + b"LOOKUP"

    buf = bytearray()
    count = 0

    def emit(nodes):
        nonlocal count
        for term, cnt, children in nodes:
            buf.extend(struct.pack("<HI", index[term], cnt))
            count += 1
            emit(children)
            buf.extend(b"\x00\x00")

    emit(tree)
    header = bytes([0x10]) + varint(1700000000) + bytes([0x18]) + varint(1766700000)
    body = u(0) + voca + b"vocadmap" + u(0) + u(len(header)) + header + b"dmap" + u(count) + bytes(buf) + u(0) + b"dmapflue"
    with open(os.path.join(out, name), "wb") as f:
        f.write(b"flue" + u(len(body)) + body)

starters = ["starter" + chr(ord("a") + i // 26) + chr(ord("a") + i % 26) for i in range(74)]
terms = [""] + starters + ["zqxdyn@example.com"]
write_model("dynamic.lm", terms, [])
PY

APP_FILES="/data/data/$PACKAGE/files"
"$ADB" shell "run-as $PACKAGE mkdir -p $APP_FILES" >/dev/null 2>&1 || true
for f in vocabulary.txt dynamic.lm; do
  "$ADB" shell "run-as $PACKAGE sh -c 'cat > $APP_FILES/$f'" < "$FILES/$f" > "$OUT/push-$f.log" 2>&1 || fail "could not push $f"
done
sleep 1
open_import_activity "file://$APP_FILES/vocabulary.txt" "file://$APP_FILES/dynamic.lm"
python3 "$UI" has_text "Found 63 lines in this file." 20 || fail "vocabulary line count not shown"
python3 "$UI" has_text "63 usable words." 5 || fail "vocabulary usable word count not shown"
python3 "$UI" has_text "Found 75 words in dynamic.lm." 5 || fail "dynamic word count not shown"
python3 "$UI" has_text "Left out 74 built-in starter words." 5 || fail "starter words count not shown"
python3 "$UI" has_text "Add 64 words" 5 || fail "add words button not shown"
screenshot "06-import-confirm"
tap_text "Add 64 words" 10 || fail "confirm button not found"
python3 "$UI" has_text "Added 64 words." 30 || fail "added word count not shown"
screenshot "07-import-done"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
open_personal_dictionary
python3 "$UI" has "Remove imported SwiftKey words and phrases" 5 || fail "remove menu not shown"
python3 "$UI" has "64 words" 5 || fail "personal dictionary word count not shown"
tap_text "English (United States)" 10 || fail "language row not found"
sleep 1
scroll_find "examplename@example.com" || fail "vocabulary email not in personal dictionary"
scroll_find "imp.common@example.com" || fail "imported common email not in personal dictionary"
scroll_find "zqxdyn@example.com" || fail "dynamic.lm email not in personal dictionary"
screenshot "08-imported-emails-in-dictionary"
open_text_box
check_side_email "hi zqxdyn" "zqxdyn@example.com" "imported-email"
check_side_email "hi imp" "imp.common@example.com" "imported-email-common"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
# Undo the import and confirm the imported address is gone again.
open_personal_dictionary
python3 "$UI" has "Remove imported SwiftKey words and phrases" 5 || fail "remove menu not shown before undo"
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "remove imported menu not found"
sleep 1
tap_exact "Remove" 10 || fail "remove confirmation button not found"
sleep 2
if python3 "$UI" has "Remove imported SwiftKey words and phrases" 3; then
  fail "remove imported menu still shown after undo"
fi
open_text_box
assert_no_completion_slot_any "hi imp" "imp.common@example.com" "imported-email-common-removed"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# A removed address must stay out of the side slot.
# First make sure the learned address is still offered before blocking it.
open_text_box
check_side_email "hi anna" "$ANNA_EMAIL" "before-blacklist"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found for blacklist"
scroll_tap "Word Blacklist" || fail "Word Blacklist not found"
tap_text "Add to blacklist" 10 || fail "Blacklist add field not found"
"$ADB" shell input text "anna.quill@example.com"
sleep 1
BLACKLIST_ADD=$(python3 "$UI" wait_right "Add to blacklist" 10) || fail "Blacklist add button not found"
"$ADB" shell input tap $BLACKLIST_ADD
sleep 1
open_text_box
assert_no_completion_slot_any "hi anna" "$ANNA_EMAIL" "removed-address"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 11. @names are learned and offered in a side slot.
open_text_box
clear_text_box
tap_at
type_word "qzxatname"
press_space
NAME_TYPED=$(read_text_box)
echo "typed at name: [$NAME_TYPED]"
printf '%s' "$NAME_TYPED" | grep -Fq "@qzxatname" || fail "at name was not typed whole: [$NAME_TYPED]"
check_side_at_name "qzx" "@qzxatname" "at-name"
clear_text_box
tap_at
type_word "hom"
sleep 2
screenshot "11-at-hom-suggestions"
for slot in 1 2 3; do
  open_text_box
  clear_text_box
  tap_at
  type_word "hom"
  sleep 2
  tap_suggestion_slot "$slot"
  sleep 0.8
  AT_HOM_TEXT=$(read_text_box)
  echo "slot $slot after @hom keeps at: [$AT_HOM_TEXT]"
  case "$AT_HOM_TEXT" in
    @*) ;;
    *) fail "tapping slot $slot after @hom removed @: [$AT_HOM_TEXT]" ;;
  esac
done
clear_text_box

assert_no_side_at_name "qz" "@qzxatname" "at-name-two-letters"
check_side_at_name "qzx" "@qzxatname" "at-name"
# Space and full stop must not insert the @name.
clear_text_box
tap_at
type_word "qzx"
press_space
sleep 0.5
AT_SPACE=$(read_text_box)
echo "after space with @qzx: [$AT_SPACE]"
if printf '%s' "$AT_SPACE" | grep -Fq "@qzxatname"; then
  fail "space inserted @name: [$AT_SPACE]"
fi
clear_text_box
tap_at
type_word "qzx"
tap_period
sleep 0.5
AT_PERIOD=$(read_text_box)
echo "after full stop with @qzx: [$AT_PERIOD]"
if printf '%s' "$AT_PERIOD" | grep -Fq "@qzxatname"; then
  fail "full stop inserted @name: [$AT_PERIOD]"
fi
# A name with a common beginning is offered.
clear_text_box
tap_at
type_word "annaqzx"
press_space
check_side_at_name "ann" "@annaqzx" "at-name-common"
# A name typed in a password box is never offered.
open_dev_text_edit
scroll_find "password next" || fail "password field not found for at-name check"
PASSWORD_COORDS=$(python3 "$UI" wait "password next" 10) || fail "password field coords not found"
"$ADB" shell input tap $PASSWORD_COORDS
wait_keyboard || fail "keyboard not visible for password at-name check"
sleep 1
clear_text_box
tap_at
type_word "qzxatpass"
sleep 1
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_text_box
assert_no_side_at_name "qzx" "@qzxatpass" "at-name-password"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_text_box
clear_text_box
tap_at
type_word "zqxfirst"
tap_period
type_word "last"
press_space
clear_text_box
tap_at
type_word "zqxf"
sleep 2
assert_no_side_at_name "zqxf" "@zqxfirst" "at-name-dot-cutoff"
# A blocked word must not come back as an @name.
clear_text_box
tap_at
type_word "qzxblock"
press_space
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found for at-name blacklist"
scroll_tap "Word Blacklist" || fail "Word Blacklist not found for at-name blacklist"
tap_text "Add to blacklist" 10 || fail "Blacklist add field not found for at-name blacklist"
"$ADB" shell input text "qzxblock"
sleep 1
BLOCK_ADD=$(python3 "$UI" wait_right "Add to blacklist" 10) || fail "Blacklist add button not found for at-name blacklist"
"$ADB" shell input tap $BLOCK_ADD
sleep 1
assert_no_side_at_name "qzxbl" "@qzxblock" "at-name-blocked"
# A picked suggestion followed by @ keeps a space.
clear_text_box
type_word "hello"
sleep 2
tap_suggestion_slot 1
sleep 0.8
tap_at
sleep 0.5
HELLO_AT=$(read_text_box)
echo "hello picked then @: [$HELLO_AT]"
printf '%s' "$HELLO_AT" | grep -Fq " @" || fail "no space before @ after picked suggestion: [$HELLO_AT]"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

echo "email words test done"
