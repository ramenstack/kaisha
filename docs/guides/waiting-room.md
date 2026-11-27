# Waiting room (待合室)

Sessions with no activity for 12 hours leave their desks for the waiting room, so the office shows who's actually working. Any new activity brings a session straight back, to its old desk when that desk is still free.

## Where to see it

- **Office:** a quiet session walks to the elevator and fades out. The sign at the bottom right counts them: **待合室 · 3 waiting**. If everyone is waiting, the office says so.
- **Menu bar:** click the 会社 icon. Under the sessions at work, **Waiting room 待合室** lists them, collapsed by default. Click the row to open it.
- **Clicking a waiting session** goes to its window, the same as any session row. Right-click for **Go to Session** or, for a background session, **Close Session…**.
- **Header:** the menu's header reads, for example, "4 at work · 3 waiting".

The widget shows only the sessions at work. Waiting sessions still count toward the [Expense slip](expense-slip.md) and the daily report.

## Who goes there

A session moves to the waiting room once it has been **quiet** for the threshold (12 hours by default). Quiet means it's idle, napping, or idle with an open pull request.

These never go to the waiting room, however long they've been in that state:

| State | Why it stays |
|---|---|
| Needs your permission, or has a question | It's waiting on you |
| Working: thinking, coding, running, reading, delegating, compacting | It's busy |
| Error or rate limited | It needs a look |

The quiet clock starts when Claude Code itself marked the session idle: `statusUpdatedAt` in `~/.claude/sessions/<pid>.json`. So a session that was already quiet for 14 hours goes straight to the waiting room when Kaisha launches. If that time is missing, the clock starts when Kaisha first saw the session idle. Any activity resets it.

## Change or turn it off

**Settings… → General → Office:**

- **Waiting room for quiet sessions:** on by default. Turn it off to keep every session at a desk.
- **Move there after:** 1 to 72 hours of quiet. The default is 12.

Changes apply at once: sessions move in or out within a second.

## Where it lives in the code

| File | Role |
|---|---|
| `Packages/KaishaCore/Sources/KaishaCore/Engine/WaitingRoom.swift` | The rule and the threshold range |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/StateReducer.swift` | The quiet clock (`idleStartedAt`) |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/SessionPipeline.swift` | Leaves waiting sessions out of desk assignment and republishes when someone crosses the threshold |
| `App/MenuBar/MenuBarContent.swift`, `App/Office/OfficeScene.swift` | The menu section, the walk-out and the sign |

Requirement: PRD **FR-32**. The `busy-morning` simulator timeline starts with two sessions in the waiting room.
