import AppKit
import Network

let args = CommandLine.arguments
let role = args.contains("child") ? "child" : args.contains("leaf") ? "leaf" : "host"
let guest = args.contains("--vm")
let target = args.first { $0.hasPrefix("--only=") } ?? "--only=all"
let selected = String(target.dropFirst(7))
let late = args.contains("--late")
let early = args.contains("--exit")
let logDir = FileManager.default.temporaryDirectory
let runID = args.first(where: { UUID(uuidString: $0) != nil }) ?? UUID().uuidString
func record(_ status: String) {
    let line = "\(Date().timeIntervalSince1970) \(role) pid=\(getpid()) parent=\(getppid()) \(status)\n"
    let url = logDir.appendingPathComponent("lan-\(runID)-\(role).log")
    if !FileManager.default.fileExists(atPath: url.path) {
        FileManager.default.createFile(atPath: url.path, contents: nil)
    }
    guard let f = try? FileHandle(forWritingTo: url) else { exit(2) }
    f.seekToEndOfFile()
    f.write(Data(line.utf8))
    f.closeFile()
}
func probe() {
    let c = NWConnection(host: guest ? "10.77.0.2" : "127.0.0.1", port: guest ? 41882 : 9, using: .tcp)
    let q = DispatchQueue(label: "probe")
    let done = DispatchSemaphore(value: 0)
    c.stateUpdateHandler = { state in
        switch state {
        case .ready: record("connected")
        case .waiting(let e), .failed(let e):
            if c.currentPath?.unsatisfiedReason == .localNetworkDenied {
                record("localNetworkDenied")
            } else { record("inconclusive: \(e)") }
        default: return
        }
        done.signal()
    }
    c.start(queue: q)
    if done.wait(timeout: .now() + 3) == .timedOut { record("timeout") }
    c.cancel()
}
func run() {
    record("start")
    var worker: Process?
    if role != "leaf" && selected != role {
        let p = Process()
        p.executableURL = role == "host"
            ? Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/Probe")
            : Bundle.main.executableURL!
        p.arguments = [role == "host" ? "child" : "leaf", runID, target] + (late ? ["--late"] : []) + (guest ? ["--vm"] : [])
        do { try p.run(); worker = p } catch { record("spawn error: \(error)"); exit(3) }
    }
    if selected == role || selected == "all" {
        if late { sleep(2) }
        record("attempt")
        probe()
    }
    if selected == "all" && role != "host" {
        sleep(6)
        record("retry")
        probe()
    }
    if !early { worker?.waitUntilExit() }
    record("end")
}
#if HOST
let app = NSApplication.shared
app.setActivationPolicy(.regular)
DispatchQueue.global().async {
    run()
    DispatchQueue.main.async { app.terminate(nil) }
}
app.run()
#else
run()
#endif
