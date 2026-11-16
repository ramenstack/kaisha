---
description: Pre-release checklist for a Kaisha build
---

Verify, in order, and report a pass/fail table:
1. `scripts/lint.sh`, `swift test --package-path Packages/KaishaCore`, and `xcodebuild -scheme Kaisha -destination 'platform=macOS' test` all pass.
2. The `security-reviewer` agent reports no blocking issues for changes since the last tag.
3. `docs/implementation-plan.md` boxes for the release scope are ticked; `docs/progress-log.md` and `CHANGELOG.md` are updated.
4. (Phase 1.1+) The notarized DMG installs on a clean macOS user account, Gatekeeper passes, the widget appears, Enhanced Mode enables and fully uninstalls.
5. Version numbers: `MARKETING_VERSION` matches the tag; build number increments.
