# Changelog

benboard's own changes are listed here, newest first. Everything else comes from FUTO Keyboard.

benboard is based on FUTO Keyboard's `master` branch at commit [`d1a27c820`](https://github.com/futo-org/android-keyboard/commit/d1a27c820908d7eccdf2758dea832b0b40c0d2c8) (December 24, 2026).

## 1.2

### Added

- Whole email addresses are imported as words from both SwiftKey files, `vocabulary.txt` and `dynamic.lm`, and counted as usable words on the import screen. An address has to be a single entry in the file; pieces of an address are not joined.
- @names such as `@name` (letters and digits only) are learned as whole words in ordinary text boxes and offered in a side suggestion slot.
- Learned emoji: the keyboard remembers the emoji you pick after a word and offers it in the suggestion bar after you pick it twice. It stays on your phone, is included in backups, and is cleared when you turn off Personalized suggestions.
- New **SwiftKey Light** theme, a light version of the default theme with the same layout and icons. The dark theme is still the default.
- **SwiftKey Auto**, in the Theme list, uses SwiftKey Light in light mode and SwiftKey Dark in dark mode, and changes when the phone's mode changes.

### Fixed

- Typing a whole email address now learns and suggests the whole address instead of the part before the dot. The suggestion appears in a side slot after at least three letters, even when many words start the same way, only taps insert it, and a cut-off address such as "examplename@example" is no longer learned or suggested.
- The import screen no longer says words found in both SwiftKey files are already in your dictionary; they now have their own count, such as "40 words are in both files.". What gets imported has not changed.
- After a very fast import, the screen could stay on the "Adding phrases" progress message although the import had finished.
- With a dark theme on a phone in light mode, the clock and icons at the top of Settings could turn dark after you rotate the phone. They now stay readable, and Settings changes color right away with a theme that follows the phone.
- benboard could keep crashing if its word prediction model file was cut short (for example, if benboard was stopped while first copying it). A short file is now replaced automatically.

## 1.1.1

### Added

- Import SwiftKey phrases made only of its built-in starter words, such as "of the" and "in the", when `dynamic.lm` has a count for them. The starter words themselves are still left out of the word list. If you imported `dynamic.lm` in 1.1, importing it again adds only what's new. The limits count what that import already added, so if it was trimmed to fit, some new phrases may not fit on top of it. Remove the earlier import first, then import again, so the most used phrases get the space.

### Changed

- The import screen's counts now add up. The found counts include everything in the file, followed by starter words left out, skipped entries, phrases left out to fit, entries already imported, and what will be added. Skipped entries say why in plain words, such as punctuation, numbers or emoji.

## 1.1

### Added

- Import SwiftKey's learned phrases from `dynamic.lm` as well as its words from `vocabulary.txt`. The importer reads the words, the phrases of two to four words, and their counts, and adds them to the learned history that benboard uses for next-word predictions. `Import SwiftKey words` now lets you pick both files at once; either file works on its own, and the screen says what the other would add. SwiftKey's 74 built-in starter words are left out.
- Undo and removal take out what was imported from SwiftKey: **Undo import** for the current language, including earlier imports, and **Remove imported SwiftKey words and phrases** for every language. Words are removed from the personal dictionary; imported phrase counts are subtracted from the learned history, so phrases you typed yourself stay.
- Backup and restore include the import record, so undo still works after restoring a backup.

### Changed

- The message that said `dynamic.lm` could not be read is gone. A damaged or older `dynamic.lm` now gets its own message.
- The personal dictionary's removal item is now **Remove imported SwiftKey words and phrases** and shows how many words and phrases were imported.

### Fixed

- Words that are only in your personal dictionary, including imported ones, are now learned the first time you type them. Before, that took a second time.

## 1.0.1

### Added

- On phones where Android leaves the strip below the keyboard to the keyboard app, such as stock Android 13 and later with gesture navigation, tapping it between the comma and period keys types a space. The system's own buttons there still work.

### Fixed

- Live dictation is much less likely to replace words it got right with a short phrase you didn't say. When a later recognition of the same speech loses most of the words on screen, the app tries once more and keeps the words shown if the new result still doesn't fit.
- **Settings > Languages & Models > Import resource file** used to grey out `vocabulary.txt`, so SwiftKey's word list could only be picked from **Personal dictionary**. It now accepts text files too. Files benboard cannot use now say what it can import, and `dynamic.lm` points to `vocabulary.txt`.

## 1.0

The first public release. It contains everything from test versions 1 to 4 below, plus these changes.

### Added

- Signed releases on GitHub, with a new signing key. Test builds have to be uninstalled before installing a release.
- A new logo and app icon.

### Changed

- The app uses benboard's name, links, and artwork in place of FUTO's. The credit to FUTO, the license notices, and FUTO's payment screen are still there.
- The space bar label is larger and centered.
- Tapping Shift steps through off, Shift, and Caps Lock at any speed, so Caps Lock no longer needs a quick double tap.
- When Shift turns on by itself, such as at the start of a sentence, one tap now turns on Caps Lock.
- Dictation uses a faster build of the speech code on phones whose processors support it, which includes most phones from about 2018 on.

### Fixed

- Swipe typing no longer crashes. benboard's earlier test builds were missing the real swipe models.
- A quick slide from the period or comma key no longer starts swipe typing. Sliding left from the period types `!`, and sliding from the comma types a comma.
- Dictation is much less likely to repeat words after a key press.
- Dictation no longer capitalizes words in the middle of a sentence after a pause.
- The app's normal log messages no longer include typed words, key codes, or touch positions.

### Known issues

- Pressing a key while dictating can leave a wrong word, or a few, at that spot.
- Live dictation can occasionally replace words it got right with a short phrase you didn't say, most likely after a pause. With **Settings > Voice Input > Show words while you speak** turned off, your words appear only after you finish speaking.

## Test versions

These came before the first release and were only available as test builds. Measurements describe each version as it was at the time.

### Version 4 (December 25, 2026)

- Added live dictation. Holding the comma key keeps the keyboard open and writes words into the text box as you speak. A **Listening** sign and a **Stop** button appear in the suggestion bar.
- Dictation continues through pauses until you tap **Stop** or hold the comma key again. It also stops after 30 seconds without speech, typing, or new words, and keeps what it has written.
- Added **Settings > Voice Input > Show words while you speak**. Turning it off brings back the voice window, which types everything once you finish. Number and password boxes always use the voice window.
- Live dictation works with the built-in voice model and with imported ones. It needs no new permissions.

### Version 3 (December 25, 2026)

- Added **Import SwiftKey words** in **Settings > Text Prediction > Personal dictionary**. It reads `vocabulary.txt` from SwiftKey's OneDrive backup, shows how many words are new, already known, or skipped, and asks before adding anything.
- Imported words go into the personal dictionary for the current keyboard language, where predictions, autocorrect, and swipe typing can use them. They are marked as imported and left out of the word list given to the language model.
- Added **Undo import** and **Remove imported SwiftKey words**. Both remove only imported words and keep the ones you added yourself.
- The importer reads UTF-8, UTF-16, and Windows-1252 text with any common line ending. It keeps capitals, apostrophes, hyphens, dots inside words, and hashtags. It skips blank lines, comments, numbers, phrases, very long entries, and anything that isn't a word. It strips word counts only when nearly every line has one in the same place.
- SwiftKey's other backup file, `dynamic.lm`, can't be imported. Choosing it shows a message that points to `vocabulary.txt`.

### Version 2 (December 24, 2026)

- Added quick prediction insert, off by default. Pressing space while a prediction is showing inserts the top prediction.
- Added incognito mode. It stops learning from typing, saving clipboard items and screenshots, and adding to recent emoji, and it hides the clipboard suggestion. The suggestion bar turns purple and shows an "Incognito" badge until you turn it off.
- Added clipboard shortcuts. A shortcut is one word, ignores capitals, and stays with the clip if you copy the same text again. Clips with a shortcut don't expire.
- Added buttons to move pinned clips up and down when **Keep pinned clips on top** is on.
- Changed the defaults for new installs to match SwiftKey: clipboard history is on, pinned clips stay on top, unpinned clips expire after an hour, holding space moves the cursor, swiping space changes the language, and holding or swiping backspace deletes whole words.
- The clipboard manager now shows how long clips are kept in hours instead of days.

### Version 1.1 (December 24, 2026)

Sizes and positions adjusted to match SwiftKey on a 1440 × 3120 screen.

- **Height and gaps:** 48.29 dp base row height, 5.7 dp horizontal gaps, 6 dp vertical gaps, and 5 dp of padding at the bottom. That gives letter keys 148 px tall, a 123 px number row, and keys 124 px wide with 20 px between them.
- **Suggestion bar:** 38 dp tall, with no line under the predictions and no extra letter spacing.
- **Text:** regular weight for keys and symbols, a 0.90 size multiplier, and separate sizes for digits, `123`, comma, and period. The space bar label became larger and semibold.
- **Icons:** key icons are 70 px and the microphone is 44 px. The arrow in the suggestion bar is smaller and further left.
- **Enter key:** shows the return arrow where FUTO Keyboard shows a check mark. Search, send, next, and go keep FUTO's icons.
- **Period pop-up:** now has all four choices (`! , . ?`) and starts on the period. The highlight follows your finger. Each column is 132 px wide.
- **Pop-up size:** 317 px tall with the 6 dp gap. The highlight is inset by 2 dp on each side, and the touch areas still fill the column.

### Version 1 (December 24, 2026)

- Added the SwiftKey layout, now the default for English. It has a number row, a symbol on every letter key, and a bottom row of `123`, emoji, comma, space, period, and Enter. Letters are lowercase until you press Shift or Caps Lock.

  ```
  Q% W^ E~ R| T[ Y] U< I> O{ P}
   A@ S# D& F* G- H+ J= K( L)
     Z_ X$ C" V' B: N; M/
  ```

- Added two symbols pages, opened with `123` and then `{&=`:

  ```
  Page 1                 Page 2
  1 2 3 4 5 6 7 8 9 0    £ € ¥ ¢ © ® ™ ~ ¿
  @ # $ & _ - ( ) = %    Tab [ ] { } < > ^ ¡
  {&= " * ' : / ! ? +    123 ` ; ÷ \ | ¦ ¬
  abc , space .          abc space × § ¶ °
  ```

- Added the SwiftKey Dark theme, now the default: `#141414` background, `#232323` keys, white letters and icons, `#777777` key symbols, and `#949494` secondary text.
- Added SwiftKey-style pop-ups for letters, numbers, and the period key. Shift and Enter keep FUTO's pop-ups.
- Added separate Shift icons for off, on, and Caps Lock.
- Changed the defaults for new installs: number row on, long-press symbols on, accented characters off, arrow keys off, key pop-ups on, and a 167 ms long press instead of 300 ms. The long-press slider now moves smoothly instead of in fixed steps.
- Removed the suggestion separators and the pinned microphone button. The middle prediction is always emphasized.
- Gave the app its own name and application ID, `io.github.benstream.benboard`, so it installs alongside FUTO Keyboard. It's built for arm64-v8a only, and FUTO's update check is off.
- Added a GitHub Actions workflow that builds the APK.
- Added the modified-software notice to the README and the app's Settings and Credits screens.

Known differences from SwiftKey: pop-ups are close but not identical in shading and size, accented characters and large key text have no effect on the SwiftKey layout, and there is no light theme.
