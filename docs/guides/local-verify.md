# Merge on a local pass

Kaisha's pull requests normally merge when GitHub CI's `ci-ok` is green. When GitHub Actions is unavailable (no minutes left, an outage), or to save the macOS minutes, the same checks can run on this Mac instead. A pass is then posted to the pull request and merged the usual way.

## The pieces

| Piece | Where | What it does |
|---|---|---|
| `scripts/verify.sh` | This repo | Runs every check CI runs, with CI's pinned tool versions. Refuses unless the branch contains the latest `main` |
| `local-check.sh` | Ian's `lean-ci` skill | Runs the repo's checks and records a pass for that exact commit, on a clean tree |
| `local-attest.sh` | Ian's `lean-ci` skill | Posts the recorded pass to GitHub as a `local/check` commit status |
| `merge-when-green.sh` | Ian's `ship-it` skill | Merges once nothing is failing or pending, at exactly the tested commit |

## Run the checks

```bash
scripts/verify.sh               # both CI jobs
```

```bash
scripts/verify.sh --job lint    # CI's lint job only
```

```bash
scripts/verify.sh --job macos   # CI's macOS job only
```

- **The lint job:** gitleaks over the tracked files, SwiftLint `--strict`, the docs converter and HTML check, sprites, sounds, contrast, perf audit logic, the appcast tool, and Semgrep `p/default`.
- **The macOS job:** core tests, an unsigned build, the app snapshot and UI smoke tests, the bridge contract, and the status line wrapper.
- **Tool versions:** a gitleaks or SwiftLint version different from the one `ci.yml` pins fails the run. A different Semgrep version is only reported.
- **A branch behind `main`** is refused, because CI tests a pull request merged with `main`. Run `git merge origin/main` first.

## What's needed before a local pass can merge

| # | Step | Who |
|---|---|---|
| 1 | Turn on macOS Automation Mode once, so the UI smoke tests can run: `automationmodetool enable-automationmode-without-authentication`. Without it, the macOS job stops at that step instead of hanging | Ian (needs his password) |
| 2 | Opt the repo in: add `ramenstack/kaisha` to `~/.claude/skills/lean-ci/attest-allowed` | Ian |
| 3 | Point `local-check.sh` at `scripts/verify.sh`. Its command list for this repo (`repos/ramenstack__kaisha.sh` in the skill) runs only the macOS job and predates the main check | After Ian picks a setup |
| 4 | Let the local pass stand in for checks GitHub never started. While Actions is blocked, every push leaves failed checks, and `merge-when-green.sh` never merges over a failure unless it runs with `--local-pass`: then a successful `local/check` status stands in for checks whose jobs never started. A check that ran and failed still stops the merge | Ready (`--local-pass`, added 2026-11-29); using it is Ian's call, with step 5 |
| 5 | Update the merge rule in `CLAUDE.md`: the gate is `ci-ok`, or a `local/check` pass from this flow | Ian's yes; its own pull request |

## Then, for each pull request

1. Merge `main` into the branch, if it moved, and push.
2. `~/.claude/skills/lean-ci/scripts/local-check.sh`
3. `~/.claude/skills/lean-ci/scripts/local-attest.sh`
4. `~/.claude/skills/ship-it/merge-when-green.sh --local-pass <number>`

## Limits

- **A commit status is a claim** posted with Ian's GitHub token. GitHub's Free plan can't require checks on a private repo, so the guarantee comes from these scripts, not from GitHub.
- **Some things only CI covers.** The local pass runs on this Mac's macOS and Xcode. CI's runner is older (macOS 26), and it has no snapshot references, so CI only renders the snapshots.
