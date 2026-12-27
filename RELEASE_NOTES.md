This is a small update to benboard, an Android keyboard with a dark, SwiftKey-style look and live dictation. It makes dictation more reliable and importing files easier.

**benboard is an unofficial, modified version of [FUTO Keyboard](https://keyboard.futo.tech/).** FUTO made the keyboard underneath, including its predictions, swipe typing, and voice typing. benboard is not affiliated with, endorsed by, or supported by FUTO Holdings, Inc. or Microsoft Corporation.

**If you have benboard 1.0,** download `benboard.apk` below and install it over the version you have. There's nothing to uninstall, and your settings stay.

## What's fixed

- **More reliable dictation.** Live dictation is much less likely to replace words it got right with a short phrase you didn't say.
- **`vocabulary.txt` is no longer grayed out.** You can now pick SwiftKey's word list in **Settings > Languages & Models > Import resource file**, as well as in **Personal dictionary**.
- **Clearer import messages.** If benboard can't use a file, it now tells you which kinds it can import.

## What's new

- **More room to tap space.** Tapping the empty bar under the keyboard, anywhere from the comma to the period, now types a space. This works on phones that leave that bar to the keyboard, such as those with standard Android 13 or later and gesture navigation. Samsung phones normally keep that bar for the system. If you use swipe gestures, you may be able to free it: open **Settings > General management > Keyboard** and turn off **Show input method button on navigation bar** and **Show button to hide keyboard**. The names can differ between One UI versions. With those buttons gone, swipe back to hide the keyboard.

The [changelog](https://github.com/benstream/benboard/blob/master/CHANGELOG.md) has the full details.

## New to benboard?

The [README](https://github.com/benstream/benboard#readme) shows what it looks like and what it does. You need a 64-bit ARM phone (arm64-v8a) running Android 7.0 or later.

1. Download `benboard.apk` below and open it. If Android asks, allow your browser or file manager to install apps.
2. Open benboard, tap **Open Input Method Settings**, and turn on benboard.
3. Go back to benboard, tap **Switch Input Methods**, and choose benboard.

benboard installs alongside FUTO Keyboard and doesn't replace it.

There are no automatic updates. When a new version comes out, download it from the [Releases page](https://github.com/benstream/benboard/releases) and install it over this one.

## Moving from a test build

Test builds are signed with a different key from releases, so you have to uninstall yours first. That deletes its settings, clipboard history, and learned words, so back them up before you start. If you have benboard 1.0, skip this section.

1. In the test build, open **Settings > Miscellaneous > Export configuration** and save the backup file.
2. Uninstall the test build.
3. Install `benboard.apk` from this release and set it up as described above.
4. Open **Settings > Miscellaneous > Import configuration** and pick the backup file. This replaces everything in the new install with the backup.
5. Delete the backup file. It contains your clipboard and personal words.

The backup covers your settings, personal dictionary, clipboard history, learned words, custom themes, and any dictionaries or models you imported.

You only need to do this once. All releases use the same key.

## Known issue

Pressing a key while you're dictating can leave a wrong word, or a few, at that spot. Finish speaking before you type.

## Reporting problems

Open an issue on [benboard's issue page](https://github.com/benstream/benboard/issues) with your phone model, your Android version, and what happened. Please don't report benboard problems to FUTO.

## License

benboard is a modified copy of FUTO Keyboard, Copyright FUTO Holdings, Inc., shared free of charge for non-commercial use under the [FUTO Source First License 1.1-kb](https://github.com/benstream/benboard/blob/master/LICENSE.md). FUTO's notices and payment screen are still in place. The [NOTICE](https://github.com/benstream/benboard/blob/master/NOTICE) for the original Android keyboard code is included.

Swipe typing is powered by FUTO Swipe technology. The FUTO Swipe model weights are Copyright FUTO Holdings, Inc. and are licensed under the [FUTO Model Weights License 1.0](https://huggingface.co/futo-org/futo-swipe/blob/main/LICENSE.md).

Copies of both licenses and the NOTICE are attached to this release.

## Checksum

To check your download, compare it with `benboard.apk.sha256` or with the value at the end of these notes.
