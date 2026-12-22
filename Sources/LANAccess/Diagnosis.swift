import SwiftUI
import ServiceCore

struct Diagnosis: View {
    @StateObject private var probe = Probe()
    @State private var ip = ""
    @State private var port = ""
    @State private var last = ""
    var body: some View {
        Section(L10n.t("单次 TCP 检测", "One-Shot TCP Probe")) {
            TextField(L10n.t("局域网 IPv4", "LAN IPv4"), text: $ip, prompt: Text(L10n.t("例如 10.77.0.2", "e.g. 10.77.0.2")))
            TextField(L10n.t("端口", "Port"), text: $port, prompt: Text("1–65535"))
            HStack {
                Text(L10n.t("仅限私有 IPv4 地址", "RFC 1918 private IPv4 only")).foregroundStyle(.secondary)
                Spacer()
                if probe.running {
                    ProgressView().controlSize(.small)
                    Button(L10n.t("取消", "Cancel")) { probe.cancel() }
                } else {
                    Button(L10n.t("检测连接", "Test Connection")) {
                        guard let target = Endpoint(ip, port) else { return }
                        last = ip + ":" + port
                        probe.start(target)
                    }.disabled(Endpoint(ip, port) == nil).buttonStyle(.borderedProminent)
                }
            }
        }
        Section {
            Label(probe.result, systemImage: probe.succeeded ? "checkmark.circle.fill" : "network")
                .foregroundStyle(probe.succeeded ? Color.green : Color.primary)
                .font(.headline)
            Text(probe.detail).foregroundStyle(.secondary).textSelection(.enabled)
        } header: {
            Text(last.isEmpty ? L10n.t("检测结果", "Result") : L10n.t("上次请求 · ", "Last Request · ") + last)
        } footer: {
            Text(L10n.t("仅代表 LAN Access 自身。不会登录目标、保存地址或上传结果。", "Applies to LAN Access only. Never logs in, stores targets, or uploads results."))
        }
        .onDisappear { probe.cancel() }
    }
}
