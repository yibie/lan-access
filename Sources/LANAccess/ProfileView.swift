import SwiftUI
import ServiceCore

struct ProfileView: View {
    @ObservedObject var service: Manager
    @Binding var suggested: Profile?
    @State private var items:[Profile] = []
    @State private var draft = Profile()
    @State private var ip = ""
    @State private var port = ""
    @State private var verify = false
    @State private var visible = false
    @State private var busy = false
    @State private var damaged = false
    @State private var message = ""
    @State private var deleting = false
    private let store = ProfileStore()
    private var target: Endpoint? { verify ? Endpoint(ip, port) : nil }

    var body: some View {
        Section(L10n.t("本机配置 · 不自动启动", "Local Profiles · No Auto-Start")) {
            ForEach(items) { item in
                Button { select(item) } label: {
                    HStack {
                        Image(systemName: item.id == draft.id ? "checkmark.circle" : "terminal")
                        Text(item.name).lineLimit(2).layoutPriority(1)
                        Spacer()
                        Text((item.kind ?? .agent).title).font(.caption).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Button(L10n.t("新建配置", "New Profile")) { select(Profile()) }
        }.disabled(busy)
        Section(L10n.t("前台协作服务", "Cooperative Foreground Service")) {
            Picker(L10n.t("服务适配器", "Adapter"), selection: Binding(get: { draft.kind ?? .agent }, set: { kind in
                draft.kind = kind
                draft.path = kind == .python ? AdapterRegistry.pythonPath : ""
                message = ""
            })) {
                ForEach(AdapterRegistry.entries, id: \.self) { Text($0.title).tag($0) }
            }
            Text((draft.kind ?? .agent).hint).font(.caption)
            if draft.kind != nil && draft.kind != .agent {
                Text(L10n.t("仅运行内置协作探针，不执行项目代码，也不启动 AI 工具。", "Runs built-in cooperative probe only; does not execute user scripts or AI tools.")).foregroundStyle(.secondary)
            }
            TextField(L10n.t("名称", "Name"), text: $draft.name)
            Button(L10n.t("选择本地可执行文件…", "Choose Local Executable…")) { choose(false) }
            Text(draft.path.isEmpty ? L10n.t("尚未选择程序", "No executable selected") : draft.path).textSelection(.enabled)
            Button(L10n.t("选择工作目录…", "Choose Working Directory…")) { choose(true) }
            Text(draft.folder).textSelection(.enabled)
            HStack {
                Button(L10n.t("保存配置", "Save Profile")) { save(false) }.disabled(!draft.valid || damaged)
                if items.contains(where: { $0.id == draft.id }) {
                    Button(L10n.t("删除", "Delete"), role: .destructive) { deleting = true }.disabled(damaged)
                }
            }
            Text(L10n.t("本地保存名称和路径。切换配置会丢弃未保存的修改。", "Stored locally. Switching profiles discards unsaved edits.")).font(.caption)
        }.disabled(busy)
        .confirmationDialog(L10n.t("仅删除配置，不停止服务", "Delete profile only; running services are unaffected"), isPresented: $deleting) {
            Button(L10n.t("删除配置", "Delete Profile"), role: .destructive) { save(true) }
        }
        Section(L10n.t("本次启动 · 参数不保存", "One-Time Launch · Arguments Not Saved")) {
            Toggle(L10n.t("由服务发起一次 TCP 检测", "Run one-shot TCP probe from service"), isOn: $verify)
            if verify {
                TextField(L10n.t("私有 IPv4", "Private IPv4"), text: $ip)
                TextField(L10n.t("端口", "Port"), text: $port)
            }
            Text(L10n.t("参数：--foreground <会话编号> ", "Args: --foreground <session-id> ") + (verify ? "verify <ip> <port>" : "idle"))
            Button(busy ? L10n.t("检查中…", "Checking…") : L10n.t("检查并预览启动…", "Check & Preview Launch…")) { prepare() }
                .buttonStyle(.borderedProminent)
                .disabled(!draft.valid || (verify && target == nil))
        }.disabled(busy || service.active)
        if !message.isEmpty { Text(message).foregroundStyle(.orange) }
        Section(L10n.t("当前前台实例", "Current Foreground Slot")) {
            LabeledContent(service.active ? service.serviceName : L10n.t("前台服务", "Foreground Service"), value: service.phase.localizedTitle)
            if service.active || service.phase != .stopped { Text(service.note) }
            if !service.serviceResult.isEmpty { Text(service.serviceResult).textSelection(.enabled) }
            if service.active { Button(L10n.t("停止当前服务", "Stop Service")) { service.stop() }.disabled(service.phase == .stopping) }
        }
        .onDisappear { visible = false }
        .onAppear {
            visible = true
            if let next = suggested { select(next); suggested = nil }
            do { items = try store.load() }
            catch { damaged = true; message = L10n.t("无法读取配置，已禁止覆盖。请检查配置文件。", "Could not load profiles; overwrite disabled.") }
        }
    }
    private func select(_ item: Profile) {
        draft = item; ip = ""; port = ""; verify = false
        if !damaged { message = "" }
    }
    private func save(_ remove: Bool) {
        var next = items.filter { $0.id != draft.id }
        if !remove { next.append(draft) }
        do {
            try store.save(next)
            items = next
            if remove { select(Profile()) }
            message = remove ? L10n.t("已删除配置。", "Profile deleted.") : L10n.t("配置已保存。", "Profile saved.")
        } catch { message = L10n.t("保存失败，未更新列表。", "Save failed.") }
    }
    private func choose(_ folder: Bool) {
        let p = NSOpenPanel()
        p.canChooseDirectories = folder
        p.canChooseFiles = !folder
        if p.runModal() == .OK, let url = p.url {
            if folder { draft.folder = url.path } else { draft.path = url.path }
        }
    }
    private func prepare() {
        busy = true
        message = ""
        let profile = draft, endpoint = target
        Task { @MainActor in
            defer { busy = false }
            do {
                let ref = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANAgent")
                let adapter = try AgentAdapter(profile, reference: ref, target: endpoint)
                let issue = try await Task.detached(priority: .utility, operation: { try adapter.issue() }).value
                guard visible else { return }
                if let issue {
                    message = issue; return
                }
                guard !service.active else { return }
                let a = NSAlert()
                a.messageText = L10n.t("启动「\(adapter.name)」？", "Start \"\(adapter.name)\"?")
                let action = endpoint.map {
                    L10n.t("服务将连接一次 \($0.ip):\($0.port)，不发送应用数据。", "Service will probe \($0.ip):\($0.port) once with no payload.")
                } ?? L10n.t("仅待机，不联网。", "Idle mode only; no network activity.")
                a.informativeText = L10n.t(
                    "\(adapter.kind.title) · 固定协作协议\n\(adapter.executable.path)\n工作目录：\(adapter.directory.path)\n\(action)\n关闭窗口后继续运行。",
                    "\(adapter.kind.title) · Cooperative Protocol\n\(adapter.executable.path)\nDirectory: \(adapter.directory.path)\n\(action)\nContinues running after window closes."
                )
                a.addButton(withTitle: L10n.t("启动", "Start"))
                a.addButton(withTitle: L10n.t("取消", "Cancel"))
                if a.runModal() == .alertFirstButtonReturn { service.startAgent(adapter) }
            } catch { message = L10n.t("无法检查。请选择本地可执行文件和有效工作目录。", "Validation failed. Choose a local executable and valid directory.") }
        }
    }
}
