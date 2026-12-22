import SwiftUI
import ServiceCore

@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    let manager = Manager(executable: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANWorker"))
    let fg = Manager(executable: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANForeground"))
    let toolManagers: [ToolAdapter: Manager] = {
        let exe = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANForeground")
        return Dictionary(uniqueKeysWithValues: ToolAdapter.allCases.map { ($0, Manager(executable: exe, slotName: $0.slotName)) })
    }()
    var allManagers: [Manager] {
        [manager, fg] + ToolAdapter.allCases.compactMap { toolManagers[$0] }
    }
    var quitting = false
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let activeManagers = allManagers.filter(\.active)
        guard !activeManagers.isEmpty else { return .terminateNow }
        guard !quitting else { return .terminateLater }
        let a = NSAlert()
        a.messageText = "停止受管理服务并退出？"
        a.informativeText = "仅停止当前管理的 \(activeManagers.count) 个服务槽位。其他应用的进程不会受到影响。"
        a.addButton(withTitle:"停止并退出")
        a.addButton(withTitle:"取消")
        NSApp.activate(ignoringOtherApps:true)
        guard a.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        quitting = true
        for m in activeManagers { m.stop() }
        Task {
            for _ in 0..<600 {
                if allManagers.allSatisfy({ !$0.active }) { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            quitting = false
            sender.reply(toApplicationShouldTerminate: allManagers.allSatisfy { !$0.active })
        }
        return .terminateLater
    }
}

@main struct LANAccessApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body: some Scene {
        MenuBarExtra {
            MenuView(m: delegate.manager, fg: delegate.fg,
                     paseo: delegate.toolManagers[.paseo]!,
                     openclaw: delegate.toolManagers[.openclaw]!)
        } label: {
            Indicator(m: delegate.manager, fg: delegate.fg,
                      paseo: delegate.toolManagers[.paseo]!,
                      openclaw: delegate.toolManagers[.openclaw]!)
        }
        Window("LAN Access", id:"main") {
            Dashboard(m: delegate.manager, fg: delegate.fg, toolManagers: delegate.toolManagers)
        }.defaultSize(width:780,height:700).defaultLaunchBehavior(.presented)
    }
}
struct Indicator: View {
    @ObservedObject var m: Manager
    @ObservedObject var fg: Manager
    @ObservedObject var paseo: Manager
    @ObservedObject var openclaw: Manager
    private var anyRunning: Bool {
        m.phase == .running || fg.phase == .running || paseo.phase == .running || openclaw.phase == .running
    }
    var body: some View {
        Image(systemName: anyRunning ? "checkmark.circle.fill" : "network")
            .accessibilityLabel("自检 " + m.phase.rawValue + "，Paseo " + paseo.phase.rawValue + "，OpenClaw " + openclaw.phase.rawValue)
    }
}
struct Controls: View {
    @ObservedObject var m: Manager
    var body: some View {
        Button(m.active ? "停止自检服务" : "启动离线自检服务") {
            if m.active { m.stop(); return }
            let alert = NSAlert()
            alert.messageText = "启动内置助手？"
            alert.informativeText = "仅验证进程管理，不访问网络，不修改现有服务。"
            alert.addButton(withTitle:"启动")
            alert.addButton(withTitle:"取消")
            NSApp.activate(ignoringOtherApps:true)
            if alert.runModal() == .alertFirstButtonReturn { m.start() }
        }.disabled(m.phase == .stopping)
    }
}
struct MenuView: View {
    @ViewBuilder private func slotView(_ manager: Manager,_ title: String) -> some View {
        Text(title + " · " + manager.phase.rawValue)
        Text(manager.note)
        if let pid = manager.pid, let id = manager.instance {
            Text("PID \(pid) · \(id.uuidString.prefix(8))")
            Button("停止" + title) { manager.stop() }.disabled(manager.phase == .stopping)
        } else {
            Button("复查" + title + "并归档失效记录") { manager.recheck() }
        }
    }
    @ObservedObject var m: Manager
    @ObservedObject var fg: Manager
    @ObservedObject var paseo: Manager
    @ObservedObject var openclaw: Manager
    @Environment(\.openWindow) var open
    var body: some View {
        Text("Paseo · " + paseo.phase.rawValue + (paseo.activePort.map { " (:\($0))" } ?? ""))
        if paseo.active { Button("停止 Paseo") { paseo.stop() }.disabled(paseo.phase == .stopping) }
        Text("OpenClaw · " + openclaw.phase.rawValue + (openclaw.activePort.map { " (:\($0))" } ?? ""))
        if openclaw.active { Button("停止 OpenClaw") { openclaw.stop() }.disabled(openclaw.phase == .stopping) }
        Divider()
        Menu("实例管理与恢复") {
            slotView(paseo, "Paseo")
            Divider()
            slotView(openclaw, "OpenClaw")
            Divider()
            slotView(m, "自检")
            Divider()
            slotView(fg, "前台")
        }
        Controls(m:m)
        if fg.active { Button("停止前台服务") { fg.stop() } }
        Divider()
        Button("打开管理窗口") { open(id:"main"); NSApp.activate(ignoringOtherApps:true) }
            .keyboardShortcut("1")
        Button("安全退出") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
enum Page: String, CaseIterable {
    case tools = "AI 工具"
    case profiles = "服务配置"
    case inspect = "外部诊断"
    case service = "服务", instance = "实例管理", diagnosis = "网络诊断", settings = "设置"
    var icon: String {
        switch self {
        case .tools: "wrench.and.screwdriver"
        case .profiles: "slider.horizontal.3"
        case .inspect: "app.badge.checkmark"
        case .service: "server.rack"
        case .instance: "square.stack.3d.up"
        case .diagnosis: "network"
        case .settings: "gearshape"
        }
    }
}
struct InstanceSlotSection: View {
    let title: String
    @ObservedObject var manager: Manager
    var body: some View {
        Section(title) {
            LabeledContent("状态", value: manager.phase.rawValue)
            LabeledContent("进程编号", value: manager.pid.map { String($0) } ?? "—")
            if let port = manager.activePort {
                LabeledContent("监听端口", value: "127.0.0.1:\(port)")
            }
            if let statePath = manager.activeStatePath {
                LabeledContent("配置目录", value: statePath)
            }
            Text(manager.instance?.uuidString ?? "无受管理实例").textSelection(.enabled)
            Text(manager.note).foregroundStyle(.secondary)
            if manager.active && !manager.serviceResult.isEmpty { Text(manager.serviceResult) }
        }
    }
}
struct Dashboard: View {
    @ObservedObject var m: Manager
    @ObservedObject var fg: Manager
    let toolManagers: [ToolAdapter: Manager]
    @State private var suggested: Profile?
    @State private var page: Page? = .tools
    var body: some View {
        NavigationSplitView {
            List(Page.allCases, id: \.self, selection:$page) { p in
                Label(p.rawValue,systemImage:p.icon).tag(p)
            }.navigationSplitViewColumnWidth(170)
        } detail: {
            Form {
                switch page ?? .service {
                case .tools: ToolView(managers: toolManagers) { page = .diagnosis }
                case .profiles: ProfileView(service:fg,suggested:$suggested)
                case .inspect: InspectionView { suggested = $0; page = .profiles }
                case .service:
                    Section("内置服务") {
                        HStack {
                            Image(systemName:"server.rack").font(.title).foregroundStyle(.tint)
                            VStack(alignment:.leading) {
                                Text("离线自检助手").font(.headline)
                                Text("内置 · 无网络访问").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Label(m.phase.rawValue,systemImage:"circle.fill").foregroundStyle(m.phase == .running ? Color.green : Color.secondary)
                        }
                        Text(m.note).foregroundStyle(.secondary)
                        Controls(m:m).buttonStyle(.borderedProminent)
                    }
                    ForegroundView(service:fg)
                    Section("管理范围") { Text("不接管外部实例。关闭窗口不会停止服务。") }
                case .instance:
                    ForEach(ToolAdapter.allCases, id: \.self) { tool in
                        if let tm = toolManagers[tool] {
                            InstanceSlotSection(title: tool == .paseo ? "Paseo 槽位" : "OpenClaw 槽位", manager: tm)
                        }
                    }
                    InstanceSlotSection(title: "前台服务 · " + fg.serviceName, manager: fg)
                    InstanceSlotSection(title: "内置自检", manager: m)
                case .diagnosis:
                    Diagnosis()
                case .settings:
                    Section("LAN Access 0.1.0") {
                        Text("支持多 AI 工具独立并行运行与持久配置目录。安全退出时并行停止本次启动的全部服务；不自动重启，不上传数据。")
                        Button("安全退出 LAN Access") { NSApp.terminate(nil) }
                    }
                }
            }.formStyle(.grouped).navigationTitle(page?.rawValue ?? "服务")
        }.frame(minWidth:580,minHeight:410)
    }
}
