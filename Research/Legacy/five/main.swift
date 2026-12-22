import AppKit
import Network
let base = "/Users/admin/lan005/"
func phase() -> String { (try? String(contentsOfFile: base+"phase",encoding:.utf8)) ?? "" }
func check() -> String {
    let c = NWConnection(host:"10.77.0.2",port:41882,using:.tcp)
    let sem = DispatchSemaphore(value:0)
    c.stateUpdateHandler = { state in
        switch state {
        case .ready,.waiting,.failed: sem.signal()
        default:break
        }
    }
    c.start(queue:.global())
    defer { c.cancel() }
    if sem.wait(timeout:.now()+2) == .timedOut { return "timeout" }
    if case .ready = c.state { return "ok" }
    return c.currentPath?.unsatisfiedReason == .localNetworkDenied ? "localNetworkDenied" : "other"
}
#if HOST
let app = NSApplication.shared
app.setActivationPolicy(.regular)
DispatchQueue.global().async {
    var jobs = [Process]()
    var started = false
    let restart = CommandLine.arguments.contains("--restart")
    for _ in 0..<600 {
        let s = phase()
        if s == "exit" || s == "stop" { break }
        if s == "start" && !started && !restart {
            started = true
            for (exe,args) in [(base+"Helper",[String]()),(base+"node",[base+"test.js"]),("/Library/Developer/CommandLineTools/usr/bin/python3",["-I",base+"test.py"])] {
                let p = Process()
                p.executableURL = URL(fileURLWithPath:exe)
                p.arguments = args
                let log = base+p.executableURL!.lastPathComponent+".log"
                FileManager.default.createFile(atPath:log,contents:nil)
                let f = FileHandle(forWritingAtPath:log)!
                p.standardOutput = f
                p.standardError = f
                try! p.run()
                jobs.append(p)
            }
        }
        let line = "\(s) host \(getpid()) \(check())\n"
        let file = base+"host.log"
        if !FileManager.default.fileExists(atPath:file) { FileManager.default.createFile(atPath:file,contents:nil) }
        let f = FileHandle(forWritingAtPath:file)!
        f.seekToEndOfFile(); f.write(Data(line.utf8)); f.closeFile()
        sleep(1)
    }
    DispatchQueue.main.async { app.terminate(nil) }
}
app.run()
#else
for _ in 0..<600 {
    let s = phase()
    if s == "stop" { break }
    print(s,"swift",getpid(),getppid(),check()); fflush(stdout); sleep(1)
}
#endif
