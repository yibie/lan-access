import Foundation
import Darwin

enum LifecycleGate {
    // Session identity is never inferred from a reusable PID.
    static func current(_ id: UUID, _ active: UUID?, _ task: Process?) -> Bool {
        active == id && task?.isRunning == true
    }

    // Dedicated lifetime pipe: data, EOF and descriptor errors all mean stop.
    static func cancelled(_ fd: Int32, timeout: Int32 = 0) -> Bool {
        var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        return fd < 0 || poll(&event, 1, timeout) != 0
    }
}

// Diagnostic evidence only. Never reconstruct a Process or signal a recorded PID.
struct InstanceEvidence: Codable, Equatable {
    let pid: Int32
    let seconds: Int64
    let micros: Int64
    let executable: String
    let home: UUID?
    let port: UInt16?
    let statePath: String?

    init?(_ task: Process, home: UUID? = nil, port: UInt16? = nil, statePath: String? = nil) {
        guard task.isRunning, let url = task.executableURL else { return nil }
        let id = task.processIdentifier
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, id]
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.size
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0,
              size == MemoryLayout<kinfo_proc>.size, task.isRunning else { return nil }
        pid = id
        seconds = Int64(info.kp_proc.p_starttime.tv_sec)
        micros = Int64(info.kp_proc.p_starttime.tv_usec)
        executable = url.path
        self.home = home
        self.port = port
        self.statePath = statePath
    }
}

struct RecoveryRecord: Codable, Equatable {
    let session: UUID
    var services: [InstanceEvidence] = []

    func matches(_ file: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath:file.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size = attrs[.size] as? NSNumber, size.intValue <= 16384,
              let bytes = try? Data(contentsOf:file) else { return false }
        return (try? JSONDecoder().decode(Self.self, from:bytes)) == self
    }
}

// One direct, cooperative helper per slot. No signals based on journal data.
final class HelperSlot {
    let directory: URL
    let file: URL
    private var lock: FileHandle?
    private var owned: RecoveryRecord?
    init(_ directory: URL, name: String) {
        self.directory = directory
        file = directory.appendingPathComponent(name + ".json")
    }
    func acquire() throws {
        guard lock == nil else { throw CocoaError(.fileWriteFileExists) }
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,
                                               attributes:[.posixPermissions:0o700])
        let fd = open(file.path+".lock",O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0o600)
        guard fd >= 0 else { throw CocoaError(.fileWriteNoPermission) }
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else { throw CocoaError(.fileWriteFileExists) }
        var st = stat()
        if lstat(file.path,&st) == 0 {
            guard st.st_mode & S_IFMT == S_IFREG, st.st_uid == getuid(), st.st_size <= 16384,
                  let prior = try? JSONDecoder().decode(RecoveryRecord.self,from:Data(contentsOf:file)),
                  prior.services.count == 1, let old = prior.services.first,
                  old.pid > 1, old.home == nil, kill(old.pid,0) == -1, errno == ESRCH,
                  prior.matches(file) else { throw CocoaError(.fileReadUnknown) }
            try FileManager.default.moveItem(at:file,to:file.appendingPathExtension(UUID().uuidString+".stale"))
        } else if errno != ENOENT { throw CocoaError(.fileReadNoPermission) }
        lock = handle
    }
    func save(_ id: UUID, _ evidence: InstanceEvidence) throws {
        guard lock != nil else { throw CocoaError(.fileWriteNoPermission) }
        let record = RecoveryRecord(session:id,services:[evidence])
        try JSONEncoder().encode(record).write(to:file,options:.withoutOverwriting)
        owned = record
    }
    func release() {
        if owned?.matches(file) == true { try? FileManager.default.removeItem(at:file) }
        owned = nil
        try? lock?.close()
        lock = nil
    }
}
