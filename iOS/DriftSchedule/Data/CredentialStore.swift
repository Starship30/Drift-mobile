import Foundation
import Security

public struct AccountCredentials: Equatable {
    public let username: String
    public let mobile: String
    public let hasActiveToken: Bool

    public var isConfigured: Bool {
        hasActiveToken || !username.isEmpty || !mobile.isEmpty
    }

    public var displayAccount: String {
        if !username.isEmpty { return username }
        if !mobile.isEmpty { return mobile }
        return "未登录"
    }
}

/// Keychain-backed credential & session store.
/// Persists ONLY tokens and session cookies (NEVER stores plaintext user password on disk).
public final class CredentialStore {
    public static let shared = CredentialStore()

    private let service = "com.drift.schedule.credentials"
    private let lock = NSLock()

    private enum Key: String, CaseIterable {
        case username
        case mobile
        case idToken
        case refreshToken
        case sessionToken
        case bootstrapSecret
        case webVpnTicket
        case webVpnRoute
        case webVpnRefresh
        case myShareSyncId
        case myShareWriteToken
        case authBlocked
    }

    private init() {}

    public var username: String {
        get { readString(.username) }
        set { writeString(newValue.trimmingCharacters(in: .whitespacesAndNewlines), for: .username) }
    }

    public var mobile: String {
        get { readString(.mobile) }
        set { writeString(newValue.trimmingCharacters(in: .whitespacesAndNewlines), for: .mobile) }
    }

    public var idToken: String {
        get { readString(.idToken) }
        set { writeString(newValue, for: .idToken) }
    }

    public var refreshToken: String {
        get { readString(.refreshToken) }
        set { writeString(newValue, for: .refreshToken) }
    }

    public var sessionToken: String {
        get { readString(.sessionToken) }
        set { writeString(newValue, for: .sessionToken) }
    }

    public var bootstrapSecret: String {
        get { readString(.bootstrapSecret) }
        set { writeString(newValue, for: .bootstrapSecret) }
    }

    public var webVpnTicket: String {
        get { readString(.webVpnTicket) }
        set { writeString(newValue, for: .webVpnTicket) }
    }

    public var webVpnRoute: String {
        get { readString(.webVpnRoute) }
        set { writeString(newValue, for: .webVpnRoute) }
    }

    public var webVpnRefresh: String {
        get { readString(.webVpnRefresh) }
        set { writeString(newValue, for: .webVpnRefresh) }
    }

    public var myShareSyncId: String {
        get { readString(.myShareSyncId) }
        set { writeString(newValue, for: .myShareSyncId) }
    }

    public var myShareWriteToken: String {
        get { readString(.myShareWriteToken) }
        set { writeString(newValue, for: .myShareWriteToken) }
    }

    public var authBlocked: Bool {
        get { readString(.authBlocked) == "1" }
        set { writeString(newValue ? "1" : "", for: .authBlocked) }
    }

    public func hasWebVpnSession() -> Bool {
        !webVpnTicket.isEmpty
    }

    public func buildWebVpnCookieHeader() -> String {
        var parts: [String] = []
        let ticket = webVpnTicket
        if !ticket.isEmpty {
            parts.append("wengine_vpn_ticketwebvpn_hstc_edu_cn=\(ticket)")
        }
        let route = webVpnRoute
        if !route.isEmpty {
            parts.append("route=\(route)")
        }
        let refresh = webVpnRefresh
        if !refresh.isEmpty {
            parts.append("refresh=\(refresh)")
        }
        return parts.joined(separator: "; ")
    }

    public func clearWebVpnSession() {
        webVpnTicket = ""
        webVpnRoute = ""
        webVpnRefresh = ""
    }

    public func saveTokenSession(username: String, idToken: String, refreshToken: String) {
        self.username = username
        self.idToken = idToken
        if !refreshToken.isEmpty {
            self.refreshToken = refreshToken
        }
        self.authBlocked = false
    }

    public func saveSmsSession(mobile: String, idToken: String, refreshToken: String) {
        self.mobile = mobile
        self.idToken = idToken
        if !refreshToken.isEmpty {
            self.refreshToken = refreshToken
        }
        self.authBlocked = false
    }

    public func getCredentials() -> AccountCredentials {
        AccountCredentials(
            username: username,
            mobile: mobile,
            hasActiveToken: !idToken.isEmpty
        )
    }

    public func clearAccountSession() {
        username = ""
        mobile = ""
        idToken = ""
        refreshToken = ""
        sessionToken = ""
        authBlocked = false
        clearWebVpnSession()
    }

    // MARK: - Keychain Primitives

    private func readString(_ key: Key) -> String {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }
        return string
    }

    private func writeString(_ value: String, for key: Key) {
        lock.lock()
        defer { lock.unlock() }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue
        ]

        if value.isEmpty {
            SecItemDelete(baseQuery as CFDictionary)
            return
        }

        let data = Data(value.utf8)
        let updateAttrs: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }
}
