# Waiting room (待合室) and desks by activity

Kaisha keeps the office about who's working. Active sessions sit at the window island, and sessions quiet for 5 minutes move to the wall island (the desks are described in [the office guide](office.md)). After 12 hours quiet, a session leaves for the waiting room, a second floor (2F) with its own window. After 48 hours there, it's removed. Any activity brings a session straight back to the office.

## Where to see the waiting room

- **The Waiting Room window:** open it from the menu → **Waiting Room…**, the **Open the Waiting Room…** link in the menu's Waiting room section, or the lounge-chair button in the office panel's toolbar.
  - **The floor:** the 2F lounge, where waiting sessions doze on three benches: two end to end under the windows and one along the left wall. That's nine seats, longest-quiet first; extras show as "+N more".
  - **The rules:** see [Change the rules](#change-the-rules).
  - **The list:** waiting sessions, each with how long it's been quiet and when it leaves ("leaves in 34 h"). Click a row to go to that session's window.
- **The office:** a session going to the waiting room walks to the elevator and fades out. The bottom-right sign counts them: **待合室 · 3 waiting**.
- **The menu bar:** under the sessions at work, a collapsible **Waiting room 待合室** section lists them under "3 quiet 12 h+". The menu's header reads "4 at work · 3 waiting", or "N need you" while anyone needs you.

The widget shows only the sessions at work. Waiting sessions still count toward the [Expense slip](expense-slip.md) and the daily report.

## Who moves where

| Session | Where it sits |
|---|---|
| Working, needs you, just finished, or quiet under 5 minutes | A desk near the windows |
| Quiet for 5 minutes or more | A desk farther from the windows |
| Quiet for 12 hours (default) | The waiting room (2F) |
| 48 hours (default) in the waiting room | Removed: not shown anywhere until it's active again |

"Quiet" means idle, napping, or idle with an open pull request. A session that needs you, is working, hit an error or is rate limited never counts as quiet.

**Near the windows.** The six desks of the window island (along the window wall, desks 0–5) are for active sessions; the six of the wall island along the left wall are for quiet ones.
- A session keeps its desk while that desk is in its zone.
- When it changes zone, it walks to a free desk in the new zone: the nearest window desk, or the farthest back desk.
- If that zone is full, it stays put.
- A desk you pinned (right-click → **Pin Desk**) always wins.

**The quiet clock** starts when Claude Code itself marked the session idle: `statusUpdatedAt` in `~/.claude/sessions/<pid>.json`. So a session already quiet for 14 hours goes straight to the waiting room when Kaisha launches. Without that time, the clock starts when Kaisha first saw the session idle. Any activity resets it.

## Change the rules

Use either place; they share the same settings:
- the **Waiting Room** window, at the top;
- **Settings… → General → Office**.

| Setting (Settings; *Waiting Room window*) | Range | Default |
|---|---|---|
| Waiting room for quiet sessions (*Move quiet sessions here*) | on / off | on |
| Move there after … h quiet (*After … h quiet*) | 1–72 h | 12 h |
| Remove from the waiting room after a while (*Remove them after a while here*) | on / off | on |
| Remove after … h there (*After … h here*) | 1–168 h (a week), in 6-hour steps | 48 h |

Turning a switch back on restores its default (12 h or 48 h). Changes apply at once: sessions move within a second. The 5-minute window-desk rule has no setting.

## Where it lives in the code

| File | Role |
|---|---|
| `Packages/KaishaCore/Sources/KaishaCore/Engine/WaitingRoom.swift` | Waiting and removal rules, setting ranges |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/DeskZones.swift` | The 5-minute zone rule and zoned desk assignment |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/SessionPipeline+Placement.swift` | What the clock alone changes, so the 1 s tick republishes |
| `App/Office/OfficeLayout.swift` | `desksByWindowDistance`: desks ranked by distance to the windows |
| `App/WaitingRoom/WaitingRoomView.swift`, `WaitingRoomScene.swift` | The window and the 2F floor (placeholder art) |

**Check it live.** `scripts/desk-zones-check.sh <Debug Kaisha.app> [renders-dir]` runs the real app against fake sessions in temp folders (never your `~/.claude`). It checks each step:
1. At launch: the working session sits by a window, the one quiet 10 minutes at the back, the one quiet 13 hours in the waiting room, and the one quiet 61 hours is gone.
2. The two at desks swap zones when one starts working and the other goes quiet.
3. A newcomer takes a free window desk.
4. The Waiting Room window is on screen.

Pass a folder to keep the office and floor renders. It takes about 45 seconds.

Requirements: PRD **FR-32** (waiting room) and **FR-33** (desks by activity). Art for the floors: [art prompt guide §3.9](../art/prompt-guide.md) and the waiting-room prompts in [Midjourney prompts](../art/midjourney-prompts.md). The `busy-morning` simulator timeline starts with two sessions in the waiting room; `full-house` fills every desk, puts 2 in the break room and 10 in the waiting room.
