<div align="center">

<img src="Verbly/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" alt="Verbly icon: a white waveform on black">

# Verbly

**Hold a key, talk, let go. Your words appear in any Mac app, already cleaned up.**

Free, open source and fully offline. No cloud, no account, no subscription.

[![Latest release](https://img.shields.io/github/v/release/PatrikPavlin/Verbly?label=download&color=111111)](https://github.com/PatrikPavlin/Verbly/releases/latest)
![macOS 14 or newer, Apple Silicon](https://img.shields.io/badge/macOS_14+-Apple_Silicon-111111)
[![MIT license](https://img.shields.io/badge/license-MIT-111111)](LICENSE)
[![Built with Claude](https://img.shields.io/badge/built_with-Claude-d97757)](#contributors)

<img src="design/demo/demo.gif" width="800" alt="Holding Right Option and saying 'Send the invoice to Peter. No, wait, send it to Maja, she handles the payments now.' Verbly types 'Send the invoice to Maja, she handles the payments now.'">

<sub>An animation of the real thing: both results are word for word what Verbly's AI cleanup typed on a MacBook with 8 GB of memory.</sub>

</div>

## What it does

- **Types where you type.** Notes, Mail, Slack, your browser, your code editor: if it has a text field, you can talk to it.
- **Cleans up as you go.** No "um", no false starts, proper punctuation. A small AI model on your Mac does it, and it never answers what you say.
- **Takes back mistakes.** Say "no, wait" and correct yourself, or say "scratch that".
- **Edits text by voice.** Select something, hold Right Command and say "make it shorter" or "turn this into bullet points".
- **Speaks your language.** Optional: talk in Slovene, Spanish or another language Whisper knows, and Verbly types it in English, or in one of about 30 other languages.
- **Matches the app.** Casual in Messages and Slack, polite in Mail, exact names in Xcode and terminals.
- **Learns your words.** Teach it names and jargon in the dictionary.
- **Shows the time you saved**, with a card you can share.

Dictation is in English. Other languages work through the translate key.

## Install

You need a Mac with Apple Silicon (M1 or newer) and macOS 14 (Sonoma) or newer.

1. Download **Verbly-x.y.z.dmg** from the [latest release](https://github.com/PatrikPavlin/Verbly/releases/latest).
2. Open it and drag **Verbly** into **Applications**.
3. Open Verbly. macOS blocks it the first time, so follow [Open Anyway](#open-anyway) below.

Or with Homebrew, which also needs Open Anyway once:

```bash
brew install --cask patrikpavlin/tap/verbly
```

### Open Anyway

macOS warns about every app that is not notarized by Apple. Notarizing needs a paid developer account
($99 a year), and Verbly is a free project without one. You approve Verbly once:

1. **Open Verbly** from Applications. macOS says it could not check the app for malware.
   Click **Done**, not Move to Trash.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to the message about Verbly, click **Open Anyway**.
4. Confirm that you want to open it, and enter your Mac password if macOS asks.

Verbly opens normally from then on.

**No Open Anyway button?** macOS shows it for about an hour after it blocked the app. Do step 1 again, then look again.

**Prefer Terminal?** This does the same as steps 1 to 4:

```bash
xattr -dr com.apple.quarantine /Applications/Verbly.app
```

Only do this for apps you trust. All of Verbly's code is in this repository, and you can
[build it yourself](CONTRIBUTING.md#build-verbly) instead. Apple explains the warning in
[Safely open apps on your Mac](https://support.apple.com/en-us/102445).

## First launch

1. Look for the **waveform icon in the menu bar**. Verbly has no Dock icon.
2. Allow the **Microphone**, **Accessibility** and **Input Monitoring**. The menu has buttons that open the right page.
   After allowing Input Monitoring, click **Restart Verbly** in the menu.
3. Wait until the menu says **Ready**. The first time, Verbly downloads its speech model and prepares it for your Mac,
   which can take a few minutes. It then downloads the AI cleanup model (about 0.7 GB) in the background.
4. Click into any text field, **hold Right Option, say a sentence, let go**.

> [!TIP]
> **Want better accuracy? Switch to Large v3** in Settings > Speech model. Verbly starts with Base because it is
> small and fast, but Base makes more mistakes. Large v3 is a 626 MB download and also runs on Macs with 8 GB of memory.

## Everyday use

| To | Do this |
|---|---|
| Dictate | Hold **Right Option**, talk, let go |
| Dictate hands-free | **Double-tap** Right Option, talk, then press it once to finish |
| Cancel | Press **Esc** |
| Start a new line | Say **"new line"** or **"new paragraph"** |
| Delete the last sentence | Say **"scratch that"** |
| Send a chat message | End with **"press enter"** |
| Edit text by voice | Select text, hold **Right Command**, say what to change |
| Type in another language | Turn on Settings > Translate, then hold **Right Control** and talk |
| Get back lost text | Menu bar icon > **Recent** |

You can change every key. The [guide](docs/guide.md) has all voice commands, every setting and help when
[something goes wrong](docs/guide.md#troubleshooting).

## Privacy

Your voice and your text never leave your Mac. Verbly goes online only to download its models from Hugging Face and
to check GitHub for updates, which you can turn off. The statistics are numbers and app names, never your words,
and they stay on your Mac too.

| Permission | Why Verbly needs it |
|---|---|
| Microphone | Records your voice, only while you dictate. |
| Input Monitoring | Sees when you press and release your key. While a dictation is running, Verbly also sees other key presses, to notice Esc or a shortcut. It never records your typing. |
| Accessibility | Pastes the text with Cmd+V, keeps the Esc that cancels a dictation away from the app you are in, and reads the text you selected for a voice edit. |

To paste, Verbly puts the text on the clipboard for a moment, then puts back what was there.

## Updates

Verbly checks GitHub once a day and asks before it installs a new version. To check now, click the menu bar icon >
**Check for Updates...**. It installs only updates signed with Verbly's own key.

## Contributing

Bug reports, ideas and pull requests are welcome. The most useful thing you can send is a dictation that came out wrong.
[CONTRIBUTING.md](CONTRIBUTING.md) explains how, and how to build Verbly. [How Verbly works](docs/architecture.md) shows
the path from your voice to the text.

## Contributors

- **[Patrik Pavlin](https://github.com/PatrikPavlin)**: creator, design decisions and testing
- **[Claude](https://claude.com/claude-code)** (Anthropic's AI): co-developer

Verbly stands on [WhisperKit](https://github.com/argmaxinc/argmax-oss-swift) and OpenAI's Whisper for speech,
[MLX](https://github.com/ml-explore/mlx-swift-lm) for the AI models and [Sparkle](https://sparkle-project.org) for updates.

## License

[MIT](LICENSE). WhisperKit, the Whisper models and MLX are MIT licensed too, and Sparkle has its own MIT-style license.
The AI models have their own licenses ([Gemma terms](https://ai.google.dev/gemma/terms),
[Llama 3.2 license](https://www.llama.com/llama3_2/license/)). Verbly downloads them from Hugging Face and does not ship them.
