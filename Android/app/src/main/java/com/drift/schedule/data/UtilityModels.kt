package com.drift.schedule.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

data class UtilityUsageStats(
    val dailyAvg: Double,
    val estimatedDays: Int
)

data class DormRoomOption(
    val roomId: String,
    val label: String
)

data class UtilityMeter(
    val areaName: String,
    val roomId: String,
    val eqptId: String,
    val categoryName: String,
    val shortLabel: String,
    val eqptName: String,
    val surplus: Double,
    val surplusText: String,
    val unit: String,
    val isWater: Boolean
) {
    val historyKey: String
        get() = eqptId.ifBlank { shortLabel }

    val isLowBalance: Boolean
        get() = if (isWater) surplus < LOW_WATER_THRESHOLD else surplus < LOW_ELEC_THRESHOLD

    val isCriticalBalance: Boolean
        get() = if (isWater) surplus < CRITICAL_WATER_THRESHOLD else surplus < CRITICAL_ELEC_THRESHOLD

    companion object {
        const val LOW_BALANCE_THRESHOLD = 10.0
        const val LOW_ELEC_THRESHOLD = 15.0
        const val CRITICAL_ELEC_THRESHOLD = 8.0
        const val LOW_WATER_THRESHOLD = 3.0
        const val CRITICAL_WATER_THRESHOLD = 1.5
    }
}

data class NetFeeInfo(
    val leftMoney: Double = 0.0,
    val leftMoneyText: String = "0.00",
    val planName: String = "",
    val expireDate: String = "",
    val usedFlowGbText: String = "",
    val onlineCount: Int = 0,
    val maxOnlineCount: Int = 0
) {
    fun daysUntilExpire(): Long? {
        if (expireDate.isBlank()) return null
        return runCatching {
            val exp = java.time.LocalDate.parse(expireDate.take(10))
            java.time.temporal.ChronoUnit.DAYS.between(java.time.LocalDate.now(), exp)
        }.getOrNull()
    }

    val shortExpireLabel: String
        get() = when {
            expireDate.length >= 10 -> expireDate.substring(5, 10) + "到期"
            else -> "¥$leftMoneyText"
        }

    val isExpiringSoon: Boolean
        get() {
            val days = daysUntilExpire()
            return days != null && days <= 3L
        }
}

data class UtilitySnapshot(
    val roomLabel: String = "",
    val meters: List<UtilityMeter> = emptyList(),
    val netFee: NetFeeInfo? = null,
    val usageStats: Map<String, UtilityUsageStats> = emptyMap(),
    val availableRooms: List<DormRoomOption> = emptyList(),
    val updatedAtMillis: Long = 0L
) {
    val hasData: Boolean get() = meters.isNotEmpty() || netFee != null

    fun lowBalanceCount(threshold: Double = UtilityMeter.LOW_BALANCE_THRESHOLD): Int {
        val meterLow = meters.count { m ->
            if (m.isWater) m.surplus < minOf(threshold, UtilityMeter.LOW_WATER_THRESHOLD)
            else m.surplus < maxOf(threshold, UtilityMeter.LOW_ELEC_THRESHOLD)
        }
        val netLow = if (netFee?.isExpiringSoon == true) 1 else 0
        return meterLow + netLow
    }

    val hasLowBalance: Boolean get() = lowBalanceCount() > 0

    fun compactSummary(): String {
        if (!hasData) return "未获取"
        val water = meters.firstOrNull { it.isWater }
        val elec = meters.filter { !it.isWater }
        val parts = mutableListOf<String>()
        if (elec.isNotEmpty()) parts.add("电${elec.first().surplusText}°")
        if (water != null) parts.add("水${water.surplusText}吨")
        if (netFee != null) parts.add("网${netFee.shortExpireLabel}")
        return parts.joinToString(" · ").ifBlank { "${meters.size}项表具" }
    }
}

class UtilityRepository(context: Context) {

    private val cacheFile = File(context.applicationContext.filesDir, CACHE_FILE_NAME)
    private val historyFile = File(context.applicationContext.filesDir, HISTORY_FILE_NAME)
    private val appPrefs = AppPreferences(context.applicationContext)

    var selectedDormRoomId: String
        get() = appPrefs.selectedDormRoomId
        set(value) { appPrefs.selectedDormRoomId = value }

    var customDormLabel: String
        get() = appPrefs.customDormLabel
        set(value) { appPrefs.customDormLabel = value }

    /** Clears cached water/electricity meters & usage history when switching dorms (keeps campus net info). */
    fun clearMetersAndHistory(): UtilitySnapshot {
        historyFile.delete()
        val current = load()
        val cleared = UtilitySnapshot(
            roomLabel = customDormLabel,
            meters = emptyList(),
            netFee = current.netFee,
            updatedAtMillis = 0L,
            usageStats = emptyMap()
        )
        save(cleared)
        return cleared
    }

    fun load(): UtilitySnapshot {
        if (!cacheFile.exists()) return UtilitySnapshot()
        return runCatching {
            val root = JSONObject(cacheFile.readText(Charsets.UTF_8))
            val roomLabel = root.optString("roomLabel", "")
            val updatedAt = root.optLong("updatedAtMillis", 0L)
            val arr = root.optJSONArray("meters") ?: JSONArray()
            val meters = buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    val surplusText = o.optString("surplusText", "0.00")
                    add(
                        UtilityMeter(
                            areaName = o.optString("areaName", ""),
                            roomId = o.optString("roomId", ""),
                            eqptId = o.optString("eqptId", ""),
                            categoryName = o.optString("categoryName", ""),
                            shortLabel = o.optString("shortLabel", ""),
                            eqptName = o.optString("eqptName", ""),
                            surplus = o.optDouble("surplus", surplusText.toDoubleOrNull() ?: 0.0),
                            surplusText = surplusText,
                            unit = o.optString("unit", "度"),
                            isWater = o.optBoolean("isWater", false)
                        )
                    )
                }
            }
            val netObj = root.optJSONObject("netFee")
            val netFee = if (netObj != null) {
                val lmText = netObj.optString("leftMoneyText", "0.00")
                NetFeeInfo(
                    leftMoney = netObj.optDouble("leftMoney", lmText.toDoubleOrNull() ?: 0.0),
                    leftMoneyText = lmText,
                    planName = netObj.optString("planName", ""),
                    expireDate = netObj.optString("expireDate", ""),
                    usedFlowGbText = netObj.optString("usedFlowGbText", ""),
                    onlineCount = netObj.optInt("onlineCount", 0),
                    maxOnlineCount = netObj.optInt("maxOnlineCount", 0)
                )
            } else {
                null
            }
            val roomsArr = root.optJSONArray("availableRooms") ?: JSONArray()
            val availableRooms = buildList {
                for (i in 0 until roomsArr.length()) {
                    val ro = roomsArr.optJSONObject(i) ?: continue
                    val rid = ro.optString("roomId", "").trim()
                    val lbl = ro.optString("label", "").trim()
                    if (rid.isNotEmpty() || lbl.isNotEmpty()) {
                        add(DormRoomOption(roomId = rid, label = lbl.ifBlank { rid }))
                    }
                }
            }
            val statsMap = computeAllUsageStats(meters)
            UtilitySnapshot(
                roomLabel = roomLabel,
                meters = meters,
                netFee = netFee,
                usageStats = statsMap,
                availableRooms = availableRooms,
                updatedAtMillis = updatedAt
            )
        }.getOrDefault(UtilitySnapshot())
    }

    fun save(snapshot: UtilitySnapshot): UtilitySnapshot {
        recordHistory(snapshot.meters)
        val enriched = snapshot.copy(usageStats = computeAllUsageStats(snapshot.meters))
        runCatching {
            val arr = JSONArray()
            for (m in enriched.meters) {
                arr.put(
                    JSONObject().apply {
                        put("areaName", m.areaName)
                        put("roomId", m.roomId)
                        put("eqptId", m.eqptId)
                        put("categoryName", m.categoryName)
                        put("shortLabel", m.shortLabel)
                        put("eqptName", m.eqptName)
                        put("surplus", m.surplus)
                        put("surplusText", m.surplusText)
                        put("unit", m.unit)
                        put("isWater", m.isWater)
                    }
                )
            }
            val roomsJsonArr = JSONArray()
            for (r in enriched.availableRooms) {
                roomsJsonArr.put(
                    JSONObject().apply {
                        put("roomId", r.roomId)
                        put("label", r.label)
                    }
                )
            }
            val root = JSONObject().apply {
                put("roomLabel", enriched.roomLabel)
                put("updatedAtMillis", enriched.updatedAtMillis)
                put("meters", arr)
                put("availableRooms", roomsJsonArr)
                enriched.netFee?.let { nf ->
                    put(
                        "netFee",
                        JSONObject().apply {
                            put("leftMoney", nf.leftMoney)
                            put("leftMoneyText", nf.leftMoneyText)
                            put("planName", nf.planName)
                            put("expireDate", nf.expireDate)
                            put("usedFlowGbText", nf.usedFlowGbText)
                            put("onlineCount", nf.onlineCount)
                            put("maxOnlineCount", nf.maxOnlineCount)
                        }
                    )
                }
            }
            val tmp = File(cacheFile.parentFile, "$CACHE_FILE_NAME.tmp")
            tmp.writeText(root.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(cacheFile)) {
                cacheFile.writeText(root.toString(), Charsets.UTF_8)
                tmp.delete()
            }
        }
        return enriched
    }

    private fun recordHistory(meters: List<UtilityMeter>) {
        if (meters.isEmpty()) return
        runCatching {
            val root = if (historyFile.exists()) {
                runCatching { JSONObject(historyFile.readText(Charsets.UTF_8)) }.getOrDefault(JSONObject())
            } else {
                JSONObject()
            }
            val todayStr = java.time.LocalDate.now().toString()
            val cutoff = java.time.LocalDate.now().minusDays(MAX_HISTORY_DAYS.toLong())

            for (meter in meters) {
                val key = meter.historyKey
                val meterObj = root.optJSONObject(key) ?: JSONObject()
                meterObj.put(todayStr, meter.surplus)

                // Prune entries older than 14 days
                val pruned = JSONObject()
                val dateKeys = mutableListOf<String>()
                val iter = meterObj.keys()
                while (iter.hasNext()) {
                    val d = iter.next()
                    val parsed = runCatching { java.time.LocalDate.parse(d) }.getOrNull()
                    if (parsed != null && !parsed.isBefore(cutoff)) {
                        dateKeys.add(d)
                    }
                }
                dateKeys.sorted().takeLast(MAX_HISTORY_DAYS).forEach { d ->
                    pruned.put(d, meterObj.optDouble(d, 0.0))
                }
                root.put(key, pruned)
            }
            historyFile.writeText(root.toString(), Charsets.UTF_8)
        }
    }

    private fun computeAllUsageStats(meters: List<UtilityMeter>): Map<String, UtilityUsageStats> {
        if (meters.isEmpty() || !historyFile.exists()) return emptyMap()
        val root = runCatching { JSONObject(historyFile.readText(Charsets.UTF_8)) }.getOrNull() ?: return emptyMap()
        val result = mutableMapOf<String, UtilityUsageStats>()
        for (meter in meters) {
            val meterObj = root.optJSONObject(meter.historyKey) ?: continue
            val points = mutableListOf<Pair<java.time.LocalDate, Double>>()
            val iter = meterObj.keys()
            while (iter.hasNext()) {
                val dStr = iter.next()
                val d = runCatching { java.time.LocalDate.parse(dStr) }.getOrNull() ?: continue
                points.add(d to meterObj.optDouble(dStr, 0.0))
            }
            points.sortBy { it.first }
            if (points.size < 2) continue

            var totalConsumed = 0.0
            var totalDays = 0L
            for (i in 1 until points.size) {
                val (prevDate, prevVal) = points[i - 1]
                val (currDate, currVal) = points[i]
                val delta = prevVal - currVal
                // If balance jumped upward, treat as recharge and skip this interval
                if (delta < 0.0) continue
                val gap = java.time.temporal.ChronoUnit.DAYS.between(prevDate, currDate).coerceAtLeast(1L)
                totalConsumed += delta
                totalDays += gap
            }
            if (totalDays > 0L && totalConsumed > 0.01) {
                val dailyAvg = totalConsumed / totalDays.toDouble()
                val estDays = (meter.surplus / dailyAvg).toInt().coerceIn(0, 999)
                result[meter.historyKey] = UtilityUsageStats(dailyAvg = dailyAvg, estimatedDays = estDays)
            }
        }
        return result
    }

    fun clear() {
        runCatching { if (cacheFile.exists()) cacheFile.delete() }
        runCatching { if (historyFile.exists()) historyFile.delete() }
    }

    companion object {
        private const val CACHE_FILE_NAME = "utility_cache.json"
        private const val HISTORY_FILE_NAME = "utility_history.json"
        private const val MAX_HISTORY_DAYS = 14
    }
}
