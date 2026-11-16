---
description: Record and redact real Claude Code payloads into KaishaCore test fixtures
---

1. Run `scripts/capture-fixtures.sh` (read-only toward `~/.claude`; never copies `*.key` files).
2. Review the diff under `Packages/KaishaCore/Tests/KaishaCoreTests/Fixtures/` — confirm no real names, paths, branch names, commands, prompts, or message text remain (search for the home directory path, project names, and long free-text strings).
3. Run `swift test --package-path Packages/KaishaCore`; if contract tests fail because Claude Code added/removed fields, update the tolerant decoders and note the Claude Code version in `docs/progress-log.md`.
