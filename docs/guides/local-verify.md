# The macOS checks

Kaisha's macOS checks run on GitHub, in `ci.yml`'s `macos` job, for every pull request that changes code. You can run the very same script on your Mac before pushing: `scripts/verify.sh --job macos`. `ci-ok`, the one check a merge waits for (the ruleset `main: ci-ok required`), needs:

- lint passed;
- for a pull request that changes code, the `macos` job passed.

Docs-only pull requests need only the lint.

From 2026-11-30 to 2026-12-04 the macOS checks ran only on Ian's Mac, because GitHub billed macOS runners at 10× while the repo was private, and their pass was posted as a `local/check` commit status. The repo is public since 2026-12-04, where standard runners are free, so they moved back to GitHub, and `local/check` is no longer part of the gate.

## The pieces

| Piece | Where | What it does |
|---|---|---|
| `scripts/verify.sh` | This repo | Runs the macOS checks (`--job macos`) or the same checks as CI's lint (`--job lint`). On your Mac it refuses unless the branch contains the latest `main` |
| `ci.yml` → `changes` | GitHub, Linux | Lists the pull request's files and says whether it changes code. A manual run, or one release-please starts, counts as code |
| `ci.yml` → `lint` | GitHub, Linux | gitleaks, SwiftLint, docs, sprites, sounds, contrast, perf audit logic, the appcast tool, Semgrep |
| `ci.yml` → `macos` | GitHub, `xcode-27` | Selects the newest released Xcode, installs XcodeGen, runs `scripts/verify.sh --job macos`. Skipped when no code changed |
| `ci.yml` → `ci-ok` | GitHub, Linux | Green when lint passed and, for code changes, `macos` passed |
| `merge-when-green.sh` | Ian's `ship-it` skill (outside the repo) | Merges once nothing is failing or pending, at exactly the tested commit |

## Why `xcode-27`

- Snapshot references are per macOS major version: `AppTests/__Snapshots__/macos-27`, recorded on Ian's Mac. On a major without references, the snapshots are only rendered (right size, not blank), not compared.
- `xcode-27` is GitHub's image on macOS 27 (27.0.1 in December 2026, with Xcode 27.0 to 27.2). `macos-latest` is still macOS 26, so it would only render them.
- It's a standard runner, free on a public repo. `xcode-27-xlarge` is a larger runner, which is billed: don't use it.

## What counts as a code change

A pull request runs the macOS job when it touches any of these paths (the same list is in `ci.yml` and the `CLAUDE.md` Merge rule):

- `App/`, `AppTests/`, `UITests/`, `Widget/`, `Bridge/`, `Packages/`, `Config/`, `Simulator/`;
- `scripts/test-*` and `scripts/verify.sh`;
- `project.yml`, `.swiftlint.yml` and `.github/workflows/`.

## Run the checks on your Mac

```bash
scripts/verify.sh --job macos   # what CI's macos job runs
```

```bash
scripts/verify.sh --job lint    # the same checks as CI's lint job
```

```bash
scripts/verify.sh               # both
```

Running it before you push is recommended, not required: a failure shows up in minutes, without a CI round trip, and your Mac compares the snapshots on the macOS release they were recorded on.

- **The macOS job:**
  - core tests, an unsigned build, the app snapshot and UI smoke tests, the bridge contract, and the status line wrapper;
  - every step gets a temp `KAISHA_HOME` and `KAISHA_CLAUDE_ROOT`, the app that hosts the tests included, so the real `~/.claude`, `~/.kaisha`, Application Support and the widget's data are never touched;
  - the UI test runner is signed ad hoc between building and testing. With signing off, Xcode leaves the runner's signature invalid, and macOS kills it before it connects. GitHub's runners let it run either way;
  - every Kaisha you have open (`/Applications`, or Debug builds from other worktrees) is closed just before the app tests, because an always-on-top office panel can cover the windows the UI tests click. When the run ends, passed or failed, the job reopens each of them in the background, with your real data, not the run's temp folders;
  - one run at a time on this Mac. The app tests take the screen and Kaisha's bundle ID, so two runs at once break each other's UI tests. A run from another worktree waits for `/tmp/kaisha-app-tests.lock`, up to 30 minutes, and says whose run holds it. A lock left by a run that died is cleared on its own.
- **While it runs** (about 2 minutes for the app tests):
  - you can keep working in other apps. macOS may keep Kaisha behind your browser or editor, so the UI tests bring it to the front before every click and key press;
  - leave Kaisha's own windows and its menu bar icon alone, and the pointer too. The clicks are real mouse events. On 2026-12-02, clicks on the welcome window during a run finished onboarding under a test and failed it.
- **The lint job:**
  - gitleaks over the tracked files, SwiftLint `--strict`, the docs converter and HTML check, sprites, sounds, contrast, perf audit logic, the appcast tool, and Semgrep `p/default`;
  - a gitleaks or SwiftLint version different from the one `ci.yml` pins fails the run; a different Semgrep version is only reported.
- **A branch behind `main` is refused,** so a pass always covers `main`'s latest changes. Run `git merge origin/main` first. In GitHub Actions the script skips this check: a pull request run already tests the branch merged with `main`.

## Each pull request

1. Commit. If `main` moved, merge `origin/main` into the branch.
2. For a code change, `scripts/verify.sh --job macos` (recommended).
3. Push, and open the pull request (`gh pr create`) if it doesn't exist yet.
4. `~/.claude/skills/ship-it/merge-when-green.sh <number>`

Every new push runs CI again.

## One-time setup on a Mac

- **macOS Automation Mode** for the UI smoke tests: `automationmodetool enable-automationmode-without-authentication` (asks for an admin password) lets Xcode turn it on for each UI test run. `automationmodetool` then says "DOES NOT REQUIRE user authentication". Without it, the macOS job on your Mac stops at that step instead of hanging; CI still runs the checks. The trade-off: any process on that Mac can then switch UI automation on without a password. To undo it: `automationmodetool disable-automationmode-without-authentication`.
- GitHub's runners need no setup.

## Limits

- **Snapshots compare on two macOS releases.** Your Mac (27.2) and the runner (27.0.1 in December 2026) are both macOS 27, so both compare against the same references, within the tolerance in `AppTests/SnapshotSupport.swift`. Record references on your Mac. When GitHub's image moves to a new macOS major, its snapshots only render until references exist for that major.
- **Snapshots are sRGB.** Every render goes into an sRGB bitmap, whatever the main display is (a built-in Display P3 screen, an external monitor, a runner's virtual display), so the references hold the theme's exact colours and fit every Mac on that macOS version. Before 2026-12-04 the SwiftUI renders followed the main display's colour profile, and references recorded on one display failed on another.
- **A green `ci-ok` covers `main` as it was when CI ran.** The ruleset doesn't require the branch to be up to date, so if `main` moved since, merge it into the branch and let CI run again before merging.
- **When GitHub Actions can't run** (an outage), nothing merges: the ruleset requires `ci-ok` with no bypass, so a local pass can't stand in for it.
- **Releases** build, sign and notarize on a GitHub macOS runner (`release.yml`), only for a version tag and only after Ian approves the `release` environment. The unsigned dry run is local: `scripts/release.sh --unsigned`.
