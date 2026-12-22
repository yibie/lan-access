import Foundation
@main struct Check {
    static func status(_ tool:ToolAdapter) -> Bool {
        let c = Process()
        c.executableURL=URL(fileURLWithPath:"/usr/bin/curl")
        c.arguments=["-q","-fsS","--max-time","2","--noproxy","*","http://127.0.0.1:\(tool.port)"+tool.health]
        c.standardOutput=FileHandle.nullDevice;c.standardError=FileHandle.nullDevice
        do { try c.run();c.waitUntilExit();return c.terminationStatus==0 } catch { return false }
    }
    static func main() throws {
        let lab=URL(fileURLWithPath:"/Users/admin/lab")
        guard CommandLine.arguments.contains("--guest"),FileManager.default.fileExists(atPath:"/Volumes/My Shared Files/QA/patch.tgz") else { exit(2) }
        let node=lab.appendingPathComponent("patch/bin/node")
        var failed=false
        for tool in ToolAdapter.allCases {
            let source=lab.appendingPathComponent(tool == .paseo ? "paseo":"claw").appendingPathComponent("node_modules/"+tool.package)
            let home=lab.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:home.appendingPathComponent("tmp"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let plan=try tool.plan(root:source,node:node,home:home)
            print(tool.rawValue,tool.version,home.lastPathComponent)
            let p=Process()
            p.executableURL=node;p.currentDirectoryURL=home;p.arguments=plan.args;p.environment=plan.env
            let file=home.appendingPathComponent("events")
            FileManager.default.createFile(atPath:file.path,contents:nil)
            let log=try FileHandle(forWritingTo:file)
            p.standardOutput=log;p.standardError=log;p.standardInput=FileHandle.nullDevice
            guard !status(tool) else {exit(3)}
            try p.run()
            var ready=false
            for _ in 0..<60 where p.isRunning {
                if status(tool) {ready=true;break}
                usleep(500000)
            }
            if ready {sleep(6);ready = p.isRunning && status(tool)}
            print("pid",p.processIdentifier,"health",ready)
            if tool == .paseo && ready && p.isRunning {
                let stop=Process()
                stop.executableURL=node
                stop.currentDirectoryURL=home
                stop.environment=["HOME":home.path,"PATH":plan.env["PATH"]!,"TMPDIR":home.path+"/tmp/"]
                stop.arguments=[plan.args[0],"daemon","stop","--home",home.path+"/state"]
                stop.standardOutput=log;stop.standardError=log;stop.standardInput=FileHandle.nullDevice
                try stop.run()
                for _ in 0..<150 where stop.isRunning {usleep(100000)}
                print("scoped stop",stop.isRunning ? -1:stop.terminationStatus)
                if stop.isRunning {stop.terminate()}
                sleep(1)
            } else if p.isRunning { p.terminate() }
            for _ in 0..<200 where p.isRunning {usleep(100000)}
            sleep(2)
            let closed = !status(tool)
            print("exit",p.isRunning ? -1:p.terminationStatus,"endpoint down",closed)
            failed = failed || !ready || p.isRunning || p.terminationStatus != 0 || !closed
        }
        if failed {exit(1)}
    }
}
