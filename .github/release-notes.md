## What's new

- (Write the changes here before you publish.)

## Install

Needs an Apple Silicon Mac (M1 or newer) with macOS 14 or newer.

1. Download **Murmur-x.y.z.dmg** below, open it and drag **Murmur** into **Applications**.
2. Open Murmur from Applications. macOS says it cannot check Murmur for malware and does not open it.
   This is because Murmur is free and not notarized by Apple (that needs a paid developer account).
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Murmur, then confirm.
   You only do this once.

Or, in Terminal, instead of steps 2 and 3:

```bash
xattr -dr com.apple.quarantine /Applications/Murmur.app
```

Then follow **First launch** in the [README](https://github.com/PatrikPavlin/Murmur#first-launch): allow the microphone, Accessibility and Input Monitoring.

## Updating from an older version

Quit Murmur, replace it in Applications with the new one and open it (and click **Open Anyway** once more).
Murmur keeps its permissions across updates.

If Murmur still asks for permissions that are switched on (this can happen once, when you update from an
older version), click the menu bar icon > **Reset Murmur's permissions and restart**, then allow them again.
