import Foundation

// Disposable guest only. Network checks require a separate explicit argument.
@main struct RuntimeCheck {
    @MainActor static func main() async throws {
        let root=URL(fileURLWithPath:"/Applications/LANAccess.app/Contents/Helpers")
        let ref=root.appendingPathComponent("LANAgent")
        let network=CommandLine.arguments.contains("--isolated-peer")
        let target=network ? Endpoint("10.77.0.2","41882") : nil
        let m=Manager(executable:root.appendingPathComponent("LANForeground"))
        var profiles=[Profile]()
        for kind in [AdapterKind.node,.python] {
            var p=Profile()
            p.kind=kind
            p.name=kind.rawValue
            p.path="/bin/ls"
            let bad=try AgentAdapter(p,reference:ref,target:nil)
            precondition(!bad.matches(ref))
            p.path=kind == .node ? "/Users/admin/Desktop/node" : AdapterRegistry.pythonPath
            profiles.append(p)
            let inspected = try Inspection.inspect(URL(fileURLWithPath:p.path))
            let suggested = AdapterRegistry.draft(for:inspected)
            precondition(suggested?.kind == kind)
            let a=try AgentAdapter(p,reference:ref,target:target)
            if let reason=try a.issue() { print("FAIL",kind,reason);exit(1) }
            m.startAgent(a)
            for _ in 0..<110 {
                try await Task.sleep(for:.milliseconds(100))
                if m.phase == .running && (!network || m.serviceResult.contains("成功")) {break}
            }
            print(kind,m.phase,m.note,m.serviceResult)
            guard m.phase == .running && (!network || m.serviceResult.contains("成功")) else { m.stop();exit(1) }
            let second=Manager(executable:root.appendingPathComponent("LANForeground"))
            second.startAgent(a)
            precondition(second.phase == .conflict && !second.active)
            m.stop()
            for _ in 0..<30 where m.active { try await Task.sleep(for:.milliseconds(100)) }
            precondition(m.phase == .stopped)
            print("PASS",kind,"identity, ready, lock, EOF")
        }
        let store=ProfileStore()
        try store.save(profiles)
        let loaded=try store.load()
        precondition(loaded==profiles)
        print("PASS typed profile roundtrip")
    }
}
