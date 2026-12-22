import Testing
import ServiceCore
@Test func privateTargets() {
    for ip in ["10.77.0.2","172.16.0.1","172.31.254.1","192.168.1.240"] {
        #expect(Endpoint(ip,"65535") != nil)
    }
    for ip in ["172.15.0.1","172.32.0.1","1.1.1.1","localhost","127.0.0.1","10.77.0.256","10.1.1", "10.0.0.01","10.0.x.1.2"] {
        #expect(Endpoint(ip,"22") == nil)
    }
    for port in ["0","-1","65536","ssh","22,23",""] {
        #expect(Endpoint("10.77.0.2",port) == nil)
    }
}
