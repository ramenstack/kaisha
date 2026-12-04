# Merge on a local pass

Kaisha's macOS checks don't run on GitHub. They moved to this Mac on 2026-11-30, when the repo was private and GitHub billed macOS runners at 10×; the repo is public since 2026-12-04, where standard runners are free, so moving them back is Ian's call. GitHub CI runs only the Linux lint. The macOS checks run on this Mac, and their pass is posted to the pull request as a `local/check` commit status. `ci-ok`, the one check a merge waits for, needs both:

- lint passed on GitHub;
- for a pull request that changes code, a successful `local/check` on its head commit, posted by `ramenstack`.

Docs-only pull requests need only the lint.

## The pieces

| Piece | Where | What it does |
|---|---|---|
| `scripts/verify.sh` | This repo | Runs the macOS checks (`--job macos`) or the same checks as CI's lint (`--job lint`). Refuses unless the branch contains the latest `main` |
| `local-check.sh` | Ian's `lean-ci` skill (outside the repo) | Runs `scripts/verify.sh --job macos` and records a pass for that exact commit, on a clean tree |
| `local-attest.sh` | Ian's `lean-ci` skill (outside the repo) | Posts the recorded pass to GitHub as a `local/check` commit status |
| `ci.yml` → `ci-ok` | GitHub | Green when lint passed and, for code changes, the head commit has a successful `local/check` from `ramenstack`. Waits up to 3 minutes for the status |
| `merge-when-green.sh` | Ian's `ship-it` skill (outside the repo) | Merges once nothing is failing or pending, at exactly the tested commit |

## What counts as a code change

A pull request needs the local pass when it touches any of these paths (the same list is in `ci.yml` and the `CLAUDE.md` Merge rule):

- `App/`, `AppTests/`, `UITests/`, `Widget/`, `Bridge/`, `Packages/`, `Config/`, `Simulator/`;
- `scripts/test-*` and `scripts/verify.sh`;
- `project.yml`, `.swiftlint.yml` and `.github/workflows/`.

## Run the checks

```bash
scripts/verify.sh --job macos   # the macOS checks: the part of the gate GitHub doesn't run
```

```bash
scripts/verify.sh --job lint    # the same checks as CI's lint job
```

```bash
scripts/verify.sh               # both
```

- **The macOS job:**
  - core tests, an unsigned build, the app snapshot and UI smoke tests, the bridge contract, and the status line wrapper;
  - every step gets a temp `KAISHA_HOME` and `KAISHA_CLAUDE_ROOT`, the app that hosts the tests included, so the real `~/.claude`, `~/.kaisha`, Application Support and the widget's data are never touched;
  - the UI test runner is signed ad hoc between building and testing. With signing off, Xcode leaves the runner's signature invalid, and macOS kills it before it connects. GitHub's runners let it run;
  - every Kaisha you have open (`/Applications`, or Debug builds from other worktrees) is closed just before the app tests, because an always-on-top office panel can cover the windows the UI tests click. When the run ends, passed or failed, the job reopens each of them in the background, with your real data, not the run's temp folders;
  - one run at a time on this Mac. The app tests take the screen and Kaisha's bundle ID, so two runs at once break each other's UI tests. A run from another worktree waits for `/tmp/kaisha-app-tests.lock`, up to 30 minutes, and says whose run holds it. A lock left by a run that died is cleared on its own.
- **While it runs** (about 2 minutes for the app tests):
  - you can keep working in other apps. macOS may keep Kaisha behind your browser or editor, so the UI tests bring it to the front before every click and key press;
  - leave Kaisha's own windows and its menu bar icon alone, and the pointer too. The clicks are real mouse events. On 2026-12-02, clicks on the welcome window during a run finished onboarding under a test and failed it.
- **The lint job:**
  - gitleaks over the tracked files, SwiftLint `--strict`, the docs converter and HTML check, sprites, sounds, contrast, perf audit logic, the appcast tool, and Semgrep `p/default`;
  - a gitleaks or SwiftLint version different from the one `ci.yml` pins fails the run; a different Semgrep version is only reported.
- **A branch behind `main` is refused,** so a pass always covers `main`'s latest changes. Run `git merge origin/main` first.

## Each code pull request

1. Commit. If `main` moved, merge `origin/main` into the branch.
2. `~/.claude/skills/lean-ci/scripts/local-check.sh`
3. Push.
4. `~/.claude/skills/lean-ci/scripts/local-attest.sh`
5. Open the pull request (`gh pr create`) if it doesn't exist yet.
6. `~/.claude/skills/ship-it/merge-when-green.sh <number>`

`ci-ok` waits up to 3 minutes for the status. If it finished first, run steps 2 and 4, then re-run it: `gh run rerun <run-id> --failed`. Every new push needs a new local pass for its head commit.

## One-time setup on a Mac

- **macOS Automation Mode** for the UI smoke tests: `automationmodetool enable-automationmode-without-authentication` (asks for an admin password) lets Xcode turn it on for each UI test run. `automationmodetool` then says "DOES NOT REQUIRE user authentication". Without it, the macOS job stops at that step instead of hanging, and no code pull request can merge. The trade-off: any process on that Mac can then switch UI automation on without a password. To undo it: `automationmodetool disable-automationmode-without-authentication`.
- **The `lean-ci` skill** runs `scripts/verify.sh --job macos` for this repo, and its `local-attest.sh` posts only for repositories Ian has opted in.

## Limits

- **A commit status is a claim** posted with Ian's GitHub token. `ci-ok` accepts only one posted by `ramenstack`, but `main` requires no check yet, so the guarantee comes from these scripts and the Merge rule, not from GitHub. Now that the repo is public, `ci-ok` can become a required check.
- **The checks run on this Mac's macOS and Xcode** (snapshot references exist for `macos-27`). An older macOS isn't covered any more; GitHub's runner was macOS 26 and only rendered the snapshots.
- **When GitHub Actions is blocked** (an outage), the lint never starts. `merge-when-green.sh --local-pass` lets a `local/check` pass stand in for checks whose jobs never started, but the local pass covers only the macOS checks: run `scripts/verify.sh --job lint` too. Using it is Ian's call.
- **Releases** still build, sign and notarize on a GitHub macOS runner (`release.yml`), only for a version tag and only after Ian approves the `release` environment. The unsigned dry run is local: `scripts/release.sh --unsigned`.
