import AppKit
let lab = URL(fileURLWithPath:"/Users/admin/lab")
let node = lab.appendingPathComponent("patch/bin/node")
func note(_ value:String) {
    let out=FileHandle(forWritingAtPath:lab.path+"/journal")!
    out.seekToEndOfFile()
    out.write(Data((value+"\n").utf8))
    out.closeFile()
}
func command(_ exe:String,_ args:[String]) -> Bool {
    let p=Process()
    p.executableURL=URL(fileURLWithPath:exe)
    p.arguments=args
    p.standardOutput=FileHandle.nullDevice
    p.standardError=FileHandle.nullDevice
    do {try p.run();p.waitUntilExit();return p.terminationStatus==0} catch {return false}
}
func busy(_ t:ToolAdapter)->Bool {
    command("/usr/sbin/lsof",["-nP","-iTCP:\(t.port)","-sTCP:LISTEN"])
}
func healthy(_ t:ToolAdapter)->Bool {
    command("/usr/bin/curl",["-q","-fsS","--max-time","2","--noproxy","*","http://127.0.0.1:\(t.port)"+t.health])
}
struct Session {
    let lifetime = Pipe()
    let t:ToolAdapter, p:Process, home:URL, entry:String
    init(_ tool:ToolAdapter) throws {
        t=tool
        home=lab.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:home.appendingPathComponent("tmp"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let root=lab.appendingPathComponent(tool == .paseo ? "paseo":"claw").appendingPathComponent("node_modules/"+tool.package)
        var plan=try tool.plan(root:root,node:node,home:home)
        entry=plan.args[0]
        plan.env["NODE_OPTIONS"]="--require=/Users/admin/lab/lifetime.cjs"
        plan.env["LA14_OWNER"]="1"
        p=Process()
        p.executableURL=node;p.arguments=plan.args;p.environment=plan.env;p.currentDirectoryURL=home
        let file=home.appendingPathComponent("events")
        FileManager.default.createFile(atPath:file.path,contents:nil)
        let out=try FileHandle(forWritingTo:file)
        p.standardOutput=out;p.standardError=out;p.standardInput=lifetime
        try p.run()
        note("start \(tool) pid \(p.processIdentifier) home \(home.lastPathComponent)")
    }
    func stop() {
        if p.isRunning && t == .paseo {
            // Early stop can return success before the daemon registers its home.
            for _ in 0..<100 {
                if !p.isRunning || healthy(t) { break }
                usleep(100000)
            }
            let stop=Process()
            stop.executableURL=node
            stop.arguments=[entry,"daemon","stop","--home",home.path+"/state"]
            stop.environment=["HOME":home.path,"PATH":p.environment!["PATH"]!,"TMPDIR":home.path+"/tmp/"]
            stop.currentDirectoryURL=home
            stop.standardInput=FileHandle.nullDevice;stop.standardOutput=FileHandle.nullDevice;stop.standardError=FileHandle.nullDevice
            do {try stop.run()}catch{note("stop command failed");return}
            for _ in 0..<150 where stop.isRunning {usleep(100000)}
            note("scoped stop \(stop.isRunning ? -1:stop.terminationStatus)")
        } else if p.isRunning {p.terminate()}
        for _ in 0..<200 where p.isRunning {usleep(100000)}
        note("stopped \(t) exit \(p.isRunning ? -1:p.terminationStatus) listener \(busy(t))")
    }
}
guard CommandLine.arguments.contains("--guest"),FileManager.default.fileExists(atPath:"/Volumes/My Shared Files/QA/patch.tgz"),FileManager.default.fileExists(atPath:lab.path+"/journal") else {exit(2)}
let guarded = CommandLine.arguments.contains("--supervise")
if !guarded && !CommandLine.arguments.contains("--baseline") {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let owner = Pipe()
    let child = Process()
    child.executableURL = Bundle.main.executableURL!
    child.arguments = ["--guest","--supervise"]
    child.standardInput = owner
    child.environment = ["PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
    child.terminationHandler = { _ in DispatchQueue.main.async { NSApplication.shared.terminate(nil) } }
    note("owner \(getpid())")
    try child.run()
    withExtendedLifetime(owner) { app.run() }
    exit(0)
}
if guarded && !CommandLine.arguments.contains("--custodian") {
    let child = Process(), life = Pipe()
    child.executableURL = Bundle.main.executableURL!
    child.arguments = ["--guest","--supervise","--custodian"]
    child.standardInput = life
    try child.run()
    while child.isRunning && !LifecycleGate.cancelled(STDIN_FILENO,timeout:200) {}
    try? life.fileHandleForWriting.close()
    child.waitUntilExit()
    exit(child.terminationStatus)
}
let fd=open(lab.path+"/lease", O_NOFOLLOW|O_CREAT|O_RDWR|O_CLOEXEC,0o600)
guard fd >= 0, flock(fd,LOCK_EX|LOCK_NB)==0 else {note("duplicate blocked");exit(75)}
func cancelled(_ delay:Int32 = 0) -> Bool {
    if guarded { return LifecycleGate.cancelled(STDIN_FILENO,timeout:delay) }
    usleep(useconds_t(delay)*1000)
    return false
}
func supervise() {
    let marker=lab.appendingPathComponent("uncertain")
    var record = RecoveryRecord(session:UUID())
    do { try JSONEncoder().encode(record).write(to:marker,options:.withoutOverwriting) }
    catch { note("uncertain ownership blocked"); return }
    var sessions=[Session]()
    defer {
        for s in sessions.reversed(){s.stop()}
        if record.matches(marker), sessions.allSatisfy({ !$0.p.isRunning && !busy($0.t) }) {
            try? FileManager.default.removeItem(at:marker)
        }
        note("finished")

    }
    note("host \(getpid())")
    for t in ToolAdapter.allCases where busy(t) {note("port conflict \(t)");return}
    do {
        for t in ToolAdapter.allCases {guard !cancelled(), !busy(t) else {return}
            guard record.matches(marker) else { return }
            let item = try Session(t)
            sessions.append(item)
            guard let home = UUID(uuidString:item.home.lastPathComponent),
                  let evidence = InstanceEvidence(item.p,home:home), record.matches(marker) else {return}
            record.services.append(evidence)
            try JSONEncoder().encode(record).write(to:marker,options:.atomic)
        }
    } catch {note("launch error");return}
    for s in sessions {
        for _ in 0..<80 where s.p.isRunning {
            if cancelled(){return}
            if healthy(s.t){break}
            if cancelled(500){return}
        }
    }
    if cancelled(6000){return}
    for s in sessions {
        guard !cancelled(), s.p.isRunning, healthy(s.t) else {note("startup failed");return}
        note("health \(s.t) \(s.p.isRunning && healthy(s.t))")
    }
    for _ in 0..<900 {
        if guarded {
            if cancelled(1000) { note("owner pipe closed"); break }
        }
        if sessions.contains(where:{ !$0.p.isRunning }) {note("service exited");return}
        if FileManager.default.fileExists(atPath:lab.path+"/stop"){break}
        if !guarded { sleep(1) }
    }
}
supervise()
