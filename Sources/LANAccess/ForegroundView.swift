import SwiftUI
import ServiceCore

struct ForegroundView: View {
    @ObservedObject var service: Manager
    @State private var name = "前台服务"
    @State private var directory = FileManager.default.temporaryDirectory
    @State private var checking = false
    @State private var error = ""
    var body: some View {
        Section("前台服务 · 协作模式") {
            LabeledContent(service.active ? service.serviceName : "离线示例",value:service.phase.rawValue)
            if service.active {
                Text(service.note)
                Button("请求停止") { service.stop() }.disabled(service.phase == .stopping)
            } else {
                Group {
                    TextField("实例名称",text:$name)
                    Button("选择工作目录…") {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        if p.runModal() == .OK, let url = p.url { directory = url }
                    }
                    Text(directory.path).font(.caption).textSelection(.enabled)
                    Button(checking ? "检查实例和启动项…" : "检查并启动…") { prepare() }
                        .buttonStyle(.borderedProminent)
                }.disabled(checking)
                if service.phase != .stopped { Text(service.note) }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            Text("仅启动随包 LANForeground，不读取目录内容，不联网。其他程序和独立启动项请使用外部诊断。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func prepare() {
        checking = true
        error = ""
        Task { @MainActor in
            defer { checking = false }
            do {
                let adapter = try OfflineAdapter(executable:Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LANForeground"), directory:directory, name:name)
                let clear = try await Task.detached(priority:.utility) { try adapter.preflight() }.value
                guard clear else { error = "发现已有进程、启动声明或无法确认的来源。未启动，请查看外部诊断。"; return }
                guard !service.active, NSApp.isRunning else { return }
                let a = NSAlert()
                a.messageText = "启动「" + adapter.name + "」？"
                a.informativeText = "随包程序：LANForeground\n参数：--foreground 和本次会话编号\n目录：" + adapter.directory.path + "\n关闭管理窗口不会停止服务。"
                a.addButton(withTitle:"启动")
                a.addButton(withTitle:"取消")
                if a.runModal() == .alertFirstButtonReturn { service.start(adapter) }
            } catch { self.error = "请检查本地目录、随包程序及名称（1–48 字符）。" }
        }
    }
}
