# Enhanced Mode: turn it on, and fix it when it won't

Enhanced Mode adds background hooks and a status line wrapper to your Claude Code settings. With it you see a permission prompt within a second, what each session is doing, your plan limits on the **Time card**, and each session's own cost on the [Expense slip](expense-slip.md).

## Turn it on

1. Open Settings one of three ways:
   - the menu → **Settings…**, then the **Enhanced Mode** tab;
   - the **Time card** → **Enable Enhanced Mode…** (opens straight on the tab);
   - the welcome tour → **Review Enhanced Mode…**.
2. Read **What it changes** and the **Exact change** diff of your `settings.json`.
3. Click **Enable Enhanced Mode**. The pill turns **On**.
4. Restart running Claude Code sessions. They read hooks only when they start.

Kaisha backs up `settings.json` first, writes the change atomically, re-reads it to check, and puts your original back if the check fails.

## If it won't turn on

| What you see | Why | Fix |
|---|---|---|
| Clicking the **Enhanced Mode** tab leaves you on General; **Review Enhanced Mode…** or **Enable Enhanced Mode…** does nothing | Builds before `2026-11-27`: the tab couldn't be selected, and those buttons opened Settings with an API macOS no longer honours | Rebuild from `main` and relaunch: run `scripts/rebuild-and-run.sh` ([Rebuild and relaunch](rebuild-and-run.md)) |
| Pill says **Problem**: "settings.json isn't strict JSON (comments or trailing commas?)" | Claude Code accepts a few things strict JSON doesn't | Remove comments and trailing commas from `~/.claude/settings.json`, then **Try again** |
| "Your status line isn't a command, so Kaisha can't wrap it." | `statusLine` exists but isn't `{"type": "command", "command": …}` | Make it a command status line, or remove it, then **Try again** |
| "settings.json has an unexpected shape" | `hooks` isn't an object, or an event under it isn't a list | Fix the shape; Claude Code's own `/hooks` shows the expected one |
| "settings.json is a link to a file outside your home folder" | `~/.claude/settings.json` is a symlink that leaves `$HOME` | Point it inside your home folder, or replace the link with the file |
| "A managed policy on this Mac only allows administrator hooks." | `/Library/Application Support/ClaudeCode/managed-settings.json` sets `allowManagedHooksOnly` or `disableAllHooks` | Ask whoever manages the Mac; Kaisha can't override a policy |
| "This copy of Kaisha is missing its bridge." | The app bundle has no `Contents/Helpers/kaisha-bridge` | Reinstall Kaisha, or rebuild it with `xcodegen generate` first |
| "The change didn't validate, so your original settings were restored." | Something rewrote `settings.json` mid-change | Close other tools that edit it, then enable again |
| Pill says **Partly on** | Some of Kaisha's hooks or its status line wrapper are missing: another tool or a manual edit removed them | **Repair** puts back only Kaisha's entries; or **Disable** |
| **On**, but no events arrive | Sessions started before you enabled it | Restart them; **Last hook event** in the tab updates within a second |

## If the Time card stays empty

Plan limits come from two places:

- **The status line.** Claude Code sends limits to Kaisha's status line wrapper as a **terminal session** replies: `claude` in any terminal, but not the desktop app and not `claude --bg`. The desktop app never runs the status line (checked 2026-11-28 and 2026-12-02). Hooks still work there, so everything else in Kaisha does too.
- **Limit checks** ([ADR-0007](../adr/0007-plan-limits-from-a-headless-check.md)), for the desktop app. Turn them on in **Settings → Time card**, or with **Turn On Limit Checks** on the card. Kaisha then sends a small Claude Haiku request of its own and reads the limits from its reply:
  - at most every 15 minutes while a session works, and when you open the menu if the reading is older than 5 minutes;
  - when you press refresh (↻) at the top right of the card, if 15 minutes have passed since the last check and the freshest reading. Pressing it sooner sends nothing: the card says when the next check may run;
  - never while a terminal session's status line keeps the card fresh;
  - about 1,000 tokens each, which count toward your plan. The request runs in Claude Code's safe mode, so none of your `CLAUDE.md` files, skills or plugins go with it.

  Checks don't need Enhanced Mode.

| The Time card says | Why | Fix |
|---|---|---|
| "…which the Desktop app doesn't run. Kaisha can check them…" with **Turn On Limit Checks** | No source: checks are off, and no terminal session was active in the last hour | Turn on limit checks, or send one message in a terminal session |
| "Waiting for a terminal session's next reply…" | Checks are off; a terminal session was active in the last hour but hasn't replied since Kaisha started | Send it a message, or turn on limit checks |
| "Kaisha checks plan limits while a session works…" | Checks are on, but no session has worked since Kaisha started | Press refresh (↻) on the card, open the menu, or start working in a session |
| "Couldn't check plan limits: Claude Code isn't logged in…" | The check's `claude` has no login | Run `claude` in a terminal and log in. Kaisha tries again in 15 minutes, backing off to every 4 hours |
| "Couldn't check plan limits: The reply had no plan limits…" | Limits come only with Pro, Max and Ultra plans, not with API keys | Nothing to fix. Kaisha can't show limits Claude Code doesn't report |
| "Checked 14:51" under the bars | The reading came from a limit check | Nothing to fix |
| "Next limit check after 15:06" | You pressed refresh within 15 minutes of the last check or reading, or during the back-off after a failure | Nothing to fix. Press it again after that time, or let Kaisha check on its own |
| **as of 14:05** above the bars | No new reading for 15 minutes | Press refresh (↻) with limit checks on, work in a session (checks run while one does) or send a message in a terminal session |

With checks off, refresh sends nothing. It re-reads Kaisha's local sources (the session files, `claude agents`, whether Enhanced Mode is installed) and works the reset countdowns out from that moment. A status line reading can't be fetched: terminal sessions send one only as they reply.

**Diagnostics** shows **Plan-limit checks** with the last check or the reason it failed.

## Check what's installed

```bash
~/.kaisha/bin/kaisha-bridge doctor
```

Kaisha's own log records each enable, disable and failure (details are private in the log):

```bash
log show --last 1h --info --predicate 'subsystem == "com.ianmapa.kaisha" AND category == "installer"'
```

## Turn it off

**Settings → Enhanced Mode → Disable Enhanced Mode** removes exactly Kaisha's hook entries and restores your original status line. If the app is already gone:

```bash
~/.kaisha/bin/kaisha-bridge uninstall
```

Backups of your settings live in `~/Library/Application Support/Kaisha/backups/`.
