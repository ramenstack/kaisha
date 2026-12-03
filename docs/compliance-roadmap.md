# Kaisha — Compliance Roadmap

> Kaisha handles no regulated data and sends nothing off the device, so no formal regime applies. It's free and open source (ADR-0006): no store, no payments, no license keys, no buyer data. This roadmap lists what must exist before Kaisha **goes public** (Phase 2). Status: DONE / READY (enabled by architecture, needs paperwork) / TODO / N/A.

## Privacy (GDPR / UK GDPR / CCPA)

| Control | Status | Implementation path |
|---|---|---|
| Data minimization | READY | Local-only; no transcript content persisted (PRD §11, §13.5) |
| No telemetry or analytics | READY | No SDKs; network limited to `gh` (with the user's own auth) and Sparkle update checks |
| Privacy statement | TODO | A few lines in the README, the site and About: "Kaisha collects nothing. Update checks fetch the appcast, which the host sees as a normal web request." |
| Buyer data | N/A | Nothing is sold, so there's no buyer data and no processor |
| Data subject requests | N/A | Ian holds no user data |
| Local data deletion | TODO | "Reset Kaisha" in Settings + documented paths (`~/Library/Application Support/Kaisha`, `~/.kaisha`, App Group container) |

## Open-source licensing

| Control | Status | Implementation path |
|---|---|---|
| Code license | DONE | `LICENSE`: MIT (ADR-0006) |
| Art, sounds and docs license | DONE | `LICENSE-ASSETS.md`: CC BY 4.0, with what it covers and how to credit |
| Trademark hygiene | DONE | `TRADEMARKS.md`: the Kaisha name and icon aren't licensed, forks rename. Nominative "for Claude Code" only; no Anthropic logos in icon or art; disclaimer in README and site |
| Third-party notices | DONE (file) / TODO (app) | `THIRD_PARTY_NOTICES.md` (Sparkle MIT with BSD-2-Clause, MIT and zlib parts; Swift Argument Parser Apache-2.0). Ship it in the app bundle with an Acknowledgements view in About before the first public release |
| Contributions | DONE | `CONTRIBUTING.md`: same licenses in and out, DCO sign-off, no CLA |
| Art & font provenance | TODO | Provenance log in `docs/art/references/README.md`; confirm each image tool's terms allow open licensing; DotGothic16 OFL file and notice when the font is added |
| Public repository | IN PROGRESS | Done 2026-12-03: gitleaks over the full history (clean) and private details out of the tracked files. Left (Ian): the old commits and pull requests go public with the repository and still hold the earlier wording, so choose between publishing them as they are and a fresh repository; then make it public and turn on private vulnerability reporting |
| EULA, sales tax / VAT, Merchant of Record | N/A | Free: the MIT and CC BY licenses are the terms |

## Apple platform

| Control | Status | Implementation path |
|---|---|---|
| Developer ID signing | READY | Pipeline in `scripts/release.sh` and `.github/workflows/release.yml`; needs Ian's Developer ID (Apple Developer Program enrollment, Developer ID Application certificate) |
| Notarization + stapling | READY | `xcrun notarytool` and `stapler` in `scripts/release.sh`, run by `release.yml`; needs Ian's App Store Connect notary key |
| Hardened runtime, minimal entitlements | READY | ADR-0003 |
| Permission usage strings | DONE | `NSAppleEventsUsageDescription` in `App/Info.plist` (Terminal, iTerm2). Notifications need no usage string |

## Security assurance (SOC 2-style, lightweight)

| Control | Status | Implementation path |
|---|---|---|
| Change management via PRs | DONE | GitHub Flow + ship-it flow |
| Dependency scanning | DONE | Dependabot (SPM + Actions) |
| SAST + secrets scanning | DONE | Semgrep in CI; gitleaks in CI and pre-commit |
| Signed updates | READY | Sparkle EdDSA: `scripts/release.sh` signs and verifies the appcast (`scripts/release/appcast.py`), run by `release.yml`; needs Ian's Sparkle keys |
| Vulnerability SLAs | READY | PRD §13.9; private reporting in `CONTRIBUTING.md` |
| Incident response runbook | TODO (Phase 2) | Triage, patch release, user notice |

## Before going public (in order)
1. ~~gitleaks over the full git history; nothing personal in tracked files~~ Done 2026-12-03. Still to decide: publish the old commits and pull requests as they are, or start a fresh repository
2. Make the repository public; turn on private vulnerability reporting
3. Apple Developer enrollment → signed + notarized DMG on a clean account
4. Licenses and notices in the app bundle (About → Acknowledgements) + privacy statement
5. "Reset Kaisha" local data deletion
6. Art/font provenance verified for open licensing
7. Support policy + incident runbook
