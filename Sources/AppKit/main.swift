import AppKit

if CommandLine.arguments.contains("--self-test") {
    exit(SelfTest.run() ? 0 : 1)
}

if CommandLine.arguments.contains("--scan-cli") {
    let json = CommandLine.arguments.contains("--json")
    exit(SelfTest.scanCLI(json: json) ? 0 : 1)
}

if let index = CommandLine.arguments.firstIndex(of: "--recovery-raw-cli"),
   CommandLine.arguments.indices.contains(index + 1) {
    exit(RecoveryService.runPrivilegedRawCLI(CommandLine.arguments[index + 1]))
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.setActivationPolicy(.regular)
application.run()
