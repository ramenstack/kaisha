# ADR-0003: Direct distribution (notarized DMG + Sparkle), no App Sandbox, no Mac App Store

- **Status:** Accepted
- **Date:** 2026-11-16

## Context
Kaisha must read `~/.claude/**`, spawn `claude`, `gh`, and `tmux`, send Apple Events to terminals, and (in Enhanced Mode) edit `~/.claude/settings.json`. The App Sandbox, which the Mac App Store requires, blocks arbitrary home-directory access and spawning user-installed CLIs. Security-scoped bookmarks would need the user to pick `~/.claude` manually and still would not allow spawning `claude` or `gh`.

## Decision
- The main app is **not sandboxed**, with the **hardened runtime** enabled and minimal entitlements (App Group; Apple Events usage descriptions for Terminal and iTerm2).
- The widget extension is sandboxed (WidgetKit requirement) and reads only the App Group snapshot.
- Distribution: Developer ID–signed, notarized, stapled DMG on GitHub Releases (later a product site), with Sparkle 2.10.1 auto-updates (EdDSA-signed appcast). A Homebrew cask follows in v2.

## Consequences
- Requires an Apple Developer Program membership ($99/yr) before public distribution (Phase 1.1).
- No App Store discovery or payments. Kaisha is free and open source, with no licensing (ADR-0006 replaced the Lemon Squeezy plan).
- Trust must be earned through transparency: an Enhanced Mode diff preview, local-only data, and a clear privacy statement.
