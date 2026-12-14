import Foundation
import zlib

public enum ShareCodeResult: Sendable {
    case shortCode(code: String, expiresInSeconds: Int, syncCode: String = "", status: String = "pending")
    case offlineToken(token: String, reason: String)
}

public struct RedeemInviteResult: Sendable {
    public let syncCode: String
    public let status: String
    public let partnerScheduleJson: String
    public let partnerUpdatedAt: Int64
}

public enum PartnerSyncFetchResult: Sendable {
    case updated(rawJson: String, updatedAt: Int64)
    case pending(syncCode: String)
    case notModified
    case stopped
    case error(message: String)
}

/// Complete iOS port of Android's `ScheduleShareClient.kt`:
/// - Cloudflare Worker HTTPS relay (`POST/GET /share`, `PUT/GET /sync/:syncId`)
/// - Pure local offline `DRIFT1:` Gzip + URL-safe Base64 token (100% compatible with Android GZIP streams)
public enum ScheduleShareClient {
    public static let offlinePrefix = "DRIFT1:"
    private static let maxUploadBytes = 200 * 1024
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    public static func isShortCode(_ input: String) -> Bool {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return s.range(of: #"^[A-HJ-NP-Z2-9]{6}$"#, options: .regularExpression) != nil
    }

    public static func isSyncId(_ input: String) -> Bool {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return s.range(of: #"^[A-HJ-NP-Z2-9]{8}$"#, options: .regularExpression) != nil
    }

    public static func isOfflineToken(_ input: String) -> Bool {
        input.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(offlinePrefix)
    }

    public static func generateSyncId() -> String {
        String((0..<8).map { _ in alphabet[Int.random(in: 0..<alphabet.count)] })
    }

    public static func generateWriteToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    public static func encodeLocalToken(_ rawJson: String) -> String {
        let rawData = Data(rawJson.utf8)
        let compressed = gzipCompress(rawData) ?? rawData
        let b64 = compressed.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "\(offlinePrefix)\(b64)"
    }

    public static func decodeLocalToken(_ token: String) throws -> String {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(offlinePrefix) else {
            throw SyncError(code: "share", message: "无效的离线课表口令格式（须以 DRIFT1: 开头）")
        }
        var payload = String(trimmed.dropFirst(offlinePrefix.count))
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = payload.count % 4
        if rem == 2 { payload += "==" }
        else if rem == 3 { payload += "=" }
        guard let compressed = Data(base64Encoded: payload) else {
            throw SyncError(code: "share", message: "离线口令 Base64 解码失败")
        }
        guard let decompressed = gzipDecompress(compressed),
              let text = String(data: decompressed, encoding: .utf8) else {
            throw SyncError(code: "share", message: "离线口令 Gzip 解压失败")
        }
        return text
    }

    public static func createShareCode(
        rawJson: String,
        configuredBaseUrl: String,
        deviceId: String = ""
    ) async -> ShareCodeResult {
        let baseUrl = ShareRelayProtocol.baseURL(configuredBaseUrl)
        guard baseUrl.hasPrefix("https://"), let url = URL(string: "\(baseUrl)/share") else {
            return .offlineToken(token: encodeLocalToken(rawJson), reason: "未配置中转服务器，已生成纯本地离线压缩口令。")
        }
        let rawData = Data(rawJson.utf8)
        guard rawData.count <= maxUploadBytes else {
            return .offlineToken(token: encodeLocalToken(rawJson), reason: "课表超过 200KB 中转限制，已降级为本地压缩口令。")
        }
        do {
            var bodyData = rawData
            if !deviceId.isEmpty, let schedObj = try? JSONSerialization.jsonObject(with: rawData) {
                let envelope: [String: Any] = ["device_id": deviceId, "schedule": schedObj]
                if let encoded = try? JSONSerialization.data(withJSONObject: envelope) {
                    bodyData = encoded
                }
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = 12
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            if !deviceId.isEmpty {
                req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
            }
            req.httpBody = bodyData
            let (data, resp) = try await URLSession.shared.data(for: req)
            try ShareRelayProtocol.checkResponse(data, resp)
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw RelayResponseError.invalidResponse
            }
            let rawCode = (obj["invite_code"] as? String) ?? (obj["code"] as? String) ?? ""
            let code = rawCode.uppercased()
            guard isShortCode(code) else {
                throw RelayResponseError.invalidResponse
            }
            let httpResp = resp as? HTTPURLResponse
            let rawSync = (obj["sync_code"] as? String)
                ?? (obj["syncId"] as? String)
                ?? httpResp?.value(forHTTPHeaderField: "X-Sync-Code")
                ?? ""
            let syncCode = isSyncId(rawSync) ? rawSync.uppercased() : ""
            let status = (obj["status"] as? String) ?? "pending"
            let ttl = (obj["expiresIn"] as? NSNumber)?.intValue ?? 86400
            return .shortCode(code: code, expiresInSeconds: ttl, syncCode: syncCode, status: status)
        } catch {
            return .offlineToken(token: encodeLocalToken(rawJson), reason: ShareRelayProtocol.message(error) + "，已自动降级为本地压缩口令。")
        }
    }

    public static func redeemShareCode(
        _ code: String,
        myRawJson: String,
        deviceId: String,
        configuredBaseUrl: String
    ) async throws -> RedeemInviteResult {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard isShortCode(clean) else {
            throw SyncError(code: "share", message: "请输入有效的 6 位大写字母/数字邀请码")
        }
        let baseUrl = ShareRelayProtocol.baseURL(configuredBaseUrl)
        guard baseUrl.hasPrefix("https://"), let url = URL(string: "\(baseUrl)/share/\(clean)") else {
            throw SyncError(code: "share", message: "请先配置 Cloudflare Worker 的 HTTPS 中转服务器地址")
        }
        var payload: [String: Any] = [:]
        if !deviceId.isEmpty { payload["device_id"] = deviceId }
        if !myRawJson.isEmpty,
           let myData = myRawJson.data(using: .utf8),
           myData.count <= maxUploadBytes,
           let myObj = try? JSONSerialization.jsonObject(with: myData) {
            payload["schedule"] = myObj
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if !deviceId.isEmpty {
            req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw SyncError(code: "share", message: ShareRelayProtocol.message(error)) }

        if let http = resp as? HTTPURLResponse, http.statusCode == 405 {
            let legacyJson = try await fetchByShortCode(clean, configuredBaseUrl: configuredBaseUrl)
            return RedeemInviteResult(
                syncCode: "",
                status: "legacy",
                partnerScheduleJson: legacyJson,
                partnerUpdatedAt: Int64(Date().timeIntervalSince1970 * 1000)
            )
        }

        try ShareRelayProtocol.checkResponse(data, resp)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RelayResponseError.invalidResponse
        }
        let partnerJson: String
        if let partnerObj = obj["partner_schedule"],
           let partnerData = try? JSONSerialization.data(withJSONObject: partnerObj) {
            partnerJson = try ShareRelayProtocol.schedule(partnerData)
        } else {
            partnerJson = try ShareRelayProtocol.schedule(data)
        }
        let httpResp = resp as? HTTPURLResponse
        let rawSync = (obj["sync_code"] as? String)
            ?? (obj["syncId"] as? String)
            ?? httpResp?.value(forHTTPHeaderField: "X-Sync-Code")
            ?? ""
        let syncCode = isSyncId(rawSync) ? rawSync.uppercased() : ""
        let status = (obj["status"] as? String) ?? "paired"
        let updatedAt = (obj["partner_updated_at"] as? NSNumber)?.int64Value
            ?? (obj["updatedAt"] as? NSNumber)?.int64Value
            ?? httpResp?.value(forHTTPHeaderField: "X-Updated-At").flatMap(Int64.init)
            ?? Int64(Date().timeIntervalSince1970 * 1000)
        return RedeemInviteResult(
            syncCode: syncCode,
            status: status,
            partnerScheduleJson: partnerJson,
            partnerUpdatedAt: updatedAt
        )
    }

    public static func fetchByShortCode(_ code: String, configuredBaseUrl: String) async throws -> String {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard isShortCode(clean) else {
            throw SyncError(code: "share", message: "请输入有效的 6 位大写字母/数字邀请码")
        }
        let baseUrl = ShareRelayProtocol.baseURL(configuredBaseUrl)
        guard baseUrl.hasPrefix("https://"), let url = URL(string: "\(baseUrl)/share/\(clean)") else {
            throw SyncError(code: "share", message: "请先配置 Cloudflare Worker 的 HTTPS 中转服务器地址")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw SyncError(code: "share", message: ShareRelayProtocol.message(error)) }
        try ShareRelayProtocol.checkResponse(data, resp)
        return try ShareRelayProtocol.schedule(data)
    }

    public static func pushSyncSchedule(
        syncId: String,
        writeToken: String,
        rawJson: String,
        configuredBaseUrl: String,
        deviceId: String = ""
    ) async throws -> Int64 {
        let cleanId = syncId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard isSyncId(cleanId) else {
            throw SyncError(code: "share", message: "无效的 8 位同步码")
        }
        guard !deviceId.isEmpty || writeToken.count >= 16 else {
            throw SyncError(code: "share", message: "无效的写入密钥或设备标识")
        }
        let baseUrl = ShareRelayProtocol.baseURL(configuredBaseUrl)
        guard baseUrl.hasPrefix("https://"), let url = URL(string: "\(baseUrl)/sync/\(cleanId)") else {
            throw SyncError(code: "share", message: "请先配置 Cloudflare Worker 的 HTTPS 中转服务器地址")
        }
        let bodyData = Data(rawJson.utf8)
        guard !bodyData.isEmpty && bodyData.count <= maxUploadBytes else {
            throw SyncError(code: "share", message: "课表体积超出 200KB 上限")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.timeoutInterval = 12
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        if writeToken.count >= 16 {
            req.setValue(writeToken, forHTTPHeaderField: "X-Write-Token")
        }
        if !deviceId.isEmpty {
            req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
        }
        req.httpBody = bodyData
        let data: Data
        let resp: URLResponse
        do { (data, resp) = try await URLSession.shared.data(for: req) }
        catch { throw SyncError(code: "share", message: ShareRelayProtocol.message(error)) }
        try ShareRelayProtocol.checkResponse(data, resp)
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ts = (obj["updatedAt"] as? NSNumber)?.int64Value, ts > 0 {
            return ts
        }
        throw RelayResponseError.invalidResponse
    }

    public static func fetchSyncSchedule(
        syncId: String,
        since: Int64,
        configuredBaseUrl: String,
        deviceId: String = ""
    ) async -> PartnerSyncFetchResult {
        let cleanId = syncId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard isSyncId(cleanId) else {
            return .error(message: "无效的 8 位同步码")
        }
        let baseUrl = ShareRelayProtocol.baseURL(configuredBaseUrl)
        var queryItems: [String] = []
        if !deviceId.isEmpty, let enc = deviceId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            queryItems.append("device_id=\(enc)")
        }
        if since > 0 {
            queryItems.append("since=\(since)")
        }
        let urlStr = queryItems.isEmpty
            ? "\(baseUrl)/sync/\(cleanId)"
            : "\(baseUrl)/sync/\(cleanId)?\(queryItems.joined(separator: "&"))"
        guard baseUrl.hasPrefix("https://"), let url = URL(string: urlStr) else {
            return .error(message: "请先配置 Cloudflare Worker 的 HTTPS 中转服务器地址")
        }
        do {
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 12
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if !deviceId.isEmpty {
                req.setValue(deviceId, forHTTPHeaderField: "X-Device-Id")
            }
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                throw RelayResponseError.invalidResponse
            }
            switch http.statusCode {
            case 304: return .notModified
            case 404 where ShareRelayProtocol.serverMessage(data) == "Sync channel not found or stopped": return .stopped
            case 200...299:
                if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   obj["status"] != nil && (obj["partner_schedule"] != nil || obj["sync_code"] != nil) {
                    let status = (obj["status"] as? String) ?? "pending"
                    let partnerUpdatedAt = (obj["partner_updated_at"] as? NSNumber)?.int64Value
                        ?? http.value(forHTTPHeaderField: "X-Updated-At").flatMap(Int64.init)
                        ?? 0
                    if let partnerObj = obj["partner_schedule"], !(partnerObj is NSNull),
                       let partnerData = try? JSONSerialization.data(withJSONObject: partnerObj) {
                        let body = try ShareRelayProtocol.schedule(partnerData)
                        let ts = partnerUpdatedAt > 0 ? partnerUpdatedAt : Int64(Date().timeIntervalSince1970 * 1000)
                        return .updated(rawJson: body, updatedAt: ts)
                    }
                    return status == "pending" ? .pending(syncCode: cleanId) : .notModified
                }
                let body = try ShareRelayProtocol.schedule(data)
                guard let updatedAt = http.value(forHTTPHeaderField: "X-Updated-At").flatMap(Int64.init), updatedAt > 0 else {
                    throw RelayResponseError.invalidResponse
                }
                return .updated(rawJson: body, updatedAt: updatedAt)
            default:
                throw RelayResponseError.http(http.statusCode, ShareRelayProtocol.serverMessage(data))
            }
        } catch {
            return .error(message: ShareRelayProtocol.message(error))
        }
    }

    // MARK: - RFC 1952 Gzip via zlib

    private static func gzipCompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            MAX_WBITS + 16,
            MAX_MEM_LEVEL,
            Z_DEFAULT_STRATEGY,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { deflateEnd(&stream) }

        var output = Data(capacity: max(data.count / 2, 128))
        let chunkSize = 16_384
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let ok: Bool = data.withUnsafeBytes { srcPtr in
            guard let base = srcPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(data.count)

            var status: Int32 = Z_OK
            repeat {
                status = buffer.withUnsafeMutableBytes { dstPtr in
                    guard let dstBase = dstPtr.bindMemory(to: Bytef.self).baseAddress else { return Z_MEM_ERROR }
                    stream.next_out = dstBase
                    stream.avail_out = uInt(chunkSize)
                    return deflate(&stream, Z_FINISH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(buffer, count: produced)
                }
            } while status == Z_OK
            return status == Z_STREAM_END
        }
        return ok ? output : nil
    }

    private static func gzipDecompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            MAX_WBITS + 32,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else { return nil }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: data.count * 3)
        let chunkSize = 16_384
        var buffer = [UInt8](repeating: 0, count: chunkSize)

        let ok: Bool = data.withUnsafeBytes { srcPtr in
            guard let base = srcPtr.bindMemory(to: Bytef.self).baseAddress else { return false }
            stream.next_in = UnsafeMutablePointer<Bytef>(mutating: base)
            stream.avail_in = uInt(data.count)

            var status: Int32 = Z_OK
            repeat {
                status = buffer.withUnsafeMutableBytes { dstPtr in
                    guard let dstBase = dstPtr.bindMemory(to: Bytef.self).baseAddress else { return Z_MEM_ERROR }
                    stream.next_out = dstBase
                    stream.avail_out = uInt(chunkSize)
                    return inflate(&stream, Z_NO_FLUSH)
                }
                let produced = chunkSize - Int(stream.avail_out)
                if produced > 0 {
                    output.append(buffer, count: produced)
                }
                if output.count > 8 * 1024 * 1024 { return false }
            } while status == Z_OK
            return status == Z_STREAM_END
        }
        return ok ? output : nil
    }
}
