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

One request on Haiku in safe mode, with no tools and a one-line system prompt, costs about 1,000 tokens (about $0.0002 at API prices) and counts toward the plan. Without `--safe-mode` it was about 2,600 tokens, because Claude Code also loads your `CLAUDE.md` files, skills and plugins.

## Decision
Kaisha may read plan limits from its own headless request, as well as from the status line.

- **Off by default.** Settings → Time card → "Check plan limits with a small Claude request", or **Turn On Limit Checks** on the card. Each check is a real request on your plan, so Kaisha never starts sending them on its own.
- **The request:**
  - `claude -p "OK" --model haiku --output-format stream-json --verbose --max-turns 1 --tools "" --system-prompt "Reply with OK." --safe-mode --strict-mcp-config --no-session-persistence --settings '{"disableAllHooks":true}'`;
  - safe mode keeps the login but leaves out `CLAUDE.md`, skills, plugins, hooks and MCP, so nothing of yours goes with the request;
  - run as an argv array (no shell), with input from `/dev/null` and a 60-second timeout;
  - with `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` removed from its environment, so it uses the subscription login;
  - in its own working folder, `<Application Support>/Kaisha/limits-check` (0700).
- **What is kept:** only the event's numbers. The reply, the rest of the output and the error text are dropped, never logged. A failure keeps a short reason of Kaisha's own.
- **When** (`LimitsCheckSchedule`):
  - only when no reading, from either source, is newer than 15 minutes (5 when you open the menu);
  - on its own, only while a session is working or was in the last hour;
  - at most every 15 minutes on its own (opening the menu can add one every 5 minutes), backing off after failures to a 4-hour maximum;
  - from the Time Card's refresh button (added 2026-12-03), only when 15 minutes have passed since the last attempt and the freshest reading, and any back-off allows it, with or without a session working. Pressing it sooner never sends one: the card says when the next may run (`LimitsCheckSchedule.refreshCheck`).

  A terminal session's status line keeps the card fresh for free, so with one active, checks don't run.
- **Both windows come from `unifiedWindows`.** If it disappears, Kaisha falls back to the documented top-level window and shows one bar.
- **Invisible to the rest of Kaisha:**
  - hooks are off for the request;
  - sessions whose working folder is the check's folder are dropped from the registry and `claude agents` results;
  - nothing is saved, so the expense slip never sees it.
- **Tests and dev runs never send a real request.** The check runs only against the standard `~/.claude`, and never in an app hosting XCTest. Any other root, such as a test's `KAISHA_CLAUDE_ROOT`, needs `KAISHA_LIMITS_CHECK_BIN`, a stand-in executable that the end-to-end check uses. The stand-in never replaces the real CLI for the standard root.

ADR-0004 otherwise stands: Kaisha never reads Claude credentials or Keychain items, and never calls Anthropic endpoints itself. The request goes through Claude Code, with its own login.

## Consequences
- The Time Card works for desktop-app users who turn checks on, without Enhanced Mode.
- Each check uses a little of the plan: about 4 an hour while you work, more only if you keep opening the menu. The setting and the card say so.
- `unifiedWindows` is undocumented. A Claude Code update could drop it or change it; the parser tests (`PlanLimitsCheckTests`) and the fallback cover the documented fields.
- Removing the API key variables doesn't cover every way to bill something else: an `apiKeyHelper` or `env` block in your Claude Code settings, or Bedrock or Vertex settings, still apply. Then checks fail and back off, or bill that key a fraction of a cent each; nothing leaks.
- The security review (2026-12-02) also noted that `ProcessRunner` reads a child's whole output before cutting it to size. A runaway or hostile `claude` could use a lot of memory for up to the 60-second timeout. That predates this change and affects every process Kaisha runs.
- If Anthropic documents a usage API or file that a program can read, adopt it with a new ADR and retire the checks.
