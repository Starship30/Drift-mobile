package com.drift.schedule.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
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
import java.util.concurrent.TimeUnit

/**
 * Fetches live dormitory water & electricity balances (`zhny.hstc.edu.cn`)
 * AND campus network fee / usage (`drcom.hstc.edu.cn`) by reusing the existing CAS `idToken`.
 */
class UtilitySyncClient(
    private val credentialStore: CredentialStore,
    private val utilityRepository: UtilityRepository,
    private val schoolSyncClient: SchoolSyncClient
) {

    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .writeTimeout(12, TimeUnit.SECONDS)
        .followRedirects(false)
        .followSslRedirects(false)
        .build()

    suspend fun fetchAndCache(): Result<UtilitySnapshot> = withContext(Dispatchers.IO) {
        runCatching {
            val idToken = schoolSyncClient.ensureValidIdToken().getOrElse { err ->
                throw IllegalStateException(err.message ?: "请先登录学校账号。")
            }
            val userNumber = resolveStudentNumber(idToken)
            val existing = utilityRepository.load()
            SyncDiagnosticLog.log("Utility", "start hasUserNo=${userNumber.isNotBlank()}")

            var zhnyError: Throwable? = null
            var drcomError: Throwable? = null

            val zhnyResult = runCatching {
                if (userNumber.isBlank()) throw IllegalStateException("无法解析学号")
                fetchZhnyUtility(idToken, userNumber)
            }.onSuccess { res ->
                SyncDiagnosticLog.log("ZHNY", "ok meters=${res.meters.size} rooms=${res.availableRooms.size} hasRoom=${res.roomLabel.isNotBlank()}")
            }.onFailure { err ->
                zhnyError = err
                SyncDiagnosticLog.log("ZHNY", "ERR ${err.javaClass.simpleName}: ${err.message.orEmpty().take(120)}")
            }.getOrNull()

            val netFeeResult = runCatching {
                fetchDrcomNetFee(idToken)
            }.onSuccess { info ->
                SyncDiagnosticLog.log("DrCOM", "ok expire=${info.expireDate.ifBlank { "none" }} plan=${info.planName.take(16)}")
            }.onFailure { err ->
                drcomError = err
                SyncDiagnosticLog.log("DrCOM", "ERR ${err.javaClass.simpleName}: ${err.message.orEmpty().take(120)}")
            }.getOrNull()

            if (zhnyResult == null && netFeeResult == null) {
                val msg = zhnyError?.message ?: drcomError?.message ?: "获取水电与网费失败。"
                throw IllegalStateException(msg)
            }

            val snapshot = UtilitySnapshot(
                roomLabel = zhnyResult?.roomLabel?.ifBlank { existing.roomLabel } ?: existing.roomLabel,
                meters = zhnyResult?.meters ?: existing.meters,
                netFee = netFeeResult ?: existing.netFee,
                availableRooms = zhnyResult?.availableRooms?.takeIf { it.isNotEmpty() } ?: existing.availableRooms,
                updatedAtMillis = System.currentTimeMillis()
            )
            utilityRepository.save(snapshot)
        }.recoverCatching { err ->
            val friendly = when (err) {
                is SocketTimeoutException -> "校园生活服务连接超时，请稍后重试。"
                is UnknownHostException -> "无法解析校园服务域名，请检查网络连接。"
                is IOException -> "水电网费网络请求失败：${err.message ?: "请检查网络"}"
                else -> err.message ?: "获取水电网费失败。"
            }
            throw IllegalStateException(friendly, err)
        }
    }

    private data class ZhnyFetchResult(
        val roomLabel: String,
        val meters: List<UtilityMeter>,
        val availableRooms: List<DormRoomOption>
    )

    @Volatile
    private var cachedScaToken: String = ""

    @Volatile
    private var cachedUseWebVpn: Boolean = false

    fun clearInMemorySession() {
        cachedScaToken = ""
        cachedUseWebVpn = false
    }

    private suspend fun ensureZhnySession(forceRefresh: Boolean = false): Pair<String, Boolean> {
        if (!forceRefresh && cachedScaToken.isNotBlank()) return cachedScaToken to cachedUseWebVpn
        if (forceRefresh) {
            clearInMemorySession()
        }
        val idToken = schoolSyncClient.ensureValidIdToken().getOrElse { err ->
            throw IllegalStateException(err.message ?: "请先登录学校账号。")
        }
        val pair = exchangeScaToken(idToken, forceWebVpnRefresh = forceRefresh)
        cachedScaToken = pair.first
        cachedUseWebVpn = pair.second
        return pair
    }

    private fun isSessionRetryableError(err: Throwable): Boolean {
        if (err is IOException) return true
        val msg = err.message.orEmpty()
        return msg.contains("HTTP 302") || msg.contains("HTTP 401") || msg.contains("HTTP 403")
    }

    private suspend fun postZhnyJsonWithRetry(path: String, jsonBody: String): String {
        val (scaToken, useWebVpn) = ensureZhnySession(forceRefresh = false)
        return try {
            val raw = postZhnyJson(path, jsonBody, scaToken, useWebVpn)
            if (!raw.trimStart().startsWith("{")) {
                throw IllegalStateException("智慧能源接口返回非 JSON 响应（可能会话已过期）")
            }
            raw
        } catch (err: Throwable) {
            val shouldRetry = isSessionRetryableError(err) || err.message.orEmpty().contains("非 JSON")
            if (!shouldRetry) throw err
            SyncDiagnosticLog.log("ZHNY", "retry once path=${path.substringAfterLast("/")} reason=${err.message.orEmpty().take(80)}")
            val (freshToken, freshVpn) = ensureZhnySession(forceRefresh = true)
            postZhnyJson(path, jsonBody, freshToken, freshVpn)
        }
    }

    suspend fun fetchPayAreas(): Result<List<Pair<String, String>>> = withContext(Dispatchers.IO) {
        runCatching {
            val raw = postZhnyJsonWithRetry("/se/baseInfo/getAllPayAreaInfo", "{}")
            val json = JSONObject(raw)
            if (json.optInt("errcode", 0) != 1) throw IllegalStateException(json.optString("errmsg", "获取区域失败"))
            val arr = json.optJSONArray("value") ?: JSONArray()
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val id = o.opt("area_id")?.toString().orEmpty().trim()
                    val name = o.optString("area_name", "").trim()
                    if (id.isNotEmpty() && name.isNotEmpty()) add(id to name)
                }
            }
        }
    }

    suspend fun fetchPayBuildings(areaId: String): Result<List<Pair<String, String>>> = withContext(Dispatchers.IO) {
        runCatching {
            val body = JSONObject().put("area_id", areaId).toString()
            val raw = postZhnyJsonWithRetry("/se/baseInfo/getAllPayBuildingInfoByAreaId", body)
            val json = JSONObject(raw)
            if (json.optInt("errcode", 0) != 1) throw IllegalStateException(json.optString("errmsg", "获取楼栋失败"))
            val arr = json.optJSONArray("value") ?: JSONArray()
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val id = o.opt("building_id")?.toString().orEmpty().trim()
                    val name = o.optString("building_name", "").trim()
                    if (id.isNotEmpty() && name.isNotEmpty()) add(id to name)
                }
            }
        }
    }

    suspend fun fetchPayFloors(buildingId: String): Result<List<Pair<String, String>>> = withContext(Dispatchers.IO) {
        runCatching {
            val body = JSONObject().put("b_area", "").put("building_id", buildingId).toString()
            val raw = postZhnyJsonWithRetry("/se/baseInfo/getAllFloorInfoByBuildingIdAndBArea", body)
            val json = JSONObject(raw)
            if (json.optInt("errcode", 0) != 1) throw IllegalStateException(json.optString("errmsg", "获取楼层失败"))
            val arr = json.optJSONArray("value") ?: JSONArray()
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val id = o.opt("floor")?.toString().orEmpty().trim()
                    val name = o.optString("floor_name", "").trim().ifBlank { "${id}层" }
                    if (id.isNotEmpty()) add(id to name)
                }
            }
        }
    }

    suspend fun fetchPayRooms(buildingId: String, floor: String): Result<List<Pair<String, String>>> = withContext(Dispatchers.IO) {
        runCatching {
            val body = JSONObject()
                .put("b_area", "")
                .put("building_id", buildingId)
                .put("floor", floor)
                .put("isHaveAir", true)
                .toString()

            val merged = linkedMapOf<String, String>()
            var lastError: String? = null

            // Query both pay-room endpoint (includes AC rooms when available) and roomTransferApply endpoint
            val endpoints = listOf(
                "/se/baseInfo/getAllPayRoomInfoByBuildingIdAndBAreaAndFloor",
                "/cpp/roomTransferApply/getAllRoomInfoByBuildingIdAndBAreaAndFloor"
            )
            for (ep in endpoints) {
                runCatching {
                    val raw = postZhnyJsonWithRetry(ep, body)
                    val json = JSONObject(raw)
                    if (json.optInt("errcode", 0) == 1) {
                        val arr = json.optJSONArray("value") ?: json.optJSONArray("data") ?: JSONArray()
                        for (i in 0 until arr.length()) {
                            val o = arr.optJSONObject(i) ?: continue
                            val id = (o.opt("room_id") ?: o.opt("roomId"))?.toString().orEmpty().trim()
                            val name = o.optString("room_name", "")
                                .ifBlank { o.optString("roomName", "") }
                                .trim()
                            if (id.isNotEmpty() && id != "null" && name.isNotEmpty()) {
                                merged[id] = name
                            }
                        }
                    } else {
                        lastError = json.optString("errmsg", "获取宿舍失败")
                    }
                }.onFailure { err ->
                    lastError = err.message ?: lastError
                }
            }

            if (merged.isEmpty()) {
                throw IllegalStateException(lastError ?: "获取宿舍失败")
            }
            merged.entries.map { it.key to it.value }
        }
    }

    private fun fetchZhnyUtility(idToken: String, userNumber: String): ZhnyFetchResult {
        val (scaToken, useWebVpn) = exchangeScaToken(idToken)
        cachedScaToken = scaToken
        cachedUseWebVpn = useWebVpn

        val discoveredRooms = linkedMapOf<String, String>()
        val discoveredRoomNames = linkedMapOf<String, String>()
        val roomOrder = mutableListOf<String>()
        var primaryRoomName = ""

        if (userNumber.isNotBlank()) {
            val roomsBody = JSONObject().apply {
                put("user_number", userNumber)
                put("isHaveAir", true)
            }.toString()
            runCatching {
                val roomsRaw = postZhnyJson(
                    path = "/cpp/payRecordStudentMobile/getRoomAndStudentDatas",
                    jsonBody = roomsBody,
                    scaToken = scaToken,
                    useWebVpn = useWebVpn
                )
                val roomsJson = JSONObject(roomsRaw)
                if (roomsJson.optInt("errcode", 0) == 1) {
                    val roomsArr = roomsJson.optJSONArray("data") ?: JSONArray()
                    for (i in 0 until roomsArr.length()) {
                        val item = roomsArr.optJSONObject(i) ?: continue
                        val rid = (item.opt("room_id") ?: item.opt("roomId"))?.toString().orEmpty().trim()
                        val area = item.optString("area_name", "")
                            .ifBlank { item.optString("areaName", "") }
                            .ifBlank { item.optString("building_name", "") }
                            .trim()
                        val rname = item.optString("room_name", "")
                            .ifBlank { item.optString("roomName", "") }
                            .ifBlank { item.optString("dorm_name", "") }
                            .trim()
                        val fullLabel = listOf(area, rname).filter { it.isNotBlank() }.joinToString(" · ")
                        if (rid.isNotEmpty() && rid != "null") {
                            if (!discoveredRooms.containsKey(rid)) roomOrder.add(rid)
                            discoveredRooms[rid] = fullLabel.ifBlank { "宿舍 $rid" }
                            discoveredRoomNames[rid] = rname
                        }
                        if (primaryRoomName.isBlank() && rname.isNotBlank()) primaryRoomName = rname
                    }
                }
            }
        }

        // User-selected dorm ALWAYS takes priority over auto-discovered bound dorm (aligned with iOS)
        val savedRoomIds = utilityRepository.selectedDormRoomId
            .split(",")
            .map { it.trim() }
            .filter { it.isNotEmpty() }
        val queryRoomIds = when {
            savedRoomIds.isNotEmpty() -> {
                val combined = savedRoomIds.toMutableList()
                if (combined.size == 1) {
                    val singleId = combined.first()
                    val singleName = discoveredRoomNames[singleId].orEmpty()
                    if (singleName.isNotBlank()) {
                        val baseName = singleName.removeSuffix("空调").trim()
                        val partnerId = roomOrder.firstOrNull { rid ->
                            rid != singleId && (discoveredRoomNames[rid] == "${baseName}空调" || discoveredRoomNames[rid] == baseName)
                        }
                        if (partnerId != null) {
                            combined.add(partnerId)
                            utilityRepository.selectedDormRoomId = combined.joinToString(",")
                        }
                    }
                }
                combined
            }
            roomOrder.isNotEmpty() -> roomOrder
            else -> emptyList()
        }
        if (queryRoomIds.isEmpty()) {
            throw IllegalStateException("当前账号未绑定宿舍水电表，可在「生活」页或「设置」中选择宿舍绑定。")
        }

        fun fetchMetersForRoomIds(ids: List<String>): Pair<List<UtilityMeter>, String> {
            val balBody = JSONObject().apply {
                put("roomId", ids.joinToString(","))
                put("state", 1)
            }.toString()
            val balRaw = postZhnyJson(
                path = "/cpp/payRecordMobile/getWaterUserInfoByOpenIdDatas",
                jsonBody = balBody,
                scaToken = scaToken,
                useWebVpn = useWebVpn
            )
            val balJson = JSONObject(balRaw)
            if (balJson.optInt("errcode", 0) != 1) {
                throw IllegalStateException(balJson.optString("errmsg", "获取水电余额失败"))
            }
            val dataArr = balJson.optJSONArray("data") ?: JSONArray()
            val parsed = mutableListOf<UtilityMeter>()
            var areaPref = ""
            for (i in 0 until dataArr.length()) {
                val item = dataArr.optJSONObject(i) ?: continue
                val area = item.optString("area_name", "").trim()
                if (areaPref.isBlank() && area.isNotBlank()) areaPref = area

                val category = item.optString("category_name", "").trim()
                val eqptName = item.optString("eqpt_name", "").trim()
                val catId = item.optString("category_id", "").trim()
                val isWater = category.contains("水") || catId.startsWith("002") || eqptName.contains("水表")
                val unit = if (isWater) "吨" else "度"
                val shortLabel = when {
                    isWater -> "生活用水"
                    category.contains("空调") || eqptName.contains("空调") || eqptName.contains("末端") || catId == "00100BB02" || category.contains("冷") -> "空调电费"
                    category.contains("照明") || category.contains("插座") -> "照明插座"
                    category.isNotBlank() -> category.take(4)
                    else -> "宿舍用电"
                }

                val rawSurplus = item.optString("surplus_data", "0.00").trim()
                val surplusVal = rawSurplus.toDoubleOrNull() ?: 0.0
                parsed.add(
                    UtilityMeter(
                        areaName = area,
                        roomId = item.opt("room_id")?.toString().orEmpty(),
                        eqptId = item.opt("eqpt_id")?.toString().orEmpty(),
                        categoryName = category,
                        shortLabel = shortLabel,
                        eqptName = eqptName,
                        surplus = surplusVal,
                        surplusText = String.format("%.2f", surplusVal),
                        unit = unit,
                        isWater = isWater
                    )
                )
            }
            return parsed to areaPref
        }

        var (meters, areaPrefix) = fetchMetersForRoomIds(queryRoomIds)

        // Auto-resolve separate AC room_id (e.g. "206" -> "206空调" room_id=5739) when switching to another dorm
        val hasAcMeter = meters.any { !it.isWater && (it.shortLabel.contains("空调") || it.eqptName.contains("空调") || it.eqptName.contains("末端")) }
        if (!hasAcMeter && queryRoomIds.size == 1) {
            val singleRoomId = queryRoomIds.first()
            val resolvedAcId = resolveAcPartnerRoomId(singleRoomId, scaToken, useWebVpn)
            if (resolvedAcId != null && resolvedAcId != singleRoomId) {
                val combinedIds = listOf(singleRoomId, resolvedAcId)
                SyncDiagnosticLog.log("ZHNY", "auto-resolved AC roomId=$resolvedAcId for base roomId=$singleRoomId")
                runCatching {
                    val (refetchedMeters, refetchedArea) = fetchMetersForRoomIds(combinedIds)
                    if (refetchedMeters.size > meters.size) {
                        meters = refetchedMeters
                        if (refetchedArea.isNotBlank()) areaPrefix = refetchedArea
                        if (utilityRepository.selectedDormRoomId.isNotBlank()) {
                            utilityRepository.selectedDormRoomId = combinedIds.joinToString(",")
                        }
                    }
                }
            }
        }

        val sortedMeters = meters.sortedBy {
            when {
                !it.isWater && !it.shortLabel.contains("空调") -> 0
                !it.isWater -> 1
                else -> 2
            }
        }
        val roomLabel = buildString {
            if (areaPrefix.isNotBlank()) append(areaPrefix)
            if (primaryRoomName.isNotBlank()) {
                if (isNotEmpty()) append(" · ")
                append(primaryRoomName)
            }
        }
        for (m in sortedMeters) {
            if (m.roomId.isNotBlank() && !discoveredRooms.containsKey(m.roomId)) {
                discoveredRooms[m.roomId] = listOf(m.areaName, primaryRoomName).filter { it.isNotBlank() }.joinToString(" · ")
                    .ifBlank { "宿舍 ${m.roomId}" }
            }
        }
        val options = discoveredRooms.map { (id, lbl) -> DormRoomOption(roomId = id, label = lbl) }
        return ZhnyFetchResult(
            roomLabel = roomLabel.ifBlank { options.firstOrNull()?.label ?: "宿舍水电" },
            meters = sortedMeters,
            availableRooms = options
        )
    }

    private fun fetchDrcomNetFee(idToken: String): NetFeeInfo {
        var jsessionId = ""

        // Step 1: Touch Dr.COM sso_login to initialize JSESSIONID
        val initReq = Request.Builder()
            .url("$DRCOM_HOST/Self/sso_login")
            .header("User-Agent", USER_AGENT)
            .get()
            .build()
        client.newCall(initReq).execute().use { resp ->
            jsessionId = extractCookieValue(resp.headers("Set-Cookie"), "JSESSIONID").ifBlank { jsessionId }
            SyncDiagnosticLog.log("DrCOM", "init sso_login -> HTTP ${resp.code}")
        }

        // Step 2: Obtain CAS ST ticket for Dr.COM using existing idToken (supports both direct & WebVPN)
        val serviceEncoded = URLEncoder.encode("$DRCOM_HOST/Self/sso_login", "UTF-8")
        val casEntryUrl = "$CAS_HOST/cas/login?idToken=${URLEncoder.encode(idToken, "UTF-8")}&service=$serviceEncoded"
        var currentUrl = casEntryUrl
        var dashboardHtml = ""
        var retriedWebVpn = false

        var hop = 0
        var keepGoing = true
        while (hop < 10 && keepGoing) {
            if (currentUrl.startsWith(WEBVPN_HOST) && !credentialStore.hasWebVpnSession()) {
                schoolSyncClient.ensureWebVpnCookie(idToken, forceRefresh = false)
            }
            val reqBuilder = Request.Builder()
                .url(currentUrl)
                .header("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
                .header("User-Agent", USER_AGENT)
                .get()

            val cookieParts = mutableListOf<String>()
            if (currentUrl.startsWith(WEBVPN_HOST)) {
                val vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if (vpnCookie.isNotEmpty()) cookieParts.add(vpnCookie)
            }
            if ((currentUrl.startsWith(DRCOM_HOST) || currentUrl.startsWith(WEBVPN_HOST)) && jsessionId.isNotEmpty()) {
                cookieParts.add("JSESSIONID=$jsessionId")
            }
            if (cookieParts.isNotEmpty()) {
                reqBuilder.header("Cookie", cookieParts.joinToString("; "))
            }

            client.newCall(reqBuilder.build()).execute().use { resp ->
                val newJsid = extractCookieValue(resp.headers("Set-Cookie"), "JSESSIONID")
                if (newJsid.isNotBlank()) jsessionId = newJsid
                val location = resp.header("Location").orEmpty().trim()
                SyncDiagnosticLog.log(
                    "DrCOM",
                    "hop=$hop HTTP ${resp.code} loc=${SyncDiagnosticLog.sanitizeUrl(location)}"
                )

                if (resp.code in 300..399 && location.isNotEmpty()) {
                    var nextUrl = resp.request.url.resolve(location)?.toString() ?: location
                    // Upgrade http://drcom.hstc.edu.cn -> https://drcom.hstc.edu.cn
                    if (nextUrl.startsWith("http://drcom.hstc.edu.cn")) {
                        nextUrl = nextUrl.replaceFirst("http://", "https://")
                    }
                    if (nextUrl.startsWith("$WEBVPN_HOST/login") && !retriedWebVpn) {
                        retriedWebVpn = true
                        schoolSyncClient.ensureWebVpnCookie(idToken, forceRefresh = true)
                        currentUrl = casEntryUrl
                    } else {
                        currentUrl = nextUrl
                    }
                } else if (resp.code == 200 && currentUrl.contains("/Self/dashboard")) {
                    dashboardHtml = resp.body?.string().orEmpty()
                    keepGoing = false
                } else {
                    keepGoing = false
                }
            }
            hop++
        }

        if (dashboardHtml.isBlank()) {
            throw IllegalStateException("未能读取校园网自助面板，请确认处于可访问 drcom.hstc.edu.cn 的网络环境。")
        }

        val leftMoney = REGEX_LEFT_MONEY.find(dashboardHtml)?.groupValues?.getOrNull(1)?.toDoubleOrNull() ?: 0.0
        val useFlowMb = REGEX_USE_FLOW.find(dashboardHtml)?.groupValues?.getOrNull(1)?.toDoubleOrNull() ?: 0.0
        val planName = REGEX_PLAN_NAME.find(dashboardHtml)?.groupValues?.getOrNull(1).orEmpty().trim()
        val ipCount = REGEX_IP_COUNT.find(dashboardHtml)?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 0
        val ipMaxCount = REGEX_IP_MAX_COUNT.find(dashboardHtml)?.groupValues?.getOrNull(1)?.toIntOrNull() ?: 0
        val expireDate = REGEX_CYCLE_EXPIRE.find(dashboardHtml)?.groupValues?.getOrNull(2).orEmpty().trim()
            .ifBlank {
                val stopMs = REGEX_STOP_DATE.find(dashboardHtml)?.groupValues?.getOrNull(1)?.toLongOrNull()
                if (stopMs != null && stopMs > 0L) {
                    java.time.Instant.ofEpochMilli(stopMs)
                        .atZone(java.time.ZoneId.systemDefault())
                        .toLocalDate()
                        .plusMonths(1)
                        .toString()
                } else {
                    ""
                }
            }

        val isUnpaidDefaultPlan = planName.equals("students", ignoreCase = true) ||
            (planName.isBlank() && leftMoney <= 0.0)
        val effectivePlanName = if (isUnpaidDefaultPlan) "未开通套餐" else planName.ifBlank { "校园宽带" }
        val effectiveExpireDate = if (isUnpaidDefaultPlan) "" else expireDate

        val usedFlowGb = if (useFlowMb >= 1024.0) {
            String.format("%.1f GB", useFlowMb / 1024.0)
        } else {
            String.format("%.0f MB", useFlowMb)
        }

        return NetFeeInfo(
            leftMoney = leftMoney,
            leftMoneyText = String.format("%.2f", leftMoney),
            planName = effectivePlanName,
            expireDate = effectiveExpireDate,
            usedFlowGbText = usedFlowGb,
            onlineCount = ipCount,
            maxOnlineCount = ipMaxCount
        )
    }

    private fun exchangeScaToken(idToken: String, forceWebVpnRefresh: Boolean = false): Pair<String, Boolean> {
        val serviceEncoded = URLEncoder.encode(ZHNY_SSO_SERVICE, "UTF-8")
        val casEntryUrl = "$CAS_HOST/cas/login?idToken=${URLEncoder.encode(idToken, "UTF-8")}&service=$serviceEncoded"
        val vpnServiceEncoded = URLEncoder.encode(WEBVPN_ZHNY_SSO_SERVICE, "UTF-8")
        val vpnCasEntryUrl = "$CAS_HOST/cas/login?idToken=${URLEncoder.encode(idToken, "UTF-8")}&service=$vpnServiceEncoded"
        var currentUrl = casEntryUrl
        var scaToken = ""
        var jsessionId = ""
        var useWebVpn = false
        var retriedWebVpn = false
        var pendingForceVpnRefresh = forceWebVpnRefresh

        var hop = 0
        var keepGoing = true
        while (hop < 10 && keepGoing) {
            if (currentUrl.startsWith(WEBVPN_HOST)) {
                useWebVpn = true
                if (pendingForceVpnRefresh || !credentialStore.hasWebVpnSession()) {
                    schoolSyncClient.ensureWebVpnCookie(idToken, forceRefresh = pendingForceVpnRefresh)
                    pendingForceVpnRefresh = false
                }
            }
            val reqBuilder = Request.Builder()
                .url(currentUrl)
                .header("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
                .header("User-Agent", USER_AGENT)
                .get()

            val cookieParts = mutableListOf<String>()
            if (currentUrl.startsWith(WEBVPN_HOST)) {
                val vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if (vpnCookie.isNotEmpty()) cookieParts.add(vpnCookie)
            }
            if ((currentUrl.startsWith(ZHNY_HOST) || currentUrl.startsWith(WEBVPN_HOST)) && jsessionId.isNotEmpty()) {
                cookieParts.add("JSESSIONID=$jsessionId")
            }
            if (cookieParts.isNotEmpty()) {
                reqBuilder.header("Cookie", cookieParts.joinToString("; "))
            }

            val callResult = runCatching { client.newCall(reqBuilder.build()).execute() }
            if (callResult.isFailure) {
                val err = callResult.exceptionOrNull()
                if (!retriedWebVpn) {
                    retriedWebVpn = true
                    useWebVpn = true
                    pendingForceVpnRefresh = false
                    SyncDiagnosticLog.log("ZHNY", "hop=$hop direct failed (${err?.javaClass?.simpleName}), fallback WebVPN once")
                    schoolSyncClient.ensureWebVpnCookie(idToken, forceRefresh = true)
                    currentUrl = vpnCasEntryUrl
                    hop++
                    continue
                }
                throw (err ?: IllegalStateException("智慧能源网络连接失败"))
            }

            callResult.getOrThrow().use { resp ->
                val setCookies = resp.headers("Set-Cookie")
                val foundSca = extractCookieValue(setCookies, "sca.token")
                if (foundSca.isNotBlank()) scaToken = foundSca
                val foundJsid = extractCookieValue(setCookies, "JSESSIONID")
                if (foundJsid.isNotBlank()) jsessionId = foundJsid

                val location = resp.header("Location").orEmpty().trim()
                val body = if (resp.code !in 300..399 && scaToken.isEmpty()) {
                    runCatching { resp.body?.string().orEmpty() }.getOrDefault("")
                } else {
                    ""
                }
                if (scaToken.isEmpty() && body.isNotBlank()) {
                    scaToken = extractScaTokenFromBody(body)
                }
                val jsRedirect = if (scaToken.isEmpty() && resp.code == 200 && body.isNotBlank()) {
                    extractHtmlOrJsRedirect(body)
                } else {
                    ""
                }
                val bodyHint = if (scaToken.isEmpty() && resp.code !in 300..399 && body.isNotBlank()) {
                    " body=${body.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim().take(110)}"
                } else {
                    ""
                }
                SyncDiagnosticLog.log(
                    "ZHNY",
                    "hop=$hop HTTP ${resp.code} hasSca=${scaToken.isNotEmpty()} vpn=$useWebVpn cookies=[${SyncDiagnosticLog.cookieNamesOnly(setCookies)}] loc=${SyncDiagnosticLog.sanitizeUrl(location.ifBlank { jsRedirect })}$bodyHint"
                )
                if (scaToken.isNotEmpty()) {
                    keepGoing = false
                } else if (resp.code in 300..399 && location.isNotEmpty()) {
                    val nextUrl = resp.request.url.resolve(location)?.toString() ?: location
                    if (nextUrl.startsWith("$WEBVPN_HOST/login") && !retriedWebVpn) {
                        retriedWebVpn = true
                        useWebVpn = true
                        pendingForceVpnRefresh = false
                        schoolSyncClient.ensureWebVpnCookie(idToken, forceRefresh = true)
                        currentUrl = vpnCasEntryUrl
                    } else {
                        currentUrl = nextUrl
                    }
                } else if (jsRedirect.isNotEmpty()) {
                    val nextUrl = resp.request.url.resolve(jsRedirect)?.toString() ?: jsRedirect
                    if (nextUrl != currentUrl) {
                        currentUrl = nextUrl
                    } else {
                        keepGoing = false
                    }
                } else {
                    keepGoing = false
                }
            }
            hop++
        }

        if (scaToken.isBlank()) {
            throw IllegalStateException("智慧能源单点换票失败，请确认学校账号登录态有效。")
        }
        return scaToken to useWebVpn
    }

    private fun extractCookieValue(setCookies: List<String>, name: String): String {
        val prefix = "$name="
        for (sc in setCookies) {
            val pair = sc.substringBefore(";").trim()
            if (pair.startsWith(prefix, ignoreCase = true)) {
                val v = pair.substring(prefix.length).trim()
                if (v.isNotEmpty()) return v
            }
        }
        return ""
    }

    private fun extractScaTokenFromBody(body: String): String {
        val normalized = body
            .replace("&quot;", "\"")
            .replace("&#34;", "\"")
            .replace("&apos;", "'")
        val trimmed = normalized.trim()
        if (trimmed.startsWith("{")) {
            val json = runCatching { JSONObject(trimmed) }.getOrNull()
            if (json != null) {
                val direct = json.optString("token", "")
                    .ifBlank { json.optString("sca.token", "") }
                    .ifBlank { json.optJSONObject("data")?.optString("token", "").orEmpty() }
                    .ifBlank { json.optJSONObject("data")?.optString("sca.token", "").orEmpty() }
                    .trim()
                if (direct.length >= 12) return direct
            }
        }
        val cookieMatch = Regex("""sca\.token['"\s:=]+([A-Za-z0-9._\-]{12,})""").find(normalized)
        if (cookieMatch != null) return cookieMatch.groupValues[1]
        val tokenMatch = Regex("""["']token["']\s*[:=]\s*["']([A-Za-z0-9._\-]{16,})["']""").find(normalized)
        if (tokenMatch != null) return tokenMatch.groupValues[1]
        return ""
    }

    private fun extractHtmlOrJsRedirect(body: String): String {
        val metaMatch = Regex(
            """<meta[^>]*http-equiv=["']?refresh["']?[^>]*content=["'][^"']*url=([^"'\s>]+)""",
            RegexOption.IGNORE_CASE
        ).find(body)
        if (metaMatch != null) return metaMatch.groupValues[1].trim()
        val jsMatch = Regex(
            """(?:window\.|top\.|self\.)?location(?:\.href)?\s*=\s*["']([^"']+)["']""",
            RegexOption.IGNORE_CASE
        ).find(body)
        if (jsMatch != null) return jsMatch.groupValues[1].trim()
        val replaceMatch = Regex(
            """location\.replace\(\s*["']([^"']+)["']\s*\)""",
            RegexOption.IGNORE_CASE
        ).find(body)
        if (replaceMatch != null) return replaceMatch.groupValues[1].trim()
        return ""
    }

    /**
     * Resolves the separate AC room_id (e.g. "206空调" -> 5739) for any manually selected dorm room_id (e.g. "206" -> 1723).
     * Uses 3 official ZHNY endpoints verified from HAR:
     * 1. /cpp/roomTransferApply/getRoomDatasById -> gets area_id, building_id, room_name
     * 2. /se/synthesizeStatement/getsynthesizeStatementDatas -> building AC meters (categoryIds=00100BB02)
     * 3. /se/commonTree/getAreaBuildingRoomEqptTree -> AC room tree (categoryIds=00100BB02)
     * 4. /se/baseInfo/getAllPayRoomInfoByBuildingIdAndBAreaAndFloor (floor="" fallback)
     */
    private fun resolveAcPartnerRoomId(baseRoomId: String, scaToken: String, useWebVpn: Boolean): String? {
        fun normBase(raw: String): String = raw
            .replace("空调末端", "")
            .replace("空调", "")
            .replace("（", "")
            .replace("）", "")
            .replace("(", "")
            .replace(")", "")
            .replace("-", "")
            .replace(" ", "")
            .trim()

        fun digitsOnly(raw: String): String = Regex("\\d+").findAll(raw).joinToString("") { it.value }

        fun extractNumericId(raw: String): String {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) return ""
            val afterHash = trimmed.substringAfterLast("#").substringAfterLast("_").trim()
            return if (afterHash.isNotEmpty() && afterHash.all { it.isDigit() }) afterHash else ""
        }

        fun matchesRoomToken(text: String, targetBase: String, targetDigits: String): Boolean {
            if (text.isBlank()) return false
            val candBase = normBase(text)
            if (targetBase.isNotBlank() && candBase.equals(targetBase, ignoreCase = true)) return true
            if (targetDigits.isNotEmpty()) {
                // Digit-boundary match: "1栋302空调" / "南二C栋206空调末端电表" matches "302"/"206",
                // while "1302空调" does NOT falsely match "302"!
                val boundaryRegex = Regex("(?<!\\d)${Regex.escape(targetDigits)}(?!\\d)")
                if (boundaryRegex.containsMatchIn(text)) return true
            }
            return false
        }

        fun matchesAcRoom(
            candidateId: String,
            candidateName: String,
            targetBase: String,
            targetDigits: String,
            extraHint: String = ""
        ): Boolean {
            if (candidateId.isBlank() || candidateId == baseRoomId) return false
            val combinedHint = "$candidateName $extraHint"
            if (!combinedHint.contains("空调") && !combinedHint.contains("末端") && !combinedHint.contains("冷") && !combinedHint.contains("00100BB02")) {
                return false
            }
            return matchesRoomToken(candidateName, targetBase, targetDigits) ||
                matchesRoomToken(extraHint, targetBase, targetDigits)
        }

        // Step 1: Fetch area_id, building_id, floor, room_name for baseRoomId
        var areaId = ""
        var buildingId = ""
        var floorVal = ""
        var roomName = ""
        runCatching {
            val raw = postZhnyJson(
                path = "/cpp/roomTransferApply/getRoomDatasById",
                jsonBody = JSONObject().put("roomId", baseRoomId).toString(),
                scaToken = scaToken,
                useWebVpn = useWebVpn
            )
            val json = JSONObject(raw)
            if (json.optInt("errcode", 0) == 1) {
                val arr = json.optJSONArray("data")
                val first = arr?.optJSONObject(0)
                if (first != null) {
                    areaId = first.opt("area_id")?.toString().orEmpty().trim()
                    buildingId = first.opt("building_id")?.toString().orEmpty().trim()
                    floorVal = first.opt("floor")?.toString().orEmpty().trim()
                    roomName = first.optString("room_name", "").ifBlank { first.optString("roomName", "") }.trim()
                }
            }
        }
        if (roomName.isBlank()) {
            roomName = utilityRepository.customDormLabel.substringAfterLast("·").trim()
        }
        val targetBase = normBase(roomName)
        val targetDigits = digitsOnly(targetBase)
        val compositeBuildingId = if (areaId.isNotBlank() && buildingId.isNotBlank()) "$areaId#$buildingId" else buildingId
        SyncDiagnosticLog.log("ZHNY-AC", "meta base:$baseRoomId a:$areaId b:$buildingId fl:$floorVal tgt:$targetBase")
        if (targetBase.isBlank() && targetDigits.isBlank()) return null

        // Step 2: Single fast call to /se/commonTree/getAreaBuildingRoomEqptTree (treeType=6 for areaId, c=001)
        // Verified from live log: treeType=6 returns all Rooms & Electricity Meters in the area (~13k nodes)
        val treeAreas = buildList {
            if (areaId.isNotBlank()) add(areaId) else add("01")
        }
        for (qArea in treeAreas) {
            val found = runCatching {
                val form = "isLinkUser=0&categoryIds=001&areaId=${URLEncoder.encode(qArea, "UTF-8")}&treeType=6&orgIds=&isSystemSign=true"
                val raw = postZhnyForm(
                    path = "/se/commonTree/getAreaBuildingRoomEqptTree",
                    formBody = form,
                    scaToken = scaToken,
                    useWebVpn = useWebVpn
                )
                val root = JSONObject(raw)
                val arr = root.optJSONArray("value") ?: root.optJSONArray("data") ?: return@runCatching null

                // Flatten all nodes (supports both flat zTree arrays and nested children arrays)
                data class TreeItem(val rawId: String, val pId: String, val name: String, val numId: String)
                val allNodes = ArrayList<TreeItem>(arr.length())
                fun collectNodes(nodes: JSONArray, inheritedPid: String) {
                    for (i in 0 until nodes.length()) {
                        val o = nodes.optJSONObject(i) ?: continue
                        val rawId = (o.opt("room_id") ?: o.opt("roomId") ?: o.opt("id"))?.toString().orEmpty().trim()
                        val pId = o.opt("pId")?.toString().orEmpty().trim().ifBlank { inheritedPid }
                        val name = o.optString("name", "").trim()
                        val numId = extractNumericId(rawId)
                        allNodes.add(TreeItem(rawId, pId, name, numId))
                        val children = o.optJSONArray("children")
                        if (children != null && children.length() > 0) {
                            collectNodes(children, rawId)
                        }
                    }
                }
                collectNodes(arr, "")

                val parentById = HashMap<String, String>(allNodes.size)
                val nodeById = HashMap<String, TreeItem>(allNodes.size)
                for (item in allNodes) {
                    if (item.rawId.isNotEmpty()) {
                        nodeById[item.rawId] = item
                        if (item.pId.isNotEmpty()) parentById[item.rawId] = item.pId
                    }
                }

                // Locate self node (baseRoomId) so we know the exact Room ID format & ancestry!
                val selfNode = allNodes.firstOrNull {
                    it.numId == baseRoomId && !it.rawId.startsWith("eqpt", ignoreCase = true)
                }
                val effectiveBldg = if (selfNode != null) {
                    // Walk up from selfNode to find its building node (1 '#' like "0101#36")
                    var cur = selfNode.pId
                    var foundBldg = compositeBuildingId
                    var d = 0
                    while (cur.isNotEmpty() && d < 5) {
                        if (cur.count { it == '#' } == 1) {
                            foundBldg = cur
                            break
                        }
                        cur = parentById[cur].orEmpty()
                        d++
                    }
                    foundBldg
                } else compositeBuildingId

                fun isUnderTargetBuilding(item: TreeItem): Boolean {
                    if (effectiveBldg.isBlank() && buildingId.isBlank()) return true
                    var cur = item.pId
                    var depth = 0
                    while (cur.isNotEmpty() && depth < 6) {
                        if (cur == effectiveBldg || cur == compositeBuildingId || cur == buildingId ||
                            (buildingId.isNotBlank() && cur.endsWith("#$buildingId"))
                        ) return true
                        cur = parentById[cur].orEmpty()
                        depth++
                    }
                    return false
                }

                // Collect sample of nodes in same building matching room number for diagnostics
                val peerDiag = mutableListOf<String>()
                var bestDirectRoom: String? = null
                var bestParentOfAcEqpt: String? = null
                var sameAreaFallback: String? = null

                for (item in allNodes) {
                    val inBldg = isUnderTargetBuilding(item)
                    val isEqpt = item.rawId.startsWith("eqpt", ignoreCase = true) ||
                        item.name.contains("电表") || item.name.contains("水表")

                    if (inBldg && matchesRoomToken(item.name, targetBase, targetDigits) && peerDiag.size < 6) {
                        peerDiag.add("${item.rawId}|p:${item.pId}|${item.name.take(16)}")
                    }

                    if (!isEqpt && item.numId.isNotEmpty() && item.numId != baseRoomId) {
                        if (matchesAcRoom(item.numId, item.name, targetBase, targetDigits)) {
                            if (inBldg && bestDirectRoom == null) {
                                bestDirectRoom = item.numId
                            } else if (sameAreaFallback == null) {
                                sameAreaFallback = item.numId
                            }
                        }
                    } else if (isEqpt && (item.name.contains("空调") || item.name.contains("末端"))) {
                        // Equipment node belongs to an AC room -> resolve its parent Room node's numeric ID!
                        val parentRoom = nodeById[item.pId]
                        val parentRoomId = parentRoom?.numId?.takeIf { it.isNotEmpty() } ?: extractNumericId(item.pId)
                        if (parentRoomId.isNotEmpty() && parentRoomId != baseRoomId) {
                            val matchName = matchesRoomToken(item.name, targetBase, targetDigits) ||
                                (parentRoom != null && matchesRoomToken(parentRoom.name, targetBase, targetDigits))
                            if (matchName) {
                                if (inBldg && bestParentOfAcEqpt == null) {
                                    bestParentOfAcEqpt = parentRoomId
                                } else if (sameAreaFallback == null) {
                                    sameAreaFallback = parentRoomId
                                }
                            }
                        }
                    }
                }

                val selfDesc = selfNode?.let { "${it.rawId}|p:${it.pId}|${it.name}" } ?: "none"
                SyncDiagnosticLog.log("ZHNY-AC", "t6 n:${allNodes.size} self:$selfDesc bldg:$effectiveBldg")
                if (peerDiag.isNotEmpty()) {
                    SyncDiagnosticLog.log("ZHNY-AC", "peers:${peerDiag.joinToString("; ").take(220)}")
                }
                bestDirectRoom ?: bestParentOfAcEqpt ?: sameAreaFallback
            }.getOrNull()
            if (found != null) {
                SyncDiagnosticLog.log("ZHNY-AC", "matched via t6 roomId:$found")
                return found
            }
        }

        // Step 3: /se/synthesizeStatement/getsynthesizeStatementDatas fallback
        val year = java.time.LocalDate.now().year.toString()
        val statQueries = buildList {
            add(Triple(4, "${targetBase}空调", "1"))
            if (targetDigits.isNotEmpty() && targetDigits != targetBase) {
                add(Triple(4, "${targetDigits}空调", "1"))
            }
        }
        for ((qType, qVal, fuzzy) in statQueries) {
            val found = runCatching {
                val searchJson = "{'areaType':'01','queryType':$qType,'queryValue':'$qVal','categoryIds':'001','dateType':'year','startDate':'$year','endDate':'','quarter':'0','fuzzySearch':'$fuzzy'}"
                val queryDataInfo = JSONObject().apply {
                    put("pageNo", 1)
                    put("pageSize", 500)
                    put("sort", "")
                    put("direction", "desc")
                    put("searchJson", searchJson)
                }.toString()
                val form = "queryDataInfo=${URLEncoder.encode(queryDataInfo, "UTF-8")}"
                val raw = postZhnyForm(
                    path = "/se/synthesizeStatement/getsynthesizeStatementDatas",
                    formBody = form,
                    scaToken = scaToken,
                    useWebVpn = useWebVpn
                )
                val obj = JSONObject(raw)
                val rows = obj.optJSONArray("rows") ?: return@runCatching null
                val r0 = rows.optJSONObject(0)
                val sample0 = r0?.let {
                    "rid:${it.opt("room_id")}|b:${it.opt("building_id")}|a:${it.opt("area_id")}|rn:${it.optString("room_name", "").take(10)}|eq:${it.optString("eqpt_name", "").take(14)}"
                }.orEmpty()
                SyncDiagnosticLog.log("ZHNY-AC", "stat q:$qType f:$fuzzy n:${rows.length()} tot:${obj.optInt("total", -1)} r0:$sample0")

                var fallbackSameArea: String? = null
                for (i in 0 until rows.length()) {
                    val row = rows.optJSONObject(i) ?: continue
                    val rid = extractNumericId(row.opt("room_id")?.toString().orEmpty())
                    if (rid.isEmpty() || rid == baseRoomId) continue
                    val rowBldg = row.opt("building_id")?.toString().orEmpty().trim()
                    val rowArea = row.opt("area_id")?.toString().orEmpty().trim()
                    val rname = row.optString("room_name", "").trim()
                    val eqptName = row.optString("eqpt_name", "").trim()
                    val catHint = "${row.optString("category_name", "")} ${row.optString("category_id", "")} $eqptName"
                    if (!matchesAcRoom(rid, rname.ifBlank { eqptName }, targetBase, targetDigits, catHint)) continue

                    val exactBldg = buildingId.isBlank() || rowBldg == buildingId || rowBldg == compositeBuildingId
                    if (exactBldg) return@runCatching rid
                    if (fallbackSameArea == null && (areaId.isBlank() || rowArea == areaId)) {
                        fallbackSameArea = rid
                    }
                }
                fallbackSameArea
            }.getOrNull()
            if (found != null) {
                SyncDiagnosticLog.log("ZHNY-AC", "matched via stat roomId:$found")
                return found
            }
        }

        SyncDiagnosticLog.log("ZHNY-AC", "no AC room found for baseId:$baseRoomId")
        return null
    }

    private fun postZhnyForm(path: String, formBody: String, scaToken: String, useWebVpn: Boolean): String {
        val url = if (useWebVpn) "$WEBVPN_ZHNY_PREFIX$path" else "$ZHNY_HOST$path"
        val origin = if (useWebVpn) WEBVPN_HOST else ZHNY_HOST
        val referer = if (useWebVpn) {
            "$WEBVPN_ZHNY_PREFIX/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
        } else {
            "$ZHNY_HOST/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
        }
        val cookieHeader = buildList {
            if (useWebVpn) {
                val vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if (vpnCookie.isNotEmpty()) add(vpnCookie)
            }
            add("sca.token=$scaToken")
            add("systemSign=")
        }.joinToString("; ")

        val req = Request.Builder()
            .url(url)
            .header("Accept", "application/json, text/javascript, */*; q=0.01")
            .header("Content-Type", "application/x-www-form-urlencoded; charset=UTF-8")
            .header("X-Requested-With", "XMLHttpRequest")
            .header("token", scaToken)
            .header("Origin", origin)
            .header("Referer", referer)
            .header("Cookie", cookieHeader)
            .header("User-Agent", USER_AGENT)
            .post(formBody.toByteArray(Charsets.UTF_8).toRequestBody("application/x-www-form-urlencoded; charset=UTF-8".toMediaType()))
            .build()

        client.newCall(req).execute().use { resp ->
            val body = resp.body?.string().orEmpty()
            val endpoint = path.substringAfterLast("/")
            SyncDiagnosticLog.log("ZHNY", "POST-FORM $endpoint vpn:$useWebVpn -> HTTP ${resp.code}")
            if (!resp.isSuccessful) {
                throw IllegalStateException("智慧能源接口返回 HTTP ${resp.code}")
            }
            return body
        }
    }

    private fun postZhnyJson(path: String, jsonBody: String, scaToken: String, useWebVpn: Boolean): String {
        val url = if (useWebVpn) "$WEBVPN_ZHNY_PREFIX$path" else "$ZHNY_HOST$path"
        val origin = if (useWebVpn) WEBVPN_HOST else ZHNY_HOST
        val referer = if (useWebVpn) {
            "$WEBVPN_ZHNY_PREFIX/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
        } else {
            "$ZHNY_HOST/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
        }
        val cookieHeader = buildList {
            if (useWebVpn) {
                val vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if (vpnCookie.isNotEmpty()) add(vpnCookie)
            }
            add("sca.token=$scaToken")
            add("systemSign=")
        }.joinToString("; ")

        val req = Request.Builder()
            .url(url)
            .header("Accept", "*/*")
            .header("Content-Type", "application/json;charset=UTF-8")
            .header("X-Requested-With", "XMLHttpRequest")
            .header("token", scaToken)
            .header("Origin", origin)
            .header("Referer", referer)
            .header("Cookie", cookieHeader)
            .header("User-Agent", USER_AGENT)
            .post(jsonBody.toByteArray(Charsets.UTF_8).toRequestBody(JSON_MEDIA_TYPE))
            .build()

        client.newCall(req).execute().use { resp ->
            val body = resp.body?.string().orEmpty()
            val endpoint = path.substringAfterLast("/")
            val errCode = runCatching { JSONObject(body).optInt("errcode", -999) }.getOrDefault(-999)
            SyncDiagnosticLog.log("ZHNY", "POST $endpoint vpn:$useWebVpn -> HTTP ${resp.code} err:$errCode")
            if (!resp.isSuccessful) {
                throw IllegalStateException("智慧能源接口返回 HTTP ${resp.code}")
            }
            return body
        }
    }

    private fun resolveStudentNumber(idToken: String): String {
        val savedUser = credentialStore.getCredentials().username.trim()
        if (savedUser.isNotBlank()) return savedUser
        return runCatching {
            val parts = idToken.split(".")
            if (parts.size < 2) return ""
            val payload = JSONObject(SchoolSyncClient.decodeBase64Utf8(parts[1]))
            payload.optString("ATTR_userNo", "")
                .ifBlank { payload.optString("sub", "") }
                .ifBlank { payload.optString("ATTR_uid", "") }
                .trim()
        }.getOrDefault("")
    }

    companion object {
        private const val CAS_HOST = "https://hscas.hstc.edu.cn"
        private const val ZHNY_HOST = "https://zhny.hstc.edu.cn"
        private const val DRCOM_HOST = "https://drcom.hstc.edu.cn"
        private const val WEBVPN_HOST = "https://webvpn.hstc.edu.cn"
        private const val WEBVPN_ZHNY_PREFIX =
            "$WEBVPN_HOST/https/77726476706e69737468656265737421eaff4f8569387b447d468ca88d1b203b"
        private const val ZHNY_SSO_SERVICE =
            "https://zhny.hstc.edu.cn/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA=="
        private const val WEBVPN_ZHNY_SSO_SERVICE =
            "$WEBVPN_ZHNY_PREFIX/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA=="
        private val JSON_MEDIA_TYPE = "application/json; charset=utf-8".toMediaType()
        private const val USER_AGENT =
            "Mozilla/5.0 (Linux; Android 15) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"

        private val REGEX_LEFT_MONEY = Regex(""""leftMoney"\s*:\s*([0-9]+(?:\.[0-9]+)?)""")
        private val REGEX_USE_FLOW = Regex(""""useFlow"\s*:\s*([0-9]+(?:\.[0-9]+)?)""")
        private val REGEX_PLAN_NAME = Regex(""""defaultName"\s*:\s*"([^"]+)"""")
        private val REGEX_IP_COUNT = Regex(""""ipCount"\s*:\s*(\d+)""")
        private val REGEX_IP_MAX_COUNT = Regex(""""ipMaxCount"\s*:\s*(\d+)""")
        private val REGEX_CYCLE_EXPIRE = Regex("""(\d{4}-\d{2}-\d{2})\s*</span>\s*至\s*<span[^>]*>\s*(\d{4}-\d{2}-\d{2})""")
        private val REGEX_STOP_DATE = Regex(""""stopDate"\s*:\s*(\d{13})""")
    }
}
