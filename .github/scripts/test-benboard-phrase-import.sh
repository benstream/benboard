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
OUT="phrase-import-test"
UI=".github/scripts/ui_helper.py"
AVD_NAME="benboard-phrases"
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
"$ADB" logcat -G 16M >/dev/null 2>&1 || true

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

log_mark() {
  "$ADB" shell log -t BENBOARD_LOG "$1" >/dev/null 2>&1 || true
}

log_after_marker() {
  "$ADB" logcat -d -v threadtime 2>/dev/null | awk -v marker="$1" '
    index($0, marker) > 0 { found = 1; buf = ""; next }
    found { buf = buf $0 "\n" }
    END { if (!found) exit 2; printf "%s", buf }
  '
}

type_round_phrase() {
  local word
  clear_text_box
  for word in "$@"; do
    type_word "$word"
    press_space
  done
}

# A slow virtual phone can make the text box answer a key in more than 200 ms, and
# benboard then pauses learning for 10 minutes. Opening the text box again ends that
# pause, so type the same round again only when the log shows learning was skipped.
learning_round() {
  local label="$1"
  shift
  local attempt marker round_log presses
  for attempt in 1 2 3; do
    marker="BENBOARD_ROUND_${label}_attempt${attempt}_$$_${RANDOM}"
    log_mark "$marker"
    "$@"
    sleep 1
    if ! round_log=$(log_after_marker "$marker"); then
      fail "the log was incomplete for $label attempt $attempt: marker missing"
    fi
    echo "$round_log" > "$OUT/$label-attempt$attempt-logcat.txt"
    presses=$(grep -c 'KeyboardState: onPressKey' <<< "$round_log" || true)
    if [ "$presses" -eq 0 ]; then
      fail "the log was incomplete for $label attempt $attempt: no KeyboardState: onPressKey lines"
    fi
    echo "Learning round $label attempt $attempt: $presses key presses in the log"
    if ! grep -q 'Skipping learning due to slow InputConnection' <<< "$round_log"; then
      return 0
    fi
    if [ "$attempt" = "3" ]; then
      fail "learning was paused for $label after 3 tries (Skipping learning due to slow InputConnection)"
    fi
    echo "::warning::Learning was skipped during $label attempt $attempt; reopening the text box and retrying this round" >&2
    "$ADB" shell input keyevent KEYCODE_BACK
    sleep 1
    open_text_box
  done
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

# Generate the made-up SwiftKey files.
python3 - "$FILES" <<'PY'
import os
import struct
import sys

out = sys.argv[1]

with open(os.path.join(out, "vocabulary.txt"), "w", encoding="utf-8") as f:
    f.write("zqxwordone\nzqxwordtwo\nzqxwordthree\n")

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

terms = [""] + starters + [
    "zqxalpha", "zqxbeta", "zqxgamma", "zqxdelta",
    "zqxepsilon", "zqxzeta", "zqxeta", "zqxwordone",
    "zqxbad!", "12345", "zqx😀",
]
tree = [
    ("zqxalpha", 40, [("zqxbeta", 30, [("zqxgamma", 20, [("zqxdelta", 10, [("zqxepsilon", 5, [])])])])]),
    ("zqxepsilon", 25, [("zqxzeta", 20, [("zqxeta", 15, [])])]),
    ("zqxgamma", 18, [("zqxdelta", 25, [])]),
    ("zqxwordone", 12, [("zqxalpha", 0, [])]),
    ("starteraa", 15, [("zqxalpha", 15, [])]),
    ("starterab", 7, [("starterac", 7, [])]),
    ("zqxbad!", 5, [("zqxalpha", 5, [])]),
    ("12345", 5, [("zqxalpha", 5, [])]),
    ("zqx😀", 5, [("zqxalpha", 5, [])]),
]
write_model("dynamic.lm", terms, tree)

# undo.lm: a bigram whose entry is also the parent of a typed trigram.
undo_terms = [""] + starters + ["zqxa", "zqxb", "zqxc", "zqxd", "zqxe"]
write_model("undo.lm", undo_terms, [("zqxb", 30, [("zqxa", 30, [])]),
    ("starteraa", 12, [("starterab", 12, [("zqxa", 12, [])])])])

# typed.lm: just the words used by the typed phrases in the cleanup test.
write_model("typed.lm", [""] + starters + ["zqxa", "zqxb", "zqxc", "zqxd", "zqxe"], [])

# full.lm: more words than the importer keeps, with bigrams and trigrams.
def full_word(i):
    letters = []
    n = i - 1
    for _ in range(4):
        letters.append(chr(ord("a") + (n % 26)))
        n //= 26
    return "w" + "".join(reversed(letters))

full_words = [full_word(i) for i in range(1, 6501)]
full_tree = []
for i in range(1, 6501):
    children = []
    if i < 6500:
        grandchildren = []
        if i < 5999:
            grandchildren.append((full_word(i + 2), 100, []))
        children.append((full_word(i + 1), 10000 - i, grandchildren))
    full_tree.append((full_word(i), 1, children))
write_model("full.lm", [""] + starters + full_words, full_tree)

# large.lm: enough phrases to pass the history's 30,000 entries per length on the old caps.
large_words = ["w%04d" % i for i in range(1, 5001)]
large_bigrams = {}
for i in range(1, 4997):
    for d in (1, 2, 3, 4):
        large_bigrams.setdefault(i, []).append(i + d)
large_trigrams = {}
for i in range(1, 4999):
    for t in ((i, i + 1, i + 2), (i, i + 2, i + 3), (i, i + 3, i + 4)):
        large_trigrams.setdefault((t[0], t[1]), []).append(t[2])
large_quads = {}
for i in range(1, 4998):
    for q in ((i, i + 1, i + 2, i + 3), (i, i + 1, i + 2, i + 4), (i, i + 2, i + 3, i + 4)):
        large_quads.setdefault((q[0], q[1], q[2]), []).append(q[3])
large_tree = []
for i in range(1, 5001):
    children = []
    for b in sorted(large_bigrams.get(i, [])):
        grandchildren = []
        for e in sorted(large_trigrams.get((i, b), [])):
            great = [(large_words[f - 1], 2, []) for f in sorted(large_quads.get((i, b, e), []))]
            grandchildren.append((large_words[e - 1], 2, great))
        children.append((large_words[b - 1], 2, grandchildren))
    large_tree.append((large_words[i - 1], 1, children))
write_model("large.lm", [""] + starters + large_words, large_tree)

# upgrade.lm: a model whose 1.1 import recorded a starter-only bigram as a
# context entry, plus a new starter-only phrase and a learned bigram.
upgrade_terms = [""] + starters + ["zqxupone", "zqxuptwo", "zqxupthree"]
upgrade_tree = [
    ("starteraa", 20, [("starterab", 20, [("zqxupone", 12, [])])]),
    ("starterac", 8, [("starterad", 8, [])]),
    ("zqxupone", 20, [("zqxuptwo", 20, [])]),
]
write_model("upgrade.lm", upgrade_terms, upgrade_tree)

# seed.lm: the entries a 1.1 import of upgrade.lm would have put in the
# history dictionary and personal dictionary.
seed_tree = [
    ("starteraa", 20, [("starterab", 12, [("zqxupone", 12, [])])]),
    ("zqxupone", 20, [("zqxuptwo", 20, [])]),
]
write_model("seed.lm", upgrade_terms, seed_tree)

import json
upgrade_record = {
    "version": 1,
    "locale": "en_US",
    "entries": [
        {"words": ["zqxupone"], "count": 20},
        {"words": ["zqxuptwo"], "count": 20},
        {"words": ["starteraa"], "count": 20},
        {"words": ["starterab"], "count": 1},
        {"words": ["zqxupone", "zqxuptwo"], "count": 20},
        {"words": ["starteraa", "starterab", "zqxupone"], "count": 12},
        {"words": ["starteraa", "starterab"], "count": 12, "context": True},
    ],
}
with open(os.path.join(out, "upgrade-record.json"), "w", encoding="utf-8") as f:
    json.dump(upgrade_record, f)

with open(os.path.join(out, "damaged.lm"), "wb") as f:
    f.write(b"flue" + bytes(range(64)))

with open(os.path.join(out, "old.lm"), "w", encoding="utf-8") as f:
    f.write("Dynamic language model created in DynamicTermModel\n")
PY

# Install the debug build and warm up the keyboard.
"$ADB" uninstall "$PACKAGE" >/dev/null 2>&1 || true
"$ADB" install -r "$DEBUG_APK" > "$OUT/install-debug.log" 2>&1 || fail "debug APK install failed"
enable_ime
warmup_keyboard

# Copy the test files into the app's own internal files folder through run-as,
# so the import activity can read them without a DocumentsUI picker tap.
APP_FILES="/data/data/$PACKAGE/files"
"$ADB" shell "run-as $PACKAGE mkdir -p $APP_FILES" >/dev/null 2>&1 || true
for f in vocabulary.txt dynamic.lm damaged.lm old.lm undo.lm full.lm typed.lm large.lm; do
  "$ADB" shell "run-as $PACKAGE sh -c 'cat > $APP_FILES/$f'" < "$FILES/$f" > "$OUT/push-$f.log" 2>&1 || fail "could not push $f"
done
sleep 1

# Turn off auto-correction so the made-up context words are committed as typed.
disable_autocorrection

# 1. Before import: the made-up phrases are not predicted.
open_text_box
clear_text_box
type_word "zqxalpha"
press_space
sleep 2
screenshot "01-before-import-zqxalpha"
assert_no_slot_any "zqxalpha" "zqxbeta" "before-import"
clear_text_box
type_word "zqxgamma"
press_space
sleep 2
screenshot "02-before-import-zqxgamma"
assert_no_slot_any "zqxgamma" "zqxdelta" "before-import"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 2. Import vocabulary.txt and dynamic.lm together.
open_personal_dictionary
tap_text "Import SwiftKey words" 10 || fail "Import SwiftKey words button not found"
sleep 2
"$ADB" logcat -d -v threadtime > "$OUT/picker-logcat.txt" 2>&1 || true
grep -q "allowMultiple=true" "$OUT/picker-logcat.txt" || fail "picker was not opened with allowMultiple=true"
echo "picker opened with allowMultiple=true"
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
VOCAB_URI=$(file_uri "vocabulary.txt")
MODEL_URI=$(file_uri "dynamic.lm")
open_import_activity "$VOCAB_URI" "$MODEL_URI"
python3 "$UI" has_text "Found 3 lines in this file." 20 || fail "vocabulary.txt line count not shown"
python3 "$UI" has_text "3 usable words." 5 || fail "vocabulary.txt usable word count not shown"
python3 "$UI" has_text "Found 85 words in dynamic.lm." 5 || fail "dynamic.lm word count not shown"
python3 "$UI" has_text "Found 13 phrases in dynamic.lm." 5 || fail "dynamic.lm phrase count not shown"
python3 "$UI" has_text "Left out 74 built-in starter words." 5 || fail "starter words count not shown"
python3 "$UI" has_text "Skipped 3 words (punctuation, numbers or emoji)." 5 || fail "skipped word count not shown"
python3 "$UI" has_text "Skipped 5 phrases (punctuation, numbers, emoji, more than 4 words or no count)." 5 || fail "skipped phrase count not shown"
python3 "$UI" has_text "1 word is already in your dictionary." 5 || fail "duplicate word count not shown"
screenshot "03-import-confirm"
tap_text "Add 10 words and 8 phrases" 10 || fail "confirm button not found"
python3 "$UI" has_text "Added 10 words." 30 || fail "added word count not shown"
python3 "$UI" has_text "Added 8 phrases." 5 || fail "added phrase count not shown"
screenshot "04-import-done"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1

# 3. After import: the imported phrases are predicted.
open_text_box
clear_text_box
type_word "zqxalpha"
press_space
sleep 2
screenshot "05-after-import-zqxalpha"
assert_slot_contains "zqxalpha" 2 "zqxbeta" "after-import"
clear_text_box
type_word "zqxepsilon"
press_space
type_word "zqxzeta"
press_space
sleep 2
screenshot "06-after-import-trigram"
assert_slot_contains "zqxepsilon zqxzeta" 2 "zqxeta" "after-import-trigram"
clear_text_box
type_word "zqxgamma"
press_space
sleep 2
screenshot "07-after-import-zqxgamma"
assert_slot_contains "zqxgamma" 2 "zqxdelta" "after-import"
clear_text_box
type_word "starterab"
press_space
sleep 2
screenshot "07b-after-import-starterab"
assert_slot_contains "starterab" 2 "starterac" "after-import-starter-only"
clear_text_box

# 4. Typing the phrase strengthens it and keeps it predicted. Learning only runs
# while auto-correction is on, so turn it back on for the typing.
set_autocorrection true
open_text_box
for i in 1 2 3; do
  learning_round "typing-phrase-$i" type_round_phrase zqxwordone zqxgamma zqxdelta
done
sleep 1
TYPED_PHRASE=$(read_text_box)
echo "typed phrase: [$TYPED_PHRASE]"
printf '%s' "$TYPED_PHRASE" | grep -q "zqxdelta" || fail "typed phrase was not committed as typed: [$TYPED_PHRASE]"
# Close the text box so the IME finishes input and flushes its learned counts to disk
# before the settings screen force-stops the app.
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
set_autocorrection false
open_text_box
clear_text_box
type_word "zqxgamma"
press_space
sleep 2
screenshot "08-after-typing-phrase"
assert_slot_contains "zqxgamma" 2 "zqxdelta" "after-typing-phrase"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 5. Export a backup and check it includes the import record and learned history.
open_settings_home
scroll_tap "Miscellaneous" || fail "Miscellaneous not found"
tap_text "Export configuration" || fail "Export configuration not found"
tap_exact "Save" 20 || fail "Save button not found in export picker"
sleep 8
screenshot "09-exported"
BACKUP_PATH=$("$ADB" shell 'ls /sdcard/Download/*.backup /sdcard/Documents/*.backup /sdcard/*.backup 2>/dev/null' | tr -d '\r' | head -n 1)
if [ -z "$BACKUP_PATH" ]; then
  BACKUP_PATH=$("$ADB" shell 'find /sdcard -name "*.backup" 2>/dev/null' | tr -d '\r' | head -n 1)
fi
[ -n "$BACKUP_PATH" ] || fail "backup file not found on device"
BACKUP_NAME=$(basename "$BACKUP_PATH")
echo "exported backup: $BACKUP_PATH"
"$ADB" pull "$BACKUP_PATH" "$OUT/backup.zip" > "$OUT/pull-backup.log" 2>&1 || fail "could not pull backup"
unzip -l "$OUT/backup.zip" > "$OUT/backup-contents.txt"
grep -q "swiftkeyimport/en_us.json" "$OUT/backup-contents.txt" || fail "backup missing the SwiftKey import record"
grep -q "userdict/UserHistoryDictionary.en_US.dict/" "$OUT/backup-contents.txt" || fail "backup missing the learned history"
echo "backup contains the SwiftKey import record and learned history"

# 6. Remove imported words and phrases.
open_personal_dictionary
python3 "$UI" has_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not found"
python3 "$UI" has_text "10 words, 8 phrases" 5 || fail "remove menu counts not shown"
screenshot "10-remove-menu"
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not clickable"
tap_exact "Remove" 10 || fail "Remove confirm button not found"
sleep 2
screenshot "11-after-remove"
if python3 "$UI" has_text "Remove imported SwiftKey words and phrases" 2; then
  fail "remove menu item still shown after removing"
fi

# 7. After removal: the imported bigram is gone, the typed one stays.
open_text_box
clear_text_box
type_word "zqxalpha"
press_space
sleep 2
screenshot "12-after-undo-zqxalpha"
assert_no_slot_any "zqxalpha" "zqxbeta" "after-undo"
clear_text_box
type_word "zqxgamma"
press_space
sleep 2
screenshot "13-after-undo-zqxgamma"
assert_any_slot_contains "zqxgamma" "zqxdelta" "after-undo-typed"
clear_text_box
type_word "starterab"
press_space
sleep 2
screenshot "13b-after-undo-starterab"
assert_no_slot_any "starterab" "starterac" "after-undo-starter-only"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 8. Restore the backup and check the imported phrases come back.
"$ADB" shell "content query --uri content://media/external/file --projection _id:_display_name --where \"_display_name LIKE 'benboardSettings%'\"" > "$OUT/media-query.txt" 2>&1 || true
MEDIA_ID=$(tr -d '\r' < "$OUT/media-query.txt" | grep -F "$BACKUP_NAME" | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | head -n 1)
[ -n "$MEDIA_ID" ] || fail "backup file not found in MediaStore"
"$ADB" shell am start -W -a android.intent.action.VIEW -d "content://media/external/file/$MEDIA_ID" --grant-read-uri-permission -n "$PACKAGE/org.futo.inputmethod.latin.uix.ImportResourceActivity" > "$OUT/start-restore.log" 2>&1 || true
tap_exact "Import" 20 || fail "Import confirm button not found for the backup"
sleep 10
screenshot "14-restored"
open_personal_dictionary
python3 "$UI" has_text "10 words, 8 phrases" 10 || fail "import record not restored from backup"
screenshot "15-restored-remove-menu"
open_text_box
clear_text_box
type_word "zqxalpha"
press_space
sleep 2
screenshot "16-restored-zqxalpha"
assert_slot_contains "zqxalpha" 2 "zqxbeta" "after-restore"
clear_text_box
type_word "starterab"
press_space
sleep 2
screenshot "16b-restored-starterab"
assert_slot_contains "starterab" 2 "starterac" "after-restore-starter-only"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 9. Either file alone works and says what the other would add.
open_personal_dictionary
open_import_activity "$(file_uri "vocabulary.txt")"
python3 "$UI" has_text "Found 3 lines in this file." 20 || fail "vocabulary.txt alone did not open the import"
python3 "$UI" has_text "3 usable words." 5 || fail "vocabulary.txt alone usable word count not shown"
python3 "$UI" has_text "dynamic.lm from the same OneDrive folder would also add the phrases SwiftKey learned, for next-word predictions." 5 || fail "missing dynamic.lm hint"
screenshot "17-hint-model"
tap_text "Cancel" 10 || fail "Cancel button not found"
sleep 1
open_import_activity "$(file_uri "dynamic.lm")"
python3 "$UI" has_text "Found 85 words in dynamic.lm." 20 || fail "dynamic.lm alone did not open the import"
python3 "$UI" has_text "Found 13 phrases in dynamic.lm." 5 || fail "dynamic.lm alone phrase count not shown"
python3 "$UI" has_text "vocabulary.txt from the same OneDrive folder would also add the words SwiftKey learned." 5 || fail "missing vocabulary.txt hint"
screenshot "18-hint-vocabulary"
tap_text "Cancel" 10 || fail "Cancel button not found"
sleep 1

# 10. Damaged and older models get clear messages.
open_import_activity "$(file_uri "damaged.lm")"
python3 "$UI" has_text "This dynamic.lm file is damaged or from a newer SwiftKey version." 15 || fail "damaged model message not shown"
screenshot "19-damaged-model"
tap_text "Close" 10 || fail "Close button not found"
sleep 1
open_import_activity "$(file_uri "old.lm")"
python3 "$UI" has_text "This is an older SwiftKey typing model that benboard cannot read." 15 || fail "old model message not shown"
screenshot "20-old-model"
tap_text "Close" 10 || fail "Close button not found"
sleep 1

# 11. Undo keeps a typed phrase that sits below an imported phrase.
open_personal_dictionary
open_import_activity "$(file_uri "undo.lm")"
python3 "$UI" has_text "Found 79 words in dynamic.lm." 20 || fail "undo.lm word count not shown"
python3 "$UI" has_text "Found 3 phrases in dynamic.lm." 5 || fail "undo.lm phrase count not shown"
tap_text "Add 5 words and 3 phrases" 10 || fail "undo.lm confirm button not found"
python3 "$UI" has_text "Added 5 words." 30 || fail "undo.lm words not added"
python3 "$UI" has_text "Added 3 phrases." 5 || fail "undo.lm phrases not added"
tap_text "Undo import" 10 || fail "undo import button not found"
python3 "$UI" has_text "Remove imported words and phrases?" 10 || fail "undo confirm dialog not shown"
tap_low "Undo import" 10 || fail "undo confirm button not found"
python3 "$UI" has_text "Removed 15 imported words." 20 || fail "undo removed word count not shown"
python3 "$UI" has_text "Removed 11 imported phrases." 5 || fail "undo removed phrase count does not match the menu"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
open_import_activity "$(file_uri "undo.lm")"
python3 "$UI" has_text "Found 79 words in dynamic.lm." 20 || fail "undo.lm word count not shown"
python3 "$UI" has_text "Found 3 phrases in dynamic.lm." 5 || fail "undo.lm phrase count not shown"
tap_text "Add 5 words and 3 phrases" 10 || fail "undo.lm confirm button not found"
python3 "$UI" has_text "Added 5 words." 30 || fail "undo.lm words not added"
python3 "$UI" has_text "Added 3 phrases." 5 || fail "undo.lm phrases not added"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
set_autocorrection true
open_text_box
for i in 1 2 3 4 5 6 7 8; do
  learning_round "undo-qxe-$i" type_round_phrase zqxwordone zqxe zqxb zqxd
done
for i in 1 2 3; do
  learning_round "undo-qxa-$i" type_round_phrase zqxwordone zqxa zqxb zqxc
done
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
set_autocorrection false
open_text_box
clear_text_box
type_word "zqxa"
press_space
type_word "zqxb"
press_space
sleep 2
screenshot "21-typed-trigram-before-undo"
assert_slot_contains "zqxa zqxb" 2 "zqxc" "typed-trigram-before-undo"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_personal_dictionary
python3 "$UI" has_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not found"
python3 "$UI" has_text "5 words, 3 phrases" 5 || fail "undo.lm remove menu counts not shown"
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not clickable"
tap_exact "Remove" 10 || fail "Remove confirm button not found"
sleep 2
open_text_box
clear_text_box
type_word "zqxa"
press_space
type_word "zqxb"
press_space
sleep 2
screenshot "22-typed-trigram-after-undo"
assert_slot_contains "zqxa zqxb" 2 "zqxc" "typed-trigram-after-undo"
clear_text_box
type_word "zqxb"
press_space
sleep 2
screenshot "23-imported-bigram-gone"
assert_no_slot_any "zqxb" "zqxa" "imported-bigram-gone"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 12. A full-size model keeps typed words through import and undo.
set_autocorrection true
open_text_box
for i in 1 2 3 4 5; do
  learning_round "typed-word-full-$i" type_round_phrase hello world
done
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
set_autocorrection false
open_text_box
clear_text_box
type_word "hello"
press_space
sleep 2
screenshot "24-typed-word-before-full-import"
assert_any_slot_contains "hello" "world" "typed-word-before-full-import"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_personal_dictionary
open_import_activity "$(file_uri "full.lm")"
python3 "$UI" has_text "Found 6574 words in dynamic.lm." 30 || fail "full.lm word count not shown"
python3 "$UI" has_text "Found 12497 phrases in dynamic.lm." 5 || fail "full.lm phrase count not shown"
python3 "$UI" has_text "Left out 500 phrases to fit benboard's dictionary." 5 || fail "full.lm left-out count not shown"
screenshot "25-full-import-confirm"
FULL_START=$(date +%s)
tap_text "Add 6500 words and 11997 phrases" 10 || fail "full.lm confirm button not found"
python3 "$UI" has_text "Added 6500 words." 180 || fail "full.lm words not added"
python3 "$UI" has_text "Added 11997 phrases." 30 || fail "full.lm phrases not added"
FULL_END=$(date +%s)
echo "full-size import took $((FULL_END - FULL_START)) seconds"
screenshot "26-full-import-done"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
open_text_box
clear_text_box
type_word "hello"
press_space
sleep 2
screenshot "27-typed-word-after-full-import"
assert_any_slot_contains "hello" "world" "typed-word-after-full-import"
clear_text_box
type_word "waaaa"
press_space
sleep 2
screenshot "28-imported-bigram-after-full-import"
assert_slot_contains "waaaa" 2 "waaab" "imported-bigram-after-full-import"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_personal_dictionary
python3 "$UI" has_text "6500 words, 11997 phrases" 15 || fail "full.lm remove menu counts not shown"
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not clickable"
tap_exact "Remove" 10 || fail "Remove confirm button not found"
sleep 3
open_text_box
clear_text_box
type_word "hello"
press_space
sleep 2
screenshot "29-typed-word-after-full-undo"
assert_any_slot_contains "hello" "world" "typed-word-after-full-undo"
clear_text_box
type_word "waaaa"
press_space
sleep 2
screenshot "30-imported-bigram-after-full-undo"
assert_no_slot_any "waaaa" "waaab" "imported-bigram-after-full-undo"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 13. A large import and a cleanup keep a typed phrase whose parent is a placeholder.
open_personal_dictionary
open_import_activity "$(file_uri "typed.lm")"
python3 "$UI" has_text "Found 79 words in dynamic.lm." 20 || fail "typed.lm word count not shown"
tap_text "Add 5 words" 10 || fail "typed.lm confirm button not found"
python3 "$UI" has_text "Added 5 words." 30 || fail "typed.lm words not added"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
set_autocorrection true
open_text_box
for i in 1 2 3 4 5 6 7 8; do
  learning_round "large-qxe-$i" type_round_phrase hello zqxe zqxb zqxd
done
for i in 1 2 3; do
  learning_round "large-qxa-$i" type_round_phrase hello zqxa zqxb zqxc
done
"$ADB" shell input keyevent KEYCODE_BACK
sleep 8
set_autocorrection false
open_text_box
clear_text_box
type_word "zqxa"
press_space
type_word "zqxb"
press_space
sleep 2
screenshot "31-typed-trigram-before-large-import"
assert_slot_contains "zqxa zqxb" 2 "zqxc" "typed-trigram-before-large-import"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_personal_dictionary
open_import_activity "$(file_uri "large.lm")"
python3 "$UI" has_text "Found 5074 words in dynamic.lm." 30 || fail "large.lm word count not shown"
python3 "$UI" has_text "Found 49960 phrases in dynamic.lm." 5 || fail "large.lm phrase count not shown"
python3 "$UI" has_text "Left out 28533 phrases to fit benboard's dictionary." 5 || fail "large.lm left-out count not shown"
screenshot "32-large-import-confirm"
LARGE_START=$(date +%s)
tap_text "Add 5000 words and 21427 phrases" 10 || fail "large.lm confirm button not found"
python3 "$UI" has_text "Added 5000 words." 300 || fail "large.lm words not added"
python3 "$UI" has_text "Added 21427 phrases." 60 || fail "large.lm phrases not added"
LARGE_END=$(date +%s)
echo "large import took $((LARGE_END - LARGE_START)) seconds"
screenshot "33-large-import-done"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
# Move the emulator clock forward so the next save runs the time-based cleanup.
"$ADB" root > "$OUT/adb-root.log" 2>&1 || true
sleep 3
"$ADB" wait-for-device
NEW_EPOCH=$(( $(date +%s) + 10800 ))
POSIX_TIME=$(date -u -d '+3 hours' '+%m%d%H%M%Y.%S')
"$ADB" shell "date -u $POSIX_TIME" > "$OUT/clock-set.log" 2>&1 || true
NOW=$("$ADB" shell date +%s | tr -d '\r')
if [ "${NOW:-0}" -lt "$NEW_EPOCH" ]; then
  "$ADB" shell "date $POSIX_TIME" >> "$OUT/clock-set.log" 2>&1 || true
  NOW=$("$ADB" shell date +%s | tr -d '\r')
fi
echo "emulator clock now ${NOW:-unknown}, wanted at least $NEW_EPOCH"
[ "${NOW:-0}" -ge "$NEW_EPOCH" ] || fail "could not move the emulator clock forward"
open_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 10
open_text_box
clear_text_box
type_word "zqxa"
press_space
type_word "zqxb"
press_space
sleep 2
screenshot "34-typed-trigram-after-cleanup"
assert_slot_contains "zqxa zqxb" 2 "zqxc" "typed-trigram-after-cleanup"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1

# 14. A second import on top of a record made by 1.1 adds only the new phrases.
open_personal_dictionary
python3 "$UI" has_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not found after large import"
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "remove menu item not clickable"
tap_exact "Remove" 10 || fail "Remove confirm button not found"
sleep 3
"$ADB" shell "run-as $PACKAGE mkdir -p $APP_FILES/SwiftKeyImport" >/dev/null 2>&1 || fail "could not create SwiftKeyImport folder"
"$ADB" shell "run-as $PACKAGE sh -c 'cat > $APP_FILES/seed.lm'" < "$FILES/seed.lm" > "$OUT/push-seed-lm.log" 2>&1 || fail "could not push seed.lm"
"$ADB" shell "run-as $PACKAGE sh -c 'cat > $APP_FILES/upgrade.lm'" < "$FILES/upgrade.lm" > "$OUT/push-upgrade-lm.log" 2>&1 || fail "could not push upgrade.lm"
sleep 1
open_personal_dictionary
open_import_activity "$(file_uri "seed.lm")"
python3 "$UI" has_text "Found 77 words in dynamic.lm." 20 || fail "seed.lm word count not shown"
python3 "$UI" has_text "Found 3 phrases in dynamic.lm." 5 || fail "seed.lm phrase count not shown"
tap_text "Add 3 words and 3 phrases" 10 || fail "seed.lm confirm button not found"
python3 "$UI" has_text "Added 3 words." 30 || fail "seed.lm words not added"
python3 "$UI" has_text "Added 3 phrases." 5 || fail "seed.lm phrases not added"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
"$ADB" shell "run-as $PACKAGE sh -c 'cat > $APP_FILES/SwiftKeyImport/en_us.json'" < "$FILES/upgrade-record.json" > "$OUT/push-upgrade-record.log" 2>&1 || fail "could not push upgrade record"
sleep 1
open_personal_dictionary
open_import_activity "$(file_uri "upgrade.lm")"
python3 "$UI" has_text "Found 77 words in dynamic.lm." 20 || fail "upgrade.lm word count not shown"
python3 "$UI" has_text "Found 4 phrases in dynamic.lm." 5 || fail "upgrade.lm phrase count not shown"
python3 "$UI" has_text "Left out 74 built-in starter words." 5 || fail "upgrade.lm starter count not shown"
python3 "$UI" has_text "3 words are already in your dictionary." 5 || fail "upgrade.lm already-present word count not shown"
python3 "$UI" has_text "2 phrases are already imported." 5 || fail "upgrade.lm already-imported count not shown"
screenshot "35-upgrade-confirm"
tap_text "Add 2 phrases" 10 || fail "upgrade.lm confirm button not found"
python3 "$UI" has_text "Added 2 phrases." 30 || fail "upgrade.lm phrases not added"
screenshot "36-upgrade-done"
tap_exact "Done" 10 || fail "Done button not found"
sleep 1
"$ADB" shell "run-as $PACKAGE cat $APP_FILES/SwiftKeyImport/en_us.json" > "$OUT/upgrade-record-after.json" 2>/dev/null || fail "could not read upgrade record"
python3 - "$OUT/upgrade-record-after.json" <<'PY'
import json, sys
record = json.load(open(sys.argv[1], encoding="utf-8"))
entries = {tuple(e["words"]): (e["count"], bool(e.get("context", False))) for e in record["entries"]}
expected = {
    ("starteraa", "starterab"): (20, False),
    ("starterac", "starterad"): (8, False),
    ("zqxupone", "zqxuptwo"): (20, False),
    ("starteraa", "starterab", "zqxupone"): (12, False),
    ("starteraa",): (20, False),
    ("starterab",): (1, False),
    ("starterac",): (8, False),
    ("starterad",): (1, False),
    ("zqxupone",): (20, False),
    ("zqxuptwo",): (20, False),
}
for key, value in expected.items():
    if entries.get(key) != value:
        raise SystemExit(f"record entry {key} is {entries.get(key)}, expected {value}")
if len(entries) != len(expected):
    raise SystemExit(f"record has {len(entries)} entries, expected {len(expected)}: {sorted(entries)}")
print("upgrade record has the 1.1 entries plus only the new phrases")
PY
open_personal_dictionary
python3 "$UI" has_text "3 words, 4 phrases" 10 || fail "upgrade.lm remove menu counts not shown"
screenshot "37-upgrade-remove-menu"
open_text_box
clear_text_box
type_word "starteraa"
press_space
sleep 2
screenshot "38-upgrade-starteraa"
assert_slot_contains "starteraa" 2 "starterab" "upgrade-starteraa"
clear_text_box
type_word "starterac"
press_space
sleep 2
screenshot "39-upgrade-starterac"
assert_slot_contains "starterac" 2 "starterad" "upgrade-starterac"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
open_personal_dictionary
tap_text "Remove imported SwiftKey words and phrases" 10 || fail "upgrade remove menu item not clickable"
tap_exact "Remove" 10 || fail "Remove confirm button not found"
sleep 3
open_text_box
clear_text_box
type_word "starteraa"
press_space
sleep 2
screenshot "41-upgrade-after-remove-starteraa"
assert_no_slot_any "starteraa" "starterab" "upgrade-after-remove-starteraa"
clear_text_box
type_word "starterac"
press_space
sleep 2
screenshot "42-upgrade-after-remove-starterac"
assert_no_slot_any "starterac" "starterad" "upgrade-after-remove-starterac"
clear_text_box
"$ADB" shell input keyevent KEYCODE_BACK
sleep 1
RECORD_STATE=$("$ADB" shell "run-as $PACKAGE sh -c 'test -f $APP_FILES/SwiftKeyImport/en_us.json && echo exists || echo missing'" 2>/dev/null | tr -d '\r')
[ "$RECORD_STATE" = "missing" ] || fail "upgrade record still exists after removal: $RECORD_STATE"
echo "upgrade record removed"

echo "phrase import tests passed"
