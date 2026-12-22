import SwiftUI
import ServiceCore

struct InspectionView: View {
    let configure: (Profile) -> Void
    @State private var result: Comparison?
    @State private var busy = false
    @State private var error = ""
    var body: some View {
        Section(L10n.t("只读检查 · 不启动或停止目标", "Read-Only Inspection · Never Starts or Stops Targets")) {
            Button(L10n.t("选择本地应用或程序（可多选）…", "Select Local Apps or Binaries…")) {
                let picker = NSOpenPanel()
                picker.allowsMultipleSelection = true
                guard picker.runModal() == .OK else { return }
                let urls = picker.urls
                guard urls.count <= 16 else { error = L10n.t("最多选择 16 个目标", "Select at most 16 targets"); return }
                busy = true
                error = ""
                result = nil
                Task {
                    defer { busy = false }
                    do {
                        result = try await Task.detached(priority: .utility) {
                            try Comparison.inspect(urls)
                        }.value
                    } catch { self.error = L10n.t("无法检查。请选择本地可读的应用或 64 位 Mach-O 程序。", "Inspection failed. Select readable local apps or 64-bit Mach-O binaries.") }
                }
            }.disabled(busy)
            if busy { ProgressView() }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Text(L10n.t("不读取运行时参数。启动配置只作线索，不证明已启用或拥有网络权限。", "Does not read runtime arguments. Launch configs are advisory hints only.")).foregroundStyle(.secondary)
        }
        if let batch = result {
            Section(L10n.t("跨目标 UUID · 仅比较所选范围", "Cross-Target UUIDs · Selected Scope Only")) {
                Text(L10n.t("目标：\(batch.items.count)    重复 UUID：\(batch.conflicts.count)", "Targets: \(batch.items.count)    Shared UUIDs: \(batch.conflicts.count)")).font(.headline)
                Text(L10n.t("相同构建或共享组件也会重复，不代表权限冲突。", "Shared binaries or identical builds also match and do not imply permission conflicts.")).foregroundStyle(.secondary)
                ForEach(batch.conflicts, id: \.self) { Text($0).textSelection(.enabled) }
            }
            ForEach(batch.items.indices, id: \.self) { i in
                let r = batch.items[i]
                Section(L10n.t("#\(i+1) 应用身份与签名", "#\(i+1) Identity & Signature")) {
                    Text(r.identity).textSelection(.enabled)
                    Text(r.signing + L10n.t(" · 完整性不代表公证或可信来源", " · Signature integrity does not imply notarization or trust"))
                    DisclosureGroup(L10n.t("主程序与 Helper · UUID", "Main Binary & Helpers · UUID")) {
                        ForEach(r.binaries.indices, id: \.self) { Text(r.binaries[$0]).font(.caption.monospaced()).textSelection(.enabled) }
                    }
                }
                Section(L10n.t("进程链 · PID 路径与当前父进程", "Process Tree · PID Path & Parent")) {
                    if r.processes.isEmpty { Text(L10n.t("未观察到匹配进程，可能因权限或快照时机缺失。", "No matching process observed in this snapshot.")) }
                    ForEach(r.processes.indices, id: \.self) { Text(r.processes[$0]).textSelection(.enabled) }
                }
                Section(L10n.t("处理建议 · 名称仅作线索", "Guidance · Names Are Advisory")) {
                    Text(AdapterRegistry.advice(r)).textSelection(.enabled)
                    if r.processes.isEmpty && r.hints.isEmpty {
                        Button(L10n.t("验证运行时并填写配置…", "Verify Runtime & Prefill Profile…")) {
                            busy = true
                            error = ""
                            Task { @MainActor in
                                defer { busy = false }
                                let draft = await Task.detached(priority: .utility) { AdapterRegistry.draft(for: r) }.value
                                if let draft { configure(draft) }
                                else { error = L10n.t("目标 #\(i+1) 不是支持的 Node.js 或 Apple Python 运行时，未执行。", "Target #\(i+1) is not a supported Node.js or Apple Python runtime.") }
                            }
                        }.disabled(busy)
                    }
                    Button(L10n.t("打开系统隐私与安全性…", "Open Privacy & Security Settings…")) {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
                Section(L10n.t("启动来源线索", "Launch Hints")) {
                    if r.hints.isEmpty { Text(L10n.t("未匹配可读声明，不能排除登录启动。", "No readable launch declaration matched.")) }
                    ForEach(r.hints.indices, id: \.self) { Text(r.hints[$0]) }
                }
            }
            Section(L10n.t("脱敏报告预览", "Sanitized Report Preview")) {
                Text(batch.report).textSelection(.enabled)
                Button(L10n.t("保存脱敏报告…", "Save Sanitized Report…")) {
                    let save = NSSavePanel()
                    save.nameFieldStringValue = "LANAccess-report.txt"
                    guard save.runModal() == .OK, let url = save.url else { return }
                    do { try batch.report.write(to: url, atomically: true, encoding: .utf8) }
                    catch { NSApp.presentError(error) }
                }
            }
        }
    }
}
