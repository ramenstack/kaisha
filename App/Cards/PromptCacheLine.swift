import KaishaCore
import SwiftUI

/// The session card's prompt-cache countdown (FR-34). It redraws only when its text or level
/// changes: once a minute, then once a second in the last minute.
struct PromptCacheLine: View {
    let cache: PromptCache

    var body: some View {
        TimelineView(CountdownSchedule(cache: cache)) { context in
            PromptCacheLabel(countdown: .make(cache, now: context.date))
        }
    }
}

/// One frame of the countdown, apart from the timeline so snapshots can pin the time.
struct PromptCacheLabel: View {
    let countdown: CacheCountdown

    static let help =
        "While the prompt cache is warm, a reply reuses the cached conversation for a fraction of the price. "
        + "Once it's cold, the next reply has to cache the whole conversation again, which costs more."

    var body: some View {
        Label(countdown.text, systemImage: countdown.level == .cold ? "cup.and.saucer" : "cup.and.saucer.fill")
            .font(.caption.monospacedDigit())
            .foregroundStyle(countdown.level == .endingSoon ? Theme.warningText : Theme.textMuted)
            .lineLimit(1)
            .help(Self.help)
    }
}

private struct CountdownSchedule: TimelineSchedule {
    let cache: PromptCache

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        var next: Date? = startDate
        return AnyIterator {
            guard let date = next else { return nil }
            next = CacheCountdown.nextChange(after: date, cache: cache)
            return date
        }
    }
}
