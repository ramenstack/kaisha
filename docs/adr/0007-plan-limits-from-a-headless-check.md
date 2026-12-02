# ADR-0007: Plan limits from a headless Claude request when no status line brings them

- **Status:** Accepted
- **Date:** 2026-12-02
- **Amends:** [ADR-0004](0004-no-undocumented-usage-api.md)

## Context
ADR-0004 lets Kaisha read plan limits only from the status line. The status line runs only in terminal sessions, and the Claude desktop app never runs it. That was checked on 2026-11-28, and again on 2026-12-02 with 9 of 10 sessions in the desktop app: Kaisha's wrapper had not run since 2026-11-27. So the Time Card stayed empty for anyone who works in the desktop app.

Claude Code's docs list no other source a separate program can read:
- No hook input carries limits.
- OpenTelemetry has no limit metric.
- `/usage` has no machine-readable form.

The Agent SDK does document a `RateLimitEvent`. Its `rate_limit_info` has `status`, `resets_at`, `rate_limit_type` (`five_hour`, `seven_day`, …) and `utilization` (0.0–1.0).

A headless request, `claude -p --output-format stream-json`, prints that event. On 2026-12-02, with Claude Code 2.1.333, it printed:
- in camelCase, the binding window's type and reset time at the top level;
- both windows, each with `utilization` and `resetsAt`, under `unifiedWindows`. The docs don't list this field.

One request on Haiku costs about 2,600 tokens with no tools and a one-line system prompt (about $0.0005 at API prices), and counts toward the plan.

## Decision
Kaisha may read plan limits from its own headless request, as well as from the status line.

- **Off by default.** Settings → Time card → "Check plan limits with a small Claude request", or **Turn On Limit Checks** on the card. Each check is a real request on your plan, so Kaisha never starts sending them on its own.
- **The request:**
  - `claude -p "OK" --model haiku --output-format stream-json --verbose --max-turns 1 --tools "" --system-prompt "Reply with OK." --strict-mcp-config --no-session-persistence --settings '{"disableAllHooks":true}'`;
  - run as an argv array (no shell), with input from `/dev/null` and a 60-second timeout;
  - with `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` removed from its environment, so it uses the subscription login;
  - in its own working folder, `<Application Support>/Kaisha/limits-check` (0700).
- **What is kept:** only the event's numbers. The reply, the rest of the output and the error text are dropped, never logged. A failure keeps a short reason of Kaisha's own.
- **When** (`LimitsCheckSchedule`):
  - only when no reading, from either source, is newer than 15 minutes (5 when you open the menu);
  - on its own, only while a session is working or was in the last hour;
  - at most every 15 minutes, backing off after failures to a 4-hour maximum.

  A terminal session's status line keeps the card fresh for free, so with one active, checks don't run.
- **Both windows come from `unifiedWindows`.** If it disappears, Kaisha falls back to the documented top-level window and shows one bar.
- **Invisible to the rest of Kaisha:**
  - hooks are off for the request;
  - sessions whose working folder is the check's folder are dropped from the registry and `claude agents` results;
  - nothing is saved, so the expense slip never sees it.
- **Tests and dev runs never send a real request.** The check runs only against the standard `~/.claude`. Any other root, such as a test's `KAISHA_CLAUDE_ROOT`, needs `KAISHA_LIMITS_CHECK_BIN`, a stand-in executable that the end-to-end check uses.

ADR-0004 otherwise stands: Kaisha never reads Claude credentials or Keychain items, and never calls Anthropic endpoints itself. The request goes through Claude Code, with its own login.

## Consequences
- The Time Card works for desktop-app users who turn checks on, without Enhanced Mode.
- Each check uses a little of the plan, at most about 4 an hour while you work. The setting says so.
- `unifiedWindows` is undocumented. A Claude Code update could drop it or change it; the parser tests (`PlanLimitsCheckTests`) and the fallback cover the documented fields.
- Claude Code may leave an empty `memory` folder for the check's working folder under `~/.claude/projects/`.
- If Anthropic documents a usage API or file that a program can read, adopt it with a new ADR and retire the checks.
