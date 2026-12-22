import Foundation
@main enum Slot14 {
    static func main() throws {
        let directory = URL(fileURLWithPath:"/Users/admin/lab/slots14")
        let a = HelperSlot(directory,name:"helper"), b = HelperSlot(directory,name:"helper")
        let child = Process(), pipe = Pipe()
        child.executableURL = URL(fileURLWithPath:"/bin/cat")
        child.standardInput = pipe
        try child.run()
        let evidence = InstanceEvidence(child)!
        try a.acquire()
        try a.save(UUID(),evidence)
        precondition((try? b.acquire()) == nil)
        a.release()
        precondition(!FileManager.default.fileExists(atPath:a.file.path))
        let stale = RecoveryRecord(session:UUID(),services:[evidence])
        try JSONEncoder().encode(stale).write(to:a.file)
        precondition((try? b.acquire()) == nil && child.isRunning)
        try pipe.fileHandleForWriting.close()
        child.waitUntilExit()
        try b.acquire()
        b.release()
        let files = try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
        precondition(files.contains { $0.pathExtension == "stale" && stale.matches($0) })
        try Data("bad".utf8).write(to:a.file)
        precondition((try? a.acquire()) == nil)
        print("exclusive slot, owned cleanup, live refusal, EOF, stale archive, corrupt refusal passed")
    }
}
