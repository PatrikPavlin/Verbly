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

## One time: the update key (auto updates)

Verbly updates itself with [Sparkle](https://sparkle-project.org). Every update is signed with a
free EdDSA key, and the app installs only updates signed with that key. It has nothing to do with
Apple: no Developer ID and no notarization.

```bash
scripts/make-update-key.sh
```

It creates the key in your login keychain (macOS may ask whether `generate_keys` may use it:
click **Always Allow**), writes the public half into `Verbly/Info.plist` (`SUPublicEDKey`), saves a
backup of the private half in `~/Verbly-signing/sparkle-private-key.txt` and helps you copy it into
the GitHub secret `SPARKLE_PRIVATE_KEY`. Then commit `Verbly/Info.plist`.

Keep the backup private and never commit it: whoever has it can push updates to every Verbly.
If you lose it, Verbly copies that have the old public key can no longer update themselves, and their
users download the next version by hand once. On a new Mac, `scripts/make-update-key.sh` imports the
backup from `~/Verbly-signing/` instead of making a new key.

Until the key is set up, releases still build but cannot update themselves (the build shows a warning).

## Auto updates

How it works, so you know what each part is for:

1. `scripts/build-release.sh` signs `Verbly-x.y.z.zip` with the update key and writes `appcast.xml`
   next to it (`scripts/make-appcast.sh`): the version, the build number, the zip's link and its signature.
   It also checks that the signature matches the public key built into the app.
2. `appcast.xml` is attached to the release like the other files.
3. When you press **Publish release**, the **Appcast** workflow copies the text under **What's new** into
   `appcast.xml`, so the update window shows it. Editing the release text later updates it again.
4. Every Verbly checks
   `https://github.com/PatrikPavlin/Verbly/releases/latest/download/appcast.xml` once a day. That link always
   points at the newest published release (not drafts or pre-releases). If its build number is higher than
   the installed one, Verbly shows the update, then downloads the zip, checks its signature, replaces itself
   and restarts.

Updates keep Verbly's permissions, because every release is signed with the same certificate, and they do
not need **Open Anyway** again: macOS only asks for files downloaded by a browser (or Homebrew).

**The repository must be public** for auto updates: GitHub serves release files of a private repository
only to people who are signed in, and Verbly is not. Until then, **Check for Updates...** shows an error.

To test an update before you announce it: install the previous release from its `.dmg`, publish the new one,
then click **Check for Updates...** in the old copy.

## Before every release

1. Test the app on your Mac (Xcode, Cmd+R): dictation, Settings, the dictionary. **Cmd+U** runs the tests.
2. Raise the version in `project.yml`:
   - `MARKETING_VERSION`: the version people see, for example `"0.1.0"` → `"0.2.0"`.
   - `CURRENT_PROJECT_VERSION`: add 1, for example `"1"` → `"2"`. Auto updates compare this number,
     so a release that does not raise it reaches nobody. The GitHub build stops if you forget.
3. In `.github/release-notes.md`, write what is new under **What's new** and update the version in the
   `.dmg` file name. This text becomes the release page, and **What's new** shows in the update window.
4. Commit and push.

The tag must match `MARKETING_VERSION`: version `0.2.0` is tag `v0.2.0`.

## Way A: build on GitHub (automatic)

```bash
git tag v0.1.0
git push origin v0.1.0
```

1. GitHub builds the app on one of its Macs (**Actions** tab, about 10 to 20 minutes).
   If the two signing secrets are missing, the run shows a warning and the build is ad-hoc signed.
2. When it is green, open **Releases**. There is a **draft** release with
   `Verbly-0.1.0.dmg`, `Verbly-0.1.0.zip`, `SHA256SUMS.txt` and `appcast.xml` attached.
   If the `SPARKLE_PRIVATE_KEY` secret is missing, the build stops with an error instead.
3. Read the text once more (the pencil changes it), then press **Publish release**.
   Everyone's Verbly offers the update within a day.

To only check that the build works, without a release: **Actions > Release > Run workflow**.
The files appear under **Artifacts** on that run's page.

If the build fails, open the failed run in **Actions** and copy the red error lines.

## Way B: build on your Mac (no GitHub build minutes)

```bash
scripts/build-release.sh
```

The files are in `build/release/`. The script signs with **Verbly Release Signing** when it is in
your keychain. Otherwise it signs ad-hoc and prints a warning. It signs the update with the key from
your keychain (see the update key above). Then on GitHub: **Releases > Draft a new release**,
create the tag (for example `v0.1.0`), paste the text of `.github/release-notes.md`,
attach the four files from `build/release/` and press **Publish release**.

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
- **Homebrew.** See the Homebrew section below.
- **Checks on pull requests.** The **Build and test** workflow (`.github/workflows/pr-check.yml`) builds
  Verbly and runs `VerblyTests` on a GitHub Mac for every pull request, and cancels its older run when you
  push again. PRs that only change `.md` files, `design/` or `homebrew/` skip it. While the repository is
  private, each run takes roughly 10 to 20 minutes of the free Mac allowance, which Mac minutes use up much faster than Linux ones.
  A red check: open it, then **Summary > TestResults** has the full log.

## Homebrew

People can install Verbly with

```bash
brew install --cask patrikpavlin/tap/verbly
```

The cask lives in a second repository, `PatrikPavlin/homebrew-tap` (Homebrew finds
`patrikpavlin/tap` there). Its source is `homebrew/verbly.rb` in this repository, and the
**Homebrew** workflow (`.github/workflows/homebrew.yml`) writes it into the tap with the new
version and checksum every time you press **Publish release**. It runs on Linux, so it costs no
Mac build minutes.

### One time: create the tap

1. Create a **public** repository named exactly `homebrew-tap`:
   [github.com/new](https://github.com/new?name=homebrew-tap&visibility=public). Tick **Add a README file**.
2. Make a token that may write to it: GitHub > Settings > Developer settings >
   **Fine-grained tokens** > Generate new token. Repository access: **Only select repositories** >
   `homebrew-tap`. Permissions: **Contents: Read and write**. Pick a long expiry (or none).
3. In this repository: Settings > Secrets and variables > Actions > **New repository secret**,
   name `HOMEBREW_TAP_TOKEN`, paste the token.

Homebrew downloads the `.zip` from the release page, so **this repository must be public** too
before `brew install` works for anyone.

### Every release

Nothing extra: publish the release and the workflow updates the tap within a minute
(**Actions > Homebrew**). Without the secret, the run shows a warning and changes nothing.

To write the cask for a release that already exists (for example the first one, published before
the tap existed): **Actions > Homebrew > Run workflow**, version `0.1.0`. Or by hand on your Mac,
from a clone of the tap next to this repository:

```bash
CASK_OUT=../homebrew-tap/Casks/verbly.rb scripts/update-homebrew-cask.sh 0.1.0
```

Then commit and push the tap.

### Open Anyway and quarantine

Homebrew marks everything it downloads as "downloaded from the internet", like Safari does, and it
no longer has a `--no-quarantine` option. So Homebrew users also click **Open Anyway** once, in
System Settings > Privacy & Security. The cask's caveats tell them.

`brew upgrade` then keeps that approval: Homebrew passes it on to the new version when both are
signed by the same certificate. That is one more reason to sign every release with
**Verbly Release Signing**. An ad-hoc signed release asks for Open Anyway after every upgrade.

`brew uninstall --zap --cask verbly` removes the app, its settings and its downloaded models.
