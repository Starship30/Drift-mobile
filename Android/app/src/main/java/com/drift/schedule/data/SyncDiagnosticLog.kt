package com.drift.schedule.data

import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.ArrayDeque

/**
 * In-memory privacy-safe diagnostic ring buffer for network sync troubleshooting
 * (schedule direct/WebVPN, SMS OTP, and Smart Energy utility sync).
 * Never stores passwords, raw tokens, cookie values, phone numbers, or student IDs.
 */
object SyncDiagnosticLog {

    private const val MAX_ENTRIES = 100
    private val formatter = DateTimeFormatter.ofPattern("HH:mm:ss")
    private val lock = Any()
    private val entries = ArrayDeque<String>(MAX_ENTRIES)

    fun log(tag: String, message: String) {
        val ts = LocalTime.now().format(formatter)
        val sanitized = sanitize(message)
        synchronized(lock) {
            if (entries.size >= MAX_ENTRIES) {
                entries.removeFirst()
            }
            entries.addLast("[$ts][$tag] $sanitized")
        }
    }

    fun exportText(): String {
        synchronized(lock) {
            if (entries.isEmpty()) return "（暂无同步诊断记录，请先触发一次登录或同步）"
            return entries.joinToString("\n")
        }
    }

    fun clear() {
        synchronized(lock) {
            entries.clear()
        }
    }

    fun sanitizeUrl(url: String): String {
        val base = url.substringBefore("?")
        val query = url.substringAfter("?", "")
        if (query.isEmpty()) return base
        val safeKeys = query.split("&").mapNotNull { part ->
            val k = part.substringBefore("=").trim()
            if (k.isEmpty()) null else "$k=<redacted>"
        }
        return "$base?${safeKeys.joinToString("; ")}"
    }

    fun cookieNamesOnly(setCookies: List<String>): String {
        if (setCookies.isEmpty()) return "none"
        return setCookies.map { it.substringBefore("=").trim() }.distinct().joinToString(",")
    }

    private fun sanitize(input: String): String {
        return input
            .replace(Regex("eyJ[A-Za-z0-9_\\-\\.]{20,}"), "<jwt>")
            .replace(Regex("(password|token|idToken|refreshToken|smscode|mobile|ticket)=[^&\\s]+", RegexOption.IGNORE_CASE), "$1=<redacted>")
            .take(260)
    }
}
