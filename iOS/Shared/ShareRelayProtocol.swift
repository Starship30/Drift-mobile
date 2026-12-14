import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum RelayResponseError: LocalizedError {
    case http(Int, String?)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case let .http(status, message): return message ?? "请求失败（HTTP \(status)）"
        case .invalidResponse: return "服务器响应格式异常"
        }
    }
}

/// Shared by the app and Widget so their endpoint and response rules stay identical.
public enum ShareRelayProtocol {
    public static let defaultBaseURL = "https://starbase401.top/api/drift"

    public static func baseURL(_ configured: String) -> String {
        var value = configured.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { value = defaultBaseURL }
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        while value.hasSuffix("/sync") {
            value = String(value.dropLast(5)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        return value
    }

    public static func serverMessage(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = object["error"] as? String,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return message
    }

    @discardableResult
    public static func checkResponse(_ data: Data, _ response: URLResponse) throws -> HTTPURLResponse {
        guard let http = response as? HTTPURLResponse else { throw RelayResponseError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            throw RelayResponseError.http(http.statusCode, serverMessage(data))
        }
        return http
    }

    public static func schedule(_ data: Data) throws -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["courses"] is [Any], let text = String(data: data, encoding: .utf8) else {
            throw RelayResponseError.invalidResponse
        }
        return text
    }

    public static func message(_ error: Error) -> String {
        if let network = error as? URLError {
            switch network.code {
            case .timedOut: return "中转服务器暂不可达（连接超时）"
            case .cannotFindHost, .dnsLookupFailed: return "中转服务器暂不可达（域名解析失败）"
            case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
                 .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid,
                 .clientCertificateRejected, .clientCertificateRequired:
                return "中转服务器暂不可达（TLS 安全连接失败）"
            case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet:
                return "中转服务器暂不可达（网络连接失败）"
            default: return network.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
