# How the expense slip is calculated

This is the full calculation behind the **Expense slip (経費)**: every rule from a transcript line to a number on the slip, with the code that does it. Checked against the code on 2026-12-02. Where to find the slip and how to read it: [Expense slip](expense-slip.md).

In short:
1. Kaisha reads token counts from Claude Code's transcripts.
2. It counts each response once.
3. It prices each response at API list prices.
4. It adds the costs up by local day, model and session.
5. The slip formats the totals.

Nothing is read from Anthropic's servers, and nothing is your bill: it's what the same tokens would cost on the API.

## 1. What is read

### Which transcripts

| Rule | Detail |
|---|---|
| Folders | `<root>/projects/**/*.jsonl` for each Claude root. The roots are `~/.claude`, plus `CLAUDE_CONFIG_DIR` if Kaisha sees it in its environment. `KAISHA_CLAUDE_ROOT` replaces both (tests and dev runs) |
| Subagents | `<project>/<sessionId>/subagents/*.jsonl` counts for the session that owns it |
| How far back | Only files modified in the last **8 days**. A file in that window is read from its first byte, so every response in it counts, whatever its date |
| Older history | Not read. On a first launch, the slip starts from the last 8 days' files |

### Which lines

A line counts only when all of these hold:
1. `type` is `"assistant"`;
2. it has a `message.id` and a `message.usage`;
3. its tokens add up to more than zero;
4. it belongs to a session, by its `sessionId` or the session id in its file path.

Assistant lines in sidechains and subagent files count: subagents spend tokens too.

### Which fields

| Transcript field | Becomes |
|---|---|
| `message.model` | The model. `"<synthetic>"` or an empty value becomes `unknown`, which has no price. Cut to 64 characters |
| `usage.input_tokens` | Input |
| `usage.output_tokens` | Output |
| `usage.cache_creation_input_tokens` | All cache writes, split below |
| `usage.cache_creation.ephemeral_1h_input_tokens` | The 1-hour part of the cache writes |
| `usage.cache_read_input_tokens` | Cache reads |
| `usage.speed` = `"fast"` | Fast mode |
| `timestamp` (ISO 8601, with or without fractions of a second) | When it happened, but never later than the file's last modification. Without one, the file's modification time |

- A missing or non-number count is 0, and a negative count becomes 0.
- **Each count is capped** at 1,000,000,000 per response (`TranscriptRecord.maxTokenCount`). A real response stays far below it: a context window is about a million tokens. A number too big for 64 bits is 0, like any other count that isn't a 64-bit number.
- **The date is never later than the file's last modification.** A line can't be written after it, so a timestamp from a clock set ahead counts on the day the file was written, not on a future day. The office's live info (the prompt-cache countdown, the in-flight tool) still uses the line's own timestamp.
- **The cache-write split:**

  ```text
  1-hour writes = min(ephemeral_1h_input_tokens, cache_creation_input_tokens)   (0 when missing)
  5-minute writes = cache_creation_input_tokens − 1-hour writes
  ```

  - With no breakdown, all cache writes are priced as 5-minute writes.
  - `ephemeral_5m_input_tokens` is read but not used, because the 5-minute part is whatever isn't 1-hour.
  - A line with a breakdown but no `cache_creation_input_tokens` has no cache writes.

## 2. Each response is counted once

The CLI can write the same response to a transcript several times. Kaisha counts it once:

| Rule | Detail |
|---|---|
| Key | `message.id` + `"|"` + `requestId` (an empty `requestId` if it has none) |
| Scope | One transcript file. The same response in two files counts twice |
| Memory | The last **128** keys per file, saved as 64-bit FNV-1a hashes |
| Restarts | The keys are saved with the totals in `usage.json`, so a relaunch doesn't recount. A file's cursor is kept until the file is 60 days old |
| Which copy | The first. Later copies are skipped |

Repeated copies of a response sit next to each other in a transcript, so 128 keys is enough.

## 3. Each response is priced

### Finding the price

The model id is normalized, then looked up:
1. Lowercase it.
2. Drop everything before `claude-`. `us.anthropic.claude-opus-4-8-v1:0` becomes `claude-opus-4-8-v1:0`.
3. Cut at the first `@` or `:`. `claude-opus-4-5@20251101` becomes `claude-opus-4-5`.
4. Drop a trailing `-v` and digits.
5. Look the result up. If there's no exact match and it ends in `-` plus 8 digits (a date), drop the date and look again: `claude-opus-4-5-20251101` matches `claude-opus-4-5`.

Nothing else is dropped, so an unknown `claude-opus-5-7` never borrows the price of `claude-opus-5`. A model with no price still has its tokens counted, but it adds no cost (see [unpriced models](#unpriced-models)).

### The formula

Prices are USD per million tokens:

```text
cost = ( input          × input price
       + output         × output price
       + 5-minute writes × cache-write-5m price
       + 1-hour writes   × cache-write-1h price
       + cache reads     × cache-read price ) ÷ 1,000,000

fast mode:  cost × fastMultiplier   (1 when the model has none)
```

All of this is in `Decimal`. Costs are added at full precision and only rounded when shown.

### The price table

`App/Resources/PriceTable.json`: version 1, updated 2026-11-16, first-party API list prices. All ids start with `claude-`.

| Model id | Input | Output | Cache write 5m | Cache write 1h | Cache read | Fast |
|---|--:|--:|--:|--:|--:|--:|
| `fable-5-2`, `mythos-5-2` | $8.00 | $40.00 | $10.00 | $16.00 | $0.20 | ×2 |
| `fable-5-1`, `mythos-5-1` | $10.00 | $50.00 | $12.50 | $20.00 | $0.25 | — |
| `fable-5`, `mythos-5` | $10.00 | $50.00 | $12.50 | $20.00 | $1.00 | — |
| `opus-5-5` | $4.00 | $20.00 | $5.00 | $8.00 | $0.20 | ×2 |
| `opus-5`, `opus-4-8` | $5.00 | $25.00 | $6.25 | $10.00 | $0.50 | ×2 |
| `opus-4-7`, `opus-4-6`, `opus-4-5` | $5.00 | $25.00 | $6.25 | $10.00 | $0.50 | — |
| `opus-4-1` | $15.00 | $75.00 | $18.75 | $30.00 | $1.50 | — |
| `sonnet-5-5` | $2.00 | $10.00 | $2.50 | $4.00 | $0.10 | — |
| `sonnet-5` | $2.00 | $10.00 | $2.50 | $4.00 | $0.20 | — |
| `sonnet-4-6`, `sonnet-4-5` | $3.00 | $15.00 | $3.75 | $6.00 | $0.30 | — |
| `haiku-5-5` | $0.10 | $0.50 | $0.125 | $0.20 | $0.01 | — |
| `haiku-4-5` | $1.00 | $5.00 | $1.25 | $2.00 | $0.10 | — |

Haiku 5.5 uses its price for prompts up to 100K tokens.

### Your own prices

`~/Library/Application Support/Kaisha/PriceTable.json` (or `$KAISHA_HOME/AppSupport/PriceTable.json`) replaces the bundled table. It is read once, at launch.

| Case | What happens |
|---|---|
| The file doesn't parse, or `version` isn't 1 | The bundled table is used |
| A model row has an id over 64 characters, or a price below 0 or at least 10,000 | That row is dropped. The rest of your table is used |
| Your table leaves a model out | That model is unpriced. Your table replaces the bundled one; it isn't merged with it |
| Model ids | Keys must be lowercase. Ids are lowercased before the lookup, so an uppercase key never matches |
| `fastMultiplier` | Not checked |
| Neither table is usable | Every cost is $0, and only tokens are counted |

Costs are stored as they are counted, so a new price applies to new responses only. Usage already counted keeps the price it had.

## 4. It's added up

Each counted response is added to three totals in the usage ledger.

| Total | Key | Kept |
|---|---|---|
| Daily | Claude root + local day + model id | 400 days (the cutoff day is included, so 401 days) |
| Session by day | Session + local day | 8 days |
| Session, all time | Session | Until the session has been quiet for 8 days |

- **The day** comes from the response's own timestamp (or its file's last modification, if that is earlier: see [Which fields](#which-fields)), in the Mac's time zone: `Calendar.current`, read when Kaisha starts. If you change time zones, the new one applies after a relaunch.
- **Today** is the current local day.
- **7 days** is today and the 6 days before it.
- **Both** add up every Claude root.
- **Sums stop at the 64-bit limit** (about 9.2 × 10^18 tokens) instead of overflowing, so even a `usage.json` edited by hand can't stop the app.
- **Midnight:** the totals are recomputed every 60 seconds, so Today moves to the new day within a minute of midnight.
- **Model totals** cover the 7 days. They're grouped by the model's price-table id: the id normalized as in [step 3](#finding-the-price) (points 1–4), without a trailing date. So `claude-haiku-4-5`, `claude-haiku-4-5-20251001` and `us.anthropic.claude-haiku-4-5-v1:0` are one line. The daily totals keep the raw id.
- **Session totals** cover all retained activity, not just today. A session busy for 3 days shows all 3 days on its line.
- **Saved** in one file, `usage.json` in Application Support: the totals and each transcript's cursor (where Kaisha stopped reading, and its last 128 keys) together, as JSON with mode 0600 and one atomic write. Kaisha writes it when something changed, at most every 10 seconds, and when it quits.
- **After a crash** the totals and cursors are the ones saved together. The next launch reads on from those cursors, so whatever was read after the last save is read and counted once, again.
- **If `usage.json` is missing or broken** (and the [two old files](#upgrading-from-the-two-old-files) aren't there), Kaisha starts fresh: it reads the last 8 days' transcripts again.

### Upgrading from the two old files

Builds before 2026-12-02 saved the totals in `usage-ledger.json` and the cursors in `cursors.json`, one after the other. The first launch of a newer build reads them, writes `usage.json` and deletes them.

If one of the two is missing or broken, Kaisha rescans:
1. It drops the cursors, so every transcript modified in the last 8 days is read again from its first byte.
2. It clears the days after the day the 8 days start on, and every session total. The rescan counts them again in full: a response dated on one of those days sits in a file modified since.
3. It keeps the day the 8 days start on and the days before it. Files modified before the 8 days aren't read again, so only the kept totals hold their responses.
4. From then on, a response dated on a kept day adds to its session's total but not to the daily totals, which already have it. The ledger saves the first recounted day as `keptBefore`.

With no old ledger there is nothing to keep, so the rescan counts every response it reads.

### Unpriced models

A response from a model with no price adds its tokens to the totals and to an unpriced-token count, but adds no cost.

## 5. Session lines and Enhanced Mode

With [Enhanced Mode](enhanced-mode.md) on, a session's status line reports the CLI's own `cost.total_cost_usd`. Kaisha accepts a number from $0 up to $1,000,000.

| Where | Cost shown | Tokens shown |
|---|---|---|
| A session line on the slip, and the hover card | The status line's cost, when the session has one; otherwise the transcript estimate | From transcripts |
| **Today**, **7 days** and the model lines | Always the transcript estimate | From transcripts |
| The daily report (CSV and Markdown) | Always the transcript estimate | From transcripts |

Sessions with no status line show the transcript estimate. That includes desktop-app and VS Code sessions, and every session without Enhanced Mode. Because of this, a session line can differ from its share of the totals.

## 6. The slip

`ExpenseSlip.make` turns the totals into lines.

| Part | Rule |
|---|---|
| **Today**, **7 days** | Cost and tokens from step 4 |
| Model lines | The first 4 models by 7-day cost, then by tokens when costs tie, then by id. An unpriced model can appear, with `$0.00` |
| Session lines | The first 6 sessions in the office by cost (seated, overflow and the waiting room), among those that have usage. Ties go by tokens, then name, then session id |
| Line ids | Each line carries an id that's unique in its list: the model's id or the session's id. The panel keys its rows on it, so two lines with the same title still draw correctly |
| Note | Always `API-equivalent estimate`, then `still counting recent transcripts` while Kaisha is catching up, then `N tokens from unpriced models` when the 7 days include any. The parts are joined with ` · ` |

### Formatting

| What | Rule | Examples |
|---|---|---|
| Money | Rounded half up to the cent, US dollars, comma thousands. Above $0 but below $0.01 shows as `<$0.01` | `123.454385935` → `$123.45`; `0` → `$0.00`; `1234.5` → `$1,234.50` |
| Tokens | Under 1,000 as is. Otherwise K, M or B, with no decimals from 100 up and one decimal below that. A trailing `.0` is dropped. A count that would round to 1000 of one unit moves up to the next | `950`, `12.4K`, `312M`, `1.2B`, `2M`; `999,950` → `1M` |
| Model names | Normalize the id as for the price lookup, drop `claude-` and a date, capitalize the family, then join the version parts with dots. Old-style ids put the version first, and anything after the version follows it | `claude-opus-5-5` → Opus 5.5; `claude-haiku-4-5-20251001` → Haiku 4.5; `claude-3-5-sonnet-20241022` → Sonnet 3.5; `claude-3-7-sonnet-latest` → Sonnet 3.7 latest; `unknown` → Unknown |

## 7. Catching up

On launch, and whenever transcripts grow, Kaisha reads them in the background:
- **How fast:** 2,000,000 bytes a second at low priority, in steps of about a second. A clock jump can't burst the read.
- **What first:** the main transcripts of live sessions, then the rest, newest first.
- **When it's done:** once every known file has been read to the end, the slip drops "still counting recent transcripts". The note comes back if a large backlog builds up again.
- **New files:** found every 60 seconds.
- **Rewritten or truncated files:** read again from the start. A file is treated as rewritten when it's a new file under the same name, or shorter than where Kaisha stopped. The 128 saved keys stop recent responses from counting twice.
- **Lines over 8 MiB:** skipped.

## 8. Worked examples

### A mixed day

Three responses on one day:

| Response | Model | Tokens | Arithmetic | Cost |
|---|---|---|---|--:|
| 1 | Opus 5.5 | 10,000 in; 5,000 out; 200,000 cache writes, 150,000 of them 1-hour; 1,000,000 cache reads | (10,000×4 + 5,000×20 + 50,000×5 + 150,000×8 + 1,000,000×0.20) ÷ 1M | $1.79 |
| 2 | Opus 5.5, `speed: "fast"` | 2,000 in; 3,000 out; 500,000 cache reads | (2,000×4 + 3,000×20 + 500,000×0.20) ÷ 1M × 2 | $0.336 |
| 3 | Sonnet 5.5 | 20,000 in; 8,000 out; 40,000 cache writes with no breakdown (5-minute); 300,000 cache reads | (20,000×2 + 8,000×10 + 40,000×2.50 + 300,000×0.10) ÷ 1M | $0.25 |

The slip shows:

```text
Today          $2.38    2.1M        2.376 rounded; 2,088,000 tokens
Opus 5.5       $2.13    1.7M        1.79 + 0.336 = 2.126; 1,720,000 tokens
Sonnet 5.5     $0.25    368K
API-equivalent estimate
```

Without the 1-hour breakdown, response 1's 150,000 tokens would cost $5.00 per million instead of $8.00, and it would come to $1.34.

### An unpriced model

1,000,000 input tokens of Opus 5.5 and 1,000,000 of a model called `mystery-1`, while Kaisha is still catching up. The test `ExpenseSlipTests.slip` checks most of this.
- Opus 5.5: 1,000,000 × $4.00 ÷ 1M = $4.00.
- `mystery-1` has no price, so it adds 1,000,000 unpriced tokens and no cost.

```text
Today          $4.00    2M
Opus 5.5       $4.00    1M
Mystery 1      $0.00    1M
API-equivalent estimate · still counting recent transcripts · 1M tokens from unpriced models
```

### A real transcript

The test fixture `transcripts/recent-1.jsonl` (Opus 5.5, no cache breakdown) counts 8 input, 9,735 output, 17,978 cache-write and 1,402,077 cache-read tokens once repeats are skipped:
- (8×4 + 9,735×20 + 17,978×5 + 1,402,077×0.20) ÷ 1M = $0.565 → **$0.57**, **1.4M** tokens.
- Cache reads are 98% of the tokens but half of the cost: that's the prompt cache at work.

## 9. Known limits

These are how the code behaves today:
- **Copies across files count twice.** If the same response is in two transcript files (a copied or resumed session), each file counts it once, so it counts twice in all.
- **Truncated files:** a rewritten file is read again from the start, and only its last 128 responses are recognised, so older ones can be counted again.
- **Transcripts resumed after 60 days:** a file's cursor is dropped 60 days after its last change. If the session is resumed later, the file is read from the start and its older responses are added again to their days. Those days are 60 to 400 days back, so the slip, which shows 7 days, doesn't change; the session's own line is rebuilt from the file, so it's right.
- **Kept days after a rescan:** a response dated on a kept day counts toward its session but never toward the daily totals, even if no file had counted it before (a transcript Kaisha had never seen). This only happens when upgrading from the two old files with one of them lost.

Fixed on 2026-12-02 (each has a regression test in `UsageSavingTests.swift`, `UsagePresentationTests.swift` or `UsageLimitsTests.swift`):
- **Rescans** counted responses dated before the 8 days twice, and could drop part of the first day. The rescan now clears only the days it recounts in full, and keeps the rest out of reach ([Upgrading from the two old files](#upgrading-from-the-two-old-files)).
- **Saving** wrote the ledger before the cursors, so a crash between the two writes counted the last few seconds twice. Both are now one file, written at once.
- **Ties:** model lines with the same cost and tokens came out in no fixed order. They now go by id.
- **Duplicate names:** `claude-haiku-4-5` and `claude-haiku-4-5-20251001` were two lines, both "Haiku 4.5", and the panel keyed rows on the title. They're one line now, and rows key on a unique id.
- **Old-style ids** read "3 5.sonnet"; now "Sonnet 3.5".
- **Rounding at the boundary:** 999,950 tokens read `1000K`; now `1M`.
- **Future dates:** a response dated in the future counted on that future day. It now counts no later than its file's last modification ([Which fields](#which-fields)).
- **Huge counts:** a count near the 64-bit limit overflowed and stopped the app. The cursor is saved only after a batch is applied, so it would have stopped again on every launch. Each count is now capped at 1,000,000,000 per response, and sums stop at the 64-bit limit.

## 10. Where it lives in the code

| File | What it does |
|---|---|
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptRecord.swift` | Parses a transcript line: which lines count, the usage fields and their cap, the cache-write split, fast mode, the dedup key |
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptReader.swift` | A file's cursor and its last 128 keys |
| `Packages/KaishaCore/Sources/KaishaCore/DataSources/TranscriptTailer.swift`, `TranscriptTailer+Types.swift` | Finds the files, the 8-day window, the 2 MB/s budget, what's read first, rewritten files, the latest date a response counts on (`responseDate`) |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/PriceTable.swift` | Normalizing ids, the id model lines group by (`canonicalId`), the lookup, the formula, loading and checking your own table |
| `App/Resources/PriceTable.json` | The bundled prices |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/UsageLedger.swift` | Daily and session totals, Today and 7 days, model lines and their order, retention, a rescan's kept days, the status line cost |
| `Packages/KaishaCore/Sources/KaishaCore/Engine/UsageEngine.swift` | Loading and saving the ledger and cursors in `usage.json`, upgrading from the two old files, rescanning |
| `Packages/KaishaCore/Sources/KaishaCore/Model/Usage.swift` | Token counts, totals, unpriced tokens, sums that stop at the 64-bit limit, `displayCostUSD` |
| `Packages/KaishaCore/Sources/KaishaCore/Model/IngestEvent.swift` | Reads `cost.total_cost_usd` from the status line |
| `Packages/KaishaCore/Sources/KaishaCore/Presentation/UsagePresentation.swift` | `ExpenseSlip.make`: the lines, the note and the formatting |
| `App/Usage/ExpenseSlipView.swift` | The panel in the menu |
| `Packages/KaishaCore/Sources/KaishaCore/Report/OfficeReport.swift` | The daily report's cost: 4 decimals in the CSV, 2 in Markdown |
| `Packages/KaishaCore/Tests/KaishaCoreTests/UsageTests.swift`, `UsageSavingTests.swift`, `UsagePresentationTests.swift`, `UsageLimitsTests.swift`, `TranscriptTests.swift` | The tests that pin these rules |

Requirement: PRD **FR-15**.
