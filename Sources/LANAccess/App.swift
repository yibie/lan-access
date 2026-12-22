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
        a.messageText = L10n.t("停止受管理服务并退出？", "Stop managed services and quit?")
        a.informativeText = L10n.t(
            "仅停止当前管理的 \(activeManagers.count) 个服务槽位。其他应用的进程不会受到影响。",
            "Stops only the \(activeManagers.count) active managed slot(s). Other apps are not affected."
        )
        a.addButton(withTitle: L10n.t("停止并退出", "Stop & Quit"))
        a.addButton(withTitle: L10n.t("取消", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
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
    @AppStorage(L10n.storageKey) private var appLanguage = AppLanguage.system.rawValue
    @AppStorage("showAdvancedPages") private var showAdvanced = false

    var body: some Scene {
        MenuBarExtra {
            MenuView(m: delegate.manager, fg: delegate.fg,
                     paseo: delegate.toolManagers[.paseo]!,
                     openclaw: delegate.toolManagers[.openclaw]!,
                     showAdvanced: showAdvanced)
                .id(appLanguage)
        } label: {
            Indicator(m: delegate.manager, fg: delegate.fg,
                      paseo: delegate.toolManagers[.paseo]!,
                      openclaw: delegate.toolManagers[.openclaw]!)
        }
        Window("LAN Access", id: "main") {
            Dashboard(m: delegate.manager, fg: delegate.fg, toolManagers: delegate.toolManagers,
                      appLanguage: $appLanguage, showAdvanced: $showAdvanced)
                .id(appLanguage)
        }.defaultSize(width: 780, height: 700).defaultLaunchBehavior(.presented)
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
            .accessibilityLabel("Paseo " + paseo.phase.localizedTitle + ", OpenClaw " + openclaw.phase.localizedTitle)
    }
}
struct Controls: View {
    @ObservedObject var m: Manager
    var body: some View {
        Button(m.active ? L10n.t("停止自检服务", "Stop Self-Test") : L10n.t("启动离线自检服务", "Start Offline Self-Test")) {
            if m.active { m.stop(); return }
            let alert = NSAlert()
            alert.messageText = L10n.t("启动内置助手？", "Start built-in helper?")
            alert.informativeText = L10n.t("仅验证进程管理，不访问网络，不修改现有服务。", "Verifies process lifecycle only. No network activity; existing services untouched.")
            alert.addButton(withTitle: L10n.t("启动", "Start"))
            alert.addButton(withTitle: L10n.t("取消", "Cancel"))
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn { m.start() }
        }.disabled(m.phase == .stopping)
    }
}
struct MenuView: View {
    @ViewBuilder private func slotView(_ manager: Manager, _ title: String) -> some View {
        Text(title + " · " + manager.phase.localizedTitle)
        Text(manager.note)
        if let pid = manager.pid, let id = manager.instance {
            Text("PID \(pid) · \(id.uuidString.prefix(8))")
            Button(L10n.t("停止 ", "Stop ") + title) { manager.stop() }.disabled(manager.phase == .stopping)
        } else {
            Button(L10n.t("复查 ", "Recheck ") + title) { manager.recheck() }
        }
    }
    @ObservedObject var m: Manager
    @ObservedObject var fg: Manager
    @ObservedObject var paseo: Manager
    @ObservedObject var openclaw: Manager
    let showAdvanced: Bool
    @Environment(\.openWindow) var open
    var body: some View {
        Text("Paseo · " + paseo.phase.localizedTitle + (paseo.activePort.map { " (:\($0))" } ?? ""))
        if paseo.active { Button(L10n.t("停止 Paseo", "Stop Paseo")) { paseo.stop() }.disabled(paseo.phase == .stopping) }
        Text("OpenClaw · " + openclaw.phase.localizedTitle + (openclaw.activePort.map { " (:\($0))" } ?? ""))
        if openclaw.active { Button(L10n.t("停止 OpenClaw", "Stop OpenClaw")) { openclaw.stop() }.disabled(openclaw.phase == .stopping) }
        Divider()
        Menu(L10n.t("实例管理与恢复", "Slots & Recovery")) {
            slotView(paseo, "Paseo")
            Divider()
            slotView(openclaw, "OpenClaw")
            if showAdvanced {
                Divider()
                slotView(m, L10n.t("自检", "Self-Test"))
                Divider()
                slotView(fg, L10n.t("前台", "Foreground"))
            }
        }
        if showAdvanced {
            Controls(m: m)
            if fg.active { Button(L10n.t("停止前台服务", "Stop Foreground")) { fg.stop() } }
        }
        Divider()
        Button(L10n.t("打开管理窗口", "Open LAN Access")) { open(id: "main"); NSApp.activate(ignoringOtherApps: true) }
            .keyboardShortcut("1")
        Button(L10n.t("安全退出", "Safe Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
enum Page: String, CaseIterable {
    case tools, instance, diagnosis, settings
    case profiles, inspect, service

    var isAdvanced: Bool {
        switch self {
        case .profiles, .inspect, .service: true
        case .tools, .instance, .diagnosis, .settings: false
        }
    }

    var title: String {
        switch self {
        case .tools: L10n.t("AI 工具", "AI Tools")
        case .instance: L10n.t("实例管理", "Instances")
        case .diagnosis: L10n.t("网络诊断", "Network Check")
        case .settings: L10n.t("设置", "Settings")
        case .profiles: L10n.t("服务配置", "Service Profiles")
        case .inspect: L10n.t("外部诊断", "App Inspector")
        case .service: L10n.t("离线自检", "Self-Test")
        }
    }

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
            LabeledContent(L10n.t("状态", "Status"), value: manager.phase.localizedTitle)
            LabeledContent(L10n.t("进程编号", "PID"), value: manager.pid.map { String($0) } ?? "—")
            if let port = manager.activePort {
                LabeledContent(L10n.t("监听端口", "Listen"), value: "127.0.0.1:\(port)")
            }
            if let statePath = manager.activeStatePath {
                LabeledContent(L10n.t("配置目录", "State Dir"), value: statePath)
            }
            Text(manager.instance?.uuidString ?? L10n.t("无受管理实例", "No active instance")).textSelection(.enabled)
            Text(manager.note).foregroundStyle(.secondary)
            if manager.active && !manager.serviceResult.isEmpty { Text(manager.serviceResult) }
        }
    }
}
struct Dashboard: View {
    @ObservedObject var m: Manager
    @ObservedObject var fg: Manager
    let toolManagers: [ToolAdapter: Manager]
    @Binding var appLanguage: String
    @Binding var showAdvanced: Bool
    @State private var suggested: Profile?
    @State private var page: Page? = .tools

    private var visiblePages: [Page] {
        showAdvanced ? Page.allCases : Page.allCases.filter { !$0.isAdvanced }
    }

    var body: some View {
        NavigationSplitView {
            List(visiblePages, id: \.self, selection: $page) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }.navigationSplitViewColumnWidth(180)
        } detail: {
            Form {
                switch page ?? .tools {
                case .tools: ToolView(managers: toolManagers) { page = .diagnosis }
                case .profiles: ProfileView(service: fg, suggested: $suggested)
                case .inspect: InspectionView { suggested = $0; page = .profiles }
                case .service:
                    Section(L10n.t("内置服务", "Built-in Helper")) {
                        HStack {
                            Image(systemName: "server.rack").font(.title).foregroundStyle(.tint)
                            VStack(alignment: .leading) {
                                Text(L10n.t("离线自检助手", "Offline Self-Test Helper")).font(.headline)
                                Text(L10n.t("内置 · 无网络访问", "Bundled · Offline")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Label(m.phase.localizedTitle, systemImage: "circle.fill")
                                .foregroundStyle(m.phase == .running ? Color.green : Color.secondary)
                        }
                        Text(m.note).foregroundStyle(.secondary)
                        Controls(m: m).buttonStyle(.borderedProminent)
                    }
                    ForegroundView(service: fg)
                    Section(L10n.t("管理范围", "Scope")) {
                        Text(L10n.t("不接管外部实例。关闭窗口不会停止服务。", "Never takes over external instances. Closing the window keeps services running."))
                    }
                case .instance:
                    ForEach(ToolAdapter.allCases, id: \.self) { tool in
                        if let tm = toolManagers[tool] {
                            InstanceSlotSection(title: tool == .paseo ? L10n.t("Paseo 槽位", "Paseo Slot") : L10n.t("OpenClaw 槽位", "OpenClaw Slot"), manager: tm)
                        }
                    }
                    if showAdvanced {
                        InstanceSlotSection(title: L10n.t("前台服务 · ", "Foreground · ") + fg.serviceName, manager: fg)
                        InstanceSlotSection(title: L10n.t("内置自检", "Built-in Self-Test"), manager: m)
                    }
                case .diagnosis:
                    Diagnosis()
                case .settings:
                    Section(L10n.t("界面与语言", "Appearance & Language")) {
                        Picker(L10n.t("界面语言", "Language"), selection: $appLanguage) {
                            ForEach(AppLanguage.allCases, id: \.rawValue) { lang in
                                Text(lang.displayName).tag(lang.rawValue)
                            }
                        }
                        Toggle(L10n.t("显示高级与研发诊断页面", "Show Advanced & Lab Pages"), isOn: $showAdvanced)
                        Text(L10n.t("开启后将显示“服务配置”、“外部诊断”和“离线自检”页面。", "Reveals Service Profiles, App Inspector, and Offline Self-Test pages."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("LAN Access 0.1.0") {
                        Text(L10n.t(
                            "支持多 AI 工具独立并行运行与持久配置目录。安全退出时并行停止本次启动的全部服务；不自动重启，不上传数据。",
                            "Supports parallel multi-tool slots and persistent state directories. Safe Quit cleanly stops all managed slots without telemetry."
                        ))
                        Button(L10n.t("安全退出 LAN Access", "Safe Quit LAN Access")) { NSApp.terminate(nil) }
                    }
                }
            }.formStyle(.grouped).navigationTitle((page ?? .tools).title)
        }
        .frame(minWidth: 580, minHeight: 440)
        .onChange(of: showAdvanced) { _, shown in
            if !shown, let current = page, current.isAdvanced {
                page = .tools
            }
        }
    }
}
