import Foundation

// The manager owns the sole write end. EOF also covers manager crashes.
let args = CommandLine.arguments
let foreground = args.count == 3 && args[1] == "--foreground" && UUID(uuidString:args[2]) != nil
guard foreground || args.count == 1 else { exit(64) }
let lockFile = FileManager.default.temporaryDirectory.appendingPathComponent(foreground ? "org.lanaccess.foreground.lock" : "org.lanaccess.selftest.lock")
let fd = open(lockFile.path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
guard fd >= 0 else { exit(70) }
guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { exit(75) }
FileHandle.standardOutput.write(Data((foreground ? "ready \(args[2])\n" : "ready\n").utf8))
while let command = readLine() {
    if command == "stop" { break }
}
