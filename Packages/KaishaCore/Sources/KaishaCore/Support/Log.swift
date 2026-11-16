import os

/// Unified logging categories. Always mark paths, names and targets `.private`;
/// never log transcript content, prompts, tool inputs or commands (PRD §13.7).
public enum Log {
    public static let subsystem = "com.ianmapa.kaisha"

    public static let ingest = Logger(subsystem: subsystem, category: "ingest")
    public static let state = Logger(subsystem: subsystem, category: "state")
    public static let usage = Logger(subsystem: subsystem, category: "usage")
    public static let installer = Logger(subsystem: subsystem, category: "installer")
    public static let focus = Logger(subsystem: subsystem, category: "focus")
    public static let ui = Logger(subsystem: subsystem, category: "ui")
    public static let widget = Logger(subsystem: subsystem, category: "widget")
}
