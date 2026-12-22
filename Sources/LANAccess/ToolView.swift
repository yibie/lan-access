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
        Section(L10n.t("1 · 运行时配置", "1 · Runtime")) {
            Text(runtime.path).textSelection(.enabled)
            Text(L10n.t(
                "选择含 bin/node 和服务子目录的可信目录。仅检查包名、最低兼容版本与入口，不执行安装。",
                "Choose a trusted prefix containing bin/node and tool packages. Read-only check; never runs npm."
            )).foregroundStyle(.secondary)
            HStack {
                Menu(L10n.t("发现安装 · ", "Detected · ") + String(candidates.count)) {
                    ForEach(candidates, id: \.path) { url in
                        Button(url.path) {
                            runtime = url
                            UserDefaults.standard.set(url.path, forKey: "runtimeRoot")
                            refreshNonce += 1
                        }
                    }
                }
                Button(L10n.t("选择目录…", "Choose Folder…")) {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        runtime = url.resolvingSymlinksInPath()
                        UserDefaults.standard.set(runtime.path, forKey: "runtimeRoot")
                        refreshNonce += 1
                    }
                }
                Button(L10n.t("重新检查", "Recheck")) { refreshNonce += 1 }
            }.disabled(anyToolActive)
            Button(L10n.t("网络诊断（仅检测本应用，不代表服务授权）", "Network Check (tests LAN Access only)")) { diagnose() }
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

    private var toolTitle: String {
        tool == .paseo ? "Paseo" : "OpenClaw"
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
            statusText = L10n.t(
                "存在未确认的托管记录。请核对残留进程和端口，不自动接管。",
                "Unconfirmed session record found. Verify no stray process or port remains before archiving."
            )
        } else if !FileManager.default.isExecutableFile(atPath: runtime.appendingPathComponent("bin/node").path) {
            statusText = L10n.t("未找到可执行的 bin/node", "Executable bin/node not found")
        } else if let detected = try? tool.check(base) {
            if tool.isCompatibleVersion(detected) {
                valid = true
                statusText = L10n.t(
                    "检测到 \(detected)（满足 ≥ \(tool.version)）· 仅回环 127.0.0.1:\(config.port)",
                    "Detected \(detected) (≥ \(tool.version)) · loopback 127.0.0.1:\(config.port)"
                )
            } else {
                statusText = L10n.t(
                    "检测到版本 \(detected)，低于最低兼容版本 \(tool.version)",
                    "Detected \(detected), below minimum supported version \(tool.version)"
                )
            }
        } else {
            statusText = L10n.t(
                "请检查 " + tool.rawValue + "/node_modules/" + tool.package + " 及入口文件",
                "Check " + tool.rawValue + "/node_modules/" + tool.package + " and entry file"
            )
        }
    }

    private func commitPort() {
        guard let p = parsedPort else { return }
        config.port = p
        tool.saveConfig(config)
        verify()
    }

    var body: some View {
        Section(toolTitle + " · " + manager.phase.localizedTitle) {
            LabeledContent(L10n.t("最低兼容版本", "Minimum Version"), value: tool.package + " ≥ " + tool.version)
            LabeledContent(L10n.t("配置目录模式", "State Mode"), value: isCustomState ? L10n.t("已有目录（复用）", "Existing Directory") : L10n.t("托管持久目录", "Managed Persistent"))
            Text(resolvedStatePath)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            HStack {
                Button(L10n.t("指定已有目录…", "Use Existing Folder…")) {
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
                    Button(L10n.t("恢复托管目录", "Reset to Managed")) {
                        config.customStatePath = nil
                        tool.saveConfig(config)
                        verify()
                    }
                }
            }.disabled(manager.active)

            HStack {
                Text(L10n.t("监听端口", "Port"))
                TextField("1024-65535", text: $portText)
                    .frame(width: 90)
                    .onChange(of: portText) { _, _ in commitPort() }
                if config.port != tool.port {
                    Button(L10n.t("恢复默认 (\(tool.port))", "Default (\(tool.port))")) {
                        config.port = tool.port
                        portText = String(tool.port)
                        tool.saveConfig(config)
                        verify()
                    }
                }
            }.disabled(manager.active)

            if parsedPort == nil {
                Text(L10n.t("端口需为 1024–65535 的整数", "Port must be an integer between 1024 and 65535"))
                    .font(.caption).foregroundStyle(.red)
            }

            Text(manager.note).foregroundStyle(.secondary)
            if !statusText.isEmpty { Text(statusText).font(.caption) }
            if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.orange) }

            HStack {
                if manager.active {
                    Button(L10n.t("停止 ", "Stop ") + toolTitle) {
                        manager.stop()
                    }.disabled(manager.phase == .stopping)
                } else {
                    Button(L10n.t("启动 ", "Start ") + toolTitle) {
                        commitPort()
                        let a = NSAlert()
                        a.messageText = L10n.t("启动 \(toolTitle) 实例？", "Start \(toolTitle)?")
                        let reuseHint = isCustomState
                            ? L10n.t("\n\n复用已有目录：请先确认没有外部进程正在使用该目录或端口，以免锁冲突。",
                                     "\n\nExisting directory: make sure no external instance is using this directory or port.")
                            : L10n.t("\n\n使用托管持久目录，重启后保留配置与密钥。",
                                     "\n\nUses a managed persistent directory; config and token are kept across restarts.")
                        a.informativeText = L10n.t(
                            "程序：\(runtime.path)/bin/node\n包路径：\(tool.packageRoot(runtime).path)\n监听：127.0.0.1:\(config.port)\n目录：\(resolvedStatePath)\(reuseHint)",
                            "Node: \(runtime.path)/bin/node\nPackage: \(tool.packageRoot(runtime).path)\nListen: 127.0.0.1:\(config.port)\nState: \(resolvedStatePath)\(reuseHint)"
                        )
                        a.addButton(withTitle: L10n.t("取消", "Cancel"))
                        a.addButton(withTitle: L10n.t("启动", "Start"))
                        if a.runModal() == .alertSecondButtonReturn {
                            manager.startTool(tool, config: config)
                        }
                    }.disabled(!valid || parsedPort == nil)

                    Button(L10n.t("复查槽位", "Recheck Slot")) {
                        manager.recheck()
                        verify()
                    }
                }

                if needsRecovery {
                    Button(L10n.t("检查并归档异常记录…", "Inspect & Archive Record…")) {
                        let a = NSAlert()
                        a.messageText = L10n.t("复查 \(toolTitle) 异常实例", "Inspect \(toolTitle) Recovery Record")
                        a.informativeText = L10n.t(
                            "请先确认没有残留服务。将检查锁、原进程和记录端口；不能排除脱离的子进程。只归档记录，不停止或重启服务。",
                            "Confirm no stray service is running. Checks lock, recorded PID, and port, then archives the record without killing processes."
                        )
                        a.addButton(withTitle: L10n.t("取消", "Cancel"))
                        a.addButton(withTitle: L10n.t("复查并归档", "Verify & Archive"))
                        if a.runModal() == .alertSecondButtonReturn {
                            do {
                                try tool.archiveIfInactive()
                                message = L10n.t("记录已归档，请手动启动。", "Record archived. You can start manually now.")
                            } catch {
                                message = L10n.t("未能确认安全，保留记录。请检查进程、端口和文件状态。", "Could not verify safety; record kept. Check running processes and port.")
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
