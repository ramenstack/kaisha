# Releasing Kaisha

How a signed release is made, and the one-time setup it needs. Kaisha ships as a notarized DMG with Sparkle 2 updates (stable and beta channels).

The pipeline is built:
- `scripts/release.sh` packages the app;
- `.github/workflows/release.yml` signs and publishes;
- `scripts/release/appcast.py` makes the signed update feed.

What's left is Ian's one-time setup below. Never publish a release or push a tag by hand: releases only go through the workflow.

## How a release runs

1. **Dry run on your Mac** (no keys needed): `scripts/release.sh --unsigned` builds a universal app, a DMG and an appcast entry in `build/release/<version>`. The appcast is signed with a throwaway key.
   - To install a DMG on your own Mac, use `scripts/release.sh --local` instead. It signs with your Apple Development team from `Config/Local.xcconfig`, as `scripts/rebuild-and-run.sh` does, and checks that the signature names the bundle ID. An unsigned app can't show notifications (macOS refuses them) or share the widget's App Group. Neither build is notarized; don't publish either.
2. **Release PR:** Actions → **release-please** → Run workflow. It opens a pull request with `CHANGELOG.md` and the new version in `project.yml`.
3. **Merge that PR.** release-please then starts `release.yml` on the new tag.
   - release-please opens or updates the PR with the Actions token, which starts no CI, and `main` requires `ci-ok`. So the release-please workflow starts `ci` on the PR's branch itself (the step **Run CI on the release PR**), which runs every check, the macOS job included. If `ci-ok` is missing anyway, close and reopen the PR.
   - Merge it with `merge-when-green.sh` once `ci-ok` is green (Merge rule in `CLAUDE.md`).
4. **Approve the `release` run.** The environment waits for Ian. The job then:
   - signs with Developer ID;
   - notarizes the app and the DMG, and staples them;
   - signs the appcast (EdDSA);
   - attaches the DMG and `appcast.xml` to the GitHub Release.

A run of `release.yml` from a branch does nothing. The unsigned dry run is step 1, on your Mac, like the other macOS checks, so the only macOS job on GitHub is this signed one, after your approval.

## One-time setup (Ian)

### 1. Apple Developer Program and certificates

1. Enroll at https://developer.apple.com/programs/enroll/ (Individual) and wait for approval.
2. Xcode → Settings → Accounts → your team → **Manage Certificates…** → **+** → **Developer ID Application**.
3. Export the certificate:
   1. Keychain Access → My Certificates → "Developer ID Application: … (TEAMID)" → right-click → **Export…** → a `.p12` with a strong password.
   2. Run `base64 -i DeveloperID.p12 | pbcopy`, then delete the `.p12`.
4. Make the notarization key:
   1. https://appstoreconnect.apple.com/access/integrations/api → **Team Keys** → **+** → name "Kaisha notarization", access **Developer** → **Generate**.
   2. Download `AuthKey_<ID>.p8` (you can only do this once), and note the **Key ID** and **Issuer ID**.
   3. Run `base64 -i AuthKey_<ID>.p8 | pbcopy`.

### 2. Sparkle keys

1. Download `Sparkle-2.10.1.tar.xz` from https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1 and extract it.
2. Run `./bin/generate_keys`. The private key goes to your login Keychain, and it prints the public key: that's `KAISHA_SPARKLE_PUBLIC_KEY` below.
3. Run `./bin/generate_keys -x sparkle_private_key.txt`, copy the file's contents into the `SPARKLE_ED_PRIVATE_KEY` secret below, then delete the file.

Never rotate this key casually: installed copies only accept updates signed by it.

### 3. GitHub settings

All of these are under github.com/ramenstack/kaisha → Settings.

1. **Environments → New environment `release`:**
   - Required reviewers: Ian.
   - Deployment branches and tags: Selected, with only the tag rule `v*`.
2. **Environment secrets:** `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD`, `NOTARY_KEY_P8_BASE64`, `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID`, `SPARKLE_ED_PRIVATE_KEY`.
3. **Environment variables:** `DEVELOPMENT_TEAM` (your Team ID), `KAISHA_SPARKLE_PUBLIC_KEY`, `KAISHA_APPCAST_URL` and `KAISHA_DOWNLOAD_BASE` (both `https://`).
4. **Actions → General → Workflow permissions:** tick "Allow GitHub Actions to create and approve pull requests" (release-please needs it).

**The public host is not chosen yet.** Builds only check for updates when `KAISHA_APPCAST_URL` is set.
- One option is a small public repo, `ramenstack/kaisha-releases`, with GitHub Pages. `KAISHA_APPCAST_URL` would then be `https://ramenstack.github.io/kaisha-releases/appcast.xml`.
- Once one is picked, the workflow needs an upload step for it.

### 4. First release and a clean-account install

1. Run the release as in [How a release runs](#how-a-release-runs), then check the GitHub Release has the DMG and `appcast.xml`.
2. System Settings → Users & Groups → **Add User…** (Standard), then log in to it.
3. Open the DMG, drag Kaisha to Applications and launch it. Expect only the normal "downloaded from the internet" prompt.
4. Run `spctl -a -vv /Applications/Kaisha.app`. It should say "source=Notarized Developer ID". Then check:
   - the menu bar icon;
   - onboarding;
   - the widget in the gallery;
   - that there's no App Group prompt.
5. With Claude Code installed there:
   1. Settings → Enhanced Mode → **Enable Enhanced Mode**.
   2. Start a session; the office should react live.
   3. **Disable Enhanced Mode**. `~/.claude/settings.json` should match the backup.
6. Quit, then delete `/Applications/Kaisha.app`, `~/Library/Application Support/Kaisha` and `~/.kaisha`. Nothing of Kaisha should remain in `~/.claude/settings.json`.
7. After a second release, Settings → General → Updates → **Check for Updates…** should install it. Then delete the test user.

The pipeline's design and its security review are in the progress log, 2026-11-17 "Phase 1.1 · D".
