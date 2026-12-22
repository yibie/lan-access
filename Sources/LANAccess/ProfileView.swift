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
    private var target: Endpoint? { verify ? Endpoint(ip,port) : nil }

    var body: some View {
        Section("本机配置 · 不自动启动") {
            ForEach(items) { item in
                Button { select(item) } label: {
                    HStack {
                        Image(systemName:item.id == draft.id ? "checkmark.circle" : "terminal")
                        Text(item.name).lineLimit(2).layoutPriority(1)
                        Spacer()
                        Text((item.kind ?? .agent).title).font(.caption).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Button("新建配置") { select(Profile()) }
        }.disabled(busy)
        Section("前台协作服务") {
            Picker("服务适配器",selection:Binding(get:{ draft.kind ?? .agent },set:{ kind in
                draft.kind = kind
                draft.path = kind == .python ? AdapterRegistry.pythonPath : ""
                message = ""
            })) {
                ForEach(AdapterRegistry.entries,id:\.self) { Text($0.title).tag($0) }
            }
            Text((draft.kind ?? .agent).hint).font(.caption)
            if draft.kind != nil && draft.kind != .agent {
                Text("仅运行内置协作探针，不执行项目代码，也不启动 AI 工具。").foregroundStyle(.secondary)
            }
            TextField("名称",text:$draft.name)
            Button("选择本地可执行文件…") { choose(false) }
            Text(draft.path.isEmpty ? "尚未选择程序" : draft.path).textSelection(.enabled)
            Button("选择工作目录…") { choose(true) }
            Text(draft.folder).textSelection(.enabled)
            HStack {
                Button("保存配置") { save(false) }.disabled(!draft.valid || damaged)
                if items.contains(where:{$0.id == draft.id}) {
                    Button("删除",role:.destructive) { deleting = true }.disabled(damaged)
                }
            }
            Text("本地保存名称和路径。切换配置会丢弃未保存的修改。").font(.caption)
        }.disabled(busy)
        .confirmationDialog("仅删除配置，不停止服务",isPresented:$deleting) {
            Button("删除配置",role:.destructive) { save(true) }
        }
        Section("本次启动 · 参数不保存") {
            Toggle("由服务发起一次 TCP 检测",isOn:$verify)
            if verify {
                TextField("私有 IPv4",text:$ip)
                TextField("端口",text:$port)
            }
            Text("参数：--foreground <会话编号> " + (verify ? "verify <地址> <端口>" : "idle"))
            Button(busy ? "检查中…" : "检查并预览启动…") { prepare() }
                .buttonStyle(.borderedProminent)
                .disabled(!draft.valid || (verify && target == nil))
        }.disabled(busy || service.active)
        if !message.isEmpty { Text(message).foregroundStyle(.orange) }
        Section("当前前台实例") {
            LabeledContent(service.active ? service.serviceName : "前台服务",value:service.phase.rawValue)
            if service.active || service.phase != .stopped { Text(service.note) }
            if !service.serviceResult.isEmpty { Text(service.serviceResult).textSelection(.enabled) }
            if service.active { Button("停止当前服务") { service.stop() }.disabled(service.phase == .stopping) }
        }
        .onDisappear { visible = false }
        .onAppear {
            visible = true
            if let next = suggested { select(next); suggested = nil }
            do { items = try store.load() }
            catch { damaged = true; message = "无法读取配置，已禁止覆盖。请检查配置文件。" }
        }
    }
    private func select(_ item:Profile) {
        draft = item; ip = ""; port = ""; verify = false
        if !damaged { message = "" }
    }
    private func save(_ remove:Bool) {
        var next = items.filter { $0.id != draft.id }
        if !remove { next.append(draft) }
        do {
            try store.save(next)
            items = next
            if remove { select(Profile()) }
            message = remove ? "已删除配置。" : "配置已保存。"
        } catch { message = "保存失败，未更新列表。" }
    }
    private func choose(_ folder:Bool) {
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
                let adapter = try AgentAdapter(profile,reference:ref,target:endpoint)
                let issue = try await Task.detached(priority:.utility,operation:{ try adapter.issue() }).value
                guard visible else { return }
                if let issue {
                    message = issue; return
                }
                guard !service.active else { return }
                let a = NSAlert()
                a.messageText = "启动「"+adapter.name+"」？"
                let action = endpoint.map { "服务将连接一次 "+$0.ip+":"+String($0.port)+"，不发送应用数据。" } ?? "仅待机，不联网。"
                a.informativeText = adapter.kind.title+" · 固定协作协议\n"+adapter.executable.path+"\n工作目录："+adapter.directory.path+"\n"+action+"\n关闭窗口后继续运行。"
                a.addButton(withTitle:"启动")
                a.addButton(withTitle:"取消")
                if a.runModal() == .alertFirstButtonReturn { service.startAgent(adapter) }
            } catch { message = "无法检查。请选择本地可执行文件和有效工作目录。" }
        }
    }
}
