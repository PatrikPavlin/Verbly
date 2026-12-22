# How Verbly works

The path from your voice to the text, and which file does what. To build Verbly, see
[CONTRIBUTING.md](../CONTRIBUTING.md).

```
Hold key ──► Record mic ──► Release key ──► Whisper (on-device) ──► Cleanup ──► Voice commands ──► AI cleanup ──► Dictionary ──► Paste into focused app
 (hotkey)   (AVAudioEngine)                  (WhisperKit)          (rules)     ("new line", ",")  (MLX model)    (your words)   (clipboard + Cmd+V)
                 │
                 ├──► waveform in a floating pill
                 └──► with streaming on: Whisper on each phrase at a pause, words shown live in the pill

Voice edit:
Select text ──► Hold edit key ──► Read selection ──► Release ──► Whisper ──► MLX model rewrites ──► Paste over the selection
                                  (Accessibility,                (your       the selection as the
                                   or Cmd+C)                      instruction) instruction asks

Translate mode (own key, off by default):
Hold translate key ──► Record ──► Release ──► Whisper in the language you spoke ──► Translation model ──► Dictionary ──► Paste
                                              (Large v3, detects it or you pick it)  (TranslateGemma, or the
                                                                                      AI cleanup model)
```

Whisper's own "translate to English" task is not used: both Large models in Verbly are Large v3 Turbo,
which OpenAI did not train for translation, so it would return the original language.

| File | Job |
|---|---|
| `VerblyApp.swift` | App entry, menu bar icon |
| `DictationController.swift` | State machine that wires everything together |
| `Permissions.swift` | Microphone, Accessibility and Input Monitoring checks and prompts |
| `HotkeyMonitor.swift` | Global push-to-talk, voice edit and translate keys (`CGEventTap`, listen only), plus Esc and shortcuts while one is held |
| `AudioRecorder.swift` | Microphone to 16 kHz mono Float32 (`AVAudioEngine`, `AVAudioConverter`), on the mic chosen in Settings |
| `Microphones.swift` | Lists the Mac's microphones with Core Audio and follows plugging in and out |
| `Transcriber.swift` | Audio to text with WhisperKit, with your dictionary words as a prompt |
| `StreamingTranscription.swift`, `StreamingChunker.swift` | Optional streaming: cuts the recording at pauses, transcribes each phrase while you talk and shows the words in the pill |
| `Cleaner.swift` | Removes tags like `[BLANK_AUDIO]` and filler words, fixes spacing and capitalization |
| `VoiceCommands.swift` | Spoken commands: line breaks, punctuation, "scratch that", "press enter" (and "Karma." heard for "comma") |
| `CleanupChunker.swift` | Cuts a long dictation into pieces of a few sentences for AI cleanup, so the small model cleans every part of it |
| `LLMCleaner.swift` | AI cleanup with a small MLX model, plus `CleanupGuard`, which drops any result that is not a cleaned copy of what you said. Also runs voice edits and translations (including TranslateGemma) |
| `VoiceEdit.swift` | The voice edit prompt and examples, plus `EditGuard`, which strips what small models add around an edit ("Here is the shorter version:") |
| `Translation.swift` | Translate mode: the languages, when to translate, and the check on what the model returns |
| `AppStyles.swift` | The tone for each app (casual, email, code, notes) |
| `CustomDictionary.swift` | Your word replacements, applied last, and the words given to Whisper as hints |
| `DictationHistory.swift` | The last 20 dictations for the menu |
| `DictationStats.swift`, `StatsStore.swift` | Words, seconds and words per app for each day, saved in `~/Library/Application Support/Verbly/stats.json`. Numbers and app names only, never the text |
| `Sounds.swift`, `DictationSounds/` | Start, stop and cancel sounds. Verbly's own sounds are made by `design/sounds/make-sounds.py` |
| `AppUpdater.swift` | Auto updates with [Sparkle](https://sparkle-project.org), from appcast.xml on the latest GitHub release |
| `TextInserter.swift` | Clipboard + Cmd+V, then restores your clipboard. Reads the selected text for voice edit |
| `PillWindow.swift`, `SettingsWindow.swift`, `Views/` | Menu, settings, stats, share card, floating pill and waveform |

Project settings (no App Sandbox, Hardened Runtime with Audio Input, `LSUIElement`, Swift 5 language mode)
live in `project.yml`, `Verbly/Info.plist` and `Verbly/Verbly.entitlements`.
Verbly cannot be sandboxed (it watches a global key and pastes into other apps), so it is distributed outside the Mac App Store.
