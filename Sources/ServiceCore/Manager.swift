import Foundation
import Combine

public enum Phase: String, Sendable {
    case stopped = "已停止", starting = "启动中", running = "运行中"
    case stopping = "停止中", conflict = "已有实例", failed = "服务异常"

    public var localizedTitle: String {
        switch self {
        case .stopped: L10n.t("已停止", "Stopped")
        case .starting: L10n.t("启动中", "Starting")
        case .running: L10n.t("运行中", "Running")
        case .stopping: L10n.t("停止中", "Stopping")
        case .conflict: L10n.t("已有实例", "Conflict")
        case .failed: L10n.t("服务异常", "Error")
        }
    }
}
@MainActor public final class Manager: ObservableObject {
    @Published public private(set) var phase = Phase.stopped
    @Published public private(set) var instance: UUID?
    @Published public private(set) var pid: Int32?
    @Published public private(set) var note = L10n.t("等待启动", "Idle")
    public var active: Bool { task != nil }
    private var lease: FileHandle?
    private var task: Process?
    private var launched: InstanceEvidence?
    private func ownsCallback(_ id: UUID) -> Bool {
        guard LifecycleGate.current(id, instance, task), let task, let launched else { return false }
        return InstanceEvidence(task) == launched
    }
    private var writer: FileHandle?
    private let executable: URL
    private let slot: HelperSlot
    public let slotName: String
    public init(executable: URL, slotName: String? = nil) {
        self.executable = executable
        let name = slotName ?? executable.lastPathComponent
        self.slotName = name
        slot = HelperSlot(URL.applicationSupportDirectory.appendingPathComponent("LANAccess/Instances"),
                          name: name)
    }
    @discardableResult public func recheck() -> Bool {
        guard !active else { return false }
        do { try slot.acquire() } catch {
            phase = .conflict
            note = L10n.t("实例锁或记录无法确认，未接管。", "Slot lock or record could not be verified; not taking over.")
            return false
        }
        slot.release()
        phase = .stopped
        note = L10n.t("助手槽位可用。专用服务记录需单独复查。", "Slot is available. Check tool recovery records separately.")
        return true
    }
    public private(set) var serviceName = "离线自检"
    public func start() { begin(nil) }
    public func start(_ adapter: OfflineAdapter) {
        guard adapter.executable == executable else { return }
        begin(adapter)
    }
    @Published public private(set) var serviceResult = ""
    public func startAgent(_ adapter: AgentAdapter) {
        guard !active else { return }
        let trusted = executable.deletingLastPathComponent().appendingPathComponent("LANAgent")
        guard adapter.matches(trusted) else {
            phase = .failed
            note = L10n.t("程序已变化或不是受支持的适配器，请重新检查。", "Executable changed or unsupported adapter. Please inspect again.")
            return
        }
        if adapter.kind != .agent {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("org.lanaccess.runtime.lock")
            let fd = open(path.path,O_CREAT|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0o600)
            guard fd >= 0 else { phase = .failed; note = L10n.t("无法创建实例锁", "Failed to create instance lock"); return }
            let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
            guard flock(fd,LOCK_EX|LOCK_NB)==0 else {
                phase = .conflict; note = L10n.t("已有受管运行时实例，未接管。", "Another managed runtime instance is active; not taking over."); return
            }
            lease = handle
        }
        begin(adapter)
    }
    @Published public private(set) var tool: ToolAdapter?
    @Published public private(set) var activePort: UInt16?
    @Published public private(set) var activeStatePath: String?
    public static var runtime: URL {
        if let path = UserDefaults.standard.string(forKey:"runtimeRoot"), path.hasPrefix("/") {
            return URL(fileURLWithPath:path)
        }
        return URL.applicationSupportDirectory.appendingPathComponent("LANAccess/Runtime")
    }
    public func startTool(_ selected: ToolAdapter, config: ToolLaunchConfig? = nil) {
        guard !active else { return }
        begin(nil, selected, config ?? selected.loadConfig())
    }
    private func begin(_ adapter: (any ServiceAdapter)?, _ selected: ToolAdapter? = nil, _ toolConfig: ToolLaunchConfig? = nil) {
        guard task == nil else { return }
        do { try slot.acquire() } catch {
            lease = nil
            phase = .conflict
            note = L10n.t("实例锁或记录无法确认，未接管。", "Slot lock or record could not be verified; not taking over.")
            return
        }
        let id = UUID(), p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = adapter?.executable ?? executable
        let endpoint = (adapter as? AgentAdapter)?.target
        serviceResult = endpoint == nil ? "" : L10n.t("等待服务检测结果…", "Waiting for service probe result…")
        serviceName = adapter?.name ?? L10n.t("离线自检", "Self-Test")
        let expected = Data((adapter == nil && selected == nil ? "ready\n" : "ready \(id.uuidString)\n").utf8)
        if let adapter {
            p.currentDirectoryURL = adapter.directory
            p.arguments = adapter.arguments(session:id)
            p.environment = ["PATH":"/usr/bin:/bin"]
            p.standardError = FileHandle.nullDevice
        }
        var launchPort: UInt16?
        var launchStatePath: String?
        if let selected {
            let cfg = toolConfig ?? selected.loadConfig()
            let listenPort = cfg.port >= 1024 ? cfg.port : selected.port
            let stateDir = selected.resolvedStateDirectory(for: cfg)
            launchPort = listenPort
            launchStatePath = stateDir.path
            serviceName = selected.rawValue
            p.executableURL = executable.deletingLastPathComponent().appendingPathComponent("ToolHost")
            p.arguments = [selected.rawValue, id.uuidString, "supervise", Self.runtime.path, String(listenPort), stateDir.path]
            p.environment = ["PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
        }
        p.standardInput = input
        p.standardOutput = output
        p.terminationHandler = { [weak self] child in
            let code = child.terminationStatus
            Task { @MainActor in self?.ended(id, code) }
        }
        phase = .starting
        do { try p.run() } catch {
            slot.release()
            lease = nil
            serviceResult = ""
            phase = .failed
            note = L10n.t("启动失败，请检查程序、工作目录和执行权限。", "Launch failed. Check executable, working directory, and permissions.")
            return
        }
        tool = selected
        activePort = launchPort
        activeStatePath = launchStatePath
        task = p
        launched = InstanceEvidence(p)
        instance = id
        pid = p.processIdentifier
        writer = input.fileHandleForWriting
        do {
            guard let launched else { throw CocoaError(.fileReadUnknown) }
            try slot.save(id,launched)
        } catch {
            stop()
            note = L10n.t("无法保存实例身份，已请求停止。", "Could not save instance identity; stopping.")
            return
        }
        note = L10n.t("等待助手确认", "Waiting for helper readiness")
        let reader = output.fileHandleForReading
        Task.detached { [weak self] in
            var data = Data()
            while data.count < expected.count {
                guard let chunk = try? reader.read(upToCount: expected.count - data.count), !chunk.isEmpty else { return }
                data.append(chunk)
            }
            guard data == expected else { return }
            await self?.ready(id)
            if let endpoint {
                let byte = try? reader.read(upToCount:1)
                await self?.network(id,endpoint,byte?.first)
            }
        }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(selected == nil ? 5 : 70))
            if self?.instance == id && self?.phase == .starting {
                self?.stop()
                self?.note = L10n.t("启动超时，正在清理", "Startup timed out; cleaning up")
            }
        }
    }
    private func network(_ id:UUID,_ target:Endpoint,_ byte:UInt8?) {
        guard ownsCallback(id), phase == .running else { return }
        let message = switch byte {
        case 89: L10n.t("TCP 连接成功，未发送应用数据。", "TCP connected. No application payload sent.")
        case 68: L10n.t("本次连接受限。系统弹窗可能尚未完成；允许后停止服务并重新检测。仍失败请检查“隐私与安全性 → 本地网络”。", "Connection blocked. If a system prompt appeared, allow it then restart and recheck, or inspect Privacy & Security → Local Network.")
        case 84: L10n.t("连接超时。请核对目标、端口及路由。", "Connection timed out. Check target, port, and route.")
        default: L10n.t("未能确认连接。请核对端口和服务监听状态；再用网络诊断对照，不能仅凭此结果判断授权。", "Could not verify connection. Check port/listener and compare with Network Check.")
        }
        serviceResult = L10n.t("服务检测 · ", "Service Probe · ")+target.ip+":"+String(target.port)+" · "+message
    }
    private func ready(_ id: UUID) {
        guard ownsCallback(id), phase == .starting else { return }
        phase = .running
        note = L10n.t("已确认启动；服务就绪不代表网络已授权。", "Running. Service readiness does not imply Local Network authorization.")
    }
    public func stop() {
        guard active, writer != nil else { return }
        phase = .stopping
        note = L10n.t("等待助手退出", "Waiting for helper to exit")
        try? writer?.close()
        writer = nil
        let current = instance
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(self?.tool == nil ? 4 : 55))
            if self?.instance == current && current != nil {
                self?.phase = .failed
                self?.note = L10n.t("尚未退出，保留实例，不强制终止。", "Still running; keeping instance without force-killing.")
            }
        }
    }
    private func ended(_ id: UUID, _ code: Int32) {
        guard instance == id else { return }
        let normal = writer == nil && code == 0
        lease = nil
        slot.release()
        launched = nil
        tool = nil
        activePort = nil
        activeStatePath = nil
        task = nil
        serviceResult = ""
        writer = nil
        instance = nil
        pid = nil
        phase = normal ? .stopped : code == 75 ? .conflict : .failed
        note = normal ? L10n.t("已确认助手退出", "Helper exited cleanly")
            : code == 75 ? L10n.t("已有助手持有锁，未接管该实例。", "Another instance holds the lock or port; not taking over.")
            : L10n.t("助手意外结束，状态码：\(code)", "Helper exited unexpectedly (code \(code))")
    }
}
