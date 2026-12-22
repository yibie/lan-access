import Foundation

/// Only the app supplies adapters. A selected file never grants execution rights.
public protocol ServiceAdapter: Sendable {
    var executable: URL { get }
    var directory: URL { get }
    var name: String { get }
    func arguments(session: UUID) -> [String]
}

public struct OfflineAdapter: ServiceAdapter {
    public let executable: URL
    public let directory: URL
    public let name: String
    public init(executable: URL, directory: URL, name: String) throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 48,
              clean.rangeOfCharacter(from: .controlCharacters) == nil,
              directory.isFileURL, executable.isFileURL else { throw CocoaError(.fileReadInvalidFileName) }
        let root = directory.resolvingSymlinksInPath()
        let info = try root.resourceValues(forKeys: [.isDirectoryKey,.volumeIsLocalKey])
        guard info.isDirectory == true, info.volumeIsLocal == true else { throw CocoaError(.fileReadUnknown) }
        self.name = clean
        self.directory = root
        self.executable = executable
    }
    public func arguments(session: UUID) -> [String] { ["--foreground",session.uuidString] }
    public func preflight() throws -> Bool {
        let report = try Inspection.inspect(executable)
        return report.processes.isEmpty && report.hints.isEmpty
    }
}
