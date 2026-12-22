import Foundation
@main enum Gate12 {
    static func main() throws {
        let task = Process(), id = UUID(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath:"/bin/cat")
        task.standardInput = pipe
        try task.run()
        precondition(LifecycleGate.current(id,id,task))
        precondition(!LifecycleGate.current(UUID(),id,task))
        try pipe.fileHandleForWriting.close()
        task.waitUntilExit()
        precondition(!LifecycleGate.current(id,id,task))
        print("same process stale UUID rejected; exited process rejected")
    }
}
