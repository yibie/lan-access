import Foundation
@main struct ProfileCheck {
    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath:"/Applications/LANAccess.app/Contents/Helpers")
        let ref = root.appendingPathComponent("LANAgent")
        let store = ProfileStore()
        var p = Profile()
        p.path = "/Users/admin/Desktop/LANAgent"
        p.name = "模拟 Agent"
        var other = Profile()
        other.path = "/bin/ls"
        try store.save([p,other])
        let loaded = try ProfileStore().load()
        precondition(loaded == [p,other])
        p.name = "Agent QA"
        try store.save([p])
        let again = try store.load()
        precondition(again == [p])
        print("PASS save edit remove reload")
        let bad = try AgentAdapter(other,reference:ref,target:nil)
        let blocked = try bad.issue()
        precondition(blocked != nil)
        print("PASS unsupported executable blocked")
        let agent = try AgentAdapter(p,reference:ref,target:nil)
        let issue = try agent.issue()
        precondition(issue == nil)
        let m = Manager(executable:root.appendingPathComponent("LANForeground"))
        m.startAgent(agent)
        try await Task.sleep(for:.seconds(1))
        precondition(m.phase == .running && m.serviceResult.isEmpty)
        let conflict = try agent.issue()
        precondition(conflict != nil)
        m.stop()
        try await Task.sleep(for:.seconds(1))
        precondition(m.phase == .stopped)
        print("PASS external idle readiness conflict stop")
    }
}
