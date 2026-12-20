# Murmur

Free, open-source, fully offline voice dictation for macOS (English).

Hold a key, talk, release the key, and the text appears in whatever app you are using.
Everything runs on your Mac with [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift)
(Whisper on Core ML). There is no cloud, no account and no subscription.

> Status: MVP (hotkey, recording, on-device Whisper, paste, menu bar, floating pill, settings, custom dictionary,
> sounds, cancel, voice commands, dictation history).

## Install

Needs an Apple Silicon Mac (M1 or newer) with macOS 14 (Sonoma) or newer.

1. Download the latest **Murmur-x.y.z.dmg** from [Releases](https://github.com/PatrikPavlin/Murmur/releases),
   open it and drag **Murmur** into **Applications**.
2. Open Murmur. macOS says it cannot check it for malware and does not open it. This is expected:
   Murmur is free and not notarized by Apple, which needs a paid developer account.
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Murmur.
   You only do this once.

Or run this in Terminal instead of steps 2 and 3:

```bash
xattr -dr com.apple.quarantine /Applications/Murmur.app
```

Then continue with [First launch](#first-launch).

**Updating:** replace the app in Applications. If the hotkey or pasting stops working after an update,
remove Murmur from Accessibility and Input Monitoring (minus button) and add it again.

## Build from source

You need:

- Apple Silicon Mac (M1 or newer)
- macOS 14 (Sonoma) or newer
- Xcode 16 or newer
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

```bash
git clone https://github.com/PatrikPavlin/Murmur.git
cd Murmur

# 1. Your signing team (one time). macOS ties permissions to the code signature,
#    so every build must be signed by the same team.
cp Configs/Local.xcconfig.example Configs/Local.xcconfig
#    then edit Configs/Local.xcconfig and set DEVELOPMENT_TEAM to your team ID

# 2. Generate the Xcode project (run again whenever project.yml changes)
xcodegen

# 3. Open it and press Run (Cmd+R)
open Murmur.xcodeproj
```

To find your team ID, open Xcode > Settings > Accounts, select your Apple ID and look at the team
(a free "Personal Team" is enough). It is a 10-character code such as `A1B2C3D4E5`.
Set the team in `Local.xcconfig`, not in Xcode's Signing tab: `xcodegen` overwrites the project file.

The first build takes a few minutes while Xcode compiles WhisperKit.

## First launch

1. A waveform icon appears in the menu bar. There is no Dock icon.
2. Allow the **Microphone** prompt.
3. Allow **Accessibility** and **Input Monitoring** in System Settings > Privacy & Security.
   The menu has buttons that open the right page. After granting Input Monitoring, quit Murmur and run it again.
4. Wait while the menu says "Downloading..." (with a percentage) and then "Preparing...". The first time, the Whisper model
   is downloaded (to `~/Library/Application Support/Murmur/Models`) and compiled for the Neural Engine.
   This happens once per model. After that, Murmur needs no internet connection.
5. Open Notes or any text field, **hold Right Option, say a sentence, release**. The text is pasted.

## Everyday use

| To | Do this |
|---|---|
| Dictate | Hold the push-to-talk key (Right Option by default), talk, release. A soft click marks start and stop. |
| Cancel | Press **Esc** while still holding the key. Nothing is pasted, and the app you are in does not get the Esc. |
| Start a new line or paragraph | Say **"new line"** or **"new paragraph"**. |
| Get back lost text | Menu bar icon > **Recent Dictations**, click one to copy it, then paste with Cmd+V. It keeps the last 20, in memory only, so they are gone when Murmur quits. |
| Use a shortcut with the same key | Just use it. Pressing another key while holding the push-to-talk key (Option+arrow, Option+e for accents) cancels the dictation quietly. |

## Why each permission is needed

| Permission | Why |
|---|---|
| Microphone | Records your voice, only while you hold the key. |
| Input Monitoring | Sees when the push-to-talk key goes down and up. Only while you hold that key, Murmur also sees other key presses, to notice Esc (cancel) or a shortcut. It never records your typing. |
| Accessibility | Sends the Cmd+V keystroke that pastes the text, and keeps the Esc that cancels a dictation away from the app you are in. |

Murmur puts the text on the clipboard, presses Cmd+V, then puts your previous clipboard back.

## Settings

Open the menu bar icon > **Settings...**

| Setting | Options |
|---|---|
| Push-to-talk key | Right Option (default), Right Command, Right Control or Fn. Takes effect right away. |
| Speech model | Base (default, fast), Small, Large v3 (most accurate, recommended) or Large v3 Turbo (fastest large model, 16 GB+ memory). A new model is downloaded the first time you pick it; the old one keeps working until it is ready. |
| Play sounds | A soft click when recording starts and stops, another sound when you cancel. On by default. |
| Voice commands | Turns "new line" and "new paragraph" into line breaks. On by default. Turn it off if you need to type those words. |
| Launch at login | Starts Murmur when you log in. If macOS asks, approve it in System Settings > General > Login Items. |
| Dictionary (second tab) | Words Whisper keeps getting wrong and what to type instead, for example `swift ui` → `SwiftUI` or `cooper netties` → `Kubernetes`. Matches whole words in any letter case. Leave the right side empty to delete a word. |

Murmur is English only: the language is forced to English, so even the multilingual large models output English.

To use Fn/Globe, also set System Settings > Keyboard > "Press 🌐 key to" > **Do Nothing**.

Launch at login remembers where the app is. A build run from Xcode lives in a temporary build folder,
so for daily use copy `Murmur.app` to `/Applications` (Product > Show Build Folder in Finder) and turn the setting on from that copy.

## Troubleshooting

| Problem | Fix |
|---|---|
| Build error "requires a development team" | Create `Configs/Local.xcconfig` with your `DEVELOPMENT_TEAM` (see above), then run `xcodegen` again. |
| Hotkey does nothing | Input Monitoring not granted, or granted after launch. Quit and run again. |
| Text is not pasted | Accessibility not granted. Pasting into password fields is blocked by macOS. |
| Permissions keep resetting | The code signature changed between builds. Keep one team in `Local.xcconfig`. In Accessibility and Input Monitoring, remove the old Murmur entry with the minus button and add it again. |
| Fn key opens the emoji picker | System Settings > Keyboard > "Press 🌐 key to" > Do Nothing. |
| First run takes minutes | Model download and Core ML compile. Only once per model. |
| Download percentage stays on one number | The percentage counts files, not bytes, and one file holds most of the model. Wait, it is still downloading. |
| A name or word is always spelled wrong | Add it in Settings > Dictionary. |
| A click plays when you use Right Option in shortcuts | The key starts a recording before Murmur can tell it is a shortcut. Turn off Play sounds, or pick another push-to-talk key. |
| "New line" is typed as a line break when you wanted the words | Turn off Settings > Voice commands. |
| Esc does not cancel | Accessibility is not granted. |
| Output says "Thank you." on silence | Raise the silence threshold in `Transcriber.swift` (`0.003` to `0.006`). |
| Mic works but text is empty | Hold the key longer than 0.3 s. Check the Xcode console or Console.app for errors. |
| Slow transcription | Use a smaller model, or the `turbo` model on a Mac with 16 GB+ RAM. |

## How it works

```
Hold key ──► Record mic ──► Release key ──► Whisper (on-device) ──► Cleanup ──► Voice commands ──► Dictionary ──► Paste into focused app
 (hotkey)   (AVAudioEngine)                  (WhisperKit)          (rules)     ("new line")       (your words)   (clipboard + Cmd+V)
                 │
                 └──► waveform in a floating pill
```

| File | Job |
|---|---|
| `MurmurApp.swift` | App entry, menu bar icon |
| `DictationController.swift` | State machine that wires everything together |
| `Permissions.swift` | Microphone, Accessibility and Input Monitoring checks and prompts |
| `HotkeyMonitor.swift` | Global push-to-talk key (`CGEventTap`, listen only), plus Esc and shortcuts while it is held |
| `AudioRecorder.swift` | Microphone to 16 kHz mono Float32 (`AVAudioEngine`, `AVAudioConverter`) |
| `Transcriber.swift` | Audio to text with WhisperKit |
| `Cleaner.swift` | Removes tags like `[BLANK_AUDIO]` and filler words, fixes spacing and capitalization |
| `VoiceCommands.swift` | "new line" and "new paragraph" |
| `CustomDictionary.swift` | Your word replacements, applied last |
| `DictationHistory.swift` | The last 20 dictations for the menu |
| `Sounds.swift` | Start, stop and cancel sounds |
| `TextInserter.swift` | Clipboard + Cmd+V, then restores your clipboard |
| `PillWindow.swift`, `SettingsWindow.swift`, `Views/` | Menu, settings, floating pill and waveform |

Project settings (no App Sandbox, Hardened Runtime with Audio Input, `LSUIElement`, Swift 5 language mode)
live in `project.yml`, `Murmur/Info.plist` and `Murmur/Murmur.entitlements`.
Murmur cannot be sandboxed (it watches a global key and pastes into other apps), so it is distributed outside the Mac App Store.

## Releasing

See [RELEASING.md](RELEASING.md): `scripts/build-release.sh` builds the `.dmg`, and pushing a tag
such as `v0.1.0` makes GitHub build it and create a draft release.

## License

[MIT](LICENSE). WhisperKit and the Whisper models are MIT licensed too.
