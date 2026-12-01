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

Plan limits come only from Claude Code's **status line**, and only **terminal sessions** run it: `claude` in any terminal, but not the desktop app and not `claude --bg`. The desktop app doesn't: in a live check on 2026-11-28, it never ran the status line while its sessions worked. Hooks still work there, so everything else in Kaisha does too.

| The Time card says | Why | Fix |
|---|---|---|
| "…only terminal sessions run, not the Desktop app. Send one message in a terminal session…" | No terminal session is open | Open `claude` in a terminal and send one message. The limits are account-wide, so one terminal session fills the card for every session |
| "Waiting for a terminal session's next reply…" | A terminal session is open but hasn't replied since Kaisha started | Send it a message. The status line carries limits only after a session's first reply |
| Still waiting after a reply | The status line carries limits only on Pro, Max and Ultra plans, not with API keys | Nothing to fix. Kaisha can't show limits Claude Code doesn't report |
| **as of 14:05** above the bars | No status line for 15 minutes | Send a message in a terminal session to refresh it |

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
