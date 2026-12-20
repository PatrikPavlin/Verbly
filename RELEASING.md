# Releasing Murmur

Murmur is released for free on GitHub Releases, without the paid Apple Developer Program.
The app is ad-hoc signed and not notarized, so every user approves it once in
System Settings > Privacy & Security > **Open Anyway**. The install steps for users are in
`.github/release-notes.md`, which becomes the text of each release.

## Before every release

1. Test the app on your Mac (Xcode, Cmd+R): dictation, Settings, the dictionary.
2. Raise the version in `project.yml`:
   - `MARKETING_VERSION`: the version people see, for example `"0.1.0"` → `"0.2.0"`.
   - `CURRENT_PROJECT_VERSION`: add 1, for example `"1"` → `"2"`.
3. Commit and push.

The tag must match `MARKETING_VERSION`: version `0.2.0` is tag `v0.2.0`.

## Way A: build on GitHub (automatic)

```bash
git tag v0.1.0
git push origin v0.1.0
```

1. GitHub builds the app on one of its Macs (**Actions** tab, about 10 to 20 minutes).
2. When it is green, open **Releases**. There is a **draft** release with
   `Murmur-0.1.0.dmg`, `Murmur-0.1.0.zip` and `SHA256SUMS.txt` attached.
3. Click the pencil, write what is new at the top, and press **Publish release**.

To only check that the build works, without a release: **Actions > Release > Run workflow**.
The files appear under **Artifacts** on that run's page.

If the build fails, open the failed run in **Actions** and copy the red error lines.

## Way B: build on your Mac (no GitHub build minutes)

```bash
scripts/build-release.sh
```

The files are in `build/release/`. Then on GitHub: **Releases > Draft a new release**,
create the tag (for example `v0.1.0`), paste the text of `.github/release-notes.md`,
attach the three files from `build/release/` and press **Publish release**.

The script uses Xcode from `/Applications` even when Terminal's tools point at the
Command Line Tools ("tool 'xcodebuild' requires Xcode"). To fix that for good:
`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.

## Test it like a new user

A copy you built yourself is not marked as "downloaded", so macOS does not block it.
To see what users see, download the `.dmg` from the release page in Safari, then install it
(ideally in a second macOS user account, so your own permissions do not hide problems).

## Good to know

- **Private repository.** Only people with access to the repository can download its releases.
  Make it public before launch: **Settings > General > Danger Zone > Change visibility**.
  Public repositories also get free GitHub Mac build minutes. On a private repository the
  Mac builds use up the small free monthly allowance quickly, which is why the workflow
  only runs for tags and by hand.
- **Permissions after updates.** Each ad-hoc signed build has a new signature, so macOS can
  forget Murmur's Accessibility and Input Monitoring permissions after an update. Users then
  remove Murmur in those lists and add it again (the release notes explain this).
  Two ways to fix it later:
  - A free self-signed certificate used for every release keeps the permissions (users still
    click Open Anyway once).
  - The Apple Developer Program ($99/year) removes the Open Anyway step too (Developer ID
    signing and notarization).
- **Homebrew.** Possible later with your own tap (`homebrew-tap` repository) pointing at the
  `.zip` or `.dmg`. Users still see the Open Anyway step.
