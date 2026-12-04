# Settings and data

Every setting Kaisha has, and every file it keeps on your Mac. Open Settings from the menu (**Settings…**). It has two tabs: **General** and **Enhanced Mode**.

## General

### Office panel

| Setting | What it does |
|---|---|
| Scale | Draws the office at 1×, 2× or 3× |
| Always on top | Keeps the panel above other windows |
| Opacity | 40% to 100%. With Reduce Transparency on (System Settings → Accessibility → Display), the panel stays opaque |
| Click-through | Clicks pass through the panel to the windows below |

### Office

| Setting | What it does |
|---|---|
| Nap after idle | How long a session sits idle before it dozes ("Zzz"): 5 to 120 minutes, default 15 |
| Waiting room for quiet sessions | On by default. **Move there after** sets the quiet time before a session leaves for the waiting room: 1 to 72 hours, default 12 |
| Remove from the waiting room after a while | On by default. **Remove after** sets how long a session stays there: 1 to 168 hours in 6-hour steps, default 48 |
| Tool details | What the hover card shows for the current tool. **Hidden**; **Redacted**, the default (file name, program, host); or **Full**. Never stored, and never in the widget |

The waiting-room settings are also in the Waiting Room window. See the [waiting room guide](waiting-room.md).

### Startup

**Launch at login** starts Kaisha when you log in.

### Updates

- **Check for updates automatically**.
- **Get beta updates** (Sparkle's beta channel).
- **Check for Updates…**

Updates are signed and notarized, and Kaisha contacts only its update feed. Development builds have no feed, so this section says updates are unavailable.

### Time card

| Setting | What it does |
|---|---|
| Check plan limits with a small Claude request | Off by default. For the desktop app, which never runs the status line: Kaisha sends one Claude Haiku request in safe mode (about 1,000 tokens, counted toward your plan, carrying none of your `CLAUDE.md` files, skills or plugins) and reads your 5-hour and weekly limits from its reply. At most every 15 minutes while a session works, and when you open the menu if the reading is older than 5 minutes. The card's refresh button (↻) runs one only if 15 minutes have passed since the last check and reading; sooner, it says when the next may run. Skipped while a terminal session's status line keeps the card fresh. A failed check shows its reason here |

Each check runs `claude -p` in safe mode from Kaisha's `limits-check` folder, with hooks off and nothing saved, so it never appears in the office or on the expense slip. Why and how: [ADR-0007](../adr/0007-plan-limits-from-a-headless-check.md).

### Alerts

All off by default.

| Setting | What it does |
|---|---|
| Notify when a session needs you | A notification for a permission prompt or a question |
| Office sounds | A chime when a session needs you, and a hanko thump when a permission request is answered. **Play chime** and **Play hanko** preview them |
| Notify when CI fails or changes are requested | For the PR of a session's branch (needs `gh`) |
| Notify at 80% and 95% of plan limits | For the 5-hour and weekly limits (needs Enhanced Mode or limit checks) |

With any notification on, a line under the toggles checks that macOS will actually show them:

| What it says | What to do |
|---|---|
| Nothing (only **Send a Test Notification**) | Notifications work. The test shows what a needs-you notification looks like |
| macOS hasn't asked yet whether Kaisha may send notifications | **Allow Notifications…** shows macOS's prompt |
| Notifications for Kaisha are turned off in System Settings | **Open Notification Settings…**, then turn on **Allow notifications** for Kaisha |
| This copy of Kaisha isn't signed for its bundle ID… | Install a signed build: a release, `scripts/rebuild-and-run.sh`, or `scripts/release.sh --local`. macOS refuses every notification from an unsigned build (`release.sh --unsigned`, CI builds) |
| macOS refused the last notification: … | **Open Notification Settings…**; the text is macOS's own error |

Kaisha asks macOS for permission when you turn a notification on, and again at launch while any is on, because a new build or a new install location needs its own permission.

### Claude Code

Read-only. This section shows:
- the Claude Code folders Kaisha reads: `~/.claude`, plus `CLAUDE_CONFIG_DIR` if you set it;
- where it found the `claude` CLI;
- whether `claude agents` is answering.

## Enhanced Mode

Turn on the hooks and status line wrapper, see the exact `settings.json` change first, repair or disable them. See the [Enhanced Mode guide](enhanced-mode.md).

## Where Kaisha keeps its data

Kaisha keeps everything on your Mac, in three places.

### `~/Library/Application Support/Kaisha/`

The app's state:

| File | Holds |
|---|---|
| `desks.json` | Which session sits at which desk |
| `usage.json` | Token counts and costs for the expense slip (daily totals for 400 days, sessions for 8), and how far Kaisha has read each transcript. Builds before 2026-12-02 kept these in `usage-ledger.json` and `cursors.json`; the first launch of a newer build replaces them |
| `office-time.json` | Hours per state for the daily report |
| `onboarding.json` | Whether you've seen the welcome |
| `enhanced-mode.json` | Enhanced Mode's state |
| `limits.json` | The latest plan limits, from the status line or a limit check, and which one |
| `limits-check/` | The empty working folder of limit checks |
| `limit-alerts.json` | Which limit alerts have already fired |
| `backups/` | Copies of your `settings.json` taken before Enhanced Mode changed it |

### `~/.kaisha/`

What Claude Code's settings point at when Enhanced Mode is on:
- `bin/`: the `kaisha-bridge` helper and the status line wrapper;
- `run/`: its socket.

### The widget's App Group container

`snapshot.json`: the office snapshot the widget draws.

Settings, pinned desks and renamed labels are kept in Kaisha's preferences (UserDefaults, `com.ianmapa.kaisha`).

No file holds prompts, transcript content, tool inputs or commands.

## Starting fresh

1. In Kaisha, turn off Enhanced Mode first: Settings → Enhanced Mode → **Disable Enhanced Mode**. That restores your `settings.json`.
2. Quit Kaisha.
3. Delete `~/Library/Application Support/Kaisha/` and `~/.kaisha/`.
4. Optionally, reset the settings in Terminal:

   ```bash
   defaults delete com.ianmapa.kaisha
   ```

If the app is already gone, `~/.kaisha/bin/kaisha-bridge uninstall` removes Kaisha's hooks from `settings.json` instead.

For development and tests, `KAISHA_HOME` replaces both `~/.kaisha` and the Application Support folder, and `KAISHA_CLAUDE_ROOT` replaces `~/.claude`. Point both at temporary folders so nothing touches your real data.
