## Summary
<!-- What changed and why (1–3 sentences). Link the implementation-plan step / FR number. -->

## Change type
- [ ] feat
- [ ] fix
- [ ] docs
- [ ] refactor
- [ ] test
- [ ] chore / ci / build

## Testing
<!-- Commands run and results. Tests never touch the real ~/.claude (KAISHA_CLAUDE_ROOT / KAISHA_HOME). -->
- [ ] `swift test --package-path Packages/KaishaCore`
- [ ] `xcodebuild -scheme Kaisha -destination 'platform=macOS' test`
- [ ] Manually verified with the simulator or live sessions
- [ ] Code changes: `scripts/verify.sh --job macos` passed locally (recommended; CI's `macos` job runs the same — docs/guides/local-verify.md)
- [ ] CI `ci-ok` is green on the latest commit (required before merge — see CLAUDE.md "Merge rule")

## Screenshots / GIF (UI changes)

## Security considerations
<!-- Installer / IPC / bridge stdout contract / redaction / process spawning / Apple Events — anything touched? -->

## Breaking change?
- [ ] Yes — describe the migration:
- [ ] No

## Rollback plan
<!-- Revert PR? Disable Enhanced Mode? Data/config migration to undo? -->
