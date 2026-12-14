import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@main
struct ShareRelayProtocolTests {
    static func main() throws {
        let base = "https://starbase401.top/api/drift"
        for input in ["", "  ", base, base + "///", base + "/sync///", base + "/sync///sync///"] {
            precondition(ShareRelayProtocol.baseURL(input) == base)
        }
        precondition(ShareRelayProtocol.baseURL(" https://custom.example/api/sync/ ") == "https://custom.example/api")
        let url = URL(string: base)!
        for status in [400, 403, 404, 500] {
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            do {
                try ShareRelayProtocol.checkResponse(Data("{\"error\":\"服务端具体原因\"}".utf8), response)
                preconditionFailure("HTTP error accepted")
            } catch { precondition(ShareRelayProtocol.message(error) == "服务端具体原因") }
        }
        precondition(ShareRelayProtocol.message(RelayResponseError.http(502, nil)) == "请求失败（HTTP 502）")
        for invalid in ["<html>SPA</html>", "{}", "[]", "{\"courses\":{}}"] {
            do { _ = try ShareRelayProtocol.schedule(Data(invalid.utf8)); preconditionFailure("Invalid JSON accepted") }
            catch { precondition(ShareRelayProtocol.message(error) == "服务器响应格式异常") }
        }
        let raw = "{ \"courses\": [], \"name\":\"原样保留\" }"
        let decoded = try ShareRelayProtocol.schedule(Data(raw.utf8))
        precondition(decoded == raw)
        precondition(ShareRelayProtocol.message(URLError(.timedOut)).contains("连接超时"))
        precondition(ShareRelayProtocol.message(URLError(.cannotFindHost)).contains("域名解析失败"))
        precondition(ShareRelayProtocol.message(URLError(.secureConnectionFailed)).contains("TLS"))
        precondition(ShareRelayProtocol.message(URLError(.notConnectedToInternet)).contains("网络连接失败"))
        precondition(!ShareRelayProtocol.message(URLError(.cancelled)).contains("暂不可达"))
        print("ShareRelayProtocol: BaseURL, HTTP, JSON and transport regression checks passed")
    }
}
