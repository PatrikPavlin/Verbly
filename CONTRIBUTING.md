# Contributing to Verbly

Thanks for helping. You do not need to write code: a good bug report or a dictation that came out wrong helps a lot.

- [Report something](#report-something)
- [Build Verbly](#build-verbly)
- [Make a change](#make-a-change)
- [What fits Verbly](#what-fits-verbly)

## Report something

[Open an issue](https://github.com/PatrikPavlin/Verbly/issues/new/choose) and pick the template that fits:

- **Wrong text**: Verbly typed something other than what you meant. Send what you said and what it typed.
  Menu bar icon > **Recent** has your last 20 dictations.
- **Bug**: something does not work. Check [Troubleshooting](docs/guide.md#troubleshooting) first.
- **Idea**: something Verbly should do.

Issues are public. Replace names, addresses and anything private in the dictations you send.

## Build Verbly

You need:

- A Mac with Apple Silicon (M1 or newer) and macOS 14 (Sonoma) or newer
- Xcode 26 or newer, with its Metal Toolchain, which MLX needs
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- A free Apple ID added in Xcode > Settings > Accounts. You do not need the paid developer program.

**1. Get the tools and the code.**

```bash
brew install xcodegen
xcodebuild -downloadComponent MetalToolchain
git clone https://github.com/PatrikPavlin/Verbly.git
cd Verbly
cp Configs/Local.xcconfig.example Configs/Local.xcconfig
```

**2. Set your signing team.** Open `Configs/Local.xcconfig` and replace `YOUR_TEAM_ID` with your team ID, a
10-character code such as `A1B2C3D4E5`. The file explains where to find it, and Git ignores it. Do not set the team in
Xcode's Signing tab, because `xcodegen` overwrites the project file. macOS ties permissions to the signature, so keep
using the same team.

**3. Make the Xcode project and open it.** Run `xcodegen` again whenever `project.yml` changes or files are added.

```bash
xcodegen
open Verbly.xcodeproj
```

**4. Press Run (Cmd+R).** The first build takes a few minutes. Xcode asks once to **Trust & Enable** the
`MLXHuggingFace` macros: click it and build again.

Two things to know about builds from Xcode:

- The AI model runs several times slower in the Debug build that Cmd+R makes. Judge its speed in a Release build
  (`scripts/build-release.sh`, see [RELEASING.md](RELEASING.md)).
- The app lives in a temporary folder. For daily use, copy `Verbly.app` to `/Applications`
  (Product > Show Build Folder in Finder) before you turn on Launch at login.

### Build problems

| Problem | Fix |
|---|---|
| "requires a development team" | Create `Configs/Local.xcconfig` with your `DEVELOPMENT_TEAM` (step 2), then run `xcodegen` again. |
| An error about Metal, or `metal` not found | `xcodebuild -downloadComponent MetalToolchain` |
| "Macro ... must be enabled" | Click Trust & Enable on the macro prompt in Xcode's issue list, then build again. |
| Permissions keep resetting | The signature changed between builds. Keep one team in `Local.xcconfig`, then menu bar icon > **Reset Verbly's permissions and restart**, and allow them again. Switching between an Xcode build and a downloaded release does this too. |
| The disk is full | `scripts/cleanup.sh --dry-run` shows what can go. See [Free disk space](docs/guide.md#free-disk-space). |

## Make a change

1. For anything bigger than a small fix, open an issue first, so you do not build something that does not fit.
2. Fork the repository and make a branch.
3. Find your way with [How Verbly works](docs/architecture.md), which lists what each file does.
4. Test it:

   | You changed | Do this |
   |---|---|
   | Anything | **Cmd+U** in Xcode runs the unit tests |
   | The AI prompt, its examples, `CleanupGuard` or `CleanupChunker` | `scripts/eval-cleanup.sh` runs the cleanup test set with the real model. The score must not go down. |
   | Something you can see or hear | Try it in the app. [TESTING.md](TESTING.md) has texts to read aloud. |

5. Open a pull request. Say what changed, why, and how you tested it. A picture helps for anything visible.
   GitHub builds the app and runs the unit tests on pull requests that change code.

Some habits of this codebase:

- Put text rules in plain Swift files that need only Foundation, as in `VoiceCommands.swift`, and add a unit test.
- Say *why* in comments, not what the line does.
- When you add or change a setting, update the table in [docs/guide.md](docs/guide.md#settings).
- If you change how the pill looks, update `design/demo/demo.html` and run `design/demo/make-demo.mjs`, which makes the
  README's animation.
- Never commit `Configs/Local.xcconfig`, certificates or keys.

Using an AI assistant is fine. Verbly itself is built with Claude. Read and test what you send, as if you wrote it all yourself.

## What fits Verbly

Yes: better accuracy, less memory, more voice commands, more languages, accessibility, clearer text.

No:

- Anything that sends your voice or text off your Mac
- Accounts, subscriptions or tracking
- Changes that need the paid Apple Developer Program

By contributing, you agree that your work is released under the [MIT license](LICENSE).
