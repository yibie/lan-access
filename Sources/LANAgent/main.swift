import Foundation
import Network
import ServiceCore

// Standalone v1 protocol fixture. Never discover devices or send payload.
let args = CommandLine.arguments
guard [4,6].contains(args.count), args[1] == "--foreground",
      UUID(uuidString:args[2]) != nil, ["idle","verify"].contains(args[3]),
      (args[3] == "verify") == (args.count == 6) else { exit(64) }
let lock = FileManager.default.temporaryDirectory.appendingPathComponent("org.lanaccess.agent.v1.lock")
let fd = open(lock.path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
guard fd >= 0 else { exit(70) }
guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { exit(75) }
@Sendable func emit(_ value:String) {
    FileHandle.standardOutput.write(Data((value+"\n").utf8))
}
emit("ready "+args[2])
if args.count == 6 {
    guard let target = Endpoint(args[4],args[5]), let ip = IPv4Address(target.ip),
          let port = NWEndpoint.Port(rawValue:target.port) else { exit(64) }
    DispatchQueue.global().async {
        let c = NWConnection(host:.ipv4(ip),port:port,using:.tcp)
        let done = DispatchSemaphore(value:0)
        c.stateUpdateHandler = { state in
            switch state {
            case .ready,.failed,.waiting: done.signal()
            default:break
            }
        }
        c.start(queue:.global())
        defer { c.cancel() }
        if done.wait(timeout:.now()+8) == .timedOut { emit("T");return }
        if case .ready = c.state { emit("Y") }
        else if c.currentPath?.unsatisfiedReason == .localNetworkDenied { emit("D") }
        else { emit("U") }
    }
}
while readLine() != nil {}
