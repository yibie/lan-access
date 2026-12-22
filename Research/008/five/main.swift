import AppKit
import Network
let base = "/Users/admin/lan008/"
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
    var path=base+"Helper", args=["--guest",role]
    switch role {
    case "node": path=base+"node";args=[base+"test.js"]
    case "python","detach": path="/Library/Developer/CommandLineTools/usr/bin/python3";args=["-I",base+"test.py",role]
    case "shell": path="/bin/bash";args=[base+"test.sh"]
    default:break
    }
    p.executableURL=URL(fileURLWithPath:path)
    p.arguments=args
    p.standardInput=pipe
    let log=base+role+".out"
    FileManager.default.createFile(atPath:log,contents:nil)
    p.standardOutput=FileHandle(forWritingAtPath:log)!
    p.standardError=p.standardOutput
    try! p.run()
    return (p,pipe)
}
#if HOST
let fd=open(base+"lock",O_RDWR|O_CREAT,0o600)
guard fd>=0, flock(fd,LOCK_EX|LOCK_NB)==0 else {
    try! "duplicate".write(toFile:base+"duplicate",atomically:true,encoding:.utf8);exit(1)
}
fcntl(fd,F_SETFD,FD_CLOEXEC)
let app=NSApplication.shared
app.setActivationPolicy(.regular)
DispatchQueue.global().async {
    sample("host")
    let job=launch("worker")
    for _ in 0..<600 {
        if phase()=="stop" || !job.0.isRunning { break }
        sample("host")
        sleep(1)
    }
    job.1.fileHandleForWriting.closeFile()
    for _ in 0..<40 where job.0.isRunning { usleep(100000) }
    if job.0.isRunning {
        try! "quit cancelled".write(toFile:base+"timeout",atomically:true,encoding:.utf8)
        job.0.waitUntilExit()
    }
    DispatchQueue.main.async { app.terminate(nil) }
}
app.run()
#else
let role=CommandLine.arguments.last!
if role=="agent" {
    for _ in 0..<600 { if phase()=="end" {break};sample(role);sleep(1) }
    exit(0)
}
var jobs=[(Process,Pipe)]()
if role=="worker" {
    for name in ["leaf","node","python","shell","detach"] { jobs.append(launch(name)) }
}
DispatchQueue.global().async {
    for _ in 0..<600 { sample(role); sleep(1) }
    exit(3)
}
_ = FileHandle.standardInput.readDataToEndOfFile()
if role=="leaf" && FileManager.default.fileExists(atPath:base+"slow") { sleep(9) }
for j in jobs { j.1.fileHandleForWriting.closeFile() }
for j in jobs { j.0.waitUntilExit() }
try! "EOF".write(toFile:base+role+".done",atomically:true,encoding:.utf8)
#endif
