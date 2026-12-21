# Releasing Verbly

Verbly is released for free on GitHub Releases, without the paid Apple Developer Program.
The app is ad-hoc signed and not notarized, so every user approves it once in
System Settings > Privacy & Security > **Open Anyway**. The install steps for users are in
`.github/release-notes.md`, which becomes the text of each release.

## One time: the signing certificate (keeps permissions after updates)

macOS remembers Verbly's Microphone, Accessibility and Input Monitoring permissions by its
signature. An ad-hoc signature is new with every build, so without this step users have to
grant the permissions again after every update. A free, self-signed certificate used for every
release gives every release the same signature, so the permissions stay.

```bash
scripts/make-signing-certificate.sh
```

It creates the certificate **Verbly Release Signing**, adds it to your login keychain (for
Way B below) and walks you through copying it into two GitHub secrets,
`VERBLY_SIGNING_P12` and `VERBLY_SIGNING_PASSWORD` (for Way A). A backup goes to
`~/Verbly-signing/`. Keep that folder private, never commit it, and keep using the same
certificate: a new one means every user grants the permissions once more.

**Made the certificate before the rename?** Then it is called **Murmur Release Signing**, its
backup is in `~/Murmur-signing/` and the GitHub secrets are `MURMUR_SIGNING_P12` and
`MURMUR_SIGNING_PASSWORD`. Keep all of it: the build script signs with that certificate,
and the GitHub build uses the `MURMUR_` secrets when the `VERBLY_` ones are missing.

The first time the build script signs with it, macOS may ask whether `codesign` may use the key.
Type your Mac password and click **Always Allow**.

Users still click **Open Anyway** once after each download, because the app is not notarized.
Only the Apple Developer Program ($99/year) removes that.

Releases made before the certificate were ad-hoc signed, so the first update to a signed release
asks for the permissions one last time.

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
   If the two signing secrets are missing, the run shows a warning and the build is ad-hoc signed.
2. When it is green, open **Releases**. There is a **draft** release with
   `Verbly-0.1.0.dmg`, `Verbly-0.1.0.zip` and `SHA256SUMS.txt` attached.
3. Click the pencil, write what is new at the top, and press **Publish release**.

To only check that the build works, without a release: **Actions > Release > Run workflow**.
The files appear under **Artifacts** on that run's page.

If the build fails, open the failed run in **Actions** and copy the red error lines.

## Way B: build on your Mac (no GitHub build minutes)

```bash
scripts/build-release.sh
```

The files are in `build/release/`. The script signs with **Verbly Release Signing** when it is in
your keychain. Otherwise it signs ad-hoc and prints a warning. Then on GitHub: **Releases > Draft a new release**,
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
- **Permissions after updates.** Kept as long as every release is signed with the same
  certificate (see the first section). If a user's permissions still break, the Verbly menu has
  **Reset Verbly's permissions and restart**, which removes Verbly's old entries
  (`tccutil reset`) so macOS asks again.
- **Xcode builds and the release copy.** Xcode signs with your Apple Development certificate,
  releases with Verbly Release Signing. macOS keeps one permission entry per app ID, so if you
  switch between an Xcode build and a release copy in Applications, each one makes macOS forget
  the other's permissions. Use the reset item in the menu when that happens.
- **Apple Developer Program ($99/year).** Developer ID signing and notarization remove the
  Open Anyway step too. Switching to it changes the signature once, so users grant the
  permissions one more time.
- **Homebrew.** Possible later with your own tap (`homebrew-tap` repository) pointing at the
  `.zip` or `.dmg`. Users still see the Open Anyway step.
