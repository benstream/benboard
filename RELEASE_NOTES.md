This is an update to benboard, an Android keyboard with a dark, SwiftKey-style look and live dictation. It imports more of the phrases SwiftKey learned from you, and the import screen's numbers now add up.

**benboard is an unofficial, modified version of [FUTO Keyboard](https://keyboard.futo.tech/).** FUTO made the keyboard underneath, including its predictions, swipe typing, and voice typing. benboard is not affiliated with, endorsed by, or supported by FUTO Holdings, Inc. or Microsoft Corporation.

**If you have benboard 1.0, 1.0.1 or 1.1,** download `benboard.apk` below and install it over the version you have. There's nothing to uninstall, and your settings stay. If you're on 1.0, you also get everything new in [1.0.1](https://github.com/benstream/benboard/releases/tag/benboard-v1.0.1) and [1.1](https://github.com/benstream/benboard/releases/tag/benboard-v1.1).

> [!IMPORTANT]
> **If you imported `dynamic.lm` in 1.1, remove that import first, then import again.** The import limits count what an earlier import already added, so if that import was trimmed to fit, the new phrases may not fit on top of it. Removing takes out the imported words too, so make sure you still have both SwiftKey files. Open **Settings > Text Prediction > Personal dictionary**, choose **Remove imported SwiftKey words and phrases**, then choose **Import SwiftKey words** and pick both files. Words and phrases you typed yourself stay.

## What's new

- **More SwiftKey phrases.** Phrases made only of SwiftKey's built-in common words, such as "of the" and "in the", are now imported. Version 1.1 left them out, so some of the combinations you use most can now appear in next-word predictions.
- **Import numbers that add up.** The import screen now starts with everything in your files and shows what was left out or skipped, why it was skipped, and what will be added.

The [changelog](https://github.com/benstream/benboard/blob/master/CHANGELOG.md) has the full details.

### Importing your files

The first time: if you back up SwiftKey to OneDrive, both files are usually under **Apps > SwiftKey**. Copy them to your phone, then open **Settings > Text Prediction > Personal dictionary > Import SwiftKey words** and pick them. The files are read on your phone; nothing is uploaded.

Large files are trimmed to fit benboard's dictionary, and the screen says how many phrases were left out. A file over 32 MB is refused with a message.

A large import can push out some of the oldest words benboard has learned from you, so export a backup first in **Settings > Miscellaneous > Export configuration**. If you import that backup later, it replaces everything in benboard, including anything added since.

## New to benboard?

The [README](https://github.com/benstream/benboard#readme) shows what it looks like and what it does. You need a 64-bit ARM phone (arm64-v8a) running Android 7.0 or later.

1. Download `benboard.apk` below and open it. If Android asks, allow your browser or file manager to install apps.
2. Open benboard, tap **Open Input Method Settings**, and turn on benboard.
3. Go back to benboard, tap **Switch Input Methods**, and choose benboard.

benboard installs alongside FUTO Keyboard and doesn't replace it.

There are no automatic updates. When a new version comes out, download it from the [Releases page](https://github.com/benstream/benboard/releases) and install it over this one.

## Moving from a test build

Test builds are signed with a different key from releases, so you have to uninstall yours first. That deletes its settings, clipboard history, and learned words, so back them up before you start. If you have benboard 1.0, 1.0.1 or 1.1, skip this section.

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
