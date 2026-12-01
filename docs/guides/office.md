# The office

Kaisha's office panel shows every live Claude Code session as a salaryman in an isometric Japanese office. This guide explains what you're looking at: where everyone sits, what the bubbles mean, and why people walk where they do.

## The room

The floor is seven tiles wide and five deep, seen from the front-right corner.

- **Two desk islands (島) in an L.**
  - The **window island** runs along the window wall: three pairs of desks, back to back.
  - The **wall island** runs along the left wall, with its desks turned to face across the room.
  - That makes 12 desks, one session each.
- **Your desk (部長, the bucho's desk)** stands in the front corner, labelled **YOU**. Sessions that need your permission come here.
- **The back corner**, between the islands:
  - along the window wall: the filing cabinet, the copier and the shredder;
  - on the left wall: the elevator, where sessions arrive and leave, with the time clock and the wall clock just in front of it.
- **Each desk** has a monitor, which glows while its occupant works, and a desk lamp that lights red when they need you.
- **The windows** show the city at your local time: day, dusk, then night.
- **Nobody at work:** the office dims and says "No one's at work yet", with a hint.
- **Two signs along the bottom edge:**
  - bottom left, **+N in the break room**: sessions beyond the 12 desks;
  - bottom right, **待合室 · N waiting**: sessions in the [waiting room](waiting-room.md).

## Who sits where

- **Active sessions sit at the window island.** A session that has been quiet for 5 minutes moves to the wall island. See [desks by activity](waiting-room.md).
- **Pinned desks:** right-click a salaryman and choose **Pin Desk** to keep that session at its desk.
- **Leaving the floor:** after 12 hours quiet, a session takes the elevator to the waiting room; after 48 hours there, it's removed. Any activity brings it back.

## What each person is doing

A session's pose shows its activity. Some activities send it to a place in the room:

| Activity | Where | Pose | Bubble |
|---|---|---|---|
| Coding | Desk | Typing | |
| Thinking | Desk | Hand on chin | `...` |
| Running a command | Copier | Making copies | |
| Reading or searching | Filing cabinet | Looking through files | |
| Compacting context | Shredder | Shredding | |
| Needs your permission | Your desk | Holding a document for your hanko | `!` (red) |
| Has a question | Desk | Hand raised | `?` (red) |
| Waiting on a PR | Desk | Checking the time, ringi-sho in the tray | `PR ..`, `PR ✓`, `PR ✗` |
| Rate-limited | Time clock | Staring at the clock | `⏱` |
| Delegating to subagents | Desk | Typing | `×3` (how many) |
| Idle | Desk | Sipping tea | |
| Napping (idle 15 min; see [settings](settings-and-data.md)) | Desk | Dozing (inemuri) | `Zzz` |
| Turn done | Desk | Bows | |
| Error | Desk | Sweat drop | `!!` (red) |

**One person per place.** Each prop and your desk take one session at a time. Others wait at their desks with the same bubble:
- a second permission request raises a hand with `!`;
- a second rate-limited session sits with `⏱`;
- the rest type until the place is free.

## Name plates and bubbles

Every salaryman carries a name plate and, when there's news, a bubble.
- The plate shows the session's name, up to 14 characters, or the label you gave it with **Rename Label**.
- Sessions in the same project folder wear the same tie colour; hair and suit vary by session.

- **Facing you** (back rows): the plate and bubble sit above the head, leaning away from the neighbour, so they land on the wall behind.
- **Back to you** (front rows): they sit on the floor in front of them, with the bubble's tail pointing up.
- Plates and bubbles draw above every desk, prop and person, so no text hides behind furniture.
- A tested rule: no plate or bubble ever covers another person, plate, bubble or sign.

## Walking

- **Routes:** people walk along the aisles, never through a desk, a prop or another person.
- **Waiting for a clear path:** a walk starts only when the whole route is clear, so someone may wait a few seconds; a new arrival waits in the elevator.
- **While walking:** plates and bubbles hide, and come back when the person stops.
- **Arrivals** step out of the elevator and walk toward you.
- **Leavers** walk back to the elevator and fade out in the doorway.
- **Reduce motion** (System Settings → Accessibility → Display) skips the walks: people appear where they're going.

## Using the office

- **The panel's toolbar:**
  - how many sessions need you;
  - the scale (1×, 2×, 3×);
  - the pin, which keeps the office on top;
  - the lounge-chair button, which opens the [waiting room](waiting-room.md).

- **Hover** a salaryman for the session card: project, branch, activity, model, context, tokens, cost, the prompt-cache countdown and PR.
- **Click** to jump to the session's terminal tab or Claude desktop app window.
- **Right-click** for Open PR, Reveal Project, Copy Session ID, Rename Label and Pin Desk, or **Close Session…** for a background session.
- **Keyboard:** click the office, then use the arrow keys, Return (go to the session) and Space (the card).

Requirements: PRD §9.5 (activity to scene and animation), FR-18 (plates), FR-32 and FR-33 (waiting room, desks by activity). The art for all of this is specified in the [art prompt guide](../art/prompt-guide.md).

## For contributors

- **Code:** `App/Office/OfficeLayout.swift` (desks, props, stand spots, aisles), `Walks.swift` and `OfficeScene+Walking.swift` (walking), `Packages/KaishaCore/Sources/KaishaCore/Presentation/AnimationCatalog.swift` (activity to pose, place and bubble).
- **Tests:** four suites in `AppTests/` keep the rules above true: `OfficeLayoutOverlapTests`, `OfficeOverlapTests`, `OfficeAisleTests`, `OfficeWalkTests`.
- **See every desk full:** run the `full-house` simulator timeline (`Simulator/full-house.json`): 12 desks, 2 in the break room and 10 in the waiting room.
