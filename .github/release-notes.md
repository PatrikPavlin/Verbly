## What's new

- (Write the changes here before you publish.)

## Install

Needs an Apple Silicon Mac (M1 or newer) with macOS 14 or newer.

1. Download **Verbly-x.y.z.dmg** below, open it and drag **Verbly** into **Applications**.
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

## Updating from Murmur

Murmur is now Verbly. Quit Murmur, delete it from Applications and install Verbly as above.
Verbly keeps your settings, dictionary and downloaded models, but macOS asks for the permissions
once more, because they belong to the app's old identity.

## Updating from an older version

Verbly updates itself: it asks when a new version is out, or click the menu bar icon > **Check for Updates...**.
It keeps its settings and permissions. (To update by hand instead: quit Verbly, replace it in Applications with
the new one, open it and click **Open Anyway** once more.)

If Verbly still asks for permissions that are switched on (this can happen once, when you update from an
older version), click the menu bar icon > **Reset Verbly's permissions and restart**, then allow them again.
