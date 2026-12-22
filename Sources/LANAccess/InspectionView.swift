import SwiftUI
import ServiceCore

struct InspectionView: View {
    let configure: (Profile) -> Void
    @State private var result: Comparison?
    @State private var busy = false
    @State private var error = ""
    var body: some View {
        Section("只读检查 · 不启动或停止目标") {
            Button("选择本地应用或程序（可多选）…") {
                let picker = NSOpenPanel()
                picker.allowsMultipleSelection = true
                guard picker.runModal() == .OK else { return }
                let urls = picker.urls
                guard urls.count <= 16 else { error = "最多选择 16 个目标"; return }
                busy = true
                error = ""
                result = nil
                Task {
                    defer { busy = false }
                    do {
                        result = try await Task.detached(priority:.utility) {
                            try Comparison.inspect(urls)
                        }.value
                    } catch { self.error = "无法检查。请选择本地可读的应用或 64 位 Mach-O 程序。" }
                }
            }.disabled(busy)
            if busy { ProgressView() }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Text("不读取运行时参数。启动配置只作线索，不证明已启用或拥有网络权限。").foregroundStyle(.secondary)
        }
        if let batch = result {
            Section("跨目标 UUID · 仅比较所选范围") {
                Text("目标：\(batch.items.count)    重复 UUID：\(batch.conflicts.count)").font(.headline)
                Text("相同构建或共享组件也会重复，不代表权限冲突。").foregroundStyle(.secondary)
                ForEach(batch.conflicts,id:\.self) { Text($0).textSelection(.enabled) }
            }
            ForEach(batch.items.indices,id:\.self) { i in
            let r = batch.items[i]
            Section("#\(i+1) 应用身份与签名") {
                Text(r.identity).textSelection(.enabled)
                Text(r.signing+" · 完整性不代表公证或可信来源")
                DisclosureGroup("主程序与 Helper · UUID") {
                    ForEach(r.binaries.indices,id:\.self) { Text(r.binaries[$0]).font(.caption.monospaced()).textSelection(.enabled) }
                }
            }
            Section("进程链 · PID 路径与当前父进程") {
                if r.processes.isEmpty { Text("未观察到匹配进程，可能因权限或快照时机缺失。") }
                ForEach(r.processes.indices,id:\.self) { Text(r.processes[$0]).textSelection(.enabled) }
            }
            Section("处理建议 · 名称仅作线索") {
                Text(AdapterRegistry.advice(r)).textSelection(.enabled)
                if r.processes.isEmpty && r.hints.isEmpty {
                    Button("验证运行时并填写配置…") {
                        busy = true
                        error = ""
                        Task { @MainActor in
                            defer { busy = false }
                            let draft = await Task.detached(priority:.utility) { AdapterRegistry.draft(for:r) }.value
                            if let draft { configure(draft) }
                            else { error = "目标 #\(i+1) 不是支持的 Node.js 或 Apple Python 运行时，未执行。" }
                        }
                    }.disabled(busy)
                }
                Button("打开系统隐私与安全性…") {
                    if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            Section("启动来源线索") {
                if r.hints.isEmpty { Text("未匹配可读声明，不能排除登录启动。") }
                ForEach(r.hints.indices,id:\.self) { Text(r.hints[$0]) }
            }
            }
            Section("脱敏报告预览") {
                Text(batch.report).textSelection(.enabled)
                Button("保存脱敏报告…") {
                    let save = NSSavePanel()
                    save.nameFieldStringValue = "LANAccess-report.txt"
                    guard save.runModal() == .OK, let url = save.url else { return }
                    do { try batch.report.write(to:url,atomically:true,encoding:.utf8) }
                    catch { NSApp.presentError(error) }
                }
            }
        }
    }
}
