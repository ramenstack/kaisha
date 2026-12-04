# ADR-0006: Free and open source, with no licensing or payments

- **Status:** Accepted
- **Date:** 2026-11-28
- **Supersedes:** the paid v2 plan (PRD §3 goal 5, §20 v2) and the Lemon Squeezy line in ADR-0003

## Context
The PRD planned to sell Kaisha in v2:
- a one-time price of $19–29, a subscription or Setapp (PRD Open Question 5);
- a 14-day trial and license keys through Lemon Squeezy as Merchant of Record;
- an EULA.

Two things changed:
- **Lemon Squeezy is going away.** It is folding into Stripe Managed Payments, so the licensing plan needed a new provider before any work started.
- **Ian decided Kaisha will be free.** On 2026-11-28 he said: no license activation, free and open source eventually, donations perhaps later.

## Decision
1. **Kaisha is free.** It has no price, no trial, no license keys, no activation and no paid sprite packs. No code for any of these goes into the app.
2. **Code: MIT.** The MIT License covers everything that is code: the app, widget, bridge, KaishaCore, scripts, tests and build files. Sparkle uses it too, and it's the most common license for Mac menu bar apps.
3. **Art, sounds and docs: CC BY 4.0** (`LICENSE-ASSETS.md`). Anyone may reuse them with credit. Code samples inside the docs stay MIT.
4. **The name and icon aren't licensed** (`TRADEMARKS.md`). Forks rename themselves and change the icon; "based on Kaisha" is fine. This keeps official builds recognizable.
5. **Contributions come in under the same licenses**, with a DCO sign-off (`CONTRIBUTING.md`). There is no contributor license agreement.
6. **Third-party notices** live in `THIRD_PARTY_NOTICES.md`: Sparkle (MIT, with BSD-2-Clause, MIT and zlib parts) and Swift Argument Parser (Apache-2.0 with the Runtime Library Exception). They have to ship inside the app before the first public release.
7. **Donations may come later** as a link (GitHub Sponsors or similar) in the README and the About window. Kaisha never limits features for people who don't donate, and has no in-app payments.

## Alternatives considered
- **GPL-3.0.** Forks would have to stay open source, which blocks closed-source resales. But it adds rules for everyone who reuses the code. And Kaisha can't go on the App Store anyway: it isn't sandboxed (ADR-0003).
- **Apache-2.0.** It adds an explicit patent grant and NOTICE handling. That's more process than a solo Mac app needs. MIT is compatible with both of Kaisha's dependencies.
- **Stay paid with Stripe Managed Payments or another Merchant of Record.** That means licensing code, a trial, a store, tax handling and buyer support. Ian chose free instead.

## Consequences
- **No billing.** The PRD, plan and compliance roadmap no longer mention a store, pricing, an EULA, sales tax or a Merchant of Record. A short privacy statement ("Kaisha collects nothing") replaces the EULA and privacy policy pair.
- **The code is ready to go public.** The repository stays private until Ian makes it public, after a scan of the full git history for secrets (made public 2026-12-04). Public repositories get GitHub Actions minutes free, macOS runners included.
- **MIT can't be taken back.** A version published under MIT stays MIT for whoever has it. Ian is the only copyright holder, so he can change the license for future versions until outside contributions arrive.
- **Signing still matters.** A free app still needs a Developer ID and notarization to install cleanly through Gatekeeper and Homebrew. PRD Open Question 6, the $99 a year Apple Developer Program, stays open.
- These are the standard license texts, not legal advice.
