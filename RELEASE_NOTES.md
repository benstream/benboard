This is an update to benboard, an Android keyboard with a SwiftKey-style look and live dictation. It adds a light theme and a theme that follows your phone, learns the email addresses and @names you type, remembers the emoji you pick after a word, and counts your imported words more clearly.

**benboard is an unofficial, modified version of [FUTO Keyboard](https://keyboard.futo.tech/).** FUTO made the keyboard underneath, including its predictions, swipe typing, and voice typing. benboard is not affiliated with, endorsed by, or supported by FUTO Holdings, Inc. or Microsoft Corporation.

**If you have benboard 1.0, 1.0.1, 1.1 or 1.1.1,** download `benboard.apk` below and install it over the version you have. There's nothing to uninstall, and your settings stay. You also get everything new in the releases after the one you have: [1.0.1](https://github.com/benstream/benboard/releases/tag/benboard-v1.0.1), [1.1](https://github.com/benstream/benboard/releases/tag/benboard-v1.1) and [1.1.1](https://github.com/benstream/benboard/releases/tag/benboard-v1.1.1).

> [!IMPORTANT]
> **If you imported your SwiftKey files before 1.2, import them again to add your email addresses.** Earlier versions skipped addresses in `vocabulary.txt` and `dynamic.lm`. Open **Settings > Text Prediction > Personal dictionary > Import SwiftKey words** and pick the same files. If you last imported `dynamic.lm` in 1.1, choose **Remove imported SwiftKey words and phrases** first, then import both files again: version 1.1.1 added phrases made only of common words, such as "of the", and they may not fit on top of your 1.1 import. Make sure you still have both files before you remove anything. Otherwise there's nothing to remove first, and nothing you already imported is added twice. Words and phrases you typed yourself are kept.

## What's new

- **Whole email addresses.** When you type an email address such as `name@example.com`, benboard keeps it whole and learns it as one word. In ordinary text boxes it is offered in a side slot of the suggestion bar after three letters, and only a tap puts it in: space and punctuation leave what you typed alone. A cut-off address such as `name@example` is no longer learned or suggested.
- **@names.** A name typed after `@` is learned whole and offered in the side slot after three letters. Only a tap puts it in.
- **Addresses from your SwiftKey files.** Whole email addresses in `vocabulary.txt` and `dynamic.lm` are imported with your other words and offered the same way. An address has to be a whole entry in the file.
- **Emoji you pick.** Pick the same emoji after a word twice and benboard offers it beside that word in the suggestion bar. Only a tap puts it in. It stays on your phone, is included in backups, and is cleared when you turn off **Personalized suggestions**.
- **SwiftKey Light and SwiftKey Auto themes.** SwiftKey Light is a light version of the default look. SwiftKey Auto uses SwiftKey Light in light mode and SwiftKey Dark in dark mode, and changes when the phone's mode changes. Pick them in **Settings > Theme**. SwiftKey Dark is still the default.

## What's fixed

- **A crash when the prediction file was cut short.** benboard could keep crashing if its word prediction file was cut short (for example, if benboard was stopped while setting up the file on first use). This version repairs the file by itself, so there's nothing to reinstall.
- **Settings after you turn the phone.** With a dark theme on a phone in light mode, the clock and icons at the top of Settings could turn dark and become hard to read. They now stay readable. Settings also changes color right away with a theme that follows your phone.
- **Import counts that add up.** Words found in both SwiftKey files now have their own count instead of being called already in your dictionary.
- **A finished import stays finished.** A very fast import could leave the screen on "Adding phrases…" after the import had finished. If that happened to you in 1.1 or 1.1.1, your phrases were most likely already saved.

### About email addresses and @names

Addresses and @names are kept on your phone, with nothing learned in password boxes. In ordinary text boxes, benboard adds a space after a full stop, so an address with a dot before the @, such as `first.last@example.com`, is split and not learned. It is learned when you type it in an email box or import it. An address typed straight after a full stop and a space is not learned.

A name after `@` can have letters and digits. Names with an underscore, a hyphen or a dot in them, and names followed straight away by punctuation, are not learned. Web addresses such as `example.com` are still not learned as a whole.

### Importing your files

The first time: if you back up SwiftKey to OneDrive, both files are usually under **Apps > SwiftKey**. Copy them to your phone, then open **Settings > Text Prediction > Personal dictionary > Import SwiftKey words** and pick them. The files are read on your phone; nothing is uploaded.

Large files are trimmed to fit benboard's dictionary, and the screen says how many phrases were left out. A file over 32 MB is refused with a message.

A large import can push out some of the oldest words benboard has learned from you, so export a backup first in **Settings > Miscellaneous > Export configuration**. If you import that backup later, it replaces everything in benboard, including anything added since.

The [changelog](https://github.com/benstream/benboard/blob/master/CHANGELOG.md) has the full details.

## New to benboard?

The [README](https://github.com/benstream/benboard#readme) shows what it looks like and what it does. You need a 64-bit ARM phone (arm64-v8a) running Android 7.0 or later.

1. Download `benboard.apk` below and open it. If Android asks, allow your browser or file manager to install apps.
2. Open benboard, tap **Open Input Method Settings**, and turn on benboard.
3. Go back to benboard, tap **Switch Input Methods**, and choose benboard.

benboard installs alongside FUTO Keyboard and doesn't replace it.

There are no automatic updates. When a new version comes out, download it from the [Releases page](https://github.com/benstream/benboard/releases) and install it over this one.

## Moving from a test build

Test builds are signed with a different key from releases, so you have to uninstall yours first. That deletes its settings, clipboard history, and learned words, so back them up before you start. If you have benboard 1.0, 1.0.1, 1.1 or 1.1.1, skip this section.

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
