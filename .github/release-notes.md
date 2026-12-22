## What's new

The first public release of Verbly: free, open source and fully offline dictation for your Mac.

- **Dictate anywhere.** Hold Right Option, talk, let go, and your words appear in the app you are using. Double-tap to dictate hands-free.
- **AI cleanup on your Mac.** Removes "um" and false starts, adds punctuation and understands "no, wait".
- **Voice edit.** Select text, hold Right Command and say what to change, such as "make it shorter".
- **Translate.** Optional: speak Slovene, Spanish or another language, and Verbly types it in English or one of about 30 other languages.
- **Your words.** A dictionary for names and jargon, and a style for each app.
- **Statistics.** See the time you saved, with a card you can share.

Tip: for better accuracy, switch to **Large v3** in Settings > Speech model (a 626 MB download).

## Install

Needs an Apple Silicon Mac (M1 or newer) with macOS 14 or newer.

1. Download **Verbly-0.1.0.dmg** below, open it and drag **Verbly** into **Applications**.
2. Open Verbly from Applications. macOS says it cannot check Verbly for malware and does not open it.
   This is because Verbly is free and not notarized by Apple (that needs a paid developer account).
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Verbly, then confirm.
   You only do this once.

Or, in Terminal, instead of steps 2 and 3:

```bash
xattr -dr com.apple.quarantine /Applications/Verbly.app
```

Or with Homebrew: `brew install --cask patrikpavlin/tap/verbly`, then step 3 once.

Then follow **First launch** in the [README](https://github.com/PatrikPavlin/Verbly#first-launch): allow the microphone, Accessibility and Input Monitoring.

## Updates

Verbly checks for new versions once a day and asks before it installs one. To check now, click the menu bar icon >
**Check for Updates...**. Updates keep your settings and permissions.
