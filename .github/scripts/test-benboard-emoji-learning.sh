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
OUT="emoji-learning-test"
UI=".github/scripts/ui_helper.py"
AVD_NAME="benboard-emoji"

mkdir -p "$OUT"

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

scroll_find() {
  local text="$1"
  for i in $(seq 1 8); do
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
focused = [n for n in root.iter("node") if n.attrib.get("class") == "android.widget.EditText" and n.attrib.get("focused") == "true"]
nodes = focused or [n for n in root.iter("node") if n.attrib.get("class") == "android.widget.EditText"]
for node in nodes[:1]:
    print(node.attrib.get("text", ""))
'
}

clear_text_box() {
  "$ADB" shell input keyevent KEYCODE_MOVE_END $(printf 'KEYCODE_DEL %.0s' $(seq 1 60))
  sleep 0.5
}

require_nonempty_text() {
  local text="$1" label="$2"
  if [ -z "$text" ]; then
    screenshot "empty-textbox-$label"
    fail "text box was empty or missing, so the check proves nothing ($label)"
  fi
}

read_password_box_bullets() {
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
    print(0)
    sys.exit(0)
for node in root.iter("node"):
    if node.attrib.get("class") == "android.widget.EditText" and node.attrib.get("password") == "true":
        print(len(node.attrib.get("text", "")))
        sys.exit(0)
print(0)
'
}

key_x() {
  case "$1" in
    q) echo 62;; w) echo 206;; e) echo 350;; r) echo 494;; t) echo 638;; y) echo 782;; u) echo 926;; i) echo 1070;; o) echo 1214;; p) echo 1358;;
    a) echo 134;; s) echo 278;; d) echo 422;; f) echo 566;; g) echo 710;; h) echo 854;; j) echo 998;; k) echo 1142;; l) echo 1286;;
    z) echo 274;; x) echo 434;; c) echo 594;; v) echo 754;; b) echo 914;; n) echo 1074;; m) echo 1234;;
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

tap_period() {
  "$ADB" shell input tap 1152 3028
  sleep 0.2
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

emu_key() {
  "$ADB" shell input tap 216 3028
  sleep 1.2
}

# The first cell of the emoji grid is 😀 both before and after it becomes recent.
FIRST_EMOJI_FACE_X=80
FIRST_EMOJI_FACE_Y=2505
EMOJI_SEARCH_X=880
EMOJI_SEARCH_Y=2255

pick_emoji_after_word() {
  local word="$1" emoji="$2"
  open_text_box
  clear_text_box
  type_word "$word"
  press_space
  emu_key
  sleep 0.8
  screenshot "emoji-panel-$word"
  "$ADB" shell input tap "$FIRST_EMOJI_FACE_X" "$FIRST_EMOJI_FACE_Y"
  sleep 0.8
  local text
  text=$(read_text_box)
  echo "emoji panel pick after $word: [$text]"
  printf '%s' "$text" | grep -Fq "$emoji" || fail "tapping the first emoji did not type $emoji after $word: [$text]"
  "$ADB" shell input keyevent KEYCODE_BACK
  sleep 0.8
}

read_dev_edit_text() {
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
    sys.exit(0)
texts = []
for node in root.iter("node"):
    if node.attrib.get("class") == "android.widget.EditText":
        t = node.attrib.get("text", "")
        if t:
            texts.append(t)
print(" | ".join(texts))
'
}

open_dev_search_field() {
  "$ADB" shell am start -S -W -n "$SETTINGS" --es navDest devtextedit > "$OUT/start-devtextedit-search.log" 2>&1 || true
  sleep 2
  local coords
  coords=$(python3 "$UI" wait "auto correct search" 20) || fail "auto correct search field not found"
  "$ADB" shell input tap $coords
  wait_keyboard || fail "keyboard not visible for the search text field"
  sleep 1
}

search_pick_after_word() {
  local word="$1" query="$2" label="$3" coords text
  open_dev_search_field
  clear_text_box
  type_word "$word"
  press_space
  emu_key
  sleep 0.8
  "$ADB" shell input tap "$EMOJI_SEARCH_X" "$EMOJI_SEARCH_Y"
  sleep 1
  type_word "$query"
  sleep 1.5
  screenshot "search-$label"
  coords=$(python3 .github/scripts/find_first_emoji.py "$OUT/search-$label.png") || fail "no emoji result found for '$query' ($label)"
  echo "search result cell ($label): $coords"
  "$ADB" shell input tap $coords
  sleep 0.8
  "$ADB" shell input keyevent KEYCODE_BACK
  sleep 0.8
  text=$(read_dev_edit_text)
  echo "search pick after $word ($label): [$text]"
  printf '%s' "$text" | grep -Fqi "$word" || fail "word $word lost after search pick ($label): [$text]"
  SEARCH_PICKED_EMOJI=$(printf '%s' "$text" | python3 -c 'import sys; s=sys.stdin.read(); print("".join(c for c in s if ord(c) > 127), end="")')
  echo "search picked emoji ($label): [$SEARCH_PICKED_EMOJI]"
  [ -n "$SEARCH_PICKED_EMOJI" ] || fail "search pick did not insert an emoji ($label): [$text]"
  "$ADB" shell input keyevent KEYCODE_BACK
  sleep 0.8
}

pick_search_in_password() {
  local word="$1" query="$2" label="$3" coords pw before after
  "$ADB" shell am start -S -W -n "$SETTINGS" --es navDest devtextedit > "$OUT/start-devtextedit-$label.log" 2>&1 || true
  sleep 2
  scroll_find "password next" || fail "password field not found ($label)"
  pw=$(python3 "$UI" wait "password next" 10) || fail "password field coords not found ($label)"
  "$ADB" shell input tap $pw
  wait_keyboard || fail "keyboard not visible for password field ($label)"
  sleep 1
  clear_text_box
  type_word "$word"
  press_space
  before=$(read_password_box_bullets)
  echo "password bullets before pick ($label): $before"
  emu_key
  sleep 0.8
  screenshot "panel-$label"
  python3 .github/scripts/find_first_emoji.py "$OUT/panel-$label.png" > /dev/null || fail "emoji panel was not showing before search ($label)"
  "$ADB" shell input tap "$EMOJI_SEARCH_X" "$EMOJI_SEARCH_Y"
  sleep 1
  type_word "$query"
  sleep 1.5
  screenshot "search-$label"
  coords=$(python3 .github/scripts/find_first_emoji.py "$OUT/search-$label.png") || fail "no emoji result found for '$query' ($label)"
  echo "search result cell ($label): $coords"
  "$ADB" shell input tap $coords
  sleep 0.8
  screenshot "search-pick-$label"
  after=$(read_password_box_bullets)
  if [ "$after" -le "$before" ]; then
    "$ADB" shell input keyevent KEYCODE_BACK
    sleep 0.8
    after=$(read_password_box_bullets)
  fi
  echo "password bullets after pick ($label): $after (before $before)"
  [ "$after" -gt "$before" ] || fail "search pick $label did not add an emoji to the password box (before $before after $after)"
  "$ADB" shell input keyevent KEYCODE_BACK
  sleep 0.8
}

# Install the debug build and warm up the keyboard.
"$ADB" uninstall "$PACKAGE" >/dev/null 2>&1 || true
"$ADB" install -r "$DEBUG_APK" > "$OUT/install-debug.log" 2>&1 || fail "debug APK install failed"
enable_ime
warmup_keyboard

# 1. Static emoji suggestion is on by default (pizza -> 🍕). The screenshot shows
# 🍕 in the side slot. Do not tap it here: that would add 🍕 to recent emoji.
open_text_box
clear_text_box
type_word "pizza"
sleep 2
screenshot "01-baseline-pizza"

# 2. Nothing is learned before an emoji is picked twice after a word.
clear_text_box
type_word "zorblax"
sleep 2
screenshot "02-before-learning"
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
require_nonempty_text "$TEXT" "before-learning"
echo "side slot after zorblax before learning: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  fail "😀 was offered for zorblax before anyone picked it: [$TEXT]"
fi
clear_text_box
type_word "zorblax"
press_space
sleep 0.5
TEXT=$(read_text_box)
echo "after space with zorblax: [$TEXT]"
printf '%s' "$TEXT" | grep -Fqi "zorblax" || fail "typed word lost after space: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  fail "space inserted an emoji: [$TEXT]"
fi

# 3. Pick 😀 after zorblax from the emoji panel twice.
pick_emoji_after_word "zorblax" "😀"
pick_emoji_after_word "zorblax" "😀"

# 4. Now zorblax suggests 😀, both while typing it and after it.
open_text_box
clear_text_box
type_word "zorblax"
sleep 2
screenshot "03-learned-zorblax"
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
echo "learned emoji side slot: [$TEXT]"
printf '%s' "$TEXT" | grep -Fq "😀" || fail "tapping the learned emoji did not type 😀: [$TEXT]"
clear_text_box
type_word "zorblax"
press_space
sleep 1
screenshot "03b-learned-after-word"
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
echo "learned emoji after space: [$TEXT]"
printf '%s' "$TEXT" | grep -Fqi "zorblax" || fail "typed word lost: [$TEXT]"
printf '%s' "$TEXT" | grep -Fq "😀" || fail "learned emoji not offered after the word: [$TEXT]"

# 4c. Searching in the emoji panel learns the word in the real box, not the search text.
SEARCH_PICKED_EMOJI=""
search_pick_after_word "festivus" "cake" "normal-1"
FIRST_SEARCH_EMOJI="$SEARCH_PICKED_EMOJI"
search_pick_after_word "festivus" "cake" "normal-2"
[ "$SEARCH_PICKED_EMOJI" = "$FIRST_SEARCH_EMOJI" ] || fail "search pick changed emoji: [$FIRST_SEARCH_EMOJI] -> [$SEARCH_PICKED_EMOJI]"
open_text_box
clear_text_box
type_word "festivus"
sleep 2
screenshot "03c-learned-after-search"
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
echo "festivus side slot after search pick: [$TEXT]"
printf '%s' "$TEXT" | grep -Fq "$SEARCH_PICKED_EMOJI" || fail "emoji picked while searching was not learned for festivus: [$TEXT]"
open_text_box
clear_text_box
type_word "cake"
sleep 2
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
require_nonempty_text "$TEXT" "cake-after-search"
echo "cake side slot after search pick: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "$SEARCH_PICKED_EMOJI"; then
  fail "search text 'cake' was learned as the word instead of festivus: [$TEXT]"
fi

# 5. Space and a full stop never insert the learned emoji.
clear_text_box
type_word "zorblax"
press_space
sleep 0.5
TEXT=$(read_text_box)
echo "after space with learned word: [$TEXT]"
printf '%s' "$TEXT" | grep -Fqi "zorblax" || fail "typed word lost after space: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  fail "space inserted the learned emoji: [$TEXT]"
fi
clear_text_box
type_word "zorblax"
tap_period
sleep 0.5
TEXT=$(read_text_box)
echo "after full stop with learned word: [$TEXT]"
printf '%s' "$TEXT" | grep -Fqi "zorblax" || fail "typed word lost after full stop: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  fail "full stop inserted the learned emoji: [$TEXT]"
fi
# Autocorrect still works as before.
clear_text_box
type_word "teh"
press_space
sleep 0.5
TEXT=$(read_text_box)
echo "autocorrect teh: [$TEXT]"
printf '%s' "$TEXT" | grep -Fq "The " || fail "autocorrect did not fix teh: [$TEXT]"

# 6. Nothing is learned in a password box.
"$ADB" shell am start -S -W -n "$SETTINGS" --es navDest devtextedit > "$OUT/start-devtextedit-password.log" 2>&1 || true
sleep 2
scroll_find "password next" || fail "password field not found"
PASSWORD_COORDS=$(python3 "$UI" wait "password next" 10) || fail "password field coords not found"
"$ADB" shell input tap $PASSWORD_COORDS
wait_keyboard || fail "keyboard not visible for password field"
sleep 1
clear_text_box
type_word "secretzw"
press_space
emu_key
sleep 0.8
"$ADB" shell input tap "$FIRST_EMOJI_FACE_X" "$FIRST_EMOJI_FACE_Y"
sleep 0.8
screenshot "04-password-emoji-pick"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 0.8
"$ADB" shell input tap $PASSWORD_COORDS
wait_keyboard || fail "keyboard not visible for password field second time"
clear_text_box
type_word "secretzw"
press_space
emu_key
sleep 0.8
"$ADB" shell input tap "$FIRST_EMOJI_FACE_X" "$FIRST_EMOJI_FACE_Y"
sleep 0.8
"$ADB" shell input keyevent KEYCODE_BACK
sleep 0.8
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_text_box
clear_text_box
type_word "secretzw"
sleep 2
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
require_nonempty_text "$TEXT" "password-learned"
echo "password word side slot in a normal box: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  screenshot "04-password-learned"
  fail "an emoji picked in a password box was learned: [$TEXT]"
fi
screenshot "04-password-not-learned"

# 6b. Searching in the emoji panel from a password box also learns nothing.
pick_search_in_password "secretzq" "cake" "password-1"
pick_search_in_password "secretzq" "cake" "password-2"
open_text_box
clear_text_box
type_word "secretzq"
sleep 2
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
require_nonempty_text "$TEXT" "password-search-learned"
echo "password search word side slot in a normal box: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "$SEARCH_PICKED_EMOJI"; then
  screenshot "04b-password-search-learned"
  fail "an emoji picked while searching in a password box was learned: [$TEXT]"
fi
screenshot "04b-password-search-not-learned"

# 7. Turning Personalized suggestions off clears the learned emoji, like learned words.
# The clear runs when the keyboard next loads with personalized suggestions off.
open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found"
scroll_find "Personalized suggestions" || fail "Personalized suggestions not found"
STATE=$(python3 "$UI" checked "Personalized suggestions" 5) || STATE="unknown"
echo "personalized suggestions before: $STATE"
tap_text "Personalized suggestions" 5 || fail "Personalized suggestions toggle not found"
sleep 1
# Load the keyboard once with Personalized suggestions off so the clear runs.
open_text_box
clear_text_box
type_word "zorblax"
sleep 2
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
# Turn Personalized suggestions back on and check the emoji is gone while suggestions work.
open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found"
scroll_find "Personalized suggestions" || fail "Personalized suggestions not found"
tap_text "Personalized suggestions" 5 || fail "Personalized suggestions toggle back not found"
sleep 1
STATE=$(python3 "$UI" checked "Personalized suggestions" 5) || STATE="unknown"
echo "personalized suggestions after turning back on: $STATE"
open_text_box
clear_text_box
type_word "zorblax"
sleep 2
tap_suggestion_slot 1
sleep 0.8
TEXT=$(read_text_box)
require_nonempty_text "$TEXT" "cleared"
echo "zorblax side slot after clearing: [$TEXT]"
if printf '%s' "$TEXT" | grep -Fq "😀"; then
  screenshot "05-not-cleared"
  fail "learned emoji still offered after personalized suggestions were cleared: [$TEXT]"
fi
screenshot "05-cleared"

echo "emoji learning test done"
