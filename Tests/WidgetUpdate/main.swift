import Darwin
import Foundation

// Run with Scripts/test_widget_update.sh. Both processes are disposable fixtures.
let root = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
let current = root.appendingPathComponent("installed/XM6Widget")
let other = root.appendingPathComponent("other/XM6Widget")

func launch(_ binary: URL) throws -> Process {
    let process = Process()
    process.executableURL = binary
    try process.run()
    return process
}

func replace(_ binary: URL) throws {
    let staged = binary.appendingPathExtension("new")
    try FileManager.default.copyItem(at: binary, to: staged)
    guard rename(staged.path, binary.path) == 0 else { fatalError("Could not replace fixture") }
}

func refresh() {
    var file = stat()
    precondition(stat(current.path, &file) == 0)
    precondition(WidgetUpdate.retireOldWidget(at: current.path, installed: file))
}

let old = try launch(current)
let unrelated = try launch(other)
defer {
    if old.isRunning { old.terminate() }
    if unrelated.isRunning { unrelated.terminate() }
}
try replace(other)
refresh()
precondition(old.isRunning && unrelated.isRunning, "A current widget or another installation was stopped")
try replace(current)
let fresh = try launch(current)
defer { if fresh.isRunning { fresh.terminate() } }
refresh()
for _ in 0..<30 where old.isRunning { Thread.sleep(forTimeInterval: 0.05) }
precondition(!old.isRunning && old.terminationReason == .uncaughtSignal && old.terminationStatus == SIGTERM,
             "The replaced executable is still running or exited for an unrelated reason")
refresh()
precondition(fresh.isRunning && unrelated.isRunning, "A fresh widget or another installation was stopped")
print("PASS: only the stale process at the installed path was retired. Repeating the check was harmless.")
