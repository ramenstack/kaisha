import Foundation

extension SessionPipeline {
    static let timeSaveInterval: TimeInterval = 60

    /// Credits the last second to each session's state (the report's hours per state).
    func recordOfficeTime(now: Date) {
        timeLedger.observe(reducer.orderedSessions, at: now, calendar: .current)
        if lastTimeSave.map({ now.timeIntervalSince($0) >= Self.timeSaveInterval }) ?? true {
            timeLedger.prune(now: now, calendar: .current)
            timeStore.save(timeLedger)
            lastTimeSave = now
        }
    }

    /// Today's office report: hours per state (observed), tokens and estimated cost per session.
    public func officeReport(now: Date = Date(), calendar: Calendar = .current) async -> OfficeReport {
        let date = UsageLedger.dayString(now, calendar: calendar)
        let usageDay = await usage.day(date)
        return OfficeReport(
            date: date, generatedAt: now, time: timeLedger.day(date), usage: usageDay.bySession,
            total: usageDay.total)
    }
}
