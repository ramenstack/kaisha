import AppKit
import KaishaCore

/// Exports today's office report as CSV and Markdown into a folder the user picks.
@MainActor
enum ReportExporter {
    static func export(store: Store) async {
        guard let report = await store.officeReport() else {
            alert("The report covers live sessions", "Stop the simulator, then export again.")
            return
        }
        let panel = NSOpenPanel()
        panel.title = "Export Today's Office Report"
        panel.message = "Kaisha writes \(report.baseName).csv and .md into this folder."
        panel.prompt = "Export"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        NSApp.activate()
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            let files = try write(report, to: folder)
            NSWorkspace.shared.activateFileViewerSelecting(files)
        } catch {
            alert("Couldn't export the report", error.localizedDescription)
        }
    }

    /// Writes `<baseName>.csv` and `.md`, replacing earlier exports of the same day.
    @discardableResult
    static func write(_ report: OfficeReport, to folder: URL, timeZone: TimeZone = .current) throws -> [URL] {
        let csv = folder.appending(path: report.baseName + ".csv", directoryHint: .notDirectory)
        let markdown = folder.appending(path: report.baseName + ".md", directoryHint: .notDirectory)
        try Data(report.csv(timeZone: timeZone).utf8).write(to: csv, options: .atomic)
        try Data(report.markdown(timeZone: timeZone).utf8).write(to: markdown, options: .atomic)
        return [csv, markdown]
    }

    private static func alert(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
