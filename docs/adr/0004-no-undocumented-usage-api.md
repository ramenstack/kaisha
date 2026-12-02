# ADR-0004: Plan limits only from the status line; never read Claude credentials

- **Status:** Accepted; amended by [ADR-0007](0007-plan-limits-from-a-headless-check.md) (2026-12-02), which adds Kaisha's own headless request as a second source of plan limits
- **Date:** 2026-11-16

## Context
Users want 5-hour and weekly plan usage (what `/usage` shows). The only documented, machine-readable source is the status line stdin field `rate_limits.five_hour` / `rate_limits.seven_day` (`used_percentage`, `resets_at`), which is present for Pro/Max subscribers after the first API response in a session. Community tools sometimes read Claude Code's OAuth token from the macOS Keychain and call undocumented usage endpoints.

## Decision
Kaisha reads plan limits **only** from status line snapshots delivered by its own wrapper (Enhanced Mode). It **never** reads Claude Code credentials or Keychain items, and never calls undocumented Anthropic endpoints. Token counts and estimated cost come from local transcripts and the status line `cost` field.

## Consequences
- Plan limits update only while at least one session is active; the UI shows "as of <time>" when the data is stale (> 15 min).
- No credential-handling risk, no terms-of-service gray area, and nothing a security-conscious buyer would object to.
- If Anthropic ships a documented usage API or file, adopt it via a new ADR.
