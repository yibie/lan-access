import Foundation
import Network
import Combine

public struct Endpoint: Equatable, Sendable {
    public let ip: String
    public let port: UInt16
    public init?(_ ip: String, _ port: String) {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { UInt8($0) }
        guard bytes.count == 4, bytes.map(String.init).joined(separator: ".") == ip,
              bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) ||
              (bytes[0] == 192 && bytes[1] == 168),
              let p = UInt16(port), p > 0, String(p) == port else { return nil }
        self.ip = ip
        self.port = p
    }
}

@MainActor public final class Probe: ObservableObject {
    @Published public private(set) var running = false
    @Published public private(set) var result = "未检测"
    @Published public private(set) var detail = "只检测 LAN Access 自身，不代表其他应用的权限。"
    private var connection: NWConnection?
    private var timer: Task<Void,Never>?
    public init() {}
    public func cancel() {
        guard running else { return }
        finish("已取消", "没有得出连接结论。")
    }
    private func finish(_ title: String, _ message: String) {
        timer?.cancel()
        timer = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        running = false
        result = title
        detail = message
    }
    public func start(_ target: Endpoint) {
        guard !running, let port = NWEndpoint.Port(rawValue: target.port),
              let ip = IPv4Address(target.ip) else { return }
        let c = NWConnection(host: .ipv4(ip), port: port, using: .tcp)
        connection = c
        running = true
        result = "正在连接"
        detail = "如出现系统提示，请选择是否允许访问本地网络。"
        c.stateUpdateHandler = { [weak self, weak c] state in
            Task { @MainActor in
                guard let self, let c, self.connection === c else { return }
                switch state {
                case .ready: self.finish("连接成功", "已建立并关闭 TCP 连接，未发送应用数据。")
                case .waiting(let e), .failed(let e):
                    if c.currentPath?.unsatisfiedReason == .localNetworkDenied {
                        self.finish("本地网络受限", "系统返回 localNetworkDenied。若尚未选择，请完成授权后重试；否则检查“隐私与安全性”中的“本地网络”。")
                    } else if case .posix(.ECONNREFUSED) = e {
                        self.finish("连接被拒绝", "请检查目标服务是否正在监听该端口。")
                    } else if case .posix(.ETIMEDOUT) = e {
                        self.finish("连接超时", "请检查设备、路由和防火墙。")
                    } else {
                        self.finish("连接未建立", "不能据此判定权限。"+String(describing:e))
                    }
                default: break
                }
            }
        }
        c.start(queue:.main)
        timer = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(8)) } catch { return }
            self?.finish("连接超时", "未在 8 秒内建立连接，无法确认权限。")
        }
    }
}
