import Foundation

// Fast path for hooks: handled before ArgumentParser so that no input can ever make the
// bridge print to stdout or exit non-zero (PRD FR-9; enforced by a contract test in Phase 1).
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "hook" {
    HookCommand.run()
    exit(0)
}

KaishaBridge.main()
