import Foundation
let root = URL(fileURLWithPath:"/tmp/Secret.app")
let service=root.appendingPathComponent("Contents/Helpers/Daemon")
func check(_ ok:Bool,_ name:String) {
    print(ok ? "PASS":"FAIL",name)
    if !ok { exit(1) }
}
let p=Process()
p.executableURL=root.appendingPathComponent("Contents/MacOS/Secret")
try p.run()
sleep(1)
let a=try Inspection.inspect(root)
print(a.signing,a.binaries,a.processes)
check(a.identity.contains("org.fixture.secret") && a.signing=="临时签名有效","identity and signature")
check(a.binaries.count==2 && !a.binaries.joined().contains("未识别"),"Mach-O + helper")
check(a.processes.count==3 && a.processes.contains{$0.contains("sleep")},"descendant chain")
let b=try Inspection.inspect(service)
check(b.processes.count==2,"standalone daemon")
p.waitUntilExit()
sleep(1)
let c=try Inspection.inspect(root)
print(c.report)
check(c.processes.contains{$0.contains("疑似残留")},"reparented helper")
for r in [a,b,c] {
    check(!["Secret","secret","Daemon","private-marker","/tmp","sleep","UUID:",String(p.processIdentifier)].contains(where:r.report.contains),"redaction")
}
for grade in ["强 · 主程序","中 · 包内程序","弱 · 子进程链"] {
    check(a.processes.contains{$0.hasPrefix(grade)},grade)
}
let clone=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".app")
try FileManager.default.copyItem(at:root,to:clone)
defer { try? FileManager.default.removeItem(at:clone) }
let single=try Comparison.inspect([root,root])
check(single.items.count==1 && single.conflicts.isEmpty,"no intra-app collision")
let pair=try Comparison.inspect([root,clone])
check(pair.conflicts.count==1,"shared UUID across apps")
check(!pair.report.contains("Secret") && !pair.report.contains(clone.lastPathComponent),"batch redaction")
