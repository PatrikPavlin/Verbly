# Homebrew tap for Verbly

[Verbly](https://github.com/PatrikPavlin/Verbly) is free, open-source, fully offline voice dictation
for macOS. Hold a key, talk, and the text appears in whatever app you are using.

```bash
brew install --cask patrikpavlin/tap/verbly
```

Needs an Apple Silicon Mac with macOS 14 (Sonoma) or newer.

Verbly is free and not notarized by Apple, so macOS blocks its first launch. Open Verbly once, then
open **System Settings > Privacy & Security** and click **Open Anyway** next to Verbly. You do this
once: `brew upgrade` keeps the approval, because every release is signed with the same certificate.
Then follow [First launch](https://github.com/PatrikPavlin/Verbly#first-launch).

| | |
|---|---|
| Update | `brew upgrade --cask verbly` |
| Remove | `brew uninstall --cask verbly` |
| Remove with settings and models | `brew uninstall --zap --cask verbly` |

The cask is written by the Homebrew workflow in the Verbly repository for every release. Do not edit
`Casks/verbly.rb` here by hand: change `homebrew/verbly.rb` in the Verbly repository instead.
