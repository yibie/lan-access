import Foundation

public struct ToolLaunchConfig: Codable, Equatable, Sendable {
    public var port: UInt16
    public var customStatePath: String?

    public init(port: UInt16, customStatePath: String? = nil) {
        self.port = port
        self.customStatePath = customStatePath
    }
}

/// Metadata is advisory. Launch requires separate user confirmation.
public enum ToolAdapter:String,CaseIterable,Sendable {
    case paseo, openclaw
    public var package:String { self == .paseo ? "@getpaseo/cli" : "openclaw" }
    public var version:String { self == .paseo ? "0.22.2" : "2026.12.17" }
    public var entry:String { self == .paseo ? "bin/paseo" : "openclaw.mjs" }
    public var health:String { self == .paseo ? "/api/health" : "/healthz" }
    public var command:String { self == .paseo ? "daemon run" : "gateway run" }
    public var port:UInt16 { self == .paseo ? 26799 : 28789 }
    public var slotName:String { "tool-" + rawValue }
    public var guidance:String {
        switch self {
        case .paseo: "核对独立或复用 state 目录和 supervisor。前台命令退出后仍需检查 worker；不要重启已有服务。"
        case .openclaw: "核对网关端口、实例锁和登录项。仅使用回环地址，不抢占已有端口。"
        }
    }

    public static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        func parse(_ raw: String) -> ([Int], Bool) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let noBuild = trimmed.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
            let parts = noBuild.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            let nums = String(parts[0]).split(separator: ".").map { Int($0) ?? 0 }
            let isPrerelease = parts.count > 1 && !parts[1].isEmpty
            return (nums, isPrerelease)
        }
        let (a, aPre) = parse(lhs)
        let (b, bPre) = parse(rhs)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av < bv ? .orderedAscending : .orderedDescending }
        }
        if aPre != bPre { return aPre ? .orderedAscending : .orderedDescending }
        return .orderedSame
    }

    public func isCompatibleVersion(_ detected: String) -> Bool {
        Self.compareVersions(detected, version) != .orderedAscending
    }

    public func defaultStateDirectory() -> URL {
        URL.applicationSupportDirectory
            .appendingPathComponent("LANAccess/Profiles/" + rawValue + "/state")
    }

    public func resolvedStateDirectory(for config: ToolLaunchConfig) -> URL {
        if let custom = config.customStatePath?.trimmingCharacters(in: .whitespacesAndNewlines),
           custom.hasPrefix("/") {
            return URL(fileURLWithPath: custom).resolvingSymlinksInPath()
        }
        return defaultStateDirectory()
    }

    public func loadConfig() -> ToolLaunchConfig {
        let key = "toolConfig." + rawValue
        if let data = UserDefaults.standard.data(forKey: key),
           var cfg = try? JSONDecoder().decode(ToolLaunchConfig.self, from: data) {
            if cfg.port < 1024 { cfg.port = port }
            return cfg
        }
        return ToolLaunchConfig(port: port, customStatePath: nil)
    }

    public func saveConfig(_ config: ToolLaunchConfig) {
        var sanitized = config
        if sanitized.port < 1024 { sanitized.port = port }
        if let custom = sanitized.customStatePath?.trimmingCharacters(in: .whitespacesAndNewlines), custom.isEmpty {
            sanitized.customStatePath = nil
        }
        if let data = try? JSONEncoder().encode(sanitized) {
            UserDefaults.standard.set(data, forKey: "toolConfig." + rawValue)
        }
    }

    public func check(_ root:URL) throws -> String {
        let meta = root.appendingPathComponent("package.json")
        let file = root.appendingPathComponent(entry)
        for url in [meta,file] {
            let info = try url.resourceValues(forKeys:[.isRegularFileKey,.volumeIsLocalKey,.isSymbolicLinkKey])
            guard info.isRegularFile == true, info.volumeIsLocal == true, info.isSymbolicLink != true,
                  url.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path+"/")
            else { throw CocoaError(.fileReadUnknown) }
        }
        struct Manifest:Decodable { let name:String;let version:String }
        let handle = try FileHandle(forReadingFrom:meta)
        defer { try? handle.close() }
        let manifest = try JSONDecoder().decode(Manifest.self,from:handle.read(upToCount:1_048_576) ?? Data())
        guard manifest.name == package else { throw CocoaError(.fileReadCorruptFile) }
        return manifest.version
    }

    private func persistentGatewayToken(in stateDir: URL) -> String? {
        let configFile = stateDir.appendingPathComponent("openclaw.json")
        if let data = try? Data(contentsOf: configFile),
           let text = String(data: data, encoding: .utf8),
           text.contains("\"token\"") {
            return nil
        }
        let tokenFile = stateDir.appendingPathComponent(".lanaccess-gateway-token")
        if let existing = try? String(contentsOf: tokenFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty {
            return existing
        }
        let fresh = UUID().uuidString
        try? FileManager.default.createDirectory(at: stateDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if FileManager.default.createFile(atPath: tokenFile.path, contents: Data((fresh + "\n").utf8), attributes: [.posixPermissions: 0o600]) {
            return fresh
        }
        return fresh
    }

    public func plan(root:URL,node:URL,home:URL,stateDir:URL? = nil,port:UInt16? = nil) throws -> (args:[String],env:[String:String]) {
        let detected = try check(root)
        guard isCompatibleVersion(detected) else { throw CocoaError(.fileReadUnsupportedScheme) }
        let listenPort = (port ?? self.port) >= 1024 ? (port ?? self.port) : self.port
        let resolvedState = stateDir ?? home.appendingPathComponent("state")
        var args = [root.appendingPathComponent(entry).path] + command.components(separatedBy:" ")
        var env = ["HOME":home.path,"PATH":node.deletingLastPathComponent().path+":/usr/bin:/bin:/usr/sbin:/sbin",
                   "TMPDIR":home.path+"/tmp/","XDG_CONFIG_HOME":home.path+"/config","XDG_CACHE_HOME":home.path+"/cache"]
        switch self {
        case .paseo:
            env["PASEO_HOME"]=resolvedState.path
            env["PASEO_RELAY_ENABLED"]="false"
            env["PASEO_LISTEN"]="127.0.0.1:\(listenPort)"
            args += ["--home",resolvedState.path]
        case .openclaw:
            env["OPENCLAW_STATE_DIR"]=resolvedState.path
            env["OPENCLAW_CONFIG_PATH"]=resolvedState.appendingPathComponent("openclaw.json").path
            if let token = persistentGatewayToken(in: resolvedState) {
                env["OPENCLAW_GATEWAY_TOKEN"]=token
            }
            env["OPENCLAW_DISABLE_BONJOUR"]="1"
            env["OPENCLAW_NO_RESPAWN"]="1"
            args += ["--bind","loopback","--port",String(listenPort),"--auth","token","--allow-unconfigured"]
        }
        return (args,env)
    }
}

extension ToolAdapter {
    public func packageRoot(_ prefix: URL) -> URL {
        let local = prefix.appendingPathComponent(rawValue+"/node_modules/"+package)
        if FileManager.default.fileExists(atPath:local.path) { return local }
        return prefix.appendingPathComponent("lib/node_modules/"+package)
    }

    // Bounded search. Never run npm or invoke candidate executables.
    public static func discover() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var paths = [home.appendingPathComponent("Runtime"),home.appendingPathComponent(".npm-global"),
                     URL(fileURLWithPath:"/opt/homebrew"),URL(fileURLWithPath:"/usr/local")]
        let nvm = home.appendingPathComponent(".nvm/versions/node")
        paths += Array(((try? FileManager.default.contentsOfDirectory(at:nvm,includingPropertiesForKeys:nil)) ?? []).prefix(32))
        return paths.filter { root in
            FileManager.default.isExecutableFile(atPath:root.appendingPathComponent("bin/node").path)
            && allCases.contains { (try? $0.check($0.packageRoot(root))) != nil }
        }
    }
}
