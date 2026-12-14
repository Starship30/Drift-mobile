import Foundation
import Security
import zlib

public enum WidgetDataSource: String {
    case appGroup = "App Group"
    case keychain = "共享 Keychain"
    case widgetConfig = "小组件同步码"
    case none = "未同步"
}

/// Compact compressed payload written by the main app and automatically read by WidgetKit
/// via shared Keychain when sideload signers strip or rewrite App Groups.
public struct WidgetSyncPayload: Codable {
    public let semesterStartYMD: String
    public let semesterCode: String
    public let courses: [CourseRule]
    public let periods: [PeriodTime]
    public let exams: [ExamItem]
    public let utility: UtilitySnapshot?
    public let electricThreshold: Double?
    public let waterThreshold: Double?
    public let liquidGlassEnabled: Bool
    public let widgetBgDimAlpha: Double
    public let bgBlurRadius: Double
    public let shareApiBaseUrl: String
    public let updatedAtMillis: Int64

    public init(
        semesterStartYMD: String,
        semesterCode: String,
        courses: [CourseRule],
        periods: [PeriodTime],
        exams: [ExamItem],
        utility: UtilitySnapshot? = nil,
        electricThreshold: Double? = nil,
        waterThreshold: Double? = nil,
        liquidGlassEnabled: Bool,
        widgetBgDimAlpha: Double,
        bgBlurRadius: Double,
        shareApiBaseUrl: String,
        updatedAtMillis: Int64
    ) {
        self.semesterStartYMD = semesterStartYMD
        self.semesterCode = semesterCode
        self.courses = courses
        self.periods = periods
        self.exams = exams
        self.utility = utility
        self.electricThreshold = electricThreshold
        self.waterThreshold = waterThreshold
        self.liquidGlassEnabled = liquidGlassEnabled
        self.widgetBgDimAlpha = widgetBgDimAlpha
        self.bgBlurRadius = bgBlurRadius
        self.shareApiBaseUrl = shareApiBaseUrl
        self.updatedAtMillis = updatedAtMillis
    }

    public func toParsedSchedule() -> ParsedSchedule {
        let start = (try? ScheduleParser.parseAndAlignMonday(semesterStartYMD))
            ?? ScheduleParser.alignToMonday(Date())
        let periodMap = Dictionary(uniqueKeysWithValues: periods.map { ($0.number, $0) })
        let mergedPeriods = PeriodTime.defaultCollegePeriods.merging(periodMap) { _, new in new }
        return ParsedSchedule(
            semesterStart: start,
            courses: courses,
            periods: mergedPeriods,
            ranges: [],
            lastSyncTimeMillis: updatedAtMillis,
            semesterCode: semesterCode
        )
    }

    public func toExamSnapshot() -> ExamSnapshot {
        ExamSnapshot(semesterId: semesterCode, exams: exams, updatedAtMillis: updatedAtMillis)
    }
}

public final class WidgetSyncKeychain {
    public static let shared = WidgetSyncKeychain()

    private let service = "com.drift.schedule.widgetsync"
    private let account = "widget_sync_payload_v1"
    public let detectedAccessGroup: String?

    private init() {
        self.detectedAccessGroup = Self.discoverPublicKeychainAccessGroup()
    }

    private static func discoverPublicKeychainAccessGroup() -> String? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let text = String(data: raw, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>") else {
            return nil
        }
        let xml = String(text[start.lowerBound..<end.upperBound])
        guard let data = xml.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["keychain-access-groups"] as? [String] else {
            return nil
        }
        // Prefer the first non-wildcard explicit shared group
        return groups.first { !$0.isEmpty && !$0.contains("*") }
    }

    private func baseQuery(useAccessGroup: Bool) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if useAccessGroup, let group = detectedAccessGroup {
            q[kSecAttrAccessGroup as String] = group
        }
        return q
    }

    @discardableResult
    public func save(_ payload: WidgetSyncPayload) -> Bool {
        guard let rawJson = try? JSONEncoder().encode(payload) else { return false }
        let compressed = (try? (rawJson as NSData).compressed(using: .zlib) as Data) ?? rawJson

        // Try explicit access group first if present; fall back to default shared group on errSecMissingEntitlement
        if detectedAccessGroup != nil {
            if writeData(compressed, useAccessGroup: true) {
                return true
            }
        }
        return writeData(compressed, useAccessGroup: false)
    }

    private func writeData(_ data: Data, useAccessGroup: Bool) -> Bool {
        let query = baseQuery(useAccessGroup: useAccessGroup)
        SecItemDelete(query as CFDictionary)
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        return status == errSecSuccess
    }

    public func load() -> WidgetSyncPayload? {
        if detectedAccessGroup != nil, let p = readData(useAccessGroup: true) {
            return p
        }
        return readData(useAccessGroup: false)
    }

    public var hasPayload: Bool {
        load() != nil
    }

    private func readData(useAccessGroup: Bool) -> WidgetSyncPayload? {
        var query = baseQuery(useAccessGroup: useAccessGroup)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let stored = result as? Data else { return nil }
        let raw = (try? (stored as NSData).decompressed(using: .zlib) as Data) ?? stored
        return try? JSONDecoder().decode(WidgetSyncPayload.self, from: raw)
    }
}

/// Lightweight decoder usable inside WidgetKit extensions for Priority #3:
/// decodes `DRIFT1:` offline tokens or fetches an 8-char Cloudflare Worker sync code.
public enum WidgetSyncCodeResolver {
    private static let offlinePrefix = "DRIFT1:"

    public static func resolve(input: String, baseUrl: String) async throws -> ParsedSchedule? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix(offlinePrefix) {
            guard let json = decodeDriftToken(trimmed) else { return nil }
            return parseScheduleWithEmbeddedOverrides(json)
        }

        let upper = trimmed.uppercased()
        let isSyncId = upper.range(of: #"^[A-HJ-NP-Z2-9]{8}$"#, options: .regularExpression) != nil
        guard isSyncId else { return nil }

        let cleanBase = ShareRelayProtocol.baseURL(baseUrl)
        guard cleanBase.hasPrefix("https://"),
              let url = URL(string: "\(cleanBase)/sync/\(upper)") else {
            return nil
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, resp) = try await URLSession.shared.data(for: req)
        try ShareRelayProtocol.checkResponse(data, resp)
        let text = try ShareRelayProtocol.schedule(data)
        guard let schedule = parseScheduleWithEmbeddedOverrides(text) else { throw RelayResponseError.invalidResponse }
        return schedule
    }

    private static func parseScheduleWithEmbeddedOverrides(_ rawJson: String) -> ParsedSchedule? {
        guard let base = try? ScheduleParser.parseScheduleJson(rawJson) else { return nil }
        if let data = rawJson.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ovRaw = obj["overrides"],
           let ovData = try? JSONSerialization.data(withJSONObject: ovRaw),
           let overrides = try? JSONDecoder().decode([ScheduleOverride].self, from: ovData) {
            return ScheduleOverrideEngine.apply(overrides: overrides, to: base)
        }
        return base
    }

    private static func decodeDriftToken(_ token: String) -> String? {
        var payload = String(token.dropFirst(offlinePrefix.count))
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = payload.count % 4
        if rem == 2 { payload += "==" }
        else if rem == 3 { payload += "=" }
        guard let compressed = Data(base64Encoded: payload),
              let decompressed = gzipDecompress(compressed) else {
            return nil
        }
        return String(data: decompressed, encoding: .utf8)
    }

    private static func gzipDecompress(_ data: Data) -> Data? {
        guard !data.isEmpty else { return Data() }
        var stream = z_stream()
        guard inflateInit2_(&stream, MAX_WBITS + 32, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            return nil
        }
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
                if produced > 0 { output.append(buffer, count: produced) }
            } while status == Z_OK
            return status == Z_STREAM_END
        }
        return ok ? output : nil
    }
}
