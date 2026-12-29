package com.drift.schedule.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

enum class ScheduleOverrideType(val raw: String) {
    MODIFY("modify"),
    SKIP("skip"),
    CUSTOM("custom");

    companion object {
        fun fromRaw(raw: String?): ScheduleOverrideType =
            entries.firstOrNull { it.raw == raw } ?: MODIFY
    }
}

enum class ScheduleOverrideScope(val raw: String) {
    SINGLE_WEEK("singleWeek"),
    FROM_WEEK("fromWeek"),
    ALL_WEEKS("allWeeks");

    companion object {
        fun fromRaw(raw: String?): ScheduleOverrideScope =
            entries.firstOrNull { it.raw == raw } ?: ALL_WEEKS
    }
}

/**
 * Cross-platform unified local schedule override patch (100% identical JSON schema to iOS & HarmonyOS).
 * Stored separately from the read-only JWXT base schedule so campus sync never overwrites user edits.
 */
data class ScheduleOverride(
    val id: String = UUID.randomUUID().toString(),
    val type: String, // "modify" | "skip" | "custom"
    val courseKey: String? = null,
    val scope: String = ScheduleOverrideScope.ALL_WEEKS.raw, // "singleWeek" | "fromWeek" | "allWeeks"
    val targetWeek: Int? = null,
    val name: String? = null,
    val location: String? = null,
    val teacher: String? = null,
    val dayOfWeek: Int? = null,
    val startSection: Int? = null,
    val endSection: Int? = null,
    val weeks: List<Int>? = null,
    val colorIndex: Int? = null
) {
    val overrideType: ScheduleOverrideType get() = ScheduleOverrideType.fromRaw(type)
    val overrideScope: ScheduleOverrideScope get() = ScheduleOverrideScope.fromRaw(scope)

    val summaryTitle: String
        get() {
            if (!name.isNullOrBlank()) return name
            val first = courseKey?.substringBefore("|")
            if (!first.isNullOrBlank()) return first
            return "未命名日程"
        }

    val summaryBadge: String
        get() = when (overrideType) {
            ScheduleOverrideType.MODIFY -> "已修改"
            ScheduleOverrideType.SKIP -> when (overrideScope) {
                ScheduleOverrideScope.SINGLE_WEEK -> "单周停课"
                ScheduleOverrideScope.FROM_WEEK -> "后续停课"
                ScheduleOverrideScope.ALL_WEEKS -> "已隐藏"
            }
            ScheduleOverrideType.CUSTOM -> "自建日程"
        }

    val summarySubtitle: String
        get() {
            val parts = mutableListOf<String>()
            when {
                overrideScope == ScheduleOverrideScope.SINGLE_WEEK && targetWeek != null -> {
                    parts.add("仅第 $targetWeek 周")
                }
                overrideScope == ScheduleOverrideScope.FROM_WEEK && targetWeek != null -> {
                    parts.add("第 $targetWeek 周及以后")
                }
                else -> {
                    parts.add("全部周次")
                }
            }
            val d = dayOfWeek
            if (d != null && d in 1..7) {
                val names = listOf("", "周一", "周二", "周三", "周四", "周五", "周六", "周日")
                if (startSection != null && endSection != null) {
                    parts.add("${names[d]} 第$startSection-${endSection}节")
                } else {
                    parts.add(names[d])
                }
            }
            if (!location.isNullOrBlank()) parts.add(location)
            if (colorIndex != null) parts.add("自定义配色")
            return parts.joinToString(" · ")
        }

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("type", type)
        if (courseKey != null) put("courseKey", courseKey)
        put("scope", scope)
        if (targetWeek != null) put("targetWeek", targetWeek)
        if (name != null) put("name", name)
        if (location != null) put("location", location)
        if (teacher != null) put("teacher", teacher)
        if (dayOfWeek != null) put("dayOfWeek", dayOfWeek)
        if (startSection != null) put("startSection", startSection)
        if (endSection != null) put("endSection", endSection)
        if (weeks != null) put("weeks", JSONArray(weeks))
        if (colorIndex != null) put("colorIndex", colorIndex)
    }

    companion object {
        fun fromJson(obj: JSONObject): ScheduleOverride? {
            val type = obj.optString("type", "").takeIf { it.isNotBlank() } ?: return null
            val weeksArr = obj.optJSONArray("weeks")
            val weeksList = if (weeksArr != null) {
                (0 until weeksArr.length()).mapNotNull { idx ->
                    val v = weeksArr.optInt(idx, -1)
                    if (v > 0) v else null
                }
            } else null

            return ScheduleOverride(
                id = obj.optString("id", "").ifBlank { UUID.randomUUID().toString() },
                type = type,
                courseKey = obj.optString("courseKey", "").takeIf { it.isNotBlank() && !obj.isNull("courseKey") },
                scope = obj.optString("scope", ScheduleOverrideScope.ALL_WEEKS.raw).ifBlank { ScheduleOverrideScope.ALL_WEEKS.raw },
                targetWeek = if (obj.has("targetWeek") && !obj.isNull("targetWeek")) obj.optInt("targetWeek") else null,
                name = if (obj.has("name") && !obj.isNull("name")) obj.optString("name") else null,
                location = if (obj.has("location") && !obj.isNull("location")) obj.optString("location") else null,
                teacher = if (obj.has("teacher") && !obj.isNull("teacher")) obj.optString("teacher") else null,
                dayOfWeek = if (obj.has("dayOfWeek") && !obj.isNull("dayOfWeek")) obj.optInt("dayOfWeek") else null,
                startSection = if (obj.has("startSection") && !obj.isNull("startSection")) obj.optInt("startSection") else null,
                endSection = if (obj.has("endSection") && !obj.isNull("endSection")) obj.optInt("endSection") else null,
                weeks = weeksList,
                colorIndex = if (obj.has("colorIndex") && !obj.isNull("colorIndex")) obj.optInt("colorIndex") else null
            )
        }
    }
}

/**
 * Pure merge engine combining the read-only JWXT base schedule with local `ScheduleOverride` patches.
 * 1:1 port of iOS `ScheduleOverrideEngine`.
 */
object ScheduleOverrideEngine {
    fun apply(overrides: List<ScheduleOverride>, base: ParsedSchedule): ParsedSchedule {
        if (overrides.isEmpty()) return base

        val resultCourses = mutableListOf<CourseRule>()

        for (baseCourse in base.courses) {
            val key = baseCourse.stableCourseKey
            val matching = overrides.filter { it.courseKey == key && it.overrideType != ScheduleOverrideType.CUSTOM }

            if (matching.isEmpty()) {
                resultCourses.add(baseCourse)
                continue
            }

            // 1. Check allWeeks skip
            if (matching.any { it.overrideType == ScheduleOverrideType.SKIP && it.overrideScope == ScheduleOverrideScope.ALL_WEEKS }) {
                continue
            }

            // 2. Apply allWeeks modify patches in order
            var workingTitle = baseCourse.title
            var workingRoom = baseCourse.room
            var workingTeacher = baseCourse.teacher
            var workingDay = baseCourse.weekday
            var workingStart = baseCourse.startSection
            var workingEnd = baseCourse.endSection
            var workingWeeks = baseCourse.weeks
            var workingColor: Int? = baseCourse.colorIndexOverride
            var appliedAllWeeksId: String? = null

            for (patch in matching) {
                if (patch.overrideType == ScheduleOverrideType.MODIFY && patch.overrideScope == ScheduleOverrideScope.ALL_WEEKS) {
                    if (!patch.name.isNullOrEmpty()) workingTitle = patch.name
                    if (patch.location != null) workingRoom = patch.location
                    if (patch.teacher != null) workingTeacher = patch.teacher
                    if (patch.dayOfWeek != null && patch.dayOfWeek in 1..7) workingDay = patch.dayOfWeek
                    if (patch.startSection != null && patch.startSection >= 1) workingStart = patch.startSection
                    if (patch.endSection != null && patch.endSection >= workingStart) workingEnd = patch.endSection
                    if (!patch.weeks.isNullOrEmpty()) workingWeeks = patch.weeks
                    if (patch.colorIndex != null) workingColor = patch.colorIndex
                    appliedAllWeeksId = patch.id
                }
            }

            // 3. Collect singleWeek skips, fromWeek skips & singleWeek modifies
            val skippedWeeks = matching
                .filter { it.overrideType == ScheduleOverrideType.SKIP && it.overrideScope == ScheduleOverrideScope.SINGLE_WEEK }
                .mapNotNull { it.targetWeek }
                .toSet()

            val minSkipFromWeek = matching
                .filter { it.overrideType == ScheduleOverrideType.SKIP && it.overrideScope == ScheduleOverrideScope.FROM_WEEK }
                .mapNotNull { it.targetWeek }
                .minOrNull()

            fun isWeekSkipped(week: Int): Boolean =
                week in skippedWeeks || (minSkipFromWeek != null && week >= minSkipFromWeek)

            val singleWeekMods = matching
                .filter { it.overrideType == ScheduleOverrideType.MODIFY && it.overrideScope == ScheduleOverrideScope.SINGLE_WEEK && it.targetWeek != null }

            val overriddenWeeks = singleWeekMods.mapNotNull { it.targetWeek }.toSet()
            val remainingWeeks = workingWeeks.filter { !isWeekSkipped(it) && it !in overriddenWeeks }

            if (remainingWeeks.isNotEmpty()) {
                resultCourses.add(
                    CourseRule(
                        title = workingTitle,
                        room = workingRoom,
                        teacher = workingTeacher,
                        startSection = workingStart,
                        endSection = workingEnd,
                        weekday = workingDay,
                        weeks = remainingWeeks,
                        parity = baseCourse.parity,
                        originCourseKey = key,
                        colorIndexOverride = workingColor,
                        overrideId = appliedAllWeeksId,
                        isCustom = false
                    )
                )
            }

            // Emit single-week modified splits
            val groupedByWeek = singleWeekMods.groupBy { it.targetWeek!! }
            for ((week, patches) in groupedByWeek.entries.sortedBy { it.key }) {
                if (isWeekSkipped(week)) continue
                var sTitle = workingTitle
                var sRoom = workingRoom
                var sTeacher = workingTeacher
                var sDay = workingDay
                var sStart = workingStart
                var sEnd = workingEnd
                var sColor = workingColor
                var lastId = patches.lastOrNull()?.id

                for (p in patches) {
                    if (!p.name.isNullOrEmpty()) sTitle = p.name
                    if (p.location != null) sRoom = p.location
                    if (p.teacher != null) sTeacher = p.teacher
                    if (p.dayOfWeek != null && p.dayOfWeek in 1..7) sDay = p.dayOfWeek
                    if (p.startSection != null && p.startSection >= 1) sStart = p.startSection
                    if (p.endSection != null && p.endSection >= sStart) sEnd = p.endSection
                    if (p.colorIndex != null) sColor = p.colorIndex
                    lastId = p.id
                }

                resultCourses.add(
                    CourseRule(
                        title = sTitle,
                        room = sRoom,
                        teacher = sTeacher,
                        startSection = sStart,
                        endSection = sEnd,
                        weekday = sDay,
                        weeks = listOf(week),
                        parity = WeekParity.ALL,
                        originCourseKey = key,
                        colorIndexOverride = sColor,
                        overrideId = lastId,
                        isCustom = false
                    )
                )
            }
        }

        // 4. Append custom events
        for (custom in overrides) {
            if (custom.overrideType != ScheduleOverrideType.CUSTOM) continue
            val title = custom.name?.trim().orEmpty()
            if (title.isEmpty()) continue
            val day = (custom.dayOfWeek ?: 1).coerceIn(1, 7)
            val startSec = (custom.startSection ?: 1).coerceAtLeast(1)
            val endSec = (custom.endSection ?: startSec).coerceAtLeast(startSec)
            val weeks = when {
                !custom.weeks.isNullOrEmpty() -> custom.weeks
                custom.targetWeek != null -> listOf(custom.targetWeek)
                else -> (1..20).toList()
            }
            resultCourses.add(
                CourseRule(
                    title = title,
                    room = custom.location.orEmpty(),
                    teacher = custom.teacher.orEmpty(),
                    startSection = startSec,
                    endSection = endSec,
                    weekday = day,
                    weeks = weeks,
                    parity = WeekParity.ALL,
                    originCourseKey = custom.courseKey ?: "custom|${custom.id}",
                    colorIndexOverride = custom.colorIndex,
                    overrideId = custom.id,
                    isCustom = true
                )
            )
        }

        return base.copy(courses = resultCourses)
    }
}

class ScheduleOverrideRepository(private val context: Context) {

    private val file: File
        get() = File(context.applicationContext.filesDir, FILE_NAME)

    fun load(): List<ScheduleOverride> {
        val f = file
        if (!f.exists()) return emptyList()
        return runCatching {
            val arr = JSONArray(f.readText(Charsets.UTF_8))
            parseJsonArray(arr)
        }.getOrDefault(emptyList())
    }

    fun save(overrides: List<ScheduleOverride>) {
        val arr = JSONArray()
        overrides.forEach { arr.put(it.toJson()) }
        val tmp = File(context.applicationContext.filesDir, "$FILE_NAME.tmp")
        tmp.writeText(arr.toString(), Charsets.UTF_8)
        val target = file
        if (!tmp.renameTo(target)) {
            target.writeText(arr.toString(), Charsets.UTF_8)
            tmp.delete()
        }
    }

    fun addOrUpdate(override: ScheduleOverride): List<ScheduleOverride> {
        val list = load().toMutableList()
        val idx = list.indexOfFirst { it.id == override.id }
        if (idx >= 0) {
            list[idx] = override
        } else {
            list.add(override)
        }
        save(list)
        return list
    }

    fun removeById(id: String): List<ScheduleOverride> {
        val list = load().filterNot { it.id == id }
        save(list)
        return list
    }

    fun removeForCourseKey(courseKey: String): List<ScheduleOverride> {
        val list = load().filterNot { it.courseKey == courseKey }
        save(list)
        return list
    }

    fun clearAll(): List<ScheduleOverride> {
        file.delete()
        return emptyList()
    }

    companion object {
        private const val FILE_NAME = "schedule_overrides.json"

        fun parseJsonArray(arr: JSONArray): List<ScheduleOverride> {
            val result = mutableListOf<ScheduleOverride>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                ScheduleOverride.fromJson(obj)?.let { result.add(it) }
            }
            return result
        }

        fun toJsonArray(overrides: List<ScheduleOverride>): JSONArray {
            val arr = JSONArray()
            overrides.forEach { arr.put(it.toJson()) }
            return arr
        }
    }
}
