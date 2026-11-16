# Kaisha — Compliance Roadmap

> v1 handles no regulated data and sends nothing off the device, so no formal regime applies. This roadmap lists what must exist before Kaisha is **sold** (Phase 2). Status: DONE / READY (enabled by architecture, needs paperwork) / TODO / N/A.

## Privacy (GDPR / UK GDPR / CCPA)

| Control | Status | Implementation path |
|---|---|---|
| Data minimization | READY | Local-only; no transcript content persisted (PRD §11, §13.5) |
| No telemetry or analytics | READY | No SDKs; network limited to `gh`, Sparkle, licensing |
| Privacy policy | TODO | One page: "Kaisha collects nothing; license activation shares license key + instance id with Lemon Squeezy" |
| Processor for buyer data | TODO | Lemon Squeezy (Merchant of Record) handles buyer email, tax, invoices; link its DPA in the privacy policy |
| Data subject requests | READY | Nothing held by Ian; buyer data requests go via Lemon Squeezy |
| Local data deletion | TODO | "Reset Kaisha" in Settings + documented paths (`~/Library/Application Support/Kaisha`, `~/.kaisha`, App Group container) |

## Commercial & legal

| Control | Status | Implementation path |
|---|---|---|
| EULA | TODO | Standard single-user software license; no warranty; license-key terms |
| Trademark hygiene | READY | Brand "Kaisha"; nominative "for Claude Code" only; no Anthropic logos in icon or art; disclaimer in README and site |
| Art & font licensing | TODO | Provenance log in `docs/art/references/README.md`; DotGothic16 OFL notice in About; confirm commercial terms of every image tool used |
| Third-party licenses | TODO | Acknowledgements screen (Sparkle MIT, swift-argument-parser Apache-2.0, fonts OFL) |
| Sales tax / VAT | READY | Lemon Squeezy is Merchant of Record |

## Apple platform

| Control | Status | Implementation path |
|---|---|---|
| Developer ID signing | TODO (Phase 1.1) | Apple Developer Program enrollment; Developer ID Application certificate |
| Notarization + stapling | TODO (Phase 1.1) | `xcrun notarytool` in `release.yml` |
| Hardened runtime, minimal entitlements | READY | ADR-0003 |
| Permission usage strings | TODO | Apple Events (Terminal, iTerm2), notifications — clear, honest copy |

## Security assurance (SOC 2-style, lightweight)

| Control | Status | Implementation path |
|---|---|---|
| Change management via PRs | DONE | GitHub Flow + ship-it flow |
| Dependency scanning | TODO (Phase 0) | Dependabot (SPM + Actions) |
| SAST + secrets scanning | TODO (Phase 0) | Semgrep + gitleaks in CI and pre-commit |
| Signed updates | TODO (Phase 1.1) | Sparkle EdDSA |
| Vulnerability SLAs | READY | PRD §13.9 |
| Incident response runbook | TODO (Phase 2) | Support inbox, triage, patch release, user notice |

## Pre-sale checklist (in order)
1. Apple Developer enrollment → signed + notarized DMG on a clean account
2. Lemon Squeezy store, product, license keys
3. EULA + privacy policy + acknowledgements
4. "Reset Kaisha" local data deletion
5. Art/font provenance verified for commercial use
6. Support policy + incident runbook
