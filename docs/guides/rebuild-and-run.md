# Rebuild and relaunch Kaisha

Kaisha has no installer yet, so a fix reaches your Mac only when you rebuild from `main` and relaunch. Do it whenever a pull request merges. The Enhanced Mode fix of `2026-11-27` is one example: older builds can't open the Enhanced Mode tab at all.

## One command

From the repository folder:

```bash
scripts/rebuild-and-run.sh
```

It runs these steps, stopping at the first one that fails:

1. Pulls `main` (it refuses to run on another branch; pass `--no-pull` to build what's checked out).
2. Regenerates the Xcode project with `xcodegen`.
3. Builds the Debug app with `xcodebuild`, into the same DerivedData folder Xcode uses, so it's the same app as ⌘R.
4. Quits the running Kaisha (waits up to 10 s, then stops it) and opens the new build.

Options: `--no-pull` builds the current checkout; `--no-relaunch` builds without touching the running app. An incremental rebuild takes about 10 seconds; a clean one a few minutes.

## In Xcode instead

1. Quit Kaisha: menu bar 会社 icon → **Quit**.
2. In Terminal, from the repository folder:
   ```bash
   git switch main && git pull --ff-only && xcodegen generate
   ```
3. Open `Kaisha.xcodeproj`, pick the **Kaisha** scheme and **My Mac**, then press ⌘R.

## Check you're on the new build

- The script ends with "Kaisha is running the build from `<commit>`". Compare it with `git log --oneline -1`.
- From the menu: **Settings… → Enhanced Mode**. If the tab opens and shows **What it changes**, you're on a build with the fix.

## Then turn on Enhanced Mode

**Settings… → Enhanced Mode → Enable Enhanced Mode**, then restart running Claude Code sessions. The full steps and every problem message are in the [Enhanced Mode guide](enhanced-mode.md).

## If something goes wrong

| What you see | Fix |
|---|---|
| `xcodegen not found` | Run `scripts/bootstrap.sh` once (Homebrew tools and pre-commit hooks). |
| A signing error, or a warning about building unsigned | Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig` and set your `DEVELOPMENT_TEAM`. Unsigned builds run, but the widget can't read its App Group. |
| `on '<branch>', not main` | `git switch main`, or run with `--no-pull` to build the branch on purpose. |
| `git pull` refuses (local changes) | Commit or stash them, then run the script again. |
| A `kaisha://` link opens an old copy | Delete stray copies of `Kaisha.app` (Downloads, old DerivedData folders), then relaunch with the script. |
| Two Kaisha icons in the menu bar | Quit both from their menus and run the script again. |
