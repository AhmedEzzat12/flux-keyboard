# Flux Keyboard

A full-featured keyboard for iPhone, built natively with UIKit and SwiftUI and styled after iOS's Liquid Glass. It brings the things people miss from Gboard to iOS: glide typing, a clipboard history, a tools menu and themes. On top of that it adds Arabic support, AutoFill for your own details, saved cards behind Face ID, and on-device AI writing with Apple Intelligence.

<p align="center">
  <img src="docs/screenshots/demo.gif" width="300" alt="Typing with suggestions, swiping to the toolbar, opening Tools and Emoji, and glide typing">
</p>

## Screenshots

| Keyboard | Suggestions | Tools menu | Emoji |
|---|---|---|---|
| <img src="docs/screenshots/keyboard.jpg" width="200"> | <img src="docs/screenshots/suggestions.jpg" width="200"> | <img src="docs/screenshots/tools.jpg" width="200"> | <img src="docs/screenshots/emoji.jpg" width="200"> |

| Clipboard | Write (AI) | Arabic, dark mode | Key size |
|---|---|---|---|
| <img src="docs/screenshots/clipboard.jpg" width="200"> | <img src="docs/screenshots/write.jpg" width="200"> | <img src="docs/screenshots/arabic-dark.jpg" width="200"> | <img src="docs/screenshots/keysize.jpg" width="200"> |

| Settings app | Themes |
|---|---|
| <img src="docs/screenshots/app-home.jpg" width="200"> | <img src="docs/screenshots/app-theme.jpg" width="200"> |

## Features

**Typing**
- Glide typing with a gesture trail, in English and Arabic
- Autocorrect with one-tap undo (press delete right after a correction)
- Word suggestions and next-word predictions; tap a suggestion with a haptic, long-press to remove one for good
- Learns the words you use; personal dictionary with shortcuts (`omw` → `On my way!`)
- Long-press for accents and symbols, swipe on space to move the cursor, swipe left on delete to remove whole words
- QWERTY, QWERTZ, AZERTY, Dvorak and Colemak layouts, plus an optional number row in three sizes
- Adjustable key height, key width and text size, with a live preview

**Languages**
- English and Arabic, with an Arabic layout, tashkeel key and Arabic-Indic digits
- One-tap switch between languages from the keyboard

**Tools** (the grid button above the keys)
- **Write:** describe what you want ("email asking for a day off") and get a draft, generated on device with Apple Intelligence
- **Proofread** and **Rewrite** in different tones (friendly, professional, concise and more), for a selection or the whole field
- **Clipboard history** with pinning, images, a configurable retention period and Delete All
- **Last copied item** offered above the keys, like the iOS 27 keyboard
- **Text editing:** cursor keys, word jumps, Select All, Copy, Cut, Paste
- **Emoji** with search, skin tones, recents and emoticons (kaomoji)
- One-handed mode, Incognito mode, and quick toggles for autocorrect, glide and the number row
- Swipe the suggestion bar left to reach the toolbar while typing

**AutoFill**
- Offers your own name, email, phone and address in matching fields, or after phrases like "my email is"
- One-time codes from a copied message
- Saved payment cards, stored in the Keychain and unlocked with Face ID; security codes are never stored

**Look and feel**
- iOS Glass theme that matches the system keyboard, plus Material and color themes, all in light and dark
- Animations you can turn off (always off with Reduce Motion)
- Haptic and sound feedback

## Requirements

| | |
|---|---|
| To build | Xcode 27 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) |
| To run | iOS 18 or later |
| Write, Proofread, Rewrite | iOS 26 or later, on a device with Apple Intelligence turned on |

## Installation

### 1. Generate the Xcode project

The Xcode project is generated from `project.yml`:

```bash
git clone git@github.com:AhmedEzzat12/flux-keyboard.git
cd flux-keyboard
xcodegen generate
open FluxKeyboard.xcodeproj
```

### 2a. Run in the Simulator

Choose the **FluxKeyboard** scheme and an iPhone simulator, then press Run.

### 2b. Install on your iPhone

1. Connect your iPhone to the Mac and unlock it.
2. Use your own signing team and bundle ID. Bundle IDs are tied to the team that registered them, so:
   - change `bundleIdPrefix` and both `PRODUCT_BUNDLE_IDENTIFIER` values in `project.yml` to your own, such as `com.yourname.flux`
   - change `com.ahmedsalama.flux` in the launch command near the end of `scripts/install-device.sh` to match
3. Run the install script with your team ID (Xcode › Settings › Accounts):

   ```bash
   DEVELOPMENT_TEAM=YOURTEAMID scripts/install-device.sh
   ```

   The script builds an optimized Release version, installs it and opens the app. Options:
   - `APP_GROUPS=1` keeps App Group entitlements. This needs a paid developer account; without one, the app and keyboard sync settings through a private pasteboard instead.
   - `CONFIGURATION=Debug` makes a debug build.

> With a free Apple developer account, apps installed this way stop opening after 7 days. Run the script again to renew.

### 3. Turn the keyboard on

1. Open **Settings › General › Keyboard › Keyboards › Add New Keyboard…** and choose **Flux Keyboard**.
2. Tap **Flux Keyboard** in the list and turn on **Allow Full Access**. This is needed for haptics, the clipboard, sound and syncing settings with the app.
3. In any text field, hold the 🌐 key and pick Flux.

For the clipboard to save what you copy in other apps, set **Settings › Flux Keyboard › Paste from Other Apps** to **Allow**.

## Privacy

- Everything stays on the device. Flux makes no network requests, and AI features use Apple's on-device model.
- Words learned from typing, the clipboard and AutoFill details are stored only on this iPhone.
- Card numbers live in the iOS Keychain, open only with Face ID or the passcode, and aren't backed up.
- Password fields and Incognito mode never learn words.

## Limitations

These are restrictions Apple places on third-party keyboards:

- **No voice typing.** Keyboards can't use the microphone; use the dictation key iOS shows under the keyboard.
- **No password or card-number fields.** iOS switches to its own keyboard in secure fields and many number pads.
- **No real text selection.** Select All is done by re-highlighting the field's text, which some apps handle differently.
- **Clipboard only while open.** The keyboard only sees the clipboard while it's on screen. For copies made elsewhere, the app's Clipboard settings walk you through a Back Tap shortcut that saves them.

## Project structure

```
App/        Settings app (SwiftUI): preferences, themes, AutoFill, dictionary, clipboard
Keyboard/   Keyboard extension (UIKit): keys, touch handling, suggestions, panels, AI tools
  Data/     Word lists, bigrams, Arabic data, emoji names
Shared/     Code used by both: settings, sync, clipboard store, AutoFill, cards, themes
scripts/    install-device.sh
docs/       AI research notes and README images
project.yml XcodeGen project definition
```

`docs/ai-features.md` covers which AI features work inside a keyboard extension and the options for adding cloud models later.
