import Foundation
import CryptoKit

public struct Profile: Codable, Identifiable, Equatable, Sendable {
    public var id = UUID()
    public var kind: AdapterKind?
    public var name = "本地服务"
    public var path = ""
    public var folder = FileManager.default.homeDirectoryForCurrentUser.path
    public init() {}
    public var valid: Bool {
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        return !title.isEmpty && title.count <= 48 && path.hasPrefix("/") && folder.hasPrefix("/")
            && [name,path,folder].allSatisfy { $0.rangeOfCharacter(from:.controlCharacters) == nil }
    }
}

public struct ProfileStore: Sendable {
    let file: URL
    public init(file:URL = URL.applicationSupportDirectory.appendingPathComponent("org.lanaccess.desktop/services-v1.json")) {
        self.file = file
    }
    public func load() throws -> [Profile] {
        guard FileManager.default.fileExists(atPath:file.path) else { return [] }
        let items = try JSONDecoder().decode([Profile].self,from:Data(contentsOf:file))
        guard items.allSatisfy(\.valid), Set(items.map(\.id)).count == items.count else { throw CocoaError(.fileReadCorruptFile) }
        return items
    }
    public func save(_ items:[Profile]) throws {
        guard items.allSatisfy(\.valid), Set(items.map(\.id)).count == items.count else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(items).write(to:file,options:.atomic)
        try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
    }
}

public struct AgentAdapter: ServiceAdapter {
    public let executable:URL
    public let directory:URL
    public let name:String
    public let target:Endpoint?
    public let kind:AdapterKind
    private let reference:URL
    public init(_ profile:Profile, reference:URL, target:Endpoint?) throws {
        guard profile.valid else { throw CocoaError(.fileReadInvalidFileName) }
        executable = URL(fileURLWithPath:profile.path).resolvingSymlinksInPath()
        let config = try OfflineAdapter(executable:executable,directory:URL(fileURLWithPath:profile.folder),name:profile.name)
        directory = config.directory
        name = config.name
        kind = profile.kind ?? .agent
        self.reference = reference
        self.target = target
    }
    public func arguments(session:UUID) -> [String] {
        AdapterRegistry.prefix(kind) + ["--foreground",session.uuidString] + (target.map { ["verify",$0.ip,String($0.port)] } ?? ["idle"])
    }
    public func matches(_ trusted:URL) -> Bool {
        guard trusted == reference else { return false }
        if kind != .agent { return AdapterRegistry.accepts(kind,executable) }
        func digest(_ file:URL) throws -> SHA256.Digest {
            let info = try file.resourceValues(forKeys:[.isRegularFileKey,.volumeIsLocalKey,.fileSizeKey,.isSymbolicLinkKey])
            guard info.isRegularFile == true, info.volumeIsLocal == true, info.isSymbolicLink != true,
                  (info.fileSize ?? Int.max) <= 32*1024*1024, FileManager.default.isExecutableFile(atPath:file.path)
            else { throw CocoaError(.fileReadUnknown) }
            return SHA256.hash(data:try Data(contentsOf:file))
        }
        do { return try digest(executable) == digest(trusted) } catch { return false }
    }
    public func issue() throws -> String? {
        let r = try Inspection.inspect(executable)
        if !r.processes.isEmpty { return "已有匹配实例。请从原启动工具退出后复查；不会自动停止。" }
        if !r.hints.isEmpty { return "存在启动声明或来源不明。请在外部诊断核对登录项，避免重复启动。" }
        guard matches(reference) else { return kind.hint + " 未执行，请在外部诊断核对身份。" }
        return nil
    }
}
