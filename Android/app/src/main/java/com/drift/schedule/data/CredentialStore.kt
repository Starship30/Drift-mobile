package com.drift.schedule.data

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

data class AccountCredentials(
    val username: String,
    val password: String,
    val mobile: String,
    val semesterStartDate: String,
    val hasActiveToken: Boolean
) {
    val hasPasswordCredentials: Boolean
        get() = username.isNotBlank() && password.isNotBlank()

    val isConfigured: Boolean
        get() = hasPasswordCredentials || hasActiveToken
}

class CredentialStore(context: Context) {

    internal val appContext: Context = context.applicationContext
    private val prefs: SharedPreferences = createEncryptedPrefs(appContext)

    var username: String
        get() = prefs.getString(KEY_USERNAME, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_USERNAME, value).apply()

    var password: String
        get() = prefs.getString(KEY_PASSWORD, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_PASSWORD, value).apply()

    var mobile: String
        get() = prefs.getString(KEY_MOBILE, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_MOBILE, value).apply()

    var semesterStartDate: String
        get() = prefs.getString(KEY_START_DATE, ScheduleParser.DEFAULT_SEMESTER_START)
            .orEmpty()
            .ifBlank { ScheduleParser.DEFAULT_SEMESTER_START }
        set(value) = prefs.edit().putString(KEY_START_DATE, value).apply()

    var idToken: String
        get() = prefs.getString(KEY_ID_TOKEN, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_ID_TOKEN, value).apply()

    var refreshToken: String
        get() = prefs.getString(KEY_REFRESH_TOKEN, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_REFRESH_TOKEN, value).apply()

    var sessionToken: String
        get() = prefs.getString(KEY_TOKEN, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_TOKEN, value).apply()

    var bootstrapSecret: String
        get() = prefs.getString(KEY_BOOTSTRAP, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_BOOTSTRAP, value).apply()

    var authBlocked: Boolean
        get() = prefs.getBoolean(KEY_AUTH_BLOCKED, false)
        set(value) = prefs.edit().putBoolean(KEY_AUTH_BLOCKED, value).apply()

    var webVpnTicket: String
        get() = prefs.getString(KEY_WEBVPN_TICKET, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_WEBVPN_TICKET, value).apply()

    var webVpnRoute: String
        get() = prefs.getString(KEY_WEBVPN_ROUTE, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_WEBVPN_ROUTE, value).apply()

    var webVpnRefresh: String
        get() = prefs.getString(KEY_WEBVPN_REFRESH, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_WEBVPN_REFRESH, value).apply()

    var myShareSyncId: String
        get() = prefs.getString(KEY_MY_SHARE_SYNC_ID, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_MY_SHARE_SYNC_ID, value).apply()

    var myShareWriteToken: String
        get() = prefs.getString(KEY_MY_SHARE_WRITE_TOKEN, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_MY_SHARE_WRITE_TOKEN, value).apply()

    fun clearMyShareSyncCredentials() {
        prefs.edit()
            .remove(KEY_MY_SHARE_SYNC_ID)
            .remove(KEY_MY_SHARE_WRITE_TOKEN)
            .apply()
    }

    fun hasWebVpnSession(): Boolean = webVpnTicket.isNotBlank()

    fun buildWebVpnCookieHeader(): String {
        val parts = mutableListOf<String>()
        if (webVpnTicket.isNotBlank()) parts.add("wengine_vpn_ticketwebvpn_hstc_edu_cn=$webVpnTicket")
        if (webVpnRoute.isNotBlank()) parts.add("route=$webVpnRoute")
        if (webVpnRefresh.isNotBlank()) parts.add("refresh=$webVpnRefresh")
        return parts.joinToString("; ")
    }

    fun clearWebVpnSession() {
        prefs.edit()
            .remove(KEY_WEBVPN_TICKET)
            .remove(KEY_WEBVPN_ROUTE)
            .remove(KEY_WEBVPN_REFRESH)
            .apply()
    }

    /**
     * Clears all CAS/WebVPN persisted cookies, expired tickets, session tokens,
     * and legacy cached login/callback URL keys while strictly preserving saved
     * username, password, mobile, semesterStartDate, and share sync credentials.
     */
    fun clearCasSessionArtifacts(clearTokens: Boolean = false) {
        val editor = prefs.edit()
            .remove(KEY_WEBVPN_TICKET)
            .remove(KEY_WEBVPN_ROUTE)
            .remove(KEY_WEBVPN_REFRESH)
            .remove(KEY_TOKEN)
            .remove(KEY_BOOTSTRAP)
            .remove(KEY_LEGACY_CAS_COOKIES)
            .remove(KEY_LEGACY_CAS_TICKET)
            .remove(KEY_LEGACY_CAS_LOGIN_URL)
            .remove(KEY_LEGACY_CAS_CALLBACK_URL)
            .remove(KEY_LEGACY_ROUTING_COOKIE)
            .putBoolean(KEY_AUTH_BLOCKED, false)
        if (clearTokens || !SchoolSyncClient.isJwtValid(idToken)) {
            editor.remove(KEY_ID_TOKEN)
            editor.remove(KEY_REFRESH_TOKEN)
        }
        editor.apply()
    }

    fun getCredentials(): AccountCredentials = AccountCredentials(
        username = username,
        password = password,
        mobile = mobile,
        semesterStartDate = semesterStartDate,
        hasActiveToken = idToken.isNotBlank()
    )

    fun saveAccount(newUsername: String, newPassword: String, newStartDate: String) {
        val effectivePassword = if (newPassword.isNotEmpty()) {
            newPassword
        } else if (newUsername == username) {
            password
        } else {
            ""
        }
        prefs.edit()
            .putString(KEY_USERNAME, newUsername)
            .putString(KEY_PASSWORD, effectivePassword)
            .putString(KEY_START_DATE, newStartDate)
            .remove(KEY_ID_TOKEN)
            .remove(KEY_REFRESH_TOKEN)
            .remove(KEY_TOKEN)
            .putBoolean(KEY_AUTH_BLOCKED, false)
            .apply()
    }

    fun saveTokenSession(newUsername: String, newIdToken: String, newRefreshToken: String) {
        prefs.edit()
            .putString(KEY_USERNAME, newUsername.trim())
            .remove(KEY_PASSWORD)
            .putString(KEY_ID_TOKEN, newIdToken)
            .putString(KEY_REFRESH_TOKEN, newRefreshToken)
            .remove(KEY_TOKEN)
            .putBoolean(KEY_AUTH_BLOCKED, false)
            .apply()
    }

    fun saveSmsSession(newMobile: String, newIdToken: String, newRefreshToken: String) {
        prefs.edit()
            .putString(KEY_MOBILE, newMobile.trim())
            .remove(KEY_PASSWORD)
            .putString(KEY_ID_TOKEN, newIdToken)
            .putString(KEY_REFRESH_TOKEN, newRefreshToken)
            .remove(KEY_TOKEN)
            .putBoolean(KEY_AUTH_BLOCKED, false)
            .apply()
    }

    fun clearAll() {
        prefs.edit().clear().apply()
    }

    private companion object {
        private const val PREFS_NAME = "drift_schedule_secure_prefs"
        private const val KEY_USERNAME = "username"
        private const val KEY_PASSWORD = "password"
        private const val KEY_MOBILE = "mobile"
        private const val KEY_START_DATE = "semester_start_date"
        private const val KEY_ID_TOKEN = "id_token"
        private const val KEY_REFRESH_TOKEN = "refresh_token"
        private const val KEY_TOKEN = "token"
        private const val KEY_BOOTSTRAP = "bootstrap_secret"
        private const val KEY_AUTH_BLOCKED = "auth_blocked"
        private const val KEY_WEBVPN_TICKET = "webvpn_ticket"
        private const val KEY_WEBVPN_ROUTE = "webvpn_route"
        private const val KEY_WEBVPN_REFRESH = "webvpn_refresh"
        private const val KEY_MY_SHARE_SYNC_ID = "my_share_sync_id"
        private const val KEY_MY_SHARE_WRITE_TOKEN = "my_share_write_token"
        private const val KEY_LEGACY_CAS_COOKIES = "cas_cookies"
        private const val KEY_LEGACY_CAS_TICKET = "cas_ticket"
        private const val KEY_LEGACY_CAS_LOGIN_URL = "cas_login_url"
        private const val KEY_LEGACY_CAS_CALLBACK_URL = "cas_callback_url"
        private const val KEY_LEGACY_ROUTING_COOKIE = "routing_cookie"

        fun createEncryptedPrefs(context: Context): SharedPreferences {
            return runCatching {
                val masterKey = MasterKey.Builder(context)
                    .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                    .build()
                EncryptedSharedPreferences.create(
                    context,
                    PREFS_NAME,
                    masterKey,
                    EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                    EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
                )
            }.getOrElse {
                context.getSharedPreferences("${PREFS_NAME}_fallback", Context.MODE_PRIVATE)
            }
        }
    }
}
