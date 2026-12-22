import Foundation
let args = CommandLine.arguments
guard (args.count == 5 || args.count == 7), args[4].hasPrefix("/"),
      let tool = ToolAdapter(rawValue:args[1]), UUID(uuidString:args[2]) != nil else {exit(64)}
let listenPort: UInt16 = {
    if args.count == 7, let p = UInt16(args[5]), p >= 1024 { return p }
    return tool.port
}()
let stateDir: URL = {
    if args.count == 7, args[6].hasPrefix("/") {
        return URL(fileURLWithPath: args[6]).resolvingSymlinksInPath()
    }
    return tool.defaultStateDirectory()
}()
let rootDir = URL.applicationSupportDirectory.appendingPathComponent("LANAccess/Runtime")
let lab = rootDir.appendingPathComponent(tool.rawValue)
try FileManager.default.createDirectory(at:lab,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
let distribution = URL(fileURLWithPath:args[4])
let node = distribution.appendingPathComponent("bin/node")
func note(_ value:String) { }
func command(_ exe:String,_ args:[String]) -> Bool {
    let p=Process()
    p.executableURL=URL(fileURLWithPath:exe)
    p.arguments=args
    p.standardOutput=FileHandle.nullDevice
    p.standardError=FileHandle.nullDevice
    do {try p.run();p.waitUntilExit();return p.terminationStatus==0} catch {return false}
}
func busy(_ port:UInt16)->Bool {
    command("/usr/sbin/lsof",["-nP","-iTCP:\(port)","-sTCP:LISTEN"])
}
func healthy(_ t:ToolAdapter, _ port:UInt16)->Bool {
    command("/usr/bin/curl",["-q","-fsS","--max-time","2","--noproxy","*","http://127.0.0.1:\(port)"+t.health])
}
struct Session {
    let lifetime = Pipe()
    let t:ToolAdapter, p:Process, home:URL, state:URL, port:UInt16, entry:String
    init(_ tool:ToolAdapter, stateDir: URL, port: UInt16) throws {
        t=tool
        state=stateDir
        self.port=port
        home=lab.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:home.appendingPathComponent("tmp"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        if !FileManager.default.fileExists(atPath: stateDir.path) {
            try FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        let root=tool.packageRoot(distribution)
        var plan=try tool.plan(root:root,node:node,home:home,stateDir:stateDir,port:port)
        entry=plan.args[0]
        plan.env["NODE_OPTIONS"]="--require=\""+URL(fileURLWithPath:args[0]).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/lifetime.cjs").path+"\""
        plan.env["LANACCESS_OWNER"]="1"
        p=Process()
        p.executableURL=node;p.arguments=plan.args;p.environment=plan.env;p.currentDirectoryURL=home
        let file=home.appendingPathComponent("events")
        FileManager.default.createFile(atPath:file.path,contents:nil)
        let out=try FileHandle(forWritingTo:file)
        p.standardOutput=out;p.standardError=out;p.standardInput=lifetime
        try p.run()
        note("start \(tool) pid \(p.processIdentifier) home \(home.lastPathComponent) state \(stateDir.path) port \(port)")
    }
    func stop() {
        if p.isRunning && t == .paseo {
            // Early stop can return success before the daemon registers its home.
            for _ in 0..<100 {
                if !p.isRunning || healthy(t, port) { break }
                usleep(100000)
            }
            let stop=Process()
            stop.executableURL=node
            stop.arguments=[entry,"daemon","stop","--home",state.path]
            stop.environment=["HOME":home.path,"PATH":p.environment!["PATH"]!,"TMPDIR":home.path+"/tmp/"]
            stop.currentDirectoryURL=home
            stop.standardInput=FileHandle.nullDevice;stop.standardOutput=FileHandle.nullDevice;stop.standardError=FileHandle.nullDevice
            do {try stop.run()}catch{note("stop command failed");return}
            for _ in 0..<150 where stop.isRunning {usleep(100000)}
            note("scoped stop \(stop.isRunning ? -1:stop.terminationStatus)")
        } else if p.isRunning {p.terminate()}
        for _ in 0..<200 where p.isRunning {usleep(100000)}
        note("stopped \(t) exit \(p.isRunning ? -1:p.terminationStatus) listener \(busy(port))")
    }
}
let guarded = true
if args[3] == "supervise" {
    let child = Process(), life = Pipe()
    child.executableURL = URL(fileURLWithPath:args[0])
    var childArgs = [args[1],args[2],"custodian",args[4]]
    if args.count == 7 { childArgs += [args[5], args[6]] }
    child.arguments = childArgs
    child.standardInput = life
    try child.run()
    while child.isRunning && !LifecycleGate.cancelled(STDIN_FILENO,timeout:200) {}
    try? life.fileHandleForWriting.close()
    child.waitUntilExit()
    exit(child.terminationStatus)
}
guard args[3] == "custodian" else {exit(64)}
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
    catch { exit(75) }
    var sessions=[Session]()
    defer {
        for s in sessions.reversed(){s.stop()}
        if record.matches(marker), sessions.allSatisfy({ !$0.p.isRunning && !busy($0.port) }) {
            try? FileManager.default.removeItem(at:marker)
        }
        note("finished")

    }
    note("host \(getpid())")
    for t in [tool] where busy(listenPort) {note("port conflict \(t)");return}
    do {
        for t in [tool] {guard !cancelled(), !busy(listenPort) else {return}
            guard record.matches(marker) else { return }
            let item = try Session(t, stateDir: stateDir, port: listenPort)
            sessions.append(item)
            guard let home = UUID(uuidString:item.home.lastPathComponent),
                  let evidence = InstanceEvidence(item.p,home:home,port:listenPort,statePath:stateDir.path),
                  record.matches(marker) else {return}
            record.services.append(evidence)
            try JSONEncoder().encode(record).write(to:marker,options:.atomic)
        }
    } catch {note("launch error");return}
    for s in sessions {
        for _ in 0..<80 where s.p.isRunning {
            if cancelled(){return}
            if healthy(s.t, s.port){break}
            if cancelled(500){return}
        }
    }
    if cancelled(6000){return}
    for s in sessions {
        guard !cancelled(), s.p.isRunning, healthy(s.t, s.port) else {note("startup failed");return}
        note("health \(s.t) \(s.p.isRunning && healthy(s.t, s.port))")
    }
    FileHandle.standardOutput.write(Data(("ready "+args[2]+"\n").utf8))
    while true {
        if guarded {
            if cancelled(1000) { note("owner pipe closed"); break }
        }
        if sessions.contains(where:{ !$0.p.isRunning }) {note("service exited");return}

        if !guarded { sleep(1) }
    }
}
supervise()

if FileManager.default.fileExists(atPath:lab.path+"/uncertain"){exit(75)}
