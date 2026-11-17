import Foundation

// Fast path for hooks: handled before ArgumentParser so that no input can ever make the
// bridge print to stdout or exit non-zero (PRD FR-9; enforced by scripts/test-bridge-contract.sh).
let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "hook" { Forwarder.run(.hook) }
if arguments.first == "statusline" { Forwarder.run(.statusline) }

KaishaBridge.main()
