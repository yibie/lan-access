import AppKit
import Network
let base = "/Users/admin/lan007/"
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
guard CommandLine.arguments.contains("--guest"), FileManager.default.fileExists(atPath:base+"phase") else { exit(2) }
func sample(_ role:String) {
    let file=base+role+".log"
    if !FileManager.default.fileExists(atPath:file) { FileManager.default.createFile(atPath:file,contents:nil) }
    let f=FileHandle(forWritingAtPath:file)!
    f.seekToEndOfFile()
    f.write(Data("\(phase()) \(role) \(getpid()) \(getppid()) \(check())\n".utf8))
    f.closeFile()
}
func launch(_ role:String) -> (Process,Pipe) {
    let p=Process(), pipe=Pipe()
    p.executableURL=URL(fileURLWithPath:base+"Helper")
    p.arguments=["--guest",role]
    p.standardInput=pipe
    try! p.run()
    return (p,pipe)
}
#if HOST
let app=NSApplication.shared
app.setActivationPolicy(.regular)
DispatchQueue.global().async {
    var job:(Process,Pipe)?
    for _ in 0..<600 {
        if phase()=="stop" { break }
        sample("host")
        if job==nil && phase()=="start" { job=launch("worker") }
        sleep(1)
    }
    job?.1.fileHandleForWriting.closeFile()
    job?.0.waitUntilExit()
    DispatchQueue.main.async { app.terminate(nil) }
}
app.run()
#else
let role=CommandLine.arguments.last!
let child=role=="worker" ? launch("leaf") : nil
DispatchQueue.global().async {
    for _ in 0..<600 { sample(role); sleep(1) }
    exit(3)
}
_ = FileHandle.standardInput.readDataToEndOfFile()
child?.1.fileHandleForWriting.closeFile()
child?.0.waitUntilExit()
try! "EOF".write(toFile:base+role+".done",atomically:true,encoding:.utf8)
#endif
