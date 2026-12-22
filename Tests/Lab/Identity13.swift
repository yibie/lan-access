import Foundation
@main enum Identity13 {
    static func main() throws {
        let child = Process(), pipe = Pipe()
        child.executableURL = URL(fileURLWithPath:"/bin/cat")
        child.standardInput = pipe
        try child.run()
        let snapshot = InstanceEvidence(child)!
        precondition(snapshot == InstanceEvidence(child))
        let record = RecoveryRecord(session:UUID(),services:[snapshot])
        let url = URL(fileURLWithPath:"/Users/admin/lab/identity13.json")
        try JSONEncoder().encode(record).write(to:url,options:.withoutOverwriting)
        precondition(record.matches(url))
        precondition(!RecoveryRecord(session:UUID(),services:[snapshot]).matches(url))
        try pipe.fileHandleForWriting.close()
        child.waitUntilExit()
        precondition(InstanceEvidence(child) == nil)
        print("identity roundtrip, session mismatch and exited child passed")
    }
}
