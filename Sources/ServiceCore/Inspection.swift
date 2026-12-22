import Foundation
import Security
import ProcessRead

private func uuids(_ url: URL) -> [String] {
    guard let f = try? FileHandle(forReadingFrom:url) else { return [] }
    defer { try? f.close() }
    func read(_ offset: UInt64,_ size:Int) -> [UInt8] {
        guard (try? f.seek(toOffset:offset)) != nil,
              let d = try? f.read(upToCount:size), d.count == size else { return [] }
        return Array(d)
    }
    func word(_ bytes:[UInt8], _ i:Int, _ big:Bool=false) -> UInt32 {
        (0..<4).reduce(UInt32(0)) { ($0 << 8) | UInt32(bytes[i+(big ? $1 : 3-$1)]) }
    }
    let h=read(0,8)
    guard h.count==8 else { return [] }
    var offsets:[UInt64]=[0]
    let magic=word(h,0,true)
    if magic==0xcafebabe || magic==0xcafebabf {
        offsets=[]
        let width=magic==0xcafebabe ? 20 : 32
        let n=Int(word(h,4,true))
        guard n<=32 else { return [] }
        for i in 0..<n {
            let a=read(UInt64(8+i*width),width)
            guard !a.isEmpty else { return [] }
            let high=UInt64(word(a,8,true))
            offsets.append(width==20 ? high : high<<32 | UInt64(word(a,12,true)))
        }
    }
    return offsets.compactMap { base in
        guard base < 1<<48 else { return nil }
        let header=read(base,32)
        guard !header.isEmpty, word(header,0)==0xfeedfacf else { return nil }
        var pos=base+32
        let end=pos+UInt64(word(header,20))
        for _ in 0..<min(4096,Int(word(header,16))) {
            let c=read(pos,8)
            guard !c.isEmpty else { return nil }
            let size=UInt64(word(c,4))
            guard size>=8, pos+size<=end else { return nil }
            if word(c,0)==0x1b && size==24 {
                let bytes=read(pos+8,16)
                guard bytes.count==16 else { return nil }
                return bytes.withUnsafeBytes { UUID(uuid:$0.loadUnaligned(as:uuid_t.self)).uuidString }
            }
            pos+=size
        }
        return nil
    }
}

private func signature(_ url:URL) -> String {
    var code:SecStaticCode?
    guard SecStaticCodeCreateWithPath(url as CFURL,[],&code)==0, let code else { return "不可读" }
    let status=SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSCheckAllArchitectures),nil)
    if status==errSecCSUnsigned { return "未签名" }
    guard status==0 else { return "校验未通过" }
    var raw:CFDictionary?
    SecCodeCopySigningInformation(code,SecCSFlags(rawValue:kSecCSSigningInformation),&raw)
    let info=raw as? [String:Any]
    return (info?[kSecCodeInfoFlags as String] as? UInt32 ?? 0) & 2 != 0 ? "临时签名有效" : "签名完整"
}

public struct Inspection: Sendable {
    public let hints:[String]
    let path:String
    fileprivate let ids:[String:[String]]
    public let identity:String
    public let signing:String
    public let binaries:[String]
    public let processes:[String]
    public let report:String
    public static func inspect(_ url:URL) throws -> Inspection {
        func canonical(_ u:URL) throws -> URL {
            guard let ptr=realpath(u.path,nil) else { throw CocoaError(.fileReadUnknown) }
            defer { free(ptr) }
            return URL(fileURLWithPath:String(cString:ptr))
        }
        let root=try canonical(url)
        let prefix=root.path+"/"
        let app=root.pathExtension=="app" ? Bundle(url:root) : nil
        let exe=try canonical(app?.executableURL ?? root)
        guard root.isFileURL, (try? root.resourceValues(forKeys:[.volumeIsLocalKey]).volumeIsLocal)==true,
              (app != nil ? exe.path.hasPrefix(prefix) : !uuids(root).isEmpty),
              FileManager.default.isExecutableFile(atPath:exe.path) else { throw CocoaError(.fileReadCorruptFile) }
        let signing=signature(root)
        var indexByUUID=[String:[String]](), paths=Set<String>()
        var seen=Set<String>(), duplicate=false
        func summary(_ u:URL)->String {
            let ids=uuids(u)
            paths.insert(u.path)
            for key in ids { indexByUUID[key,default:[]].append(u.lastPathComponent) }
            for id in ids { if !seen.insert(id).inserted { duplicate=true } }
            return u.lastPathComponent+" · "+(ids.isEmpty ? "UUID 未识别" : ids.joined(separator:" / "))
        }
        var binaries=[summary(exe)]
        let fm=FileManager.default
        var partial=false
        if app != nil, let it=fm.enumerator(at:root,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey],options:[],errorHandler:{ _,_ in partial=true; return true }) {
            for case let u as URL in it {
                if binaries.count>=65 { partial=true; break }
                guard let v=try? u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey]),v.isRegularFile==true,v.isSymbolicLink != true, (try? canonical(u).path) != exe.path, fm.isExecutableFile(atPath:u.path),
                      u.path.contains("/Helpers/") || u.path.contains("/MacOS/") || u.path.contains("/XPCServices/") || u.path.contains("/LoginItems/") else { continue }
                binaries.append(summary(u)+" · "+signature(u))
            }
        } else if app != nil { partial=true }
        struct Row { let path:String; let parent:Int32; let birth:UInt64 }
        var ids=[Int32](repeating:0,count:65536)
        let count=listIDs(&ids,262144)
        guard count>0 else { throw CocoaError(.fileReadNoPermission) }
        var rows=[Int32:Row]()
        var buf=[CChar](repeating:0,count:4096)
        for pid in ids.prefix(Int(count)) where pid>1 {
            var birth:UInt64=0
            let parent=readIdentity(pid,&buf,4096,&birth)
            if parent>=0 { rows[pid]=Row(path:buf.withUnsafeBufferPointer{String(cString:$0.baseAddress!)},parent:parent,birth:birth) }
        }
        let owned=rows.filter{$0.value.path.hasPrefix(prefix) || $0.value.path==exe.path}
        let hosts=owned.filter{$0.value.path==exe.path}.count
        var suspects=0, lines=[String]()
        for pid in rows.keys.sorted() {
            guard let r=rows[pid] else { continue }
            var chain=[pid], current=r
            while chain.count<64, let parent=rows[current.parent], parent.birth<=current.birth,!chain.contains(current.parent) {
                chain.append(current.parent); current=parent
            }
            guard let index=chain.lastIndex(where:{owned[$0] != nil}) else { continue }
            let suspect=hosts==0 && r.parent==1 && owned[pid] != nil
            if suspect { suspects+=1 }
            let source=r.parent==1 ? "PID 1（系统启动或重新托管）" : rows[r.parent].map{URL(fileURLWithPath:$0.path).lastPathComponent} ?? "未知"
            let tree=chain.prefix(index+1).reversed().map{String($0)}.joined(separator:" / ")
            let grade = r.path==exe.path ? "强 · 主程序" : owned[pid] != nil ? "中 · 包内程序" : "弱 · 子进程链"
            lines.append(grade+" · "+tree+" · "+URL(fileURLWithPath:r.path).lastPathComponent+" · 父进程 "+source+(suspect ? " · 疑似残留，需核实" : ""))
        }
        let identity=exe.lastPathComponent+" · "+(app?.bundleIdentifier ?? "无标识")+" · "+(app?.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "版本未知")
        let hints=launchHints(root,paths,app?.bundleIdentifier)
        let report="""
        LAN Access 0.1.0 | 只读快照（当前用户可见范围）
        主签名：\(signing)
        辅助程序候选：\(binaries.count-1)；文件枚举不完整：\(partial)
        包内 UUID 重复：\(duplicate)
        启动线索：\(hints.count)
        主实例：\(hosts)；相关进程：\(lines.count)；疑似残留：\(suspects)
        PID 1 不证明启动来源或残留。未检测目标应用网络权限。
        """
        return Inspection(hints:hints,path:root.path,ids:indexByUUID,identity:identity,signing:signing,binaries:binaries,processes:lines,report:report)
    }
}

private func launchHints(_ root: URL, _ paths:Set<String>, _ identifier:String?) -> [String] {
    let fm = FileManager.default
    var hints = [String]()
    let dirs = [(fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents"),"用户"),
                (URL(fileURLWithPath:"/Library/LaunchAgents"),"系统共享"),
                (root.appendingPathComponent("Contents/Library/LaunchAgents"),"包内")]
    for (dir,label) in dirs {
        guard fm.fileExists(atPath:dir.path) else { continue }
        guard let files = try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) else {
            hints.append("未知 · "+label+" LaunchAgents 不可读"); continue
        }
        for f in files where f.pathExtension=="plist" {
            guard let meta=try? f.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
                  meta.isRegularFile==true,meta.isSymbolicLink != true,(meta.fileSize ?? Int.max)<=1048576,
                  let data=try? Data(contentsOf:f),
                  let d=try? PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any] else { continue }
            var program=d["Program"] as? String
            if program==nil && label=="包内", let relative=d["BundleProgram"] as? String {
                program=root.appendingPathComponent(relative).standardizedFileURL.path
            }
            if program==nil { program=(d["ProgramArguments"] as? [String])?.first }
            let associated=(d["AssociatedBundleIdentifiers"] as? [String]) ?? [d["AssociatedBundleIdentifiers"] as? String].compactMap{$0}
            let title=label+" LaunchAgent · "+f.lastPathComponent
            if let program,paths.contains(program) {
                hints.append("强 · "+title+" · 程序路径一致")
            } else if let identifier,associated.contains(identifier) {
                hints.append("中 · "+title+" · 声明关联标识")
            } else if label=="包内" { hints.append("弱 · "+title+" · 仅发现声明") }
        }
    }
    let login=root.appendingPathComponent("Contents/Library/LoginItems")
    for item in (try? fm.contentsOfDirectory(at:login,includingPropertiesForKeys:nil)) ?? [] where item.pathExtension=="app" {
        hints.append("弱 · 内嵌登录项 "+item.lastPathComponent+" · 启用状态未知")
    }
    return hints.sorted()
}

public struct Comparison: Sendable {
    public let items:[Inspection]
    public let conflicts:[String]
    public let report:String
    public static func inspect(_ targets:[URL]) throws -> Comparison {
        guard (1...16).contains(targets.count) else { throw CocoaError(.fileReadUnknown) }
        var items=[Inspection](),owners=[String:Set<Int>]()
        for url in targets {
            let item=try Inspection.inspect(url)
            if items.contains(where:{$0.path==item.path}) { continue }
            for key in item.ids.keys { owners[key,default:[]].insert(items.count) }
            items.append(item)
        }
        let keys=owners.keys.filter{owners[$0]!.count>1}.sorted()
        let details=keys.map { key in
            key+"\n"+owners[key]!.sorted().map { i in
                "#\(i+1) "+(items[i].ids[key] ?? []).joined(separator:", ")
            }.joined(separator:" · ")
        }
        let report="选择目标：\(items.count)；跨目标重复 UUID：\(keys.count)\n"+items.map(\.report).joined(separator:"\n\n")
        return Comparison(items:items,conflicts:details,report:report)
    }
}
