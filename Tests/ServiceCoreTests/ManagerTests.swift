import Testing
import Foundation
import ServiceCore

@MainActor private func waitFor(_ m:Manager, _ phase:Phase) async throws {
    for _ in 0..<150 {
        if m.phase == phase { return }
        try await Task.sleep(for:.milliseconds(20))
    }
    Issue.record("Expected \(phase), got \(m.phase): \(m.note)")
}
@Suite(.serialized) struct ManagerProcessTests {
    @Test @MainActor func lifecycle() async throws {
        let worker = URL(fileURLWithPath:try #require(ProcessInfo.processInfo.environment["TEST_WORKER"]))
        let a = Manager(executable:worker), b = Manager(executable:worker)
        defer { a.stop(); b.stop() }
        a.start()
        let id = a.instance
        a.start()
        #expect(id != nil && a.instance == id)
        try await waitFor(a,.running)
        b.start()
        try await waitFor(b,.conflict)
        #expect(a.active && !b.active)
        a.stop()
        try await waitFor(a,.stopped)
        #expect(a.pid == nil && a.instance == nil)
        b.start()
        try await waitFor(b,.running)
        b.stop()
        try await waitFor(b,.stopped)
    }
    @Test @MainActor func parallelDistinctSlots() async throws {
        let worker = URL(fileURLWithPath:try #require(ProcessInfo.processInfo.environment["TEST_WORKER"]))
        let a = Manager(executable: worker, slotName: "test-slot-a-" + UUID().uuidString)
        let b = Manager(executable: worker, slotName: "test-slot-b-" + UUID().uuidString)
        let fgAdapter = try OfflineAdapter(executable: worker, directory: FileManager.default.temporaryDirectory, name: "SlotB")
        defer { a.stop(); b.stop() }
        a.start()
        b.start(fgAdapter)
        try await waitFor(a, .running)
        try await waitFor(b, .running)
        #expect(a.active && b.active && a.pid != b.pid)
        a.stop()
        try await waitFor(a, .stopped)
        #expect(b.active && b.phase == .running)
        b.stop()
        try await waitFor(b, .stopped)
    }
}
@Test @MainActor func missingWorker() {
    let m = Manager(executable:URL(fileURLWithPath:"/nonexistent/lanaccess-worker"))
    m.start()
    #expect(m.phase == .failed && !m.active)
}
@Test func versionCompatibility() {
    #expect(ToolAdapter.paseo.isCompatibleVersion("0.22.2"))
    #expect(ToolAdapter.paseo.isCompatibleVersion("0.23.0"))
    #expect(ToolAdapter.paseo.isCompatibleVersion("1.0.0"))
    #expect(!ToolAdapter.paseo.isCompatibleVersion("0.22.1"))
    #expect(!ToolAdapter.paseo.isCompatibleVersion("0.22.2-beta.1"))

    #expect(ToolAdapter.openclaw.isCompatibleVersion("2026.12.17"))
    #expect(ToolAdapter.openclaw.isCompatibleVersion("2027.1.0"))
    #expect(!ToolAdapter.openclaw.isCompatibleVersion("2026.12.16"))
}
@Test func persistentStateAndCustomPortPlan() throws {
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("lanaccess-plan-" + UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: tmp) }

    // Fake Paseo package with newer version
    let paseoRoot = tmp.appendingPathComponent("paseo-pkg")
    try FileManager.default.createDirectory(at: paseoRoot.appendingPathComponent("bin"), withIntermediateDirectories: true)
    try Data(#"{"name":"@getpaseo/cli","version":"0.25.0"}"#.utf8).write(to: paseoRoot.appendingPathComponent("package.json"))
    try Data("#!/usr/bin/env node\n".utf8).write(to: paseoRoot.appendingPathComponent("bin/paseo"))

    let stateDir = tmp.appendingPathComponent("existing-paseo-state")
    let node = tmp.appendingPathComponent("bin/node")
    let plan = try ToolAdapter.paseo.plan(root: paseoRoot, node: node, home: tmp, stateDir: stateDir, port: 19999)
    #expect(plan.env["PASEO_HOME"] == stateDir.path)
    #expect(plan.env["PASEO_LISTEN"] == "127.0.0.1:19999")
    #expect(plan.args.contains("--home") && plan.args.contains(stateDir.path))

    // Fake OpenClaw package: managed state persists stable token; existing config with token is not overwritten
    let clawRoot = tmp.appendingPathComponent("claw-pkg")
    try FileManager.default.createDirectory(at: clawRoot, withIntermediateDirectories: true)
    try Data(#"{"name":"openclaw","version":"2027.1.5"}"#.utf8).write(to: clawRoot.appendingPathComponent("package.json"))
    try Data("export {}\n".utf8).write(to: clawRoot.appendingPathComponent("openclaw.mjs"))

    let managedState = tmp.appendingPathComponent("managed-claw")
    let claw1 = try ToolAdapter.openclaw.plan(root: clawRoot, node: node, home: tmp, stateDir: managedState, port: 29999)
    let claw2 = try ToolAdapter.openclaw.plan(root: clawRoot, node: node, home: tmp, stateDir: managedState, port: 29999)
    #expect(claw1.env["OPENCLAW_GATEWAY_TOKEN"] != nil)
    #expect(claw1.env["OPENCLAW_GATEWAY_TOKEN"] == claw2.env["OPENCLAW_GATEWAY_TOKEN"])
    #expect(claw1.args.contains("29999"))

    let existingState = tmp.appendingPathComponent("existing-claw")
    try FileManager.default.createDirectory(at: existingState, withIntermediateDirectories: true)
    try Data(#"{"gateway":{"token":"user-existing-secret"}}"#.utf8).write(to: existingState.appendingPathComponent("openclaw.json"))
    let clawReuse = try ToolAdapter.openclaw.plan(root: clawRoot, node: node, home: tmp, stateDir: existingState, port: 28789)
    #expect(clawReuse.env["OPENCLAW_GATEWAY_TOKEN"] == nil)
}
@Test func localizationSwitching() {
    let saved = UserDefaults.standard.string(forKey: L10n.storageKey)
    defer {
        if let saved { UserDefaults.standard.set(saved, forKey: L10n.storageKey) }
        else { UserDefaults.standard.removeObject(forKey: L10n.storageKey) }
    }
    L10n.preferred = .en
    #expect(L10n.isEnglish)
    #expect(L10n.t("设置", "Settings") == "Settings")
    #expect(Phase.running.localizedTitle == "Running")

    L10n.preferred = .zhHans
    #expect(!L10n.isEnglish)
    #expect(L10n.t("设置", "Settings") == "设置")
    #expect(Phase.running.localizedTitle == "运行中")
}
