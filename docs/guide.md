# Verbly guide

Everything Verbly can do, every setting, and what to do when something goes wrong.
New here? Start with [Install](../README.md#install) and [First launch](../README.md#first-launch).

- [Everyday use](#everyday-use)
- [Settings](#settings)
- [Troubleshooting](#troubleshooting)
- [Free disk space](#free-disk-space)
- [Updating from Murmur](#updating-from-murmur)

## Everyday use

| To | Do this |
|---|---|
| Dictate | Hold the push-to-talk key (Right Option by default), talk, release. A soft click marks start and stop. |
| Dictate hands-free | **Double-tap** the key. A lock shows in the pill; talk as long as you like, then press the key once to finish. |
| Cancel | Press **Esc** while still holding the key (or any time in hands-free mode). Nothing is pasted, and the app you are in does not get the Esc. |
| Start a new line or paragraph | Say **"new line"** or **"new paragraph"**. |
| Add punctuation yourself | Say **"period"** (or "full stop"), **"comma"**, **"question mark"**, **"exclamation mark"**, **"colon"**, **"semicolon"**, **"dash"** or **"dot dot dot"**. "A period of time" or "the comma" stay words. |
| Quote or bracket something | **"open quote"** … **"close quote"**, **"open paren"** … **"close paren"**. |
| Take back what you just said | Say **"scratch that"**: the sentence before it is deleted. "Meet at 5. Scratch that. Meet at 6." types "Meet at 6." |
| Send a chat message | End with **"press enter"** (or "press return"): Verbly pastes the text, then presses Return. Saying only "press enter" just presses Return. |
| Edit text by voice | **Select text** in any app, hold the **edit key** (Right Command by default) and say what to change: "make it shorter", "more formal", "fix the grammar", "turn this into bullet points", "translate to Spanish". Release, and the AI model rewrites the selection in place. A pencil shows in the pill. Cmd+Z in the app brings the old text back. Say the instruction in English; the text itself can be in any language the model knows. |
| Speak one language, type another | Turn on Settings > **Translate** first (off by default). Hold the **translate key** (Right Control by default) and speak in any language Whisper knows; Verbly types it in the language you picked, for example Slovene in, English or Spanish out. A globe shows in the pill. Needs a Large v3 speech model unless you speak English. Your push-to-talk key keeps dictating exactly as before. |
| Get back lost text | Menu bar icon > **Recent**, click one to copy it, then paste with Cmd+V. It keeps the last 20, in memory only, so they are gone when Verbly quits. |
| See the time you saved | Settings > **Stats**: time saved compared with typing, words, speaking speed, streak and top apps. **Copy Image** or **Save Image** makes a card to post. |
| Use a shortcut with the same key | Just use it. Pressing another key while holding the push-to-talk key (Option+arrow, Option+e for accents) cancels the dictation quietly. |

## Settings

Open the menu bar icon > **Settings...**

| Setting | Options |
|---|---|
| Microphone | System default (default, follows System Settings > Sound > Input) or a specific mic. If the chosen mic is unplugged, Verbly uses the default input until it is back. |
| Push-to-talk key | Right Option (default), Right Command, Right Control or Fn. Takes effect right away. Each action has its own key: keys that voice edit or translate use are greyed out. |
| Speech model | Base (default: small and fast, more mistakes), Small, Large v3 (626 MB, most accurate, recommended) or Large v3 Turbo (fastest large model, 16 GB+ memory). A new model is downloaded the first time you pick it; the old one keeps working until it is ready. |
| Streaming transcription | Off by default. Shows the words in the pill while you speak and pastes almost right away when you let go: Verbly transcribes each phrase at the next pause, so only the last few seconds are left when you release the key. Voice commands, AI cleanup and the dictionary still run on the whole text at the end. Uses more battery while you dictate. Not used for voice edit. |
| Play sounds | A sound when recording starts and stops, another one when you cancel. On by default. |
| Start sound | The sound when you press the key: Soft (default), Rise, Bubble, Click, Tink (the old one) or None. You hear each one as you pick it. |
| Stop sound | The sound when the recording ends: Pop (default), Soft, Fall, Bubble, Click or None. They mirror the start sounds. |
| Double-tap for hands-free | Double-tap the key to keep listening without holding it. On by default. |
| Voice commands | Line breaks, punctuation, "scratch that" and "press enter" (see Everyday use, or "All voice commands" in Settings). On by default. Turn it off if you need to type those words. |
| Clean up with AI | Removes filler words and false starts and fixes punctuation with a small model on your Mac. On by default. Off frees its memory. |
| AI model | Fast (Gemma 3 1B, about 0.7 GB, default) or Better (Llama 3.2 3B, about 1.8 GB, 16 GB of memory recommended). |
| Voice edit | Select text, hold the edit key and say how to change it. On by default. Uses the AI model above, so that model stays loaded while voice edit is on, even with AI cleanup off. |
| Edit key | Right Command (default), Right Option, Right Control or Fn. Keys another action uses are greyed out. |
| Translate (Settings sidebar) | Off by default. **Translate key**: Right Control (default), or any key another action does not use. **Type in**: English (default), about 30 other languages, or "Same language" to dictate in the language you speak without translating. **I speak**: Auto-detect (default) or your language, which helps with short phrases and close languages such as Slovene and Croatian. **Translation model**: TranslateGemma 4B (default, made for translation, about 2.2 GB, loaded only while translate is on) or the AI cleanup model (no extra download, less accurate). Voice commands and AI cleanup are skipped in translate mode; the dictionary still applies. |
| Match the app's style | Casual tone in Messages, Slack and WhatsApp, polite in Mail, exact code names in Xcode and terminals. The list is in `AppStyles.swift`. |
| Storage | Lists the speech and AI models you downloaded but no longer use, with their size. **Delete Unused Models** removes them; the models picked above always stay. A deleted model downloads again if you pick it later. |
| Updates | Check for updates automatically (daily, on by default), and optionally download and install them without asking. **Check Now** checks right away. Off in builds from Xcode. |
| Launch at login | Starts Verbly when you log in. If macOS asks, approve it in System Settings > General > Login Items. |
| Stats (Settings sidebar) | **Your typing speed** (50 words a minute by default) is what time saved is compared with. **Count my dictations** (on by default) turns counting off, **Reset Stats** starts over. |
| Dictionary (Settings sidebar) | Words Whisper keeps getting wrong and what to type instead, for example `swift ui` → `SwiftUI` or `cooper netties` → `Kubernetes`. Matches whole words in any letter case. Leave the right side empty to delete a word, or the left side empty to only teach Whisper the spelling. |
| Teach Whisper these words (Dictionary) | Gives Whisper the "Verbly types" words as a prompt before each dictation, so it spells them right more often. On by default. If Whisper copies the word list instead of hearing you, Verbly transcribes again without it. |

Dictation is English only: the language is forced to English, so even the multilingual large models output English.
Only the translate key uses other languages.

To use Fn/Globe, also set System Settings > Keyboard > "Press 🌐 key to" > **Do Nothing**.

Launch at login remembers where the app is. A build run from Xcode lives in a temporary build folder,
so for daily use copy `Verbly.app` to `/Applications` (Product > Show Build Folder in Finder) and turn the setting on from that copy.

## Troubleshooting

| Problem | Fix |
|---|---|
| macOS says it cannot check Verbly for malware | Expected: see [Open Anyway](../README.md#open-anyway). |
| There is no Open Anyway button | macOS shows it for about an hour after it blocked the app. Open Verbly once more, then look again. |
| Verbly mishears you often | Pick **Large v3** in Settings > Speech model. New installs start with Base, the smallest one. |
| Hotkey does nothing | Input Monitoring not granted, or granted after launch. Quit and run again. |
| Text is not pasted | Accessibility not granted. Pasting into password fields is blocked by macOS. |
| Permissions keep resetting | Menu bar icon > **Reset Verbly's permissions and restart**, then allow them again. If you build Verbly yourself, see [CONTRIBUTING.md](../CONTRIBUTING.md#build-problems). |
| Fn key opens the emoji picker | System Settings > Keyboard > "Press 🌐 key to" > Do Nothing. |
| First run takes minutes | Model download and Core ML compile. Only once per model. |
| Download percentage stays on one number | The percentage counts files, not bytes, and one file holds most of the model. Wait, it is still downloading. |
| A name or word is always spelled wrong | Add it in Settings > Dictionary. |
| A click plays when you use Right Option in shortcuts | The key starts a recording before Verbly can tell it is a shortcut. Turn off Play sounds, or pick another push-to-talk key. |
| "New line" or "period" turns into formatting when you wanted the words | Turn off Settings > Voice commands. |
| Esc does not cancel | Accessibility is not granted. |
| Voice edit says "Select some text first" | Verbly could not read a selection. Select the text again (it must be in a text field you can type in), then hold the edit key. |
| Voice edit says "AI model is still loading" | Wait for Settings > AI cleanup to show the model as ready. The first time it downloads about 0.7 GB. |
| The pill says "Translating needs a Large speech model" | Base and Small know English only. Pick Large v3 in Settings > Speech model (or use **Use Large v3** in Settings > Translate), or set "I speak" to English. |
| The pill says "Translation model is still loading" | Wait for Settings > Translate to show the model as ready. TranslateGemma downloads about 2.2 GB the first time. |
| Translate mode typed the wrong language | Whisper guessed your language wrong, which happens with short phrases and close languages. Set "I speak" in Settings > Translate. |
| Voice edit pasted the result in the wrong place | You clicked elsewhere while it was working. If you switch apps, Verbly copies the result instead, so you can paste it with Cmd+V. |
| A sound plays when you use Right Command in shortcuts | Same as Right Option: the edit key starts listening before Verbly can tell it is a shortcut. Pick another edit key, or turn off Play sounds. |
| Output says "Thank you." on silence | Raise the silence threshold in `Transcriber.swift` (`0.003` to `0.006`). |
| AI cleanup changed nothing | It only runs on 3 words or more, and it keeps your text whenever its result does not look like a cleaned copy (for example if it tried to answer a question). That is on purpose. |
| AI cleanup is slow | Pick the Fast model. Verbly cleans long dictations in pieces of a few sentences, gives each piece about 5 to 10 seconds, and pastes any piece that takes longer without AI cleanup. |
| Disk is full after building and trying models | Settings > Storage > **Delete Unused Models**, or `scripts/cleanup.sh` (see [Free disk space](#free-disk-space)). |
| Mic works but text is empty | Hold the key longer than 0.3 s. Check the Xcode console or Console.app for errors. |
| Slow transcription | Use a smaller model, or the `turbo` model on a Mac with 16 GB+ RAM. |

## Free disk space

Building Verbly and trying the models fills the disk quickly: the models are 0.1 to 1.8 GB each,
Xcode's build folders a few GB, the Metal Toolchain about 0.9 GB. `scripts/cleanup.sh` shows what can go
and asks before deleting each group:

```bash
scripts/cleanup.sh --dry-run
scripts/cleanup.sh
```

The first line only shows the sizes. The second deletes, after asking: this repo's `build/` folder,
Xcode's DerivedData for Verbly, and the speech and AI cleanup models that are not picked in Settings
(also old copies from Murmur and from `~/Documents/huggingface`). Quit Verbly first, or the script skips the models.

| Option | Also deletes |
|---|---|
| `--metal-toolchain` | Xcode's Metal Toolchain. Building Verbly needs it again (`scripts/build-release.sh` downloads it). |
| `--all-models` | The models in use too. Verbly downloads them again on its next launch. |
| `--xcode-caches` | DerivedData and the Swift package cache of all your Xcode projects. |
| `--yes` | Nothing more, but does not ask. |

Everything it deletes comes back when needed. In the app, Settings > Storage > **Delete Unused Models** does the model part.

## Updating from Murmur

Verbly was called Murmur before. Quit Murmur, delete it from Applications and install Verbly.
Verbly brings over your settings, dictionary and downloaded models on its first launch. macOS ties permissions
to the app's identity, which changed with the name, so allow the microphone, Accessibility and Input Monitoring
once more. If Murmur was set to launch at login, turn that on again in Verbly's Settings.
