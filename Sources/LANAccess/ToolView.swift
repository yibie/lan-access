import SwiftUI
import ServiceCore

struct ToolView: View {
    let managers: [ToolAdapter: Manager]
    let diagnose: () -> Void
    @State private var runtime = Manager.runtime
    @State private var candidates = [URL]()
    @State private var refreshNonce = 0

    private var anyToolActive: Bool {
        managers.values.contains(where: \.active)
    }

    var body: some View {
        Section("1 · 运行时配置") {
            Text(runtime.path).textSelection(.enabled)
            Text("选择含 bin/node 和服务子目录的可信目录。仅检查包名、最低兼容版本与入口，不执行安装。").foregroundStyle(.secondary)
            HStack {
                Menu("发现安装 · " + String(candidates.count)) {
                    ForEach(candidates, id: \.path) { url in
                        Button(url.path) {
                            runtime = url
                            UserDefaults.standard.set(url.path, forKey: "runtimeRoot")
                            refreshNonce += 1
                        }
                    }
                }
                Button("选择目录…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        runtime = url.resolvingSymlinksInPath()
                        UserDefaults.standard.set(runtime.path, forKey: "runtimeRoot")
                        refreshNonce += 1
                    }
                }
                Button("重新检查") { refreshNonce += 1 }
            }.disabled(anyToolActive)
            Button("网络诊断（仅检测本应用，不代表服务授权）") { diagnose() }
        }.task {
            candidates = await Task.detached { ToolAdapter.discover() }.value
        }

        ForEach(ToolAdapter.allCases, id: \.self) { tool in
            if let manager = managers[tool] {
                ToolSlotCard(tool: tool, manager: manager, runtime: runtime, refreshNonce: refreshNonce)
            }
        }
    }
}

private struct ToolSlotCard: View {
    let tool: ToolAdapter
    @ObservedObject var manager: Manager
    let runtime: URL
    let refreshNonce: Int

    @State private var config: ToolLaunchConfig
    @State private var portText: String
    @State private var valid = false
    @State private var needsRecovery = false
    @State private var statusText = ""
    @State private var message = ""

    init(tool: ToolAdapter, manager: Manager, runtime: URL, refreshNonce: Int) {
        self.tool = tool
        self.manager = manager
        self.runtime = runtime
        self.refreshNonce = refreshNonce
        let loaded = tool.loadConfig()
        _config = State(initialValue: loaded)
        _portText = State(initialValue: String(loaded.port))
    }

    private var parsedPort: UInt16? {
        guard let p = UInt16(portText.trimmingCharacters(in: .whitespacesAndNewlines)), p >= 1024 else { return nil }
        return p
    }

    private var resolvedStatePath: String {
        tool.resolvedStateDirectory(for: config).path
    }

    private var isCustomState: Bool {
        config.customStatePath != nil
    }

    private func verify() {
        valid = false
        needsRecovery = false
        let base = tool.packageRoot(runtime)
        let marker = URL.applicationSupportDirectory.appendingPathComponent("LANAccess/Runtime/" + tool.rawValue + "/uncertain")
        if FileManager.default.fileExists(atPath: marker.path) {
            needsRecovery = true
            statusText = "存在未确认的托管记录。请核对残留进程和端口，不自动接管。"
        } else if !FileManager.default.isExecutableFile(atPath: runtime.appendingPathComponent("bin/node").path) {
            statusText = "未找到可执行的 bin/node"
        } else if let detected = try? tool.check(base) {
            if tool.isCompatibleVersion(detected) {
                valid = true
                statusText = "检测到 \(detected)（满足 ≥ \(tool.version)）· 仅回环 127.0.0.1:\(config.port)"
            } else {
                statusText = "检测到版本 \(detected)，低于最低兼容版本 \(tool.version)"
            }
        } else {
            statusText = "请检查 " + tool.rawValue + "/node_modules/" + tool.package + " 及入口文件"
        }
    }

    private func commitPort() {
        guard let p = parsedPort else { return }
        config.port = p
        tool.saveConfig(config)
        verify()
    }

    var body: some View {
        Section((tool == .paseo ? "Paseo" : "OpenClaw") + " · " + manager.phase.rawValue) {
            LabeledContent("最低兼容版本", value: tool.package + " ≥ " + tool.version)
            LabeledContent("配置目录模式", value: isCustomState ? "已有目录（复用）" : "托管持久目录")
            Text(resolvedStatePath)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            HStack {
                Button("指定已有目录…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    panel.showsHiddenFiles = true
                    if panel.runModal() == .OK, let url = panel.url {
                        config.customStatePath = url.resolvingSymlinksInPath().path
                        tool.saveConfig(config)
                        verify()
                    }
                }
                if isCustomState {
                    Button("恢复托管目录") {
                        config.customStatePath = nil
                        tool.saveConfig(config)
                        verify()
                    }
                }
            }.disabled(manager.active)

            HStack {
                Text("监听端口")
                TextField("1024-65535", text: $portText)
                    .frame(width: 90)
                    .onChange(of: portText) { _, _ in commitPort() }
                if config.port != tool.port {
                    Button("恢复默认 (\(tool.port))") {
                        config.port = tool.port
                        portText = String(tool.port)
                        tool.saveConfig(config)
                        verify()
                    }
                }
            }.disabled(manager.active)

            if parsedPort == nil {
                Text("端口需为 1024–65535 的整数").font(.caption).foregroundStyle(.red)
            }

            Text(manager.note).foregroundStyle(.secondary)
            if !statusText.isEmpty { Text(statusText).font(.caption) }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }

            HStack {
                if manager.active {
                    Button("停止 " + (tool == .paseo ? "Paseo" : "OpenClaw")) {
                        manager.stop()
                    }.disabled(manager.phase == .stopping)
                } else {
                    Button("启动 " + (tool == .paseo ? "Paseo" : "OpenClaw")) {
                        commitPort()
                        let a = NSAlert()
                        a.messageText = "启动 \(tool == .paseo ? "Paseo" : "OpenClaw") 实例？"
                        let reuseHint = isCustomState
                            ? "\n\n复用已有目录：请先确认没有外部进程正在使用该目录或端口，以免锁冲突。"
                            : "\n\n使用托管持久目录，重启后保留配置与密钥。"
                        a.informativeText = "程序：\(runtime.path)/bin/node\n包路径：\(tool.packageRoot(runtime).path)\n监听：127.0.0.1:\(config.port)\n目录：\(resolvedStatePath)\(reuseHint)"
                        a.addButton(withTitle: "取消")
                        a.addButton(withTitle: "启动")
                        if a.runModal() == .alertSecondButtonReturn {
                            manager.startTool(tool, config: config)
                        }
                    }.disabled(!valid || parsedPort == nil)

                    Button("复查槽位") {
                        manager.recheck()
                        verify()
                    }
                }

                if needsRecovery {
                    Button("检查并归档异常记录…") {
                        let a = NSAlert()
                        a.messageText = "复查 " + tool.rawValue + " 异常实例"
                        a.informativeText = "请先确认没有残留服务。将检查锁、原进程和记录端口；不能排除脱离的子进程。只归档记录，不停止或重启服务。"
                        a.addButton(withTitle: "取消")
                        a.addButton(withTitle: "复查并归档")
                        if a.runModal() == .alertSecondButtonReturn {
                            do {
                                try tool.archiveIfInactive()
                                message = "记录已归档，请手动启动。"
                            } catch {
                                message = "未能确认安全，保留记录。请检查进程、端口和文件状态。"
                            }
                            verify()
                        }
                    }.disabled(manager.active)
                }
            }
        }
        .onAppear { verify() }
        .onChange(of: refreshNonce) { _, _ in verify() }
        .onChange(of: manager.active) { _, active in if !active { verify() } }
    }
}
