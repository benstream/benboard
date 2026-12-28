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
IMPORT_ACTIVITY="$PACKAGE/org.futo.inputmethod.latin.uix.ImportResourceActivity"

DEBUG_APK="${BENBOARD_DEBUG_APK:-dist/benboard-debug-x86_64.apk}"
OUT="import-picker-test"
UI=".github/scripts/ui_helper.py"
AVD_NAME="benboard-import"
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

# Stop any emulator left by an earlier test step and reset adb.
"$ADB" devices > "$OUT/adb-devices-before.txt" 2>&1 || true
for d in $("$ADB" devices 2>/dev/null | tr -d '\r' | awk 'NR>1 && $1 ~ /^emulator-/ {print $1}'); do
  "$ADB" -s "$d" emu kill >/dev/null 2>&1 || true
done
pkill -f qemu-system >/dev/null 2>&1 || true
sleep 2
"$ADB" kill-server >/dev/null 2>&1 || true
"$ADB" start-server >/dev/null 2>&1 || true
for i in $(seq 1 30); do
  LEFT=$("$ADB" devices 2>/dev/null | tr -d '\r' | awk 'NR>1 && $1 ~ /^emulator-/ {print $1}')
  if [ -z "$LEFT" ]; then
    break
  fi
  sleep 1
done
"$ADB" devices > "$OUT/adb-devices-after.txt" 2>&1 || true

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

current_activity() {
  "$ADB" shell dumpsys activity activities 2>/dev/null | tr -d '\r' | grep -E 'mResumedActivity|topResumedActivity' | head -n 1
}

open_downloads_root() {
  local target="$1"
  if python3 "$UI" has_text "$target" 3; then
    return 0
  fi
  tap_text "Show roots" 3 || tap_text "Open navigation drawer" 3 || true
  sleep 1
  tap_text "Downloads" 5 || true
  sleep 1
  if python3 "$UI" has_text "$target" 5; then
    return 0
  fi
  tap_text "Show roots" 3 || tap_text "Open navigation drawer" 3 || true
  sleep 1
  local root
  for root in "Android SDK built for x86" "sdk_gphone_x86" "sdk_gphone64_x86_64" "Internal storage"; do
    if python3 "$UI" has_text "$root" 2; then
      tap_text "$root" 2 || true
      sleep 1
      break
    fi
  done
  tap_text "Download" 5 || true
  sleep 1
  python3 "$UI" has_text "$target" 5
}

open_settings_home() {
  "$ADB" shell am start -S -W -n "$SETTINGS" > "$OUT/start-settings.log" 2>&1 || true
  sleep 2
}

open_languages_screen() {
  if python3 "$UI" has_text "Import resource file" 3; then
    return 0
  fi
  open_settings_home
  tap_text "Languages & Models" 10 || fail "Languages & Models not found"
  sleep 1
  if python3 "$UI" has_text "Import resource file" 5; then
    return 0
  fi
  scroll_find "Import resource file" || fail "Import resource file not found"
}

open_resource_picker() {
  open_languages_screen || fail "Languages & Models screen not found"
  tap_text "Import resource file" 10 || fail "Import resource file button not found"
  sleep 2
}

check_last_picker_type() {
  local expected="$1" label="$2"
  local line
  line=$("$ADB" logcat -d -v brief 2>/dev/null | tr -d '\r' | grep "OPEN_DOCUMENT" | grep "PickActivity" | tail -n 1)
  echo "$label picker intent: $line"
  if ! echo "$line" | grep -Fq "typ=$expected "; then
    fail "$label picker used the wrong type (expected $expected): $line"
  fi
}

open_picker_direct() {
  local type="$1" label="$2"
  "$ADB" shell am start -W -a android.intent.action.OPEN_DOCUMENT -c android.intent.category.OPENABLE -t "'$type'" --eu android.provider.extra.INITIAL_URI "content://com.android.providers.downloads.documents/root/downloads" > "$OUT/start-picker-$label.log" 2>&1 || true
  sleep 2
}

check_picker_file() {
  local name="$1" expected="$2" label="$3"
  local found=0
  for i in 1 2 3 4 5; do
    if python3 "$UI" has_text "$name" 2; then
      found=1
      break
    fi
    "$ADB" shell input swipe 720 2400 720 1200 300
    sleep 1
  done
  if [ "$found" != "1" ]; then
    open_downloads_root "$name" || fail "$name not found in the $label picker"
  fi
  local state
  state=$(python3 "$UI" file_state "$name" 5) || state="missing"
  echo "$name state in $label picker: $state"
  if [ "$state" != "$expected" ]; then
    dump_ui "fail-$label-$name"
    screenshot "fail-$label-$name"
    fail "$name is $state in the $label picker (expected $expected)"
  fi
}

get_media_id() {
  local name="$1"
  "$ADB" shell "content query --uri content://media/external/file --projection _id:_display_name --where \"_display_name LIKE '$name'\"" 2>/dev/null | tr -d '\r' | grep -F "$name" | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | head -n 1
}

open_import_activity() {
  local name="$1"
  local id
  id=$(get_media_id "$name")
  [ -n "$id" ] || fail "MediaStore id not found for $name"
  "$ADB" shell am start -W -a android.intent.action.VIEW -d "content://media/external/file/$id" --grant-read-uri-permission -n "$IMPORT_ACTIVITY" > "$OUT/start-import-$name.log" 2>&1 || true
  sleep 2
}

wait_for_import_finish() {
  for i in $(seq 1 20); do
    if ! current_activity | grep -q "ImportResourceActivity"; then
      return 0
    fi
    sleep 1
  done
  fail "ImportResourceActivity did not finish"
}

# Generate the test files.
python3 - "$FILES" <<'PY'
import os
import struct
import sys
import zipfile

out = sys.argv[1]

with open(os.path.join(out, "vocabulary.txt"), "w", encoding="utf-8") as f:
    f.write("zqxbenboard\nqwertyuiop\nasdfghjkl\n")

with open(os.path.join(out, "dynamic.lm"), "wb") as f:
    f.write(b"flue" + bytes(range(256)))

with open(os.path.join(out, "unusable.dat"), "wb") as f:
    f.write(b"\x00\x01\x02\x03" + bytes(range(256)))

with open(os.path.join(out, "test.dict"), "wb") as f:
    f.write(bytes([0x9b, 0xc1, 0x3a, 0xfe]))
    f.write(b"date\x1f2026-12-27\x1fdescription\x1fTest Dictionary\x1flocale\x1fen_US\x1fversion\x1f1\x1f")

with open(os.path.join(out, "voice.bin"), "wb") as f:
    f.write(b"lmgg" + b"\x00" * 64)

with open(os.path.join(out, "model.gguf"), "wb") as f:
    f.write(b"GGUF" + b"\x00" * 64)

theme_txt = """name = "Test Theme"
author = "benboard test"
id = "testtheme"
version = 1
description = "Test theme"

[colors]
primary = "#ffffff"
on_primary = "#000000"
primary_container = "#ffffff"
on_primary_container = "#000000"
inverse_primary = "#ffffff"
secondary = "#ffffff"
on_secondary = "#000000"
secondary_container = "#ffffff"
on_secondary_container = "#000000"
tertiary = "#ffffff"
on_tertiary = "#000000"
tertiary_container = "#ffffff"
on_tertiary_container = "#000000"
background = "#000000"
on_background = "#ffffff"
surface = "#000000"
on_surface = "#ffffff"
surface_variant = "#000000"
on_surface_variant = "#ffffff"
surface_tint = "#ffffff"
inverse_surface = "#ffffff"
inverse_on_surface = "#000000"
error = "#ffffff"
on_error = "#000000"
error_container = "#ffffff"
on_error_container = "#000000"
outline = "#ffffff"
outline_variant = "#ffffff"
scrim = "#000000"
surface_bright = "#000000"
surface_dim = "#000000"
surface_container = "#000000"
surface_container_high = "#000000"
surface_container_highest = "#000000"
surface_container_low = "#000000"
surface_container_lowest = "#000000"
keyboard_surface = "#000000"
keyboard_surface_dim = "#000000"
keyboard_container = "#000000"
keyboard_container_variant = "#000000"
on_keyboard_container = "#ffffff"
keyboard_press = "#ffffff"
keyboard_container_pressed = "#000000"
on_keyboard_container_pressed = "#ffffff"
"""
with zipfile.ZipFile(os.path.join(out, "theme.zip"), "w") as z:
    z.writestr("FUTOKeyboardTheme_Version", struct.pack("<Bq", 1, 0))
    z.writestr("theme.txt", theme_txt)

with zipfile.ZipFile(os.path.join(out, "backup.backup"), "w") as z:
    z.writestr("FUTOKeyboardSettings_CfgExportVersion", struct.pack("<Bq", 1, 0))
    z.writestr("sharedPreferences.json", "{}")
    z.writestr("userdictionary.json", "[]")
    z.writestr("ext/backup-marker.txt", "backup-marker")
PY

# Install the debug build and warm up the keyboard.
"$ADB" uninstall "$PACKAGE" >/dev/null 2>&1 || true
"$ADB" install -r "$DEBUG_APK" > "$OUT/install-debug.log" 2>&1 || fail "debug APK install failed"
enable_ime
warmup_keyboard

# Push the test files to Downloads and index them.
for f in vocabulary.txt dynamic.lm unusable.dat test.dict voice.bin model.gguf theme.zip backup.backup; do
  "$ADB" push "$FILES/$f" "/sdcard/Download/$f" > "$OUT/push-$f.log" 2>&1 || fail "could not push $f"
  "$ADB" shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///sdcard/Download/$f" >/dev/null 2>&1 || true
  "$ADB" shell content call --uri content://media --method scan_file --arg "/sdcard/Download/$f" >/dev/null 2>&1 || true
done
for i in $(seq 1 30); do
  INDEXED=$("$ADB" shell "content query --uri content://media/external/file --projection _display_name --where \"_display_name IN ('vocabulary.txt','dynamic.lm','unusable.dat','test.dict','voice.bin','model.gguf','theme.zip','backup.backup')\"" 2>/dev/null | tr -d '\r' | grep -c "_display_name=")
  if [ "$INDEXED" -ge 8 ]; then
    break
  fi
  sleep 1
done
sleep 1
"$ADB" shell "content query --uri content://media/external/file --projection _id:_display_name --where \"_display_name LIKE 'vocabulary.txt'\"" > "$OUT/media-query.txt" 2>&1 || true

# 1. Import SwiftKey words picker: vocabulary.txt must be selectable.
open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found"
scroll_tap "Personal dictionary" || fail "Personal dictionary not found"
"$ADB" logcat -c >/dev/null 2>&1 || true
tap_text "Import SwiftKey words" 10 || fail "Import SwiftKey words button not found"
sleep 2
check_last_picker_type "*/*" "swiftkey"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_picker_direct "*/*" "swiftkey"
check_picker_file "vocabulary.txt" "enabled" "swiftkey"
screenshot "01-swiftkey-picker-vocabulary"
dump_ui "01-swiftkey-picker-vocabulary"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 2. Import resource file picker: vocabulary.txt and the other import types must be selectable.
open_languages_screen || fail "Languages & Models screen not found"
"$ADB" logcat -c >/dev/null 2>&1 || true
tap_text "Import resource file" 10 || fail "Import resource file button not found"
sleep 2
check_last_picker_type "*/*" "resource"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_picker_direct "*/*" "resource"
for f in vocabulary.txt dynamic.lm unusable.dat test.dict voice.bin model.gguf theme.zip backup.backup; do
  check_picker_file "$f" "enabled" "resource"
done
screenshot "02-resource-picker-files"
dump_ui "02-resource-picker-files"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 3. The other caller of the same helper (Transformer Models > Import from file) must accept vocabulary.txt.
open_settings_home
tap_text "Text Prediction" 10 || fail "Text Prediction not found for model list"
scroll_tap "Transformer Models" || fail "Transformer Models not found"
"$ADB" logcat -c >/dev/null 2>&1 || true
scroll_tap "Import from file" || fail "Import from file button not found"
sleep 2
check_last_picker_type "*/*" "model-list"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_picker_direct "*/*" "model-list"
check_picker_file "vocabulary.txt" "enabled" "model-list"
screenshot "03-model-list-picker-vocabulary"
dump_ui "03-model-list-picker-vocabulary"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 4. vocabulary.txt lands in the SwiftKey word import.
open_import_activity "vocabulary.txt"
python3 "$UI" has_text "Found 3 lines in this file." 20 || fail "vocabulary.txt did not open the SwiftKey word import"
python3 "$UI" has_text "3 usable words." 5 || fail "vocabulary.txt usable word count not shown"
screenshot "04-import-vocabulary"
tap_text "Cancel" 10 || fail "Cancel button not found on SwiftKey word import"
wait_for_import_finish || fail "vocabulary.txt import did not finish"

# 5. A damaged dynamic.lm must say so clearly.
open_import_activity "dynamic.lm"
python3 "$UI" has_text "dynamic.lm" 15 || fail "dynamic.lm message did not mention dynamic.lm"
python3 "$UI" has_text "damaged or from a newer SwiftKey version" 5 || fail "dynamic.lm message did not say it is damaged"
screenshot "05-import-dynamic-lm"
tap_text "Close" 10 || fail "Close button not found on dynamic.lm message"
wait_for_import_finish || fail "dynamic.lm message did not finish"

# 6. An unusable file must say so clearly.
open_import_activity "unusable.dat"
python3 "$UI" has_text "benboard cannot use this file" 15 || fail "unusable file message did not say benboard cannot use it"
python3 "$UI" has_text "vocabulary.txt" 5 || fail "unusable file message did not list vocabulary.txt"
screenshot "06-import-unusable"
tap_text "Cancel" 10 || fail "Cancel button not found on unusable file message"
wait_for_import_finish || fail "unusable file message did not finish"

# 7. A dictionary still imports.
open_import_activity "test.dict"
python3 "$UI" has_text "Import - Dictionary" 15 || fail "test.dict was not detected as a dictionary"
python3 "$UI" has_text "Test Dictionary" 5 || fail "dictionary name not shown"
screenshot "07-import-dictionary"
tap_text "English (US)" 10 || fail "language not found for dictionary import"
wait_for_import_finish || fail "dictionary import did not finish"
"$ADB" shell "run-as $PACKAGE ls -l /sdcard/Android/data/$PACKAGE/files/dictionary_en_US.dict" > "$OUT/dictionary-file.txt" 2>&1 || true
grep -q "dictionary_en_US.dict" "$OUT/dictionary-file.txt" || fail "dictionary file was not copied to app files"

# 8. A voice input model still imports.
open_import_activity "voice.bin"
python3 "$UI" has_text "Import - Voice Input Model" 15 || fail "voice.bin was not detected as a voice input model"
screenshot "08-import-voice"
tap_text "English (US)" 10 || fail "language not found for voice model import"
wait_for_import_finish || fail "voice model import did not finish"
"$ADB" shell "run-as $PACKAGE ls -l /sdcard/Android/data/$PACKAGE/files/voiceinput_en_US.bin" > "$OUT/voice-file.txt" 2>&1 || true
grep -q "voiceinput_en_US.bin" "$OUT/voice-file.txt" || fail "voice model file was not copied to app files"

# 9. A custom theme still imports.
open_import_activity "theme.zip"
python3 "$UI" has_text "Import custom theme" 15 || fail "theme.zip was not detected as a custom theme"
python3 "$UI" has_text "Theme name: Test Theme" 5 || fail "theme name not shown"
screenshot "09-import-theme"
tap_exact "Import" 10 || fail "Import button not found for theme"
wait_for_import_finish || fail "theme import did not finish"
"$ADB" shell "run-as $PACKAGE ls -l files/themes/testtheme.zip" > "$OUT/theme-file.txt" 2>&1 || true
grep -q "testtheme.zip" "$OUT/theme-file.txt" || fail "theme file was not copied to app files"

# 10. A settings backup still imports.
open_import_activity "backup.backup"
python3 "$UI" has_text "Import - Configuration Backup" 15 || fail "backup.backup was not detected as a settings backup"
screenshot "10-import-backup"
tap_exact "Import" 10 || fail "Import button not found for backup"
wait_for_import_finish || fail "backup import did not finish"
"$ADB" shell "run-as $PACKAGE ls -l /sdcard/Android/data/$PACKAGE/files/backup-marker.txt" > "$OUT/backup-marker.txt" 2>&1 || true
grep -q "backup-marker.txt" "$OUT/backup-marker.txt" || fail "backup marker file was not restored"

# 11. A transformer model still imports.
open_import_activity "model.gguf"
python3 "$UI" has_text "Import - Transformer Model" 15 || fail "model.gguf was not detected as a transformer model"
screenshot "11-import-transformer"
tap_text "English (US)" 10 || fail "language not found for transformer model import"
wait_for_import_finish || fail "transformer model import did not finish"
"$ADB" shell "run-as $PACKAGE ls -l files/transformer-models/transformer_en_US.gguf" > "$OUT/transformer-file.txt" 2>&1 || true
grep -q "transformer_en_US.gguf" "$OUT/transformer-file.txt" || fail "transformer model file was not copied to app files"

echo "import picker tests passed"
