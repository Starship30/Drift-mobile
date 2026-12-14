package com.drift.schedule.data

import android.content.Context
import android.webkit.CookieManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.SocketTimeoutException
import java.net.URLEncoder
import java.net.UnknownHostException
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Base64
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLException

sealed class SyncResult {
    data class Success(val schedule: CachedSchedule, val note: String? = null) : SyncResult()
    data class Failure(val code: String, val message: String) : SyncResult()
}

data class AcademicSyncOutput(
    val exams: ExamSnapshot,
    val gradeResult: GradeSaveResult
)

class SyncException(val code: String, override val message: String) : Exception(message)

class SchoolSyncClient(
    private val credentialStore: CredentialStore,
    private val repository: ScheduleRepository
) {

    private val sessionCookieJar = PersistentSessionCookieJar(credentialStore)

    private val client: OkHttpClient = OkHttpClient.Builder()
        .cookieJar(sessionCookieJar)
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .writeTimeout(12, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

    @Volatile
    private var routingCookie: String = ""

    init {
        migrateAuthCacheIfNeeded(credentialStore.appContext, credentialStore)
    }

    fun clearInMemorySession() {
        routingCookie = ""
        sessionCookieJar.clearAll()
    }

    /**
     * Clears non-CAS session state (e.g. routing cookie & WebVPN/JW cookies) while preserving
     * active CAS (`hscas.hstc.edu.cn`) cookies during an in-flight SMS OTP flow.
     */
    fun clearNonCasSession() {
        routingCookie = ""
        sessionCookieJar.clearAllExceptHost("hscas.hstc.edu.cn")
    }

    /**
     * Self-healing reset triggered on HTTP 405/500 or Spring Boot Whitelabel Error Page:
     * wipes CAS cookies, in-memory routing state, persisted CAS/WebVPN artifacts, and WebView cookies
     * while preserving saved username/password fields.
     */
    fun resetCasSessionForFreshLogin(clearTokens: Boolean = false) {
        routingCookie = ""
        sessionCookieJar.clearAll()
        credentialStore.clearCasSessionArtifacts(clearTokens = clearTokens)
        clearWebViewCookiesSafely()
        SyncDiagnosticLog.log("CAS", "self-heal reset: cleared CAS/WebVPN/WebView cookies (clearTokens=$clearTokens)")
    }

    /**
     * Exchanges username + password purely in memory for CAS idToken/refreshToken,
     * persists ONLY the encrypted session token (NEVER stores the password on disk),
     * and immediately synchronizes the schedule.
     */
    suspend fun loginWithPasswordAndSync(
        username: String,
        password: String,
        onProgress: (String) -> Unit = {}
    ): SyncResult = withContext(Dispatchers.IO) {
        val cleanUser = username.trim()
        if (cleanUser.isBlank() || password.isEmpty()) {
            return@withContext SyncResult.Failure("auth", "请填写学号和密码。")
        }
        val stage = "换取登录凭证(passwordLogin)"
        try {
            onProgress("验证账号并换取凭证")
            val (idToken, refreshToken) = passwordLogin(cleanUser, password)
            credentialStore.saveTokenSession(cleanUser, idToken, refreshToken)
            synchronize(manual = true, onProgress = onProgress)
        } catch (e: SyncException) {
            SyncResult.Failure(e.code, e.message)
        } catch (e: SocketTimeoutException) {
            SyncResult.Failure("timeout", "[$stage] 请求超时，请稍后重试。")
        } catch (e: UnknownHostException) {
            SyncResult.Failure("dns", "[$stage] 无法解析学校认证域名，请检查网络。")
        } catch (e: IOException) {
            SyncResult.Failure("offline", "[$stage] 网络请求失败：${e.message ?: "请检查网络连接"}")
        } catch (e: Exception) {
            SyncResult.Failure("data", "[$stage] 处理异常：${e.message ?: "请重试"}")
        }
    }

    /**
     * SMS OTP Step 1 & 2: initialize session nonce and trigger SMS code delivery.
     * Returns the active nonce required for `loginWithSmsCode`.
     */
    suspend fun requestSmsCode(mobile: String): Result<String> = withContext(Dispatchers.IO) {
        var stage = "短信初始化(smsInit)"
        runCatching {
            val cleanMobile = mobile.trim()
            require(cleanMobile.length == 11 && cleanMobile.all { it.isDigit() }) {
                "请输入有效的 11 位手机号。"
            }

            fun performSmsInitAndSend(): String {
                stage = "短信初始化(smsInit)"
                val initRaw = executeRequest(
                    url = "$AUTH/token/passwordless/smsInit",
                    formBody = null,
                    tokenHeader = "",
                    isAuthEndpoint = true,
                    isAsset = false,
                    httpMethod = "GET",
                    stageLabel = stage
                )
                val initJson = runCatching { JSONObject(initRaw) }.getOrNull()
                    ?: throw SyncException("json", "[$stage] 返回格式异常。")
                if (initJson.optInt("code", -1) != 0) {
                    throw SyncException("auth", "[$stage] ${extractServerMessage(initRaw, "短信登录初始化失败。")}")
                }
                val initDataObj = initJson.optJSONObject("data")
                val initDataStr = (initJson.opt("data") as? String)?.trim().orEmpty()
                val initNonce = initDataObj?.optString("nonce", "").orEmpty()
                    .ifBlank { initJson.optString("nonce", "") }
                    .ifBlank { initDataStr }
                if (initNonce.isBlank()) {
                    throw SyncException("data", "[$stage] 未能获取短信会话校验码。")
                }

                stage = "发送短信验证码(smsSend)"
                val sendQuery = encodeFormOrdered(
                    listOf(
                        "mobile" to cleanMobile,
                        "nonce" to initNonce
                    )
                )
                val sendRaw = executeRequest(
                    url = "$AUTH/token/passwordless/smsSend?$sendQuery",
                    formBody = "{}",
                    tokenHeader = "",
                    isAuthEndpoint = true,
                    isAsset = false,
                    httpMethod = "POST",
                    stageLabel = stage
                )
                val sendJson = runCatching { JSONObject(sendRaw) }.getOrNull()
                    ?: throw SyncException("json", "[$stage] 返回格式异常。")
                if (sendJson.optInt("code", -1) != 0) {
                    throw SyncException("auth", "[$stage] ${extractServerMessage(sendRaw, "发送短信验证码失败。")}")
                }
                val sendData = sendJson.optJSONObject("data")
                val sendDataStr = (sendJson.opt("data") as? String)?.trim().orEmpty()
                if (sendData != null && sendData.has("success") && !sendData.optBoolean("success", true)) {
                    throw SyncException("auth", "[$stage] ${extractServerMessage(sendRaw, "发送短信验证码失败。")}")
                }
                val updatedNonce = sendData?.optString("nonce", "")?.takeIf { it.isNotBlank() }
                    ?: sendJson.optString("nonce", "").takeIf { it.isNotBlank() }
                    ?: sendDataStr.takeIf { it.length >= 8 && !it.contains(" ") }
                    ?: initNonce
                SyncDiagnosticLog.log("CAS", "smsSend ok nonceUpdated=${updatedNonce != initNonce}")
                return updatedNonce
            }

            // Start from a clean CAS session and auto-retry once if a stale session triggers 405/500/Whitelabel
            clearInMemorySession()
            try {
                performSmsInitAndSend()
            } catch (err: SyncException) {
                if (err.code == "session_reset") {
                    SyncDiagnosticLog.log("CAS", "retrying smsInit->smsSend after session self-heal")
                    performSmsInitAndSend()
                } else {
                    throw err
                }
            }
        }
    }

    /**
     * SMS OTP Step 3: verify SMS code, persist encrypted idToken/refreshToken, and immediately sync schedule.
     */
    suspend fun loginWithSmsCode(
        mobile: String,
        smsCode: String,
        nonce: String,
        onProgress: (String) -> Unit = {}
    ): SyncResult = withContext(Dispatchers.IO) {
        val cleanMobile = mobile.trim()
        val cleanCode = smsCode.trim()
        if (cleanMobile.length != 11 || cleanCode.isBlank() || nonce.isBlank()) {
            return@withContext SyncResult.Failure("auth", "请填写手机号并先获取有效短信验证码。")
        }
        val stage = "短信验证码登录(smsLogin)"
        try {
            onProgress("校验短信验证码")
            fun callSmsLogin(codeParamName: String): String {
                val query = encodeFormOrdered(
                    listOf(
                        "mobile" to cleanMobile,
                        codeParamName to cleanCode,
                        "appId" to "APP_ID",
                        "deviceId" to "DEVICE_ID",
                        "osType" to "OS_TYPE",
                        "geo" to "GEO",
                        "nonce" to nonce
                    )
                )
                return executeRequest(
                    url = "$AUTH/token/passwordless/smsLogin?$query",
                    formBody = "{}",
                    tokenHeader = "",
                    isAuthEndpoint = true,
                    isAsset = false,
                    httpMethod = "POST",
                    stageLabel = stage
                )
            }
            val raw = try {
                callSmsLogin("smscode")
            } catch (firstErr: SyncException) {
                if (firstErr.code == "auth") {
                    try {
                        callSmsLogin("smsCode")
                    } catch (_: Exception) {
                        throw firstErr
                    }
                } else {
                    throw firstErr
                }
            }
            val json = runCatching { JSONObject(raw) }.getOrNull()
                ?: throw SyncException("json", "[$stage] 返回格式异常。")
            val data = json.optJSONObject("data")
            val idToken = data?.optString("idToken", "").orEmpty()
            val refreshToken = data?.optString("refreshToken", "").orEmpty()
            if (json.optInt("code", -1) != 0 || !isJwtValid(idToken)) {
                val msg = extractServerMessage(raw, "短信验证码错误或已过期。")
                throw SyncException("auth", "[$stage] $msg")
            }
            credentialStore.saveSmsSession(cleanMobile, idToken, refreshToken)
            synchronize(manual = true, onProgress = onProgress)
        } catch (e: SyncException) {
            if (e.code == "session_reset") {
                SyncResult.Failure("session_reset", "登录会话已失效，已自动清理旧会话缓存，请重新获取短信验证码后登录。")
            } else {
                SyncResult.Failure(e.code, e.message)
            }
        } catch (e: SocketTimeoutException) {
            SyncResult.Failure("timeout", "[$stage] 请求超时，请稍后重试。")
        } catch (e: UnknownHostException) {
            SyncResult.Failure("dns", "[$stage] 无法解析学校认证域名，请检查网络。")
        } catch (e: IOException) {
            SyncResult.Failure("offline", "[$stage] 网络请求失败：${e.message ?: "请检查网络连接"}")
        } catch (e: Exception) {
            SyncResult.Failure("data", "[$stage] 处理异常：${e.message ?: "请重试"}")
        }
    }

    /**
     * Ensures a valid CAS `idToken` is available (reusing cached token or silently refreshing
     * with saved account/password). Used by both schedule sync and Smart Energy utility sync.
     */
    suspend fun ensureValidIdToken(): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val existing = credentialStore.idToken
            if (isJwtValid(existing)) return@runCatching existing
            val creds = credentialStore.getCredentials()
            if (creds.hasPasswordCredentials) {
                val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                credentialStore.idToken = newIdToken
                if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                newIdToken
            } else {
                throw SyncException("auth", "学校登录态已过期，请重新登录学校账号。")
            }
        }
    }

    suspend fun synchronize(
        manual: Boolean = true,
        fullSync: Boolean = false,
        onProgress: (String) -> Unit = {}
    ): SyncResult = withContext(Dispatchers.IO) {
        if (manual) {
            credentialStore.authBlocked = false
        } else if (credentialStore.authBlocked) {
            return@withContext SyncResult.Failure("auth", "登录凭证已暂停自动重试，请在 App 内重新登录。")
        }

        val creds = credentialStore.getCredentials()
        if (!creds.isConfigured) {
            return@withContext SyncResult.Failure("auth", "请先在设置中登录学号或手机号。")
        }

        var currentStage = "准备同步"
        var useWebVpn = false
        try {
            routingCookie = ""

            // Step 1: Ensure a valid CAS idToken (hscas.hstc.edu.cn is reachable from both campus & external networks)
            var activeIdToken = credentialStore.idToken
            if (!isJwtValid(activeIdToken)) {
                if (creds.hasPasswordCredentials) {
                    currentStage = "学校账号登录"
                    onProgress(currentStage)
                    val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                    activeIdToken = newIdToken
                    credentialStore.idToken = newIdToken
                    if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                } else {
                    throw SyncException("auth", "短信登录态已过期，请重新获取验证码登录（或补充学号密码以支持静默续签）。")
                }
            }

            // Step 2: Try Direct campus channel first; silently fall back to WebVPN if unreachable or redirected
            currentStage = "读取教务入口"
            onProgress(currentStage)
            var bootstrap = loadBootstrapSecret(useWebVpn = false)

            var session: Pair<String, String>? = null
            try {
                currentStage = "交换教务凭证（校内直连）"
                onProgress(currentStage)
                session = exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
            } catch (directErr: Exception) {
                if (directErr is SyncException && directErr.code == "session_reset") {
                    resetCasSessionForFreshLogin(clearTokens = true)
                    if (creds.hasPasswordCredentials) {
                        currentStage = "会话异常，自动重新登录"
                        onProgress(currentStage)
                        val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                        activeIdToken = newIdToken
                        credentialStore.idToken = newIdToken
                        if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                        session = exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
                    } else {
                        throw SyncException("auth", "登录会话异常，已自动清理旧缓存，请重新登录校园账号。")
                    }
                } else if (isFallbackableChannelError(directErr)) {
                    useWebVpn = true
                    currentStage = "切换公网 WebVPN 通道"
                    onProgress(currentStage)
                    session = exchangeViaWebVpnWithRetry(activeIdToken, bootstrap) { refreshedBootstrap ->
                        bootstrap = refreshedBootstrap
                    }
                } else if (directErr is SyncException && directErr.code == "auth" && creds.hasPasswordCredentials) {
                    // Cached idToken rejected by jwmobile -> refresh via passwordLogin once
                    currentStage = "重新验证学校账号"
                    onProgress(currentStage)
                    val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                    activeIdToken = newIdToken
                    credentialStore.idToken = newIdToken
                    if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                    session = exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
                } else {
                    throw directErr
                }
            }

            val (token, secretKey) = session
            credentialStore.sessionToken = token

            currentStage = if (useWebVpn) "读取教务业务类型（公网）" else "读取教务业务类型"
            onProgress(currentStage)
            val bizRaw = apiCall(
                path = "/common/get-biz-types",
                params = mapOf("identity" to "0", "token" to token),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val bizArray = JSONArray(bizRaw)
            if (bizArray.length() != 1) {
                throw SyncException("data", "教务业务类型数量不唯一，已取消覆盖本地缓存。")
            }
            val bizId = identifierOf(bizArray.getJSONObject(0).get("id"))

            currentStage = "读取当前学期"
            onProgress(currentStage)
            val semRaw = apiCall(
                path = "/common/get-semester",
                params = mapOf("biz_type_id" to bizId, "token" to token),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val semObj = JSONObject(semRaw)
            val today = LocalDate.now()
            val selectedCandidate = selectActiveSemester(semObj, today)
                ?: throw SyncException("data", "未在教务系统中找到可用的学期信息。")
            val selected = selectedCandidate.raw
            val semesterId = selectedCandidate.id

            val rawStartDate = selectedCandidate.startDate
            val rawEndDate = selectedCandidate.endDate
            var startDate = rawStartDate?.let { ScheduleParser.alignToMonday(it) }
            val queryStart = startDate ?: ScheduleParser.alignToMonday(today.minusWeeks(4))
            val queryEnd = rawEndDate ?: queryStart.plusWeeks(22)

            val spanDays = ChronoUnit.DAYS.between(queryStart, queryEnd)
            if (spanDays < 0 || spanDays >= 378) {
                throw SyncException("data", "学期起止日期范围异常。")
            }

            // Fast sync: when user already has a valid cache for the same semester and fullSync is false,
            // start fetching from current week's Monday through semester end while preserving historical weeks.
            val currentWeekMonday = ScheduleParser.alignToMonday(today)
            val existingCacheForMerge = if (!fullSync && repository.hasUserCache()) {
                runCatching {
                    val existing = repository.loadSchedule()
                    val existingJson = JSONObject(existing.rawJson)
                    val sameSemester = existingJson.optString("semesterId", "") == semesterId ||
                        (existing.schedule.semesterCode.isNotBlank() && existing.schedule.semesterCode == selected.optString("code", ""))
                    if (sameSemester && currentWeekMonday.isAfter(queryStart) && !currentWeekMonday.isAfter(queryEnd)) {
                        existingJson
                    } else null
                }.getOrNull()
            } else null

            val fetchStart = if (existingCacheForMerge != null) currentWeekMonday else queryStart
            val allRows = mutableListOf<JSONObject>()
            var cursor = fetchStart
            while (!cursor.isAfter(queryEnd)) {
                val weekNum = (ChronoUnit.DAYS.between(queryStart, cursor) / 7L).toInt() + 1
                currentStage = if (useWebVpn) "读取第 $weekNum 周课表（公网）" else "读取第 $weekNum 周课表"
                onProgress(currentStage)

                if (cursor != fetchStart) {
                    delay(220L)
                }
                val weekEnd = minOfDate(cursor.plusDays(6), queryEnd)
                val weekRaw = apiCall(
                    path = "/student/course/schedule/get-course-tables",
                    params = mapOf(
                        "biz_type_id" to bizId,
                        "semester_id" to semesterId,
                        "start_date" to cursor.format(DateTimeFormatter.ISO_LOCAL_DATE),
                        "end_date" to weekEnd.format(DateTimeFormatter.ISO_LOCAL_DATE),
                        "token" to token
                    ),
                    signKey = secretKey,
                    useWebVpn = useWebVpn
                )
                val weekRows = JSONArray(weekRaw)
                for (i in 0 until weekRows.length()) {
                    val row = weekRows.getJSONObject(i)
                    val rowDate = ScheduleParser.parseDateOnly(row.getString("date"))
                    if (rowDate.isBefore(cursor) || rowDate.isAfter(weekEnd)) {
                        throw SyncException("data", "返回课程日期超出查询周范围。")
                    }
                    allRows.add(row)
                    if (allRows.size > 10_000) {
                        throw SyncException("data", "返回课程条数超出上限。")
                    }
                }
                cursor = cursor.plusDays(7)
            }

            // Cross-semester / vacation protection: never overwrite valid local cache with an empty schedule
            if (allRows.isEmpty() && repository.hasUserCache()) {
                val existing = repository.loadSchedule()
                if (existing.schedule.courses.isNotEmpty()) {
                    return@withContext SyncResult.Success(
                        schedule = existing,
                        note = "当前学期暂未发布课表（可能处于寒暑假），已保留本地有效课表。"
                    )
                }
            }

            if (startDate == null) {
                startDate = ScheduleParser.inferSemesterMondayFromRows(allRows)
                    ?: ScheduleParser.alignToMonday(today)
            }
            val effectiveStartStr = startDate.format(DateTimeFormatter.ISO_LOCAL_DATE)
            val effectiveEndDate = rawEndDate ?: startDate.plusWeeks(22)
            val effectiveEndStr = effectiveEndDate.format(DateTimeFormatter.ISO_LOCAL_DATE)

            currentStage = "解析并写入本地缓存"
            onProgress(currentStage)

            val normalizedRoot = normalize(
                semesterId = semesterId,
                semesterCode = selected.optString("code", ""),
                startDateStr = effectiveStartStr,
                endDateStr = effectiveEndStr,
                startDate = startDate,
                endDate = effectiveEndDate,
                rows = allRows
            )
            // Merge historical weeks (< currentWeek) from previous cache when running fast sync
            if (existingCacheForMerge != null) {
                val cutoffWeek = (ChronoUnit.DAYS.between(startDate, fetchStart) / 7L).toInt() + 1
                val prevCourses = existingCacheForMerge.optJSONArray("courses")
                val newCourses = normalizedRoot.optJSONArray("courses")
                if (prevCourses != null && newCourses != null && cutoffWeek > 1) {
                    val mergedCourses = JSONArray()
                    for (i in 0 until newCourses.length()) {
                        mergedCourses.put(newCourses.getJSONObject(i))
                    }
                    for (i in 0 until prevCourses.length()) {
                        val oldCourse = prevCourses.optJSONObject(i) ?: continue
                        val oldWeeks = oldCourse.optJSONArray("weeks") ?: continue
                        val keptWeeks = JSONArray()
                        for (j in 0 until oldWeeks.length()) {
                            val w = oldWeeks.optInt(j, -1)
                            if (w in 1 until cutoffWeek) keptWeeks.put(w)
                        }
                        if (keptWeeks.length() > 0) {
                            val copyObj = JSONObject(oldCourse.toString())
                            copyObj.put("weeks", keptWeeks)
                            mergedCourses.put(copyObj)
                        }
                    }
                    normalizedRoot.put("courses", mergedCourses)
                }
            }
            // Keep full semester metadata from get-semester for diagnostics and cross-semester traceability
            normalizedRoot.put("semesterMeta", selected)

            // Preserve existing overrides & periods if a local user cache already exists
            var existingRawOverrides: String? = null
            if (repository.hasUserCache()) {
                val existing = repository.loadSchedule()
                existingRawOverrides = existing.rawOverrides
                val existingJson = runCatching { JSONObject(existing.rawJson) }.getOrNull()
                if (existingJson != null) {
                    if (existingJson.has("overrides")) {
                        normalizedRoot.put("overrides", existingJson.get("overrides"))
                    }
                    if (existingJson.has("periods")) {
                        normalizedRoot.put("periods", existingJson.get("periods"))
                    }
                }
            }
            normalizedRoot.put("lastSyncTime", Instant.now().toString())

            val saved = repository.saveJson(normalizedRoot.toString(), existingRawOverrides)
                .getOrElse { throw SyncException("storage", "写入本地缓存失败：${it.message}") }

            SyncResult.Success(saved)
        } catch (e: SyncException) {
            if (e.code == "auth") {
                credentialStore.authBlocked = true
            }
            SyncResult.Failure(e.code, "[$currentStage] ${e.message}")
        } catch (e: SocketTimeoutException) {
            SyncResult.Failure("timeout", "[$currentStage] 请求超时，请稍后重试。")
        } catch (e: UnknownHostException) {
            SyncResult.Failure("dns", "[$currentStage] 无法解析学校域名，请检查网络连接。")
        } catch (e: SSLException) {
            SyncResult.Failure("tls", "[$currentStage] 安全连接校验失败，请检查设备时间或网络环境。")
        } catch (e: IOException) {
            SyncResult.Failure("offline", "[$currentStage] 网络请求未成功，请检查网络权限与连接。")
        } catch (e: Exception) {
            SyncResult.Failure("data", "[$currentStage] 课表数据校验失败，已保留原本地缓存。")
        }
    }

    /**
     * Synchronizes both Exam Schedule (`get-exam-tasks`) and All-Semester Grades (`get-grades`)
     * by reusing the exact same direct campus + public WebVPN dual-channel session, MD5 signing,
     * and Base64 decoding used by `synchronize()`.
     */
    suspend fun synchronizeAcademic(
        examRepository: ExamRepository,
        gradeRepository: GradeRepository,
        manual: Boolean = true
    ): Result<AcademicSyncOutput> = withContext(Dispatchers.IO) {
        runCatching {
            val creds = credentialStore.getCredentials()
            if (!creds.isConfigured) {
                throw SyncException("auth", "请先在设置中登录校园账号。")
            }
            if (!manual && credentialStore.authBlocked) {
                throw SyncException("auth", "登录凭证已暂停自动重试。")
            }

            var activeIdToken = ensureValidIdToken().getOrThrow()
            var useWebVpn = false
            var bootstrap = loadBootstrapSecret(useWebVpn = false)

            val session: Pair<String, String> = try {
                exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
            } catch (directErr: Exception) {
                if (directErr is SyncException && directErr.code == "session_reset") {
                    resetCasSessionForFreshLogin(clearTokens = true)
                    if (creds.hasPasswordCredentials) {
                        val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                        activeIdToken = newIdToken
                        credentialStore.idToken = newIdToken
                        if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                        exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
                    } else {
                        throw SyncException("auth", "登录会话异常，已自动清理旧缓存，请重新登录校园账号。")
                    }
                } else if (isFallbackableChannelError(directErr)) {
                    useWebVpn = true
                    exchangeViaWebVpnWithRetry(activeIdToken, bootstrap) { refreshed ->
                        bootstrap = refreshed
                    }
                } else if (directErr is SyncException && directErr.code == "auth" && creds.hasPasswordCredentials) {
                    val (newIdToken, newRefresh) = passwordLogin(creds.username, creds.password)
                    activeIdToken = newIdToken
                    credentialStore.idToken = newIdToken
                    if (newRefresh.isNotBlank()) credentialStore.refreshToken = newRefresh
                    exchangeLoginToken(activeIdToken, bootstrap, useWebVpn = false)
                } else {
                    throw directErr
                }
            }

            val (token, secretKey) = session
            credentialStore.sessionToken = token

            val bizRaw = apiCall(
                path = "/common/get-biz-types",
                params = mapOf("identity" to "0", "token" to token),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val bizArray = JSONArray(bizRaw)
            val bizId = identifierOf(bizArray.getJSONObject(0).get("id"))

            val semRaw = apiCall(
                path = "/common/get-semester",
                params = mapOf("biz_type_id" to bizId, "token" to token),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val semObj = JSONObject(semRaw)
            val selectedSemester = selectActiveSemester(semObj, LocalDate.now())
                ?: throw SyncException("data", "未找到当前学期信息。")
            val semesterId = selectedSemester.id

            // 1. Fetch Exam Tasks for active semester
            val examsRaw = apiCall(
                path = "/student/exam/schedule/lesson/get-exam-tasks",
                params = mapOf(
                    "biz_type_id" to bizId,
                    "semester_id" to semesterId,
                    "token" to token
                ),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val examArr = JSONArray(examsRaw)
            val syncedExams = buildList {
                for (i in 0 until examArr.length()) {
                    val o = examArr.optJSONObject(i) ?: continue
                    val taskId = o.opt("exam_task_id")?.toString().orEmpty().trim()
                    val lessonId = o.opt("lesson_id")?.toString().orEmpty().trim()
                    val date = o.optString("date", "").trim()
                    val id = if (taskId.isNotEmpty() && taskId != "null") {
                        "sync_$taskId"
                    } else {
                        "sync_${lessonId}_$date"
                    }
                    add(
                        ExamItem(
                            id = id,
                            courseCode = o.optString("course_code", "").trim(),
                            courseName = o.optString("course_name", "").trim().ifBlank { "未命名考试" },
                            examTypeName = o.optString("exam_type_name", "期末考试").trim().ifBlank { "期末考试" },
                            date = date,
                            timeStart = o.optString("time_start", "").trim(),
                            timeEnd = o.optString("time_end", "").trim(),
                            placeName = o.optString("place_name", "").trim(),
                            seatNo = o.optString("seat_no", "").ifBlank { o.optString("seat_number", "") }.trim(),
                            remark = o.optString("remark", "").trim(),
                            finished = GradeRepository.parseFlexibleBoolean(o, "finished", false),
                            source = ExamItem.SOURCE_SYNC
                        )
                    )
                }
            }
            val mergedExams = examRepository.mergeSyncedExams(semesterId, syncedExams)

            // 2. Fetch All-Semester Grades in a single call
            val gradesRaw = apiCall(
                path = "/student/exam/grade/get-grades",
                params = mapOf(
                    "biz_type_id" to bizId,
                    "kind" to "all",
                    "token" to token
                ),
                signKey = secretKey,
                useWebVpn = useWebVpn
            )
            val gradesObj = JSONObject(gradesRaw)
            val totalCredits = gradesObj.opt("total_credits")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
            val totalGp = gradesObj.opt("total_gp")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
            val semLessonsArr = gradesObj.optJSONArray("semester_lessons") ?: JSONArray()
            val semesters = buildList {
                for (i in 0 until semLessonsArr.length()) {
                    val so = semLessonsArr.optJSONObject(i) ?: continue
                    val semId = so.opt("id")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
                    val semCode = so.optString("code", "").trim()
                    val semCredits = so.opt("semester_credits")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
                    val semGp = so.opt("semester_gp")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
                    val lesArr = so.optJSONArray("lessons") ?: JSONArray()
                    val lessons = buildList {
                        for (j in 0 until lesArr.length()) {
                            val lo = lesArr.optJSONObject(j) ?: continue
                            val creditStr = lo.opt("course_credit")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
                            val gpStr = lo.opt("course_gp")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim()
                            val subArr = lo.optJSONArray("exam_grades") ?: JSONArray()
                            val subs = buildList {
                                for (k in 0 until subArr.length()) {
                                    val sub = subArr.optJSONObject(k) ?: continue
                                    add(
                                        GradeSubItem(
                                            type = sub.optString("type", "").trim(),
                                            scoreText = sub.optString("score_text", "").trim(),
                                            passed = GradeRepository.parseFlexibleBoolean(sub, "passed", true)
                                        )
                                    )
                                }
                            }
                            add(
                                GradeLesson(
                                    id = lo.opt("id")?.toString().orEmpty().takeIf { it != "null" }.orEmpty().trim(),
                                    courseCode = lo.optString("course_code", "").trim(),
                                    courseName = lo.optString("course_name", "").trim(),
                                    credit = creditStr.toDoubleOrNull() ?: 0.0,
                                    creditText = creditStr.ifBlank { "0" },
                                    gp = gpStr.toDoubleOrNull() ?: 0.0,
                                    gpText = gpStr.ifBlank { "0.0" },
                                    scoreText = lo.optString("score_text", "").trim(),
                                    passed = GradeRepository.parseFlexibleBoolean(lo, "passed", true),
                                    courseType = lo.optString("course_type", "").trim(),
                                    subGrades = subs
                                )
                            )
                        }
                    }
                    add(
                        GradeSemester(
                            id = semId,
                            code = semCode.ifBlank { "学期 $semId" },
                            semesterCredits = semCredits,
                            semesterGp = semGp,
                            lessons = lessons
                        )
                    )
                }
            }
            val incomingGrades = GradeSnapshot(
                totalCredits = totalCredits,
                totalGp = totalGp,
                semesters = semesters,
                updatedAtMillis = System.currentTimeMillis()
            )
            val gradeResult = gradeRepository.saveAndDiff(incomingGrades)

            SyncDiagnosticLog.log(
                "Academic",
                "ok vpn=$useWebVpn exams=${syncedExams.size} semesters=${semesters.size} newGrades=${gradeResult.newlyPublished.size}"
            )
            AcademicSyncOutput(exams = mergedExams, gradeResult = gradeResult)
        }
    }

    /**
     * External-network fallback: fetch a standard schedule JSON directly from a custom HTTPS URL.
     */
    suspend fun fetchRemoteJson(url: String): SyncResult = withContext(Dispatchers.IO) {
        val trimmed = url.trim()
        if (!trimmed.startsWith("https://")) {
            return@withContext SyncResult.Failure("data", "远程订阅链接必须以 https:// 开头。")
        }
        try {
            val remoteClient = client.newBuilder()
                .followRedirects(true)
                .followSslRedirects(true)
                .build()
            val req = Request.Builder()
                .url(trimmed)
                .header("Accept", "application/json, text/plain, */*")
                .get()
                .build()
            val rawText = remoteClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) {
                    throw SyncException("http", "远程订阅返回 HTTP ${resp.code}。")
                }
                val text = resp.body?.string().orEmpty()
                if (text.toByteArray(Charsets.UTF_8).size > ScheduleParser.MAX_CACHE_BYTES) {
                    throw SyncException("data", "远程 JSON 文件超出 8 MiB 上限。")
                }
                text
            }
            val parsed = ScheduleParser.parseScheduleJson(rawText)
            if (parsed.courses.isEmpty() && repository.hasUserCache()) {
                val existing = repository.loadSchedule()
                if (existing.schedule.courses.isNotEmpty()) {
                    return@withContext SyncResult.Success(
                        schedule = existing,
                        note = "远程订阅课表为空，已保留本地有效缓存。"
                    )
                }
            }
            val root = JSONObject(rawText)
            if (!root.has("lastSyncTime")) {
                root.put("lastSyncTime", Instant.now().toString())
            }
            val existingRawOverrides = if (repository.hasUserCache()) repository.loadSchedule().rawOverrides else null
            val saved = repository.saveJson(root.toString(), existingRawOverrides)
                .getOrElse { throw SyncException("storage", "保存远程课表失败：${it.message}") }
            SyncResult.Success(saved, note = "已通过远程订阅更新课表（${saved.schedule.courses.size} 组课程）。")
        } catch (e: SyncException) {
            SyncResult.Failure(e.code, e.message)
        } catch (e: SocketTimeoutException) {
            SyncResult.Failure("timeout", "远程订阅连接超时。")
        } catch (e: UnknownHostException) {
            SyncResult.Failure("dns", "无法解析远程订阅域名。")
        } catch (e: SSLException) {
            SyncResult.Failure("tls", "远程订阅 HTTPS 证书校验失败。")
        } catch (e: IOException) {
            SyncResult.Failure("offline", "无法连接远程订阅地址。")
        } catch (e: Exception) {
            SyncResult.Failure("data", "远程 JSON 格式校验失败：${e.message ?: "无效格式"}")
        }
    }

    private fun isFallbackableChannelError(error: Exception): Boolean {
        return when (error) {
            is IOException -> true
            is SyncException -> error.code in setOf("redirect", "timeout", "dns", "offline", "gateway", "tls", "http")
            else -> false
        }
    }

    private fun exchangeViaWebVpnWithRetry(
        idToken: String,
        initialBootstrap: String,
        onBootstrapUpdated: (String) -> Unit
    ): Pair<String, String> {
        ensureWebVpnSession(idToken, forceRefresh = !credentialStore.hasWebVpnSession())
        val vpnBootstrap = loadBootstrapSecret(useWebVpn = true).ifBlank { initialBootstrap }
        onBootstrapUpdated(vpnBootstrap)
        return try {
            exchangeLoginToken(idToken, vpnBootstrap, useWebVpn = true)
        } catch (err: Exception) {
            // If cached WebVPN ticket expired, re-exchange ticket once and retry
            if (err is SyncException && err.code in setOf("redirect", "auth", "json", "http")) {
                ensureWebVpnSession(idToken, forceRefresh = true)
                exchangeLoginToken(idToken, vpnBootstrap, useWebVpn = true)
            } else {
                throw err
            }
        }
    }

    /**
     * Ensures a valid WebVPN session cookie is cached (used by both schedule sync and utility sync
     * when campus services redirect to `webvpn.hstc.edu.cn` on external networks).
     */
    fun ensureWebVpnCookie(idToken: String, forceRefresh: Boolean = false) {
        ensureWebVpnSession(idToken, forceRefresh = forceRefresh)
    }

    /**
     * Exchanges CAS idToken at the WebVPN entry URL to obtain persistent
     * `wengine_vpn_ticketwebvpn_hstc_edu_cn`, `route`, and `refresh` cookies.
     * Redirects are disabled so 302 responses are intercepted and every Set-Cookie is captured.
     */
    private fun ensureWebVpnSession(idToken: String, forceRefresh: Boolean) {
        if (!forceRefresh && credentialStore.hasWebVpnSession()) return
        if (forceRefresh) {
            credentialStore.clearWebVpnSession()
            sessionCookieJar.clearHost("webvpn.hstc.edu.cn")
        }

        val query = encodeFormOrdered(
            listOf(
                "redirectURI" to "/student/course-table",
                "token" to idToken
            )
        )
        var currentUrl = "$WEBVPN_API/super/app/index?$query"
        var lastCode = 0
        var lastDetail = ""
        var hop = 0
        var keepGoing = true
        var triedCasLoginEntry = false

        while (hop < 10 && keepGoing) {
            SyncDiagnosticLog.log("WebVPN", "hop=$hop GET ${SyncDiagnosticLog.sanitizeUrl(currentUrl)}")
            val reqBuilder = Request.Builder()
                .url(currentUrl)
                .header(
                    "Accept",
                    "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/wxpic,image/webp,image/apng,*/*;q=0.8"
                )
                .header("Accept-Language", "zh-CN")
                .header("User-Agent", USER_AGENT)
                .header("Referer", WECHAT_REFERER)
                .get()

            if (currentUrl.startsWith(WEBVPN_HOST)) {
                val existingCookie = credentialStore.buildWebVpnCookieHeader()
                if (existingCookie.isNotEmpty()) {
                    reqBuilder.header("Cookie", existingCookie)
                }
            }

            client.newCall(reqBuilder.build()).execute().use { response ->
                lastCode = response.code
                val setCookies = response.headers("Set-Cookie")
                val location = response.header("Location").orEmpty().trim()
                val body = if (lastCode !in 300..399) {
                    runCatching { response.body?.string().orEmpty() }.getOrDefault("")
                } else {
                    ""
                }
                val bodyHint = if (body.isNotBlank()) {
                    val safeHint = if (isHtmlErrorBody(body)) {
                        if (body.contains("Whitelabel Error Page", ignoreCase = true)) "Whitelabel Error Page" else "<html-page>"
                    } else {
                        extractServerMessage(body).take(120)
                    }
                    if (safeHint.isNotBlank()) " body=$safeHint" else ""
                } else ""
                SyncDiagnosticLog.log(
                    "WebVPN",
                    "hop=$hop -> HTTP $lastCode cookies=[${SyncDiagnosticLog.cookieNamesOnly(setCookies)}] loc=${SyncDiagnosticLog.sanitizeUrl(location)}$bodyHint"
                )
                if (isCorruptedCasSessionResponse(lastCode, body)) {
                    resetCasSessionForFreshLogin(clearTokens = false)
                    throw SyncException("session_reset", "公网通道会话异常（HTTP $lastCode），已自动清理旧会话缓存。")
                }
                rememberWebVpnCookies(setCookies)
                val nextResolved = if (lastCode in 300..399 && location.isNotEmpty()) {
                    response.request.url.resolve(location)?.toString() ?: location
                } else {
                    ""
                }
                val redirectingToAuth = nextResolved.isNotEmpty() &&
                    (nextResolved.startsWith(AUTH) || isLoginRedirect(nextResolved))
                val authenticatedOnWebVpn = credentialStore.hasWebVpnSession() && (
                    (lastCode == 200 && currentUrl.startsWith(WEBVPN_HOST) && !isLoginRedirect(currentUrl)) ||
                        (lastCode in 300..399 && !redirectingToAuth && nextResolved.startsWith(WEBVPN_HOST) &&
                            (nextResolved.contains("/https/") || nextResolved.contains("/app-web/") || nextResolved == "$WEBVPN_HOST/"))
                    )
                if (authenticatedOnWebVpn) {
                    SyncDiagnosticLog.log("WebVPN", "ticket authenticated on hop=$hop")
                    return
                }
                lastDetail = extractServerMessage(body, location.take(80))
                if (lastCode in 300..399 && nextResolved.isNotEmpty()) {
                    var nextUrl = nextResolved
                    // If WebVPN redirects to CAS login (direct or proxied via WebVPN), inject idToken for seamless SSO ticket exchange
                    if (nextUrl.contains("/cas/login") && !nextUrl.contains("idToken=")) {
                        val sep = if (nextUrl.contains("?")) "&" else "?"
                        nextUrl = "$nextUrl${sep}idToken=${URLEncoder.encode(idToken, "UTF-8")}"
                    }
                    currentUrl = nextUrl
                } else if (!triedCasLoginEntry) {
                    // Some WebVPN portals serve a 200 login page at /login and only trigger CAS SSO via /login?cas_login=true
                    triedCasLoginEntry = true
                    currentUrl = "$WEBVPN_HOST/login?cas_login=true"
                } else {
                    keepGoing = false
                }
            }
            hop++
        }

        if (!credentialStore.hasWebVpnSession()) {
            val detailSuffix = if (lastDetail.isNotBlank()) "：$lastDetail" else ""
            throw SyncException("auth", "公网 WebVPN 换票未获取到会话凭证（HTTP $lastCode）$detailSuffix")
        }
    }

    private fun rememberWebVpnCookies(setCookies: List<String>) {
        for (header in setCookies) {
            val pair = header.substringBefore(";").trim()
            val eqIdx = pair.indexOf('=')
            if (eqIdx <= 0) continue
            val name = pair.substring(0, eqIdx).trim()
            val value = pair.substring(eqIdx + 1).trim()
            if (value.length > 4096) continue
            when (name) {
                "wengine_vpn_ticketwebvpn_hstc_edu_cn" -> if (value.isNotEmpty()) credentialStore.webVpnTicket = value
                "route" -> if (value.isNotEmpty()) credentialStore.webVpnRoute = value
                "refresh" -> if (value.isNotEmpty()) credentialStore.webVpnRefresh = value
            }
        }
    }

    private fun loadBootstrapSecret(useWebVpn: Boolean): String {
        var value = credentialStore.bootstrapSecret.ifBlank { PUBLIC_BOOTSTRAP_SECRET }
        try {
            val url = if (useWebVpn) "$WEBVPN_JW_PREFIX/app-web/main.js" else "$JW/app-web/main.js"
            val script = executeRequest(
                url = url,
                formBody = null,
                tokenHeader = "",
                isAuthEndpoint = false,
                isAsset = true
            )
            val match = BOOTSTRAP_REGEX.find(script)
            val extracted = match?.groupValues?.getOrNull(1).orEmpty()
            if (extracted.isNotBlank()) {
                value = extracted
                credentialStore.bootstrapSecret = extracted
            }
        } catch (_: Exception) {
            // Fallback silently to cached or public bootstrap constant
        }
        return value
    }

    private fun passwordLogin(username: String, password: String): Pair<String, String> {
        fun executePasswordLoginOnce(): Pair<String, String> {
            val query = encodeFormOrdered(
                listOf(
                    "username" to username,
                    "password" to password,
                    "appId" to "APP_ID",
                    "deviceId" to "DEVICE_ID",
                    "osType" to "OS_TYPE",
                    "geo" to "GEO"
                )
            )
            val raw = executeRequest(
                url = "$AUTH/token/password/passwordLogin?$query",
                formBody = "{}",
                tokenHeader = "",
                isAuthEndpoint = true,
                isAsset = false,
                httpMethod = "POST",
                stageLabel = "账号密码登录(passwordLogin)"
            )
            val json = runCatching { JSONObject(raw) }.getOrNull()
                ?: throw SyncException("json", "登录接口未返回有效 JSON。")
            val code = json.optInt("code", -1)
            val data = json.optJSONObject("data")
            val idToken = data?.optString("idToken", "").orEmpty()
            val refreshToken = data?.optString("refreshToken", "").orEmpty()
            if (code != 0 || !isJwtValid(idToken)) {
                val serverMsg = extractServerMessage(raw, "学校拒绝了登录凭证，请检查学号、密码或验证要求。")
                throw SyncException("auth", serverMsg)
            }
            return idToken to refreshToken
        }

        return try {
            executePasswordLoginOnce()
        } catch (err: SyncException) {
            if (err.code == "session_reset") {
                resetCasSessionForFreshLogin(clearTokens = true)
                SyncDiagnosticLog.log("CAS", "retrying passwordLogin once after session self-heal")
                try {
                    executePasswordLoginOnce()
                } catch (retryErr: SyncException) {
                    if (retryErr.code == "session_reset") {
                        throw SyncException("auth", "学校认证服务返回异常，已自动重置登录会话，请稍后重试。")
                    }
                    throw retryErr
                }
            } else {
                throw err
            }
        }
    }

    private fun exchangeLoginToken(
        idToken: String,
        bootstrapSecret: String,
        useWebVpn: Boolean
    ): Pair<String, String> {
        val raw = apiCall(
            path = "/super/app/login-token",
            params = mapOf("userToken" to idToken),
            signKey = bootstrapSecret,
            isAuthentication = true,
            useWebVpn = useWebVpn
        )
        val obj = JSONObject(raw)
        val identity = obj.optString("cur_identity", "")
        val loginStatus = obj.optString("login_status", "")
        val token = obj.optString("token", "")
        val secret = obj.optString("secret", "")
        if (identity != "0" || loginStatus != "true" || token.isBlank() || secret.isBlank() ||
            token.contains('\r') || token.contains('\n')
        ) {
            throw SyncException("auth", "教务系统登录态交换失败。")
        }
        return token to secret
    }

    private fun apiCall(
        path: String,
        params: Map<String, String>,
        signKey: String,
        isAuthentication: Boolean = false,
        useWebVpn: Boolean = false
    ): String {
        val signed = signParams(params, signKey)
        val body = encodeForm(signed)
        val url = if (useWebVpn) "$WEBVPN_API$path?$WEBVPN_QUERY_FLAG" else "$API$path"
        val raw = executeRequest(
            url = url,
            formBody = body,
            tokenHeader = params["token"].orEmpty(),
            isAuthEndpoint = isAuthentication,
            isAsset = false
        )
        val envelope = runCatching { JSONObject(raw) }.getOrNull()
            ?: throw SyncException("json", "接口返回内容不是预期 JSON。")
        val errCode = envelope.optString("err_code", "")
        if (errCode != "00000") {
            throw SyncException(
                if (isAuthentication) "auth" else "data",
                "教务接口返回异常码：$errCode"
            )
        }
        val businessData = envelope.optString("business_data", "")
        return decodeBase64Utf8(businessData)
    }

    private fun executeRequest(
        url: String,
        formBody: String?,
        tokenHeader: String,
        isAuthEndpoint: Boolean,
        isAsset: Boolean,
        httpMethod: String = if (isAsset) "GET" else "POST",
        stageLabel: String = ""
    ): String {
        val isCasHost = url.startsWith("$AUTH/")
        val isWebVpnHost = url.startsWith("$WEBVPN_HOST/")
        require(isCasHost || isWebVpnHost || url.startsWith("$JW/")) { "非受信任域名" }

        var targetUrl = url
        var redirects = 0
        var retries = 0

        while (true) {
            val builder = Request.Builder()
                .url(targetUrl)
                .header(
                    "Accept",
                    when {
                        isCasHost -> "application/json"
                        isAsset -> "*/*"
                        else -> "application/json, text/plain, */*"
                    }
                )
                .header("Accept-Language", "zh-CN")
                .header("User-Agent", if (isCasHost) CAS_USER_AGENT else USER_AGENT)

            when {
                isCasHost -> {
                    builder.header("Referer", WECHAT_REFERER)
                    builder.header("xweb_xhr", "1")
                    builder.header("Sec-Fetch-Site", "cross-site")
                    builder.header("Sec-Fetch-Mode", "cors")
                    builder.header("Sec-Fetch-Dest", "empty")
                    if (httpMethod == "GET") {
                        builder.header("Content-Type", "application/x-www-form-urlencoded")
                    }
                }
                isWebVpnHost -> {
                    builder.header("Origin", WEBVPN_HOST)
                    builder.header("Referer", "$WEBVPN_JW_PREFIX/app-web/")
                    if (tokenHeader.isNotEmpty()) {
                        builder.header("token", tokenHeader)
                    }
                    val cookies = buildList {
                        val vpnCookie = credentialStore.buildWebVpnCookieHeader()
                        if (vpnCookie.isNotEmpty()) add(vpnCookie)
                        if (routingCookie.isNotEmpty()) add("SVRNAME=$routingCookie")
                    }.joinToString("; ")
                    if (cookies.isNotEmpty()) {
                        builder.header("Cookie", cookies)
                    }
                }
                else -> {
                    builder.header("Origin", JW)
                    builder.header("Referer", "$JW/app-web/")
                    if (tokenHeader.isNotEmpty()) {
                        builder.header("token", tokenHeader)
                    }
                    if (routingCookie.isNotEmpty()) {
                        builder.header("Cookie", "SVRNAME=$routingCookie")
                    }
                }
            }

            if (httpMethod == "GET") {
                builder.get()
            } else {
                // Pass ByteArray so OkHttp sends exact `Content-Type: application/x-www-form-urlencoded`
                val rawBytes = (formBody ?: "").toByteArray(Charsets.UTF_8)
                builder.post(rawBytes.toRequestBody(FORM_MEDIA_TYPE))
            }

            client.newCall(builder.build()).execute().use { response ->
                val status = response.code
                val setCookies = response.headers("Set-Cookie")
                val isRoutineWeekFetch = status == 200 && targetUrl.contains("/student/course/schedule/get-course-tables")
                if (!isRoutineWeekFetch && (status != 200 || isWebVpnHost || isCasHost)) {
                    val loc = response.header("Location").orEmpty()
                    SyncDiagnosticLog.log(
                        if (isWebVpnHost) "WebVPN" else if (isCasHost) "CAS" else "JW",
                        "$httpMethod ${SyncDiagnosticLog.sanitizeUrl(targetUrl)} -> HTTP $status" +
                            (if (setCookies.isNotEmpty()) " cookies=[${SyncDiagnosticLog.cookieNamesOnly(setCookies)}]" else "") +
                            (if (loc.isNotEmpty()) " loc=${SyncDiagnosticLog.sanitizeUrl(loc)}" else "")
                    )
                }
                if (isWebVpnHost) {
                    rememberWebVpnCookies(setCookies)
                    rememberRoutingCookie(setCookies)
                } else if (!isCasHost) {
                    rememberRoutingCookie(setCookies)
                }

                if (status in 300..399) {
                    val location = response.header("Location").orEmpty()
                    if (isAsset && redirects < 3) {
                        val next = resolveSameOriginAssetRedirect(targetUrl, location)
                        if (next != null) {
                            targetUrl = next
                            redirects++
                            return@use
                        }
                    }
                    if (!isAsset && isAuthEndpoint && !(!isWebVpnHost && location.startsWith("$WEBVPN_HOST/")) && isLoginRedirect(location)) {
                        throw SyncException("auth", prefixStage(stageLabel, "登录态已失效，需重新验证。"))
                    }
                    throw SyncException("redirect", prefixStage(stageLabel, "学校接口返回了跳转（HTTP $status），已中止发送凭证。"))
                }

                if (status in RETRYABLE_CODES && !isCasHost && !isAuthEndpoint && retries < 2) {
                    retries++
                    Thread.sleep(600L * retries)
                    return@use
                }

                val text = response.body?.string().orEmpty()
                if (isCorruptedCasSessionResponse(status, text)) {
                    val isWhitelabel = text.contains("Whitelabel Error Page", ignoreCase = true)
                    SyncDiagnosticLog.log(
                        if (isWebVpnHost) "WebVPN" else if (isCasHost) "CAS" else "JW",
                        "ERR HTTP $status whitelabel=$isWhitelabel -> triggering session self-heal"
                    )
                    resetCasSessionForFreshLogin(clearTokens = false)
                    throw SyncException(
                        "session_reset",
                        prefixStage(stageLabel, "登录会话异常（HTTP $status），已自动清理旧会话缓存并重置登录流程。")
                    )
                }
                if (status != 200) {
                    val safeDetail = if (isHtmlErrorBody(text)) "<html-error-page>" else extractServerMessage(text).take(140)
                    SyncDiagnosticLog.log(
                        if (isWebVpnHost) "WebVPN" else if (isCasHost) "CAS" else "JW",
                        "ERR HTTP $status detail=$safeDetail"
                    )
                }
                if (status == 401 || status == 403 || (isCasHost && status in 400..499 && status != 429)) {
                    val serverMsg = extractServerMessage(text)
                    val detail = if (serverMsg.isNotBlank()) "：$serverMsg" else ""
                    throw SyncException("auth", prefixStage(stageLabel, "鉴权被拒绝（HTTP $status）$detail"))
                }
                if (status >= 500 || status == 429) {
                    val serverMsg = extractServerMessage(text)
                    val detail = if (serverMsg.isNotBlank()) "：$serverMsg" else ""
                    throw SyncException("gateway", prefixStage(stageLabel, "学校网关暂时不可用（HTTP $status）$detail"))
                }
                if (status == 408) {
                    throw SyncException("timeout", prefixStage(stageLabel, "请求超时（HTTP 408）。"))
                }
                if (status != 200) {
                    val serverMsg = extractServerMessage(text)
                    val detail = if (serverMsg.isNotBlank()) "：$serverMsg" else ""
                    throw SyncException("http", prefixStage(stageLabel, "非预期 HTTP 状态：$status$detail"))
                }

                if (text.toByteArray(Charsets.UTF_8).size > ScheduleParser.MAX_CACHE_BYTES) {
                    throw SyncException("data", prefixStage(stageLabel, "接口响应体积超出限制。"))
                }
                return text
            }
        }
    }

    private fun prefixStage(stage: String, message: String): String {
        return if (stage.isNotBlank()) "[$stage] $message" else message
    }

    private fun isCorruptedCasSessionResponse(status: Int, body: String): Boolean {
        if (status == 405 || status == 500) return true
        if (body.contains("Whitelabel Error Page", ignoreCase = true)) return true
        return false
    }

    private fun isHtmlErrorBody(body: String): Boolean {
        val trimmed = body.trimStart()
        return trimmed.contains("Whitelabel Error Page", ignoreCase = true) ||
            trimmed.startsWith("<!DOCTYPE html", ignoreCase = true) ||
            trimmed.startsWith("<html", ignoreCase = true) ||
            trimmed.contains("<body", ignoreCase = true)
    }

    private fun extractServerMessage(rawBody: String, fallback: String = ""): String {
        val trimmed = rawBody.trim()
        if (trimmed.isBlank()) return fallback
        if (isHtmlErrorBody(trimmed)) return fallback
        val json = runCatching { JSONObject(trimmed) }.getOrNull()
        if (json != null) {
            val codePart = when {
                json.has("code") && !json.isNull("code") -> "code=${json.opt("code")}"
                json.has("err_code") && !json.isNull("err_code") -> "err_code=${json.opt("err_code")}"
                else -> ""
            }
            val dataObj = json.optJSONObject("data")
            val msgCandidates = listOfNotNull(
                dataObj?.optString("message", "")?.trim(),
                dataObj?.optString("msg", "")?.trim(),
                json.optString("message", "").trim(),
                json.optString("msg", "").trim(),
                json.optString("err_msg", "").trim(),
                json.optString("error_description", "").trim(),
                json.optString("error", "").trim()
            ).firstOrNull { it.isNotBlank() && it != "null" }.orEmpty()

            if (msgCandidates.isNotBlank()) {
                return if (codePart.isNotBlank()) "$codePart, $msgCandidates" else msgCandidates
            }
            return trimmed.take(160)
        }
        val plain = trimmed.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
        return plain.take(160).ifBlank { fallback }
    }

    private fun normalize(
        semesterId: String,
        semesterCode: String,
        startDateStr: String,
        endDateStr: String,
        startDate: LocalDate,
        endDate: LocalDate,
        rows: List<JSONObject>
    ): JSONObject {
        data class CourseKey(
            val lessonId: String,
            val courseCode: String,
            val name: String,
            val weekday: Int,
            val startSection: Int,
            val endSection: Int,
            val rooms: List<String>,
            val teachers: List<String>
        )

        val groups = linkedMapOf<CourseKey, MutableSet<Int>>()
        val sectionTimes = linkedMapOf<Pair<Int, Int>, Pair<String, String>>()

        for (row in rows) {
            val date = ScheduleParser.parseDateOnly(row.getString("date"))
            if (date.isBefore(startDate) || date.isAfter(endDate)) {
                throw SyncException("data", "课程日期超出学期范围。")
            }
            val startSec = row.getInt("start_unit")
            val endSec = row.getInt("end_unit")
            require(startSec in 1..30 && endSec in startSec..30)
            val startTime = row.getString("start_time")
            val endTime = row.getString("end_time")
            require(ScheduleParser.parseMinutes(endTime) > ScheduleParser.parseMinutes(startTime))

            val timeKey = startSec to endSec
            val existingTime = sectionTimes[timeKey]
            if (existingTime != null && existingTime != (startTime to endTime)) {
                throw SyncException("data", "同一节次范围出现冲突作息时间。")
            }
            sectionTimes[timeKey] = startTime to endTime

            val key = CourseKey(
                lessonId = identifierOf(row.get("lesson_id")),
                courseCode = row.get("course_code").toString(),
                name = row.getString("course_name"),
                weekday = date.dayOfWeek.value,
                startSection = startSec,
                endSection = endSec,
                rooms = extractNames(row.optJSONArray("rooms")),
                teachers = extractNames(row.optJSONArray("teachers"))
            )
            val weekNum = (ChronoUnit.DAYS.between(startDate, date) / 7L).toInt() + 1
            groups.getOrPut(key) { sortedSetOf() }.add(weekNum)
        }

        val coursesArray = JSONArray()
        for ((k, weekSet) in groups) {
            coursesArray.put(
                JSONObject().apply {
                    put("lessonId", k.lessonId)
                    put("courseCode", k.courseCode)
                    put("name", k.name)
                    put("weekday", k.weekday)
                    put("startSection", k.startSection)
                    put("endSection", k.endSection)
                    put("rooms", JSONArray(k.rooms))
                    put("teachers", JSONArray(k.teachers))
                    put("weeks", JSONArray(weekSet.sorted()))
                }
            )
        }

        val sectionTimesArray = JSONArray()
        sectionTimes.entries
            .sortedWith(compareBy({ it.key.first }, { it.key.second }))
            .forEach { (sec, times) ->
                sectionTimesArray.put(
                    JSONObject().apply {
                        put("startSection", sec.first)
                        put("endSection", sec.second)
                        put("startTime", times.first)
                        put("endTime", times.second)
                    }
                )
            }

        return JSONObject().apply {
            put("semesterId", semesterId)
            put("semesterCode", semesterCode)
            put("semesterStartDate", startDateStr)
            put("semesterEndDate", endDateStr)
            put("coverage", JSONObject().put("complete", true))
            put("courses", coursesArray)
            put("sectionTimes", sectionTimesArray)
            put("overrides", JSONObject())
        }
    }

    private fun rememberRoutingCookie(setCookies: List<String>) {
        for (header in setCookies) {
            val firstPart = header.substringBefore(";").trim()
            if (firstPart.startsWith("SVRNAME=")) {
                val value = firstPart.removePrefix("SVRNAME=")
                if (value.length <= 4096 && value.all { it.code in 0x21..0x7E && it != ';' && it != ',' && it != '\\' && it != '"' }) {
                    routingCookie = value
                }
            }
        }
    }

    private fun resolveSameOriginAssetRedirect(currentUrl: String, location: String): String? {
        if (location.isBlank() || location.any { it.isWhitespace() || it == '\\' }) return null
        val target = when {
            location.startsWith("//") -> "https:$location"
            location.startsWith("http://") || location.startsWith("https://") -> location
            location.startsWith("/") -> "$JW$location"
            else -> {
                val base = currentUrl.substringBefore('?').substringBefore('#')
                if (location.startsWith("?")) base + location
                else base.substringBeforeLast('/') + "/" + location
            }
        }
        return if (target.startsWith("$JW/")) target else null
    }

    private fun isLoginRedirect(location: String): Boolean {
        val lower = location.lowercase()
        return lower.contains("/cas/login") ||
            lower.contains("/token/login") ||
            lower.contains("/authserver/login") ||
            Regex("""/login(?:[/?#]|$)""").containsMatchIn(lower)
    }

    private fun extractNames(arr: JSONArray?): List<String> {
        if (arr == null) return emptyList()
        val set = sortedSetOf<String>()
        for (i in 0 until arr.length()) {
            val name = arr.optJSONObject(i)?.optString("name", "").orEmpty()
            if (name.isNotEmpty()) set.add(name)
        }
        return set.toList()
    }

    private fun identifierOf(value: Any?): String {
        return when (value) {
            is String -> if (value.isNotEmpty()) value else throw SyncException("data", "空标识字段")
            is Number -> value.toLong().toString()
            else -> throw SyncException("data", "无效标识字段")
        }
    }

    private fun minOfDate(a: LocalDate, b: LocalDate): LocalDate = if (a.isBefore(b)) a else b

    private data class SemesterCandidate(
        val id: String,
        val raw: JSONObject,
        val startDate: LocalDate?,
        val endDate: LocalDate?,
        val isMarkedCurrent: Boolean
    )

    private fun selectActiveSemester(semObj: JSONObject, today: LocalDate): SemesterCandidate? {
        val curId = runCatching { identifierOf(semObj.opt("cur_semester_id")) }.getOrNull()
        val arr = semObj.optJSONArray("semesters") ?: return null
        val candidates = mutableListOf<SemesterCandidate>()
        for (i in 0 until arr.length()) {
            val item = arr.optJSONObject(i) ?: continue
            val id = runCatching { identifierOf(item.opt("id")) }.getOrNull() ?: continue
            val start = extractDateField(item, "start_date", "startDate", "begin_date", "beginDate")
            val end = extractDateField(item, "end_date", "endDate")
            val markedCurrent = (curId != null && id == curId) ||
                item.optBoolean("current", false) ||
                item.optBoolean("is_current", false) ||
                item.optBoolean("isCurrent", false)
            candidates.add(SemesterCandidate(id, item, start, end, markedCurrent))
        }
        if (candidates.isEmpty()) return null

        // 1. Prefer a semester containing today's date (tie-break by markedCurrent)
        val containingToday = candidates.filter { c ->
            c.startDate != null && c.endDate != null && !today.isBefore(c.startDate) && !today.isAfter(c.endDate)
        }
        if (containingToday.isNotEmpty()) {
            return containingToday.firstOrNull { it.isMarkedCurrent } ?: containingToday.last()
        }

        // 2. Otherwise prefer the semester explicitly marked current by the school API
        candidates.firstOrNull { it.isMarkedCurrent }?.let { return it }

        // 3. Vacation fallback: most recent semester that has already started, else nearest upcoming
        val pastOrStarted = candidates.filter { it.startDate != null && !it.startDate.isAfter(today) }
            .maxByOrNull { it.startDate!! }
        if (pastOrStarted != null) return pastOrStarted

        return candidates.filter { it.startDate != null }.minByOrNull { it.startDate!! } ?: candidates.last()
    }

    private fun extractDateField(obj: JSONObject, vararg keys: String): LocalDate? {
        for (k in keys) {
            if (obj.has(k) && !obj.isNull(k)) {
                val raw = obj.optString(k, "").trim().take(10)
                val parsed = runCatching { ScheduleParser.parseDateOnly(raw) }.getOrNull()
                if (parsed != null) return parsed
            }
        }
        return null
    }

    companion object {
        private const val AUTH = "https://hscas.hstc.edu.cn"
        private const val JW = "https://jwmobile.hstc.edu.cn"
        private const val API = "$JW/app-ws/ws/app-service"
        private const val WEBVPN_HOST = "https://webvpn.hstc.edu.cn"
        private const val WEBVPN_JW_PREFIX =
            "$WEBVPN_HOST/https/77726476706e69737468656265737421fae04c932539645530009ab89b1b26311d0d0c0e"
        private const val WEBVPN_API = "$WEBVPN_JW_PREFIX/app-ws/ws/app-service"
        private const val WEBVPN_QUERY_FLAG = "vpn-12-o2-jwmobile.hstc.edu.cn"
        private const val PUBLIC_BOOTSTRAP_SECRET = "supwisdom_eams_app_secret"
        private const val WECHAT_REFERER = "https://servicewechat.com/wx8512297e9286e958/25/page-frame.html"
        private const val CAS_USER_AGENT =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) " +
                "Chrome/144.0.0.0 Safari/537.36 MicroMessenger/7.0.20.1781(0x6700143B) NetType/WIFI " +
                "MiniProgramEnv/Windows WindowsWechat/WMPF WindowsWechat(0x63090a13) " +
                "UnifiedPCWindowsWechat(0xf2542035) XWEB/26134"
        private const val USER_AGENT =
            "$CAS_USER_AGENT miniProgram/wx8512297e9286e958"

        private val FORM_MEDIA_TYPE = "application/x-www-form-urlencoded".toMediaType()
        private val BOOTSTRAP_REGEX = Regex("""BaseContants\.defaultSecret\s*=\s*['"]([^'"\r\n]+)['"]""")
        private val RETRYABLE_CODES = setOf(408, 429, 502, 503, 504)
        private val migrationLock = Any()

        /**
         * One-time migration on app startup / CAS client init:
         * if `auth_cache_version` < CURRENT_AUTH_CACHE_VERSION (2), clears all persisted CAS/WebVPN
         * cookies, expired tickets, cached login/callback URLs, and WebView cookies while preserving
         * user's saved username and password fields.
         */
        fun migrateAuthCacheIfNeeded(context: Context, existingStore: CredentialStore? = null) {
            synchronized(migrationLock) {
                val appContext = context.applicationContext
                val appPrefs = AppPreferences(appContext)
                val oldVersion = appPrefs.authCacheVersion
                if (oldVersion >= AppPreferences.CURRENT_AUTH_CACHE_VERSION) return

                val credStore = existingStore ?: CredentialStore(appContext)
                credStore.clearCasSessionArtifacts(clearTokens = false)
                clearWebViewCookiesSafely()
                appPrefs.authCacheVersion = AppPreferences.CURRENT_AUTH_CACHE_VERSION
                SyncDiagnosticLog.log(
                    "AuthMigrate",
                    "auth_cache_version $oldVersion -> ${AppPreferences.CURRENT_AUTH_CACHE_VERSION}: cleared CAS/WebVPN/WebView cookies"
                )
            }
        }

        fun clearWebViewCookiesSafely() {
            runCatching {
                val cm = CookieManager.getInstance()
                cm.removeSessionCookies(null)
                cm.removeAllCookies(null)
                cm.flush()
            }
        }

        fun md5Upper(text: String): String {
            val digest = MessageDigest.getInstance("MD5").digest(text.toByteArray(Charsets.UTF_8))
            return digest.joinToString("") { "%02X".format(it) }
        }

        fun signParams(
            params: Map<String, String>,
            key: String,
            timestamp: String = System.currentTimeMillis().toString(),
            random: String = (UUID.randomUUID().toString().substring(0, 8).toLong(16) % 100_000L).toString()
        ): Map<String, String> {
            val sortedValues = params.keys.sorted().map { params.getValue(it) }
            val raw = (listOf(key) + sortedValues + listOf(timestamp, random)).joinToString("|")
            return params + mapOf(
                "sign" to md5Upper(raw),
                "timestamp" to timestamp,
                "random" to random
            )
        }

        fun encodeForm(params: Map<String, String>): String {
            return encodeFormOrdered(params.keys.sorted().map { it to params.getValue(it) })
        }

        fun encodeFormOrdered(params: List<Pair<String, String>>): String {
            fun enc(s: String): String {
                return URLEncoder.encode(s, "UTF-8")
                    .replace("+", "%20")
                    .replace("*", "%2A")
                    .replace("%7E", "~")
                    .replace("!", "%21")
                    .replace("'", "%27")
                    .replace("(", "%28")
                    .replace(")", "%29")
            }
            return params.joinToString("&") { (k, v) -> "${enc(k)}=${enc(v)}" }
        }

        fun decodeBase64Utf8(value: String): String {
            val cleaned = value.replace(Regex("""\s+"""), "")
                .replace('-', '+')
                .replace('_', '/')
            if (cleaned.isEmpty()) throw SyncException("base64", "空的 Base64 响应。")
            val padded = when (cleaned.length % 4) {
                0 -> cleaned
                2 -> "$cleaned=="
                3 -> "$cleaned="
                else -> throw SyncException("base64", "Base64 长度无效。")
            }
            val bytes = try {
                Base64.getDecoder().decode(padded)
            } catch (_: Exception) {
                throw SyncException("base64", "Base64 字节解码失败。")
            }
            return String(bytes, Charsets.UTF_8)
        }

        fun isJwtValid(token: String): Boolean {
            if (token.isBlank()) return false
            return try {
                val parts = token.split(".")
                if (parts.size < 3) return false
                val payload = JSONObject(decodeBase64Utf8(parts[1]))
                val exp = payload.optDouble("exp", 0.0)
                exp > System.currentTimeMillis() / 1000.0 + 60.0
            } catch (_: Exception) {
                false
            }
        }
    }

    /**
     * Thread-safe in-memory CookieJar that preserves all CAS (`hscas.hstc.edu.cn`) session cookies
     * across `smsInit -> smsSend -> smsLogin` and mirrors WebVPN cookies into encrypted storage.
     */
    private class PersistentSessionCookieJar(
        private val credentialStore: CredentialStore
    ) : CookieJar {
        private val store = ConcurrentHashMap<String, ConcurrentHashMap<String, Cookie>>()

        override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
            if (cookies.isEmpty()) return
            val hostMap = store.getOrPut(url.host) { ConcurrentHashMap() }
            val now = System.currentTimeMillis()
            for (cookie in cookies) {
                if (cookie.expiresAt < now) {
                    hostMap.remove(cookie.name)
                } else {
                    hostMap[cookie.name] = cookie
                }
                if (url.host.endsWith("webvpn.hstc.edu.cn")) {
                    when (cookie.name) {
                        "wengine_vpn_ticketwebvpn_hstc_edu_cn" -> if (cookie.value.isNotEmpty()) credentialStore.webVpnTicket = cookie.value
                        "route" -> if (cookie.value.isNotEmpty()) credentialStore.webVpnRoute = cookie.value
                        "refresh" -> if (cookie.value.isNotEmpty()) credentialStore.webVpnRefresh = cookie.value
                    }
                }
            }
        }

        override fun loadForRequest(url: HttpUrl): List<Cookie> {
            // WebVPN & jwmobile Cookie headers are assembled explicitly in executeRequest
            if (url.host.endsWith("webvpn.hstc.edu.cn") || url.host.endsWith("jwmobile.hstc.edu.cn")) {
                return emptyList()
            }
            val hostMap = store[url.host] ?: return emptyList()
            val now = System.currentTimeMillis()
            val valid = mutableListOf<Cookie>()
            val expiredKeys = mutableListOf<String>()
            for ((name, cookie) in hostMap) {
                if (cookie.expiresAt < now) {
                    expiredKeys.add(name)
                } else if (cookie.matches(url)) {
                    valid.add(cookie)
                }
            }
            expiredKeys.forEach { hostMap.remove(it) }
            return valid
        }

        fun clearHost(host: String) {
            store.remove(host)
        }

        fun clearAllExceptHost(preservedHost: String) {
            val keysToRemove = store.keys.filter { !it.equals(preservedHost, ignoreCase = true) }
            keysToRemove.forEach { store.remove(it) }
        }

        fun clearAll() {
            store.clear()
        }
    }
}
