# Expense slip (経費): where to find it and how it's calculated

The **Expense slip** (sometimes called the expense clip) is Kaisha's cost readout: what your Claude Code sessions would cost at API list prices, today and over the last 7 days, by model and by session. It is an estimate, and it always says so.

## Where to find it

1. Click the **会社** (building) icon in the menu bar.
2. Look under the **Time card**: the panel headed **Expense slip 経費** is the expense slip.

It has four parts, top to bottom:

| Part | What it shows |
|---|---|
| **Today** and **7 days** | Estimated cost (large) and total tokens (small) for each window |
| Model lines | Up to 4 models, largest 7-day cost first. One line per model, however the transcripts spell its id (`claude-haiku-4-5` and `claude-haiku-4-5-20251001` are one line) |
| Session lines | Up to 6 sessions in the office (the waiting room included), largest cost first. A line covers all of a session's retained days, not just today |
| Note | Always "API-equivalent estimate", plus "still counting recent transcripts" or "N tokens from unpriced models" (over the 7 days) when they apply |

The same numbers appear in two other places:

| Where | What you get |
|---|---|
| Hover a salaryman in the office | That session's tokens and cost on its session card, and how long its prompt cache stays warm ([below](#prompt-cache-countdown)) |
| Menu → **Export Today's Report…** | Tokens and estimated cost per session for the day, as CSV and Markdown (always the transcript estimate) |

## How it's calculated

The short version follows. Every rule, with the code behind it, worked examples and the known limits: [How the expense slip is calculated](expense-slip-calculation.md).

### 1. Read token counts from transcripts

Kaisha tails every transcript under `<Claude root>/projects/**/*.jsonl` modified in the last 8 days (the default root is `~/.claude`). From each assistant response it reads the model id and the `usage` numbers. It never reads or stores the text.

| Transcript field | Counts as |
|---|---|
| `usage.input_tokens` | Input |
| `usage.output_tokens` | Output |
| `usage.cache_creation_input_tokens` | Cache writes, all of them |
| `usage.cache_creation.ephemeral_1h_input_tokens` | The 1-hour part of the cache writes; the rest are 5-minute writes |
| `usage.cache_read_input_tokens` | Cache read |
| `usage.speed` = `"fast"` | Fast mode (price multiplier) |

A response with no 5-minute / 1-hour breakdown has all of `usage.cache_creation_input_tokens` priced as 5-minute writes.

### 2. Count each response once

The CLI can write the same response to a transcript more than once. Kaisha keys each one on `message.id` + `requestId` and counts it once within that transcript file (it remembers the last 128 per file, across restarts). Subagent (sidechain) responses cost tokens too, so they count.

### 3. Price each response

```text
cost = ( input       × input price
       + output      × output price
       + cache 5m    × cache-write-5m price
       + cache 1h    × cache-write-1h price
       + cache read  × cache-read price ) ÷ 1,000,000

fast mode: cost × fastMultiplier (2 for the models that have one)
```

Prices are USD per million tokens from `App/Resources/PriceTable.json` (first-party API list prices, updated `2026-11-16`). A few of them:

| Model | Input | Output | Cache write 5m | Cache write 1h | Cache read |
|---|--:|--:|--:|--:|--:|
| Opus 5.5 | $4.00 | $20.00 | $5.00 | $8.00 | $0.20 |
| Sonnet 5.5 | $2.00 | $10.00 | $2.50 | $4.00 | $0.10 |
| Haiku 5.5 | $0.10 | $0.50 | $0.125 | $0.20 | $0.01 |
| Fable 5.2 | $8.00 | $40.00 | $10.00 | $16.00 | $0.20 |

A model that isn't in the table still has its tokens counted, but it adds no cost. The note line then reads "N tokens from unpriced models".

### 4. Add it up by day

- **Today** is your local calendar day: midnight to midnight in your Mac's time zone.
- **7 days** is today plus the 6 days before it.
- **Model lines** use the 7-day totals.
- Daily totals are kept for 400 days; a session's numbers until it has been quiet for 8 days.

### 5. Session lines: the status line wins

With [Enhanced Mode](enhanced-mode.md) on, each session's status line reports the CLI's own `cost.total_cost_usd`. Kaisha shows that figure on the session lines and the hover card. Without Enhanced Mode it shows the transcript estimate from steps 1–3. **Today** and **7 days** always use the transcript estimate, so a session line can differ a little from its share of the totals.

### Worked example

One day of Opus 5.5 work:

| Part | Tokens | Price per 1M | Cost |
|---|--:|--:|--:|
| Input | 120,000 | $4.00 | $0.48 |
| Output | 45,000 | $20.00 | $0.90 |
| Cache write, 5-minute | 300,000 | $5.00 | $1.50 |
| Cache read | 2,400,000 | $0.20 | $0.48 |
| **Total** | **2,865,000** | | **$3.36** |

The slip shows **Today $3.36 · 2.9M tokens**, and the model line reads **Opus 5.5 · 2.9M · $3.36**. The same tokens in fast mode cost $6.72.

## What "API-equivalent" means

It is what the same tokens would cost at API list prices. It is not your bill: on a Pro or Max plan you pay a flat subscription. Read the slip as the value of the work your agents did. Your plan's real limits are on the **Time card**, from a terminal session's status line (Enhanced Mode) or from limit checks.

## Prompt cache countdown

A session card also shows **Prompt cache: 52 min left**: how long that session's prompt cache stays warm.

- **Why it matters:** while the cache is warm, the next reply reads the conversation from it at a tenth of the input price or less (see the `cacheRead` prices in `PriceTable.json`). Once it's cold, the next reply writes the whole conversation to the cache again, at 1.25× the input price (5-minute cache) or 2× (1-hour cache). On a long conversation that is the most expensive reply of the session.
- **What you see:** minutes, then seconds in the last minute, then **Prompt cache: cold**. The last 5 minutes (the last minute of a 5-minute cache) are in the warning color. Hover the line for a reminder of why it matters.

How Kaisha works it out, from the session's transcript (so desktop-app sessions get it too):

1. Find the newest response in the main conversation whose `usage` read or wrote the cache. Subagent turns don't count: they have their own cache.
2. Its request went out right after the user line before it (your prompt or a tool result). That is when the cache was refreshed.
3. The TTL is the one the newest cache write used. `usage.cache_creation` splits writes into `ephemeral_1h_input_tokens` and `ephemeral_5m_input_tokens`: only 1-hour writes mean 1 hour (subscriptions write these); anything else, or no breakdown, means 5 minutes.
4. The cache is warm until the refresh time plus the TTL.

A reply in flight refreshes the cache before its first line reaches the transcript, so for a few seconds after you send a message the card can still show the old countdown.

## Display rules

- Money rounds to the cent. Anything above $0 and under $0.01 shows as `<$0.01`.
- Tokens: `950`, `12.4K`, `304M`, `1.2B`. A count that would round to `1000K` shows as `1M`.
- Model ids become names: `claude-opus-5-5` → Opus 5.5, `claude-haiku-4-5-20251001` → Haiku 4.5, and old-style `claude-3-5-sonnet-20241022` → Sonnet 3.5.
- On first launch the 7-day history fills in over a few minutes (Kaisha reads transcripts at 2 MB/s, at low priority). The note says "still counting recent transcripts" until it has caught up.

## Change the prices

1. Copy `App/Resources/PriceTable.json` to `~/Library/Application Support/Kaisha/PriceTable.json`.
2. Edit the prices (USD per million tokens). Keep `"version": 1`.
3. Quit and reopen Kaisha. It reads the table at launch.

A file that doesn't parse, or isn't `"version": 1`, is ignored, and Kaisha uses the bundled table. A model row with a price below 0 or at least 10,000 is dropped, and the rest of your file is used. Your file replaces the bundled table: a model it leaves out has no price. New prices apply to responses counted from then on; usage already counted keeps its cost.

## Where it lives in the code

| File | Role |
|---|---|
| `App/Usage/ExpenseSlipView.swift` | The panel in the menu |
| `Packages/KaishaCore/Sources/KaishaCore/Presentation/UsagePresentation.swift` | `ExpenseSlip.make`: picks the lines, formats money, tokens and model names |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/UsageLedger.swift` | Daily totals, the 7-day window, per-session totals, the status line override |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/PriceTable.swift` | Price lookup and the cost formula |
| `App/Resources/PriceTable.json` | The bundled prices |
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptRecord.swift` | Reads `usage` and builds the dedup key |
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptReader.swift`, `TranscriptTailer.swift` | A file's last 128 keys; which files are read, how fast and in what order |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/UsageEngine.swift` | Saves the ledger and the read positions together in `usage.json`, and reloads them |
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptSessionTracker.swift` | Finds when the prompt cache was last refreshed, and its TTL |
| `Packages/KaishaCore/Sources/KaishaCore/Presentation/CacheCountdown.swift` | The countdown's text, level and when it next changes |
| `App/Cards/PromptCacheLine.swift` | The line on the session card |

Requirements: PRD **FR-15**; the prompt-cache countdown is **FR-34**.
