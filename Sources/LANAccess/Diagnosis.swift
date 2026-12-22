import SwiftUI
import ServiceCore

struct Diagnosis: View {
    @StateObject private var probe = Probe()
    @State private var ip = ""
    @State private var port = ""
    @State private var last = ""
    var body: some View {
        Section("单次 TCP 检测") {
            TextField("局域网 IPv4",text:$ip,prompt:Text("例如 10.77.0.2"))
            TextField("端口",text:$port,prompt:Text("1–65535"))
            HStack {
                Text("仅限私有 IPv4 地址").foregroundStyle(.secondary)
                Spacer()
                if probe.running {
                    ProgressView().controlSize(.small)
                    Button("取消") { probe.cancel() }
                } else {
                    Button("检测连接") {
                        guard let target = Endpoint(ip,port) else { return }
                        last = ip + ":" + port
                        probe.start(target)
                    }.disabled(Endpoint(ip,port) == nil).buttonStyle(.borderedProminent)
                }
            }
        }
        Section {
            Label(probe.result, systemImage:probe.result == "连接成功" ? "checkmark.circle.fill" : "network")
                .foregroundStyle(probe.result == "连接成功" ? Color.green : Color.primary)
                .font(.headline)
            Text(probe.detail).foregroundStyle(.secondary).textSelection(.enabled)
        } header: { Text(last.isEmpty ? "检测结果" : "上次请求 · " + last) } footer: {
            Text("仅代表 LAN Access 自身。不会登录目标、保存地址或上传结果。")
        }
        .onDisappear { probe.cancel() }
    }
}
