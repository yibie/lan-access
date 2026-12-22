import Foundation
import Darwin

extension ToolAdapter {
    public func archiveIfInactive() throws {
        let dir = URL.applicationSupportDirectory.appendingPathComponent("LANAccess/Runtime/"+rawValue)
        let fd = open(dir.appendingPathComponent("lease").path,O_RDWR|O_NOFOLLOW|O_CLOEXEC)
        guard fd >= 0 else { throw CocoaError(.fileReadUnknown) }
        defer { close(fd) }
        guard flock(fd,LOCK_EX|LOCK_NB)==0 else { throw CocoaError(.fileWriteFileExists) }
        let file = dir.appendingPathComponent("uncertain")
        var st = stat()
        guard lstat(file.path,&st)==0, st.st_mode & S_IFMT == S_IFREG,
              st.st_uid == getuid(), st.st_size <= 16384 else { throw CocoaError(.fileReadUnknown) }
        let record = try JSONDecoder().decode(RecoveryRecord.self,from:Data(contentsOf:file))
        guard record.services.count == 1, let item = record.services.first, item.home != nil,
              item.pid > 1, kill(item.pid,0) == -1, errno == ESRCH else { throw CocoaError(.fileReadUnknown) }
        let sock = socket(AF_INET6,SOCK_STREAM,0)
        guard sock >= 0 else { throw CocoaError(.fileReadUnknown) }
        defer {close(sock)}
        var addr = sockaddr_in6()
        addr.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        addr.sin6_family = sa_family_t(AF_INET6)
        addr.sin6_port = (item.port ?? port).bigEndian
        var off:Int32 = 0
        guard setsockopt(sock,IPPROTO_IPV6,IPV6_V6ONLY,&off,4)==0,
              withUnsafePointer(to:&addr, { p in p.withMemoryRebound(to:sockaddr.self,capacity:1) {
                  Darwin.bind(sock,$0,socklen_t(MemoryLayout<sockaddr_in6>.size))
              }}) == 0, record.matches(file) else {throw CocoaError(.fileReadUnknown)}
        try FileManager.default.moveItem(at:file,to:file.appendingPathExtension(UUID().uuidString+".stale"))
    }
}
