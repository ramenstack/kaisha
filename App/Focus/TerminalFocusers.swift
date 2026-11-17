import AppKit
import Carbon.HIToolbox
import KaishaCore

/// Selects a Terminal.app or iTerm2 tab by TTY with Apple Events (FR-23, PRD §13.1 Flow D).
/// The TTY is passed as a handler *parameter* (an `NSAppleEventDescriptor`), never spliced into
/// script source, so a crafted value can't change what the script does.
@MainActor
enum TerminalFocuser {
    private static let terminalScript = """
        on focusTTY(theTTY)
            tell application id "com.apple.Terminal"
                repeat with w in windows
                    repeat with t in tabs of w
                        if tty of t is theTTY then
                            set selected of t to true
                            set index of w to 1
                            activate
                            return true
                        end if
                    end repeat
                end repeat
            end tell
            return false
        end focusTTY
        """

    private static let itermScript = """
        on focusTTY(theTTY)
            tell application id "com.googlecode.iterm2"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            if tty of s is theTTY then
                                select w
                                select t
                                select s
                                activate
                                return true
                            end if
                        end repeat
                    end repeat
                end repeat
            end tell
            return false
        end focusTTY
        """

    /// Returns true when the tab was found and selected. The first use triggers macOS's
    /// Automation permission prompt for that terminal (requested lazily, per PRD §13.1).
    static func focus(tty: String, bundleId: String) -> Bool {
        guard Validate.isTTYPath(tty), FocusRouter.terminalBundleIds.contains(bundleId) else { return false }
        let source = bundleId == "com.googlecode.iterm2" ? itermScript : terminalScript
        guard let script = NSAppleScript(source: source) else { return false }

        let parameters = NSAppleEventDescriptor.list()
        parameters.insert(NSAppleEventDescriptor(string: tty), at: 1)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kASAppleScriptSuite), eventID: AEEventID(kASSubroutineEvent),
            targetDescriptor: .currentProcess(), returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID))
        event.setDescriptor(NSAppleEventDescriptor(string: "focustty"), forKeyword: AEKeyword(keyASSubroutineName))
        event.setDescriptor(parameters, forKeyword: keyDirectObject)

        var error: NSDictionary?
        let result = script.executeAppleEvent(event, error: &error)
        if error != nil { Log.focus.error("Terminal focus script failed") }
        return result.booleanValue
    }
}
