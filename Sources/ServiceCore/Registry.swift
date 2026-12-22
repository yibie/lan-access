import Foundation
import Security

/// Built-in registry only. Profiles cannot add commands, scripts or trust rules.
public enum AdapterKind: String, Codable, CaseIterable, Sendable {
    case agent, node, python
    public var title:String {
        switch self {
        case .agent: "LANAgent · 本版"
        case .node: "Node.js · 官方签名"
        case .python: "Python 3 · Apple CLT"
        }
    }
    public var hint:String {
        switch self {
        case .agent: "选择与本版本一致的 LANAgent。"
        case .node: "选择 Node.js 官方签名的 node，不选择 npm、脚本或版本管理器。"
        case .python: "选择 Apple 命令行工具的 python3，不选择虚拟环境或第三方解释器。"
        }
    }
}

public enum AdapterRegistry {
    public static let entries = AdapterKind.allCases
    public static let pythonPath = "/Library/Developer/CommandLineTools/usr/bin/python3"
    public static func accepts(_ kind:AdapterKind, _ file:URL) -> Bool {
        guard let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.volumeIsLocalKey,.isSymbolicLinkKey]),
              info.isRegularFile == true, info.volumeIsLocal == true, info.isSymbolicLink != true,
              FileManager.default.isExecutableFile(atPath:file.path) else { return false }
        let rule:String
        switch kind {
        case .agent: return false // Requires same-build digest instead.
        case .python:
            guard file.path == URL(fileURLWithPath:pythonPath).resolvingSymlinksInPath().path else { return false }
            rule = #"identifier "com.apple.python3" and anchor apple"#
        case .node:
            rule = #"identifier "node" and anchor apple generic and certificate leaf[subject.OU] = "HX7739G8FX""#
        }
        var req:SecRequirement?, code:SecStaticCode?
        guard SecRequirementCreateWithString(rule as CFString,[],&req)==errSecSuccess,let req,
              SecStaticCodeCreateWithPath(file as CFURL,[],&code)==errSecSuccess,let code else { return false }
        return SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSCheckAllArchitectures),req)==errSecSuccess
    }
    public static func draft(for report:Inspection) -> Profile? {
        guard report.processes.isEmpty, report.hints.isEmpty else { return nil }
        let url = URL(fileURLWithPath:report.path)
        guard let kind = entries.first(where:{ accepts($0,url) }) else { return nil }
        var profile = Profile()
        profile.kind = kind
        profile.name = kind.title
        profile.path = report.path
        return profile
    }
    public static func advice(_ report:Inspection) -> String {
        let key = report.identity.lowercased()
        var notes = [String]()
        if !report.hints.isEmpty { notes.append("先核对登录项及启动声明。独立启动的服务可能有自己的授权项，不要重复启动。") }
        if !report.processes.isEmpty { notes.append("有匹配进程。请先在原工具确认实例和工作，勿按进程名强制结束。") }
        if key.contains("paseo") { notes.append("Paseo：区分 daemon run 与后台 supervisor，检查对应实例目录和状态。") }
        if key.contains("openclaw") { notes.append("OpenClaw：检查 Gateway 所属服务、端口及实例锁，不要另起重复网关。") }
        if key.contains("codex") || key.contains("mcp") { notes.append("核对 stdio 协议和客户端连接；不要用普通控制管道接管会话。") }
        if notes.isEmpty { notes.append("尚无启动冲突证据。请在目标工具内复测；宿主检测不代表它已获授权。") }
        return notes.joined(separator:"\n")
    }
    // Only typed session and endpoint values are passed as argv, never source.
    static func prefix(_ kind:AdapterKind) -> [String] {
        switch kind {
        case .agent: return []
        case .python: return ["-I","-S","-u","-c",python]
        case .node: return ["-e",node,"--"]
        }
    }
    private static let python = #"""
import sys, socket, threading
_, flag, session, mode, *target = sys.argv
print('ready '+session)
def probe():
    try:
        with socket.create_connection((target[0],int(target[1])),timeout=8): pass
        result='Y'
    except TimeoutError: result='T'
    except OSError: result='U'
    print(result)
if mode=='verify': threading.Thread(target=probe,daemon=True).start()
sys.stdin.buffer.read(1)
"""#
    private static let node = #"""
const net=require('node:net');
const [,flag,session,mode,ip,port]=process.argv;
process.stdin.resume().on('end',()=>process.exit(0));
console.log('ready '+session);
if(mode==='verify'){
  const s=new net.Socket();
  let complete=false;
  function end(x){if(complete)return;complete=true;s.destroy();console.log(x)}
  s.once('connect',()=>end('Y')).once('error',()=>end('U')).setTimeout(8000,()=>end('T'));
  s.connect(Number(port),ip);
}
"""#
}
