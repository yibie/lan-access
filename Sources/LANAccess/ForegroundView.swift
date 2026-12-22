import SwiftUI
import ServiceCore

struct ForegroundView: View {
    @ObservedObject var service: Manager
    @State private var name = L10n.t("前台服务", "Foreground Service")
    @State private var directory = FileManager.default.temporaryDirectory
    @State private var checking = false
    @State private var error = ""
    var body: some View {
        Section(L10n.t("前台服务 · 协作模式", "Foreground Service · Cooperative Mode")) {
            LabeledContent(service.active ? service.serviceName : L10n.t("离线示例", "Offline Sample"), value: service.phase.localizedTitle)
            if service.active {
                Text(service.note)
                Button(L10n.t("请求停止", "Request Stop")) { service.stop() }.disabled(service.phase == .stopping)
            } else {
                Group {
                    TextField(L10n.t("实例名称", "Instance Name"), text: $name)
                    Button(L10n.t("选择工作目录…", "Choose Working Directory…")) {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        if p.runModal() == .OK, let url = p.url { directory = url }
                    }
                    Text(directory.path).font(.caption).textSelection(.enabled)
                    Button(checking ? L10n.t("检查实例和启动项…", "Checking instances and startup hints…") : L10n.t("检查并启动…", "Check & Start…")) { prepare() }
                        .buttonStyle(.borderedProminent)
                }.disabled(checking)
                if service.phase != .stopped { Text(service.note) }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            Text(L10n.t("仅启动随包 LANForeground，不读取目录内容，不联网。其他程序和独立启动项请使用外部诊断。", "Launches bundled LANForeground only. Does not read directory contents or access the network."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func prepare() {
        checking = true
        error = ""
        Task { @MainActor in
            defer { checking = false }
            do {
                let adapter = try OfflineAdapter(executable: Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANForeground"), directory: directory, name: name)
                let clear = try await Task.detached(priority: .utility) { try adapter.preflight() }.value
                guard clear else { error = L10n.t("发现已有进程、启动声明或无法确认的来源。未启动，请查看外部诊断。", "Found existing process, launch agent hint, or unverified source. Launch aborted."); return }
                guard !service.active, NSApp.isRunning else { return }
                let a = NSAlert()
                a.messageText = L10n.t("启动「\(adapter.name)」？", "Start \"\(adapter.name)\"?")
                a.informativeText = L10n.t(
                    "随包程序：LANForeground\n参数：--foreground 和本次会话编号\n目录：\(adapter.directory.path)\n关闭管理窗口不会停止服务。",
                    "Bundled helper: LANForeground\nArguments: --foreground <session-id>\nDirectory: \(adapter.directory.path)\nClosing the window keeps the service running."
                )
                a.addButton(withTitle: L10n.t("启动", "Start"))
                a.addButton(withTitle: L10n.t("取消", "Cancel"))
                if a.runModal() == .alertFirstButtonReturn { service.start(adapter) }
            } catch { self.error = L10n.t("请检查本地目录、随包程序及名称（1–48 字符）。", "Check local directory, bundled helper, and name (1–48 chars).") }
        }
    }
}
