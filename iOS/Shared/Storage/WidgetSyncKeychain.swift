import Foundation
import Security
import zlib

public enum WidgetDataSource: String, Codable {
    case appGroup = "App Group"
    case keychain = "共享 Keychain"
    case widgetConfig = "小组件同步码"
    case none = "未同步"

    public var heartbeatKey: String {
        switch self {
        case .appGroup: return "app_group"
        case .keychain: return "keychain"
        case .widgetConfig: return "widget_config"
        case .none: return "none"
        }
    }
}

/// Lightweight heartbeat written by WidgetKit extensions on every `getTimeline` run
/// so the main app's About screen can verify actual cross-process widget connectivity.
public struct WidgetHeartbeat: Codable {
    public let timestampMillis: Int64
    public let widgetKind: String
    public let resolvedGroupId: String
    public let isSharedGroup: Bool
    public let dataSource: String
    public let keychainAccessGroup: String
    public let keychainStatus: Int32
    public let lastError: String?

    public init(
        timestampMillis: Int64,
        widgetKind: String,
        resolvedGroupId: String,
        isSharedGroup: Bool,
        dataSource: String,
        keychainAccessGroup: String,
        keychainStatus: Int32,
        lastError: String?
    ) {
        self.timestampMillis = timestampMillis
        self.widgetKind = widgetKind
        self.resolvedGroupId = resolvedGroupId
        self.isSharedGroup = isSharedGroup
        self.dataSource = dataSource
        self.keychainAccessGroup = keychainAccessGroup
        self.keychainStatus = keychainStatus
        self.lastError = lastError
    }
}

public struct KeychainReadResult {
    public let payload: WidgetSyncPayload?
    public let status: OSStatus
    public let usedAccessGroup: String?
    public let decodeError: String?

    public init(payload: WidgetSyncPayload?, status: OSStatus, usedAccessGroup: String?, decodeError: String? = nil) {
        self.payload = payload
        self.status = status
        self.usedAccessGroup = usedAccessGroup
        self.decodeError = decodeError
    }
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
    public let widgetTransparentEnabled: Bool?
    public let widgetBgOpacity: Double?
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
        widgetTransparentEnabled: Bool? = nil,
        widgetBgOpacity: Double? = nil,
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
        self.widgetTransparentEnabled = widgetTransparentEnabled
        self.widgetBgOpacity = widgetBgOpacity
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
    private let heartbeatAccount = "widget_heartbeat_v1"
    public let detectedAccessGroup: String?

    private let statusLock = NSLock()
    private var _lastWriteStatus: OSStatus = errSecSuccess
    private var _lastReadStatus: OSStatus = errSecItemNotFound

    public var lastWriteStatus: OSStatus {
        statusLock.lock(); defer { statusLock.unlock() }
        return _lastWriteStatus
    }

    public var lastReadStatus: OSStatus {
        statusLock.lock(); defer { statusLock.unlock() }
        return _lastReadStatus
    }

    private init() {
        self.detectedAccessGroup = Self.discoverSharedKeychainAccessGroup()
    }

    /// Resolves a shared `kSecAttrAccessGroup` usable by both the main app and `.appex`:
    /// 1. First explicit non-wildcard entry in `keychain-access-groups`.
    /// 2. If only a wildcard entry (`<TeamID>.*`) or team prefix exists, constructs
    ///    `<TeamID>.com.drift.schedule.shared` so both main app and extension target the exact same group
    ///    instead of falling back to separate private per-bundle groups.
    private static func discoverSharedKeychainAccessGroup() -> String? {
        var provisionURLs: [URL] = []
        if let own = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            provisionURLs.append(own)
        }
        // When running inside PlugIns/*.appex, also inspect the host .app's embedded.mobileprovision
        if Bundle.main.bundleURL.pathExtension == "appex" {
            let parentApp = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            let parentProvision = parentApp.appendingPathComponent("embedded.mobileprovision")
            if FileManager.default.fileExists(atPath: parentProvision.path) {
                provisionURLs.append(parentProvision)
            }
        }

        var wildcardTeamPrefix: String?
        var fallbackTeamId: String?

        for url in provisionURLs {
            guard let entitlements = parseProvisionEntitlements(at: url) else { continue }
            if let groups = entitlements["keychain-access-groups"] as? [String] {
                if let explicit = groups.first(where: {
                    !$0.isEmpty && !$0.contains("*") && $0 != "com.apple.token" && !$0.hasPrefix("com.apple.")
                }) {
                    return explicit
                }
                if wildcardTeamPrefix == nil,
                   let wild = groups.first(where: { $0.hasSuffix(".*") && $0.count > 2 }) {
                    wildcardTeamPrefix = String(wild.dropLast(2))
                }
            }
            if fallbackTeamId == nil {
                if let team = entitlements["com.apple.developer.team-identifier"] as? String, !team.isEmpty {
                    fallbackTeamId = team
                } else if let appId = entitlements["application-identifier"] as? String,
                          let dotIdx = appId.firstIndex(of: ".") {
                    let prefix = String(appId[..<dotIdx])
                    if !prefix.isEmpty { fallbackTeamId = prefix }
                }
            }
        }

        if let prefix = wildcardTeamPrefix ?? fallbackTeamId, !prefix.isEmpty {
            return "\(prefix).com.drift.schedule.shared"
        }
        return nil
    }

    private static func parseProvisionEntitlements(at url: URL) -> [String: Any]? {
        guard let raw = try? Data(contentsOf: url),
              let text = String(data: raw, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>") else {
            return nil
        }
        let xml = String(text[start.lowerBound..<end.upperBound])
        guard let data = xml.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else {
            return nil
        }
        return entitlements
    }

    private func baseQuery(account: String, useAccessGroup: Bool) -> [String: Any] {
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
    public func save(_ payload: WidgetSyncPayload) -> OSStatus {
        guard let rawJson = try? JSONEncoder().encode(payload) else {
            setLastWriteStatus(errSecParam)
            return errSecParam
        }
        let compressed = (try? (rawJson as NSData).compressed(using: .zlib) as Data) ?? rawJson
        let status = writeRawData(compressed, account: account)
        setLastWriteStatus(status)
        return status
    }

    @discardableResult
    public func saveHeartbeat(_ heartbeat: WidgetHeartbeat) -> OSStatus {
        guard let rawJson = try? JSONEncoder().encode(heartbeat) else { return errSecParam }
        return writeRawData(rawJson, account: heartbeatAccount)
    }

    public func loadHeartbeat() -> WidgetHeartbeat? {
        let res = readRawData(account: heartbeatAccount)
        guard res.status == errSecSuccess, let data = res.data else { return nil }
        return try? JSONDecoder().decode(WidgetHeartbeat.self, from: data)
    }

    private func writeRawData(_ data: Data, account: String) -> OSStatus {
        var lastStatus: OSStatus = errSecItemNotFound
        if detectedAccessGroup != nil {
            let status = writeData(data, account: account, useAccessGroup: true)
            if status == errSecSuccess {
                return status
            }
            lastStatus = status
        }
        let fallbackStatus = writeData(data, account: account, useAccessGroup: false)
        return fallbackStatus == errSecSuccess ? fallbackStatus : (lastStatus != errSecItemNotFound ? lastStatus : fallbackStatus)
    }

    private func writeData(_ data: Data, account: String, useAccessGroup: Bool) -> OSStatus {
        let query = baseQuery(account: account, useAccessGroup: useAccessGroup)
        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return errSecSuccess
        }
        if addStatus == errSecDuplicateItem {
            let updateAttrs: [String: Any] = [
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            ]
            let updateStatus = SecItemUpdate(query as CFDictionary, updateAttrs as CFDictionary)
            if updateStatus == errSecSuccess {
                return errSecSuccess
            }
            // If accessibility attribute transition prevented in-place update, delete and re-add cleanly
            SecItemDelete(query as CFDictionary)
            return SecItemAdd(addQuery as CFDictionary, nil)
        }
        return addStatus
    }

    public func loadDetailed() -> KeychainReadResult {
        let rawRes = readRawData(account: account)
        setLastReadStatus(rawRes.status)
        guard rawRes.status == errSecSuccess, let stored = rawRes.data else {
            return KeychainReadResult(payload: nil, status: rawRes.status, usedAccessGroup: rawRes.usedGroup, decodeError: nil)
        }
        let raw = (try? (stored as NSData).decompressed(using: .zlib) as Data) ?? stored
        do {
            let decoded = try JSONDecoder().decode(WidgetSyncPayload.self, from: raw)
            return KeychainReadResult(payload: decoded, status: errSecSuccess, usedAccessGroup: rawRes.usedGroup, decodeError: nil)
        } catch {
            return KeychainReadResult(payload: nil, status: errSecDecode, usedAccessGroup: rawRes.usedGroup, decodeError: "decode_err")
        }
    }

    public func load() -> WidgetSyncPayload? {
        loadDetailed().payload
    }

    public var hasPayload: Bool {
        loadDetailed().payload != nil
    }

    private func readRawData(account: String) -> (data: Data?, status: OSStatus, usedGroup: String?) {
        var sharedStatus: OSStatus = errSecItemNotFound
        if let group = detectedAccessGroup {
            let res = queryData(account: account, useAccessGroup: true)
            if res.status == errSecSuccess, let data = res.data {
                return (data, errSecSuccess, group)
            }
            sharedStatus = res.status
        }
        let fallback = queryData(account: account, useAccessGroup: false)
        if fallback.status == errSecSuccess, let data = fallback.data {
            return (data, errSecSuccess, nil)
        }
        let reportedStatus = (detectedAccessGroup != nil && sharedStatus != errSecItemNotFound) ? sharedStatus : fallback.status
        return (nil, reportedStatus, detectedAccessGroup)
    }

    private func queryData(account: String, useAccessGroup: Bool) -> (data: Data?, status: OSStatus) {
        var query = baseQuery(account: account, useAccessGroup: useAccessGroup)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (result as? Data, status)
    }

    private func setLastWriteStatus(_ status: OSStatus) {
        statusLock.lock(); defer { statusLock.unlock() }
        _lastWriteStatus = status
    }

    private func setLastReadStatus(_ status: OSStatus) {
        statusLock.lock(); defer { statusLock.unlock() }
        _lastReadStatus = status
    }

    public static func shortStatusLabel(_ status: OSStatus) -> String {
        switch status {
        case errSecSuccess: return "ok"
        case errSecItemNotFound: return "no_item(-25300)"
        case errSecMissingEntitlement: return "no_ent(-34018)"
        case errSecInteractionNotAllowed: return "locked(-25308)"
        case errSecDecode: return "decode_err"
        default: return "err(\(status))"
        }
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
        req.timeoutInterval = 2.5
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
