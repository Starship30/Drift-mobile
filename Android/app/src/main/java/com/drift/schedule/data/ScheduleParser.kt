package com.drift.schedule.data

import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters

object ScheduleParser {

    const val DEFAULT_SEMESTER_START = "2026-09-07"
    const val MAX_CACHE_BYTES = 8 * 1024 * 1024

    // Official HSTC 1–12 period start minutes verified from JWXT HAR:
    // 07:50, 08:45, 09:50, 10:45, 11:40, 14:00, 14:55, 16:00, 16:55, 19:15, 20:10, 21:05
    private val DEFAULT_PERIOD_STARTS = intArrayOf(
        470, 525, 590, 645, 700, 840, 895, 960, 1015, 1155, 1210, 1265
    )

    private val DATE_REGEX = Regex("""^\d{4}-\d{2}-\d{2}$""")
    private val TIME_REGEX = Regex("""^\d{2}:\d{2}$""")
    private val WEEK_LOCAL_REGEX = Regex("""^(\d+)(?:-(\d+))?$""")
    private val WEEK_REMOTE_REGEX = Regex("""^(\d+)(?:-(\d+))?(?:周)?(?:\(([单双])(?:周)?\)|([单双])(?:周)?)?$""")

    fun parseDateOnly(text: String): LocalDate {
        require(DATE_REGEX.matches(text)) { "日期格式须为 YYYY-MM-DD：$text" }
        val date = LocalDate.parse(text, DateTimeFormatter.ISO_LOCAL_DATE)
        require(date.year in 1601..9999) { "年份超出范围：$text" }
        return date
    }

    fun alignToMonday(date: LocalDate): LocalDate {
        return date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
    }

    fun parseMonday(text: String): LocalDate {
        val date = parseDateOnly(text)
        require(date.dayOfWeek == DayOfWeek.MONDAY) { "开学基准日必须是星期一：$text" }
        return date
    }

    fun parseAndAlignMonday(text: String): LocalDate {
        return alignToMonday(parseDateOnly(text.trim().take(10)))
    }

    /**
     * Infers Week 1 Monday from course rows that contain concrete `date` plus `weeks`/`weekstate`
     * when the semester API did not supply a start date.
     */
    fun inferSemesterMondayFromRows(rows: List<JSONObject>): LocalDate? {
        for (row in rows) {
            val dateStr = row.optString("date", "").trim().take(10)
            if (!DATE_REGEX.matches(dateStr)) continue
            val rowDate = runCatching { parseDateOnly(dateStr) }.getOrNull() ?: continue
            val weeksRaw = row.opt("weeks") ?: row.opt("weekstate") ?: continue
            val parsedWeeks = runCatching { parseWeeks(weeksRaw, remote = true) }.getOrNull()
            if (parsedWeeks != null && parsedWeeks.size == 1) {
                val weekNum = parsedWeeks.first()
                return alignToMonday(rowDate.minusWeeks((weekNum - 1).toLong()))
            }
        }
        // Fallback: use earliest row date and its first listed week
        val earliest = rows.mapNotNull { row ->
            val dateStr = row.optString("date", "").trim().take(10)
            val d = runCatching { parseDateOnly(dateStr) }.getOrNull() ?: return@mapNotNull null
            val w = runCatching {
                parseWeeks(row.opt("weeks") ?: row.opt("weekstate"), remote = true).firstOrNull()
            }.getOrNull() ?: 1
            d to w
        }.minByOrNull { it.first }
        return earliest?.let { (d, w) -> alignToMonday(d.minusWeeks((w - 1).toLong())) }
    }

    fun removeOverrideSemesterStart(rawJson: String): String {
        val root = JSONObject(rawJson)
        val overrides = root.optJSONObject("overrides") ?: return rawJson
        if (!overrides.has("semesterStartDate")) return rawJson
        overrides.remove("semesterStartDate")
        root.put("overrides", overrides)
        return root.toString()
    }

    fun parseMinutes(text: String): Int {
        require(TIME_REGEX.matches(text)) { "时间格式须为 HH:mm：$text" }
        val parts = text.split(":")
        val h = parts[0].toInt()
        val m = parts[1].toInt()
        require(h in 0..23 && m in 0..59) { "无效时间：$text" }
        return h * 60 + m
    }

    fun parseWeeks(value: Any?, remote: Boolean = false): List<Int> {
        if (value is JSONArray) {
            require(value.length() > 0) { "周次数组不能为空" }
            val set = sortedSetOf<Int>()
            for (i in 0 until value.length()) {
                val w = value.getInt(i)
                require(w in 1..54) { "无效周次：$w" }
                set.add(w)
            }
            return set.toList()
        }
        require(value is String) { "周次必须是数组或字符串" }
        var text = value.replace("，", ",")
        if (remote) {
            text = text.replace(Regex("""\s"""), "")
                .replace("、", ",")
                .replace("（", "(")
                .replace("）", ")")
        }
        val set = sortedSetOf<Int>()
        val regex = if (remote) WEEK_REMOTE_REGEX else WEEK_LOCAL_REGEX
        for (part in text.split(",")) {
            val match = regex.matchEntire(part.trim())
                ?: throw IllegalArgumentException("无法解析周次片段：$part")
            val first = match.groupValues[1].toInt()
            val last = match.groupValues[2].ifEmpty { match.groupValues[1] }.toInt()
            require(first in 1..54 && last in first..54) { "周次范围无效：$part" }
            val parity = if (remote) {
                match.groupValues[3].ifEmpty { match.groupValues[4] }
            } else {
                ""
            }
            for (w in first..last) {
                if (parity.isEmpty() || (w % 2 == if (parity == "单") 1 else 0)) {
                    set.add(w)
                }
            }
        }
        require(set.isNotEmpty()) { "解析周次结果为空" }
        return set.toList()
    }

    fun parseScheduleJson(jsonText: String): ParsedSchedule {
        val bytes = jsonText.toByteArray(Charsets.UTF_8)
        require(bytes.size <= MAX_CACHE_BYTES) { "课表文件超过 8 MiB 上限" }

        val root = JSONObject(jsonText)
        val coverage = root.optJSONObject("coverage")
        if (coverage != null && !coverage.optBoolean("complete", false)) {
            throw IllegalArgumentException("缓存缺少完整学期标记")
        }

        val normalized = root.has("semesterStartDate")
        val overrides = if (normalized) root.optJSONObject("overrides") else null

        val startStr = if (normalized) {
            if (overrides != null && overrides.has("semesterStartDate") && !overrides.isNull("semesterStartDate")) {
                overrides.getString("semesterStartDate")
            } else {
                root.getString("semesterStartDate")
            }
        } else {
            root.getString("semester_start")
        }
        val start = parseAndAlignMonday(startStr)

        val baseCourses = root.getJSONArray("courses")
        require(baseCourses.length() <= 300) { "课程数量超出上限" }

        var maximum = 1
        val rawCourseObjects = mutableListOf<JSONObject>()

        if (normalized && overrides != null && overrides.has("courses") && !overrides.isNull("courses")) {
            val overrideCourses = overrides.getJSONArray("courses")
            require(overrideCourses.length() <= 300) { "调课课程数量超出上限" }
            for (i in 0 until overrideCourses.length()) {
                val obj = overrideCourses.getJSONObject(i)
                rawCourseObjects.add(obj)
                val endP = readIntAlias(obj, "end_period", "结束节次", fallback = readSectionEnd(obj))
                maximum = maxOf(maximum, endP)
            }
        } else if (normalized) {
            for (i in 0 until baseCourses.length()) {
                val c = baseCourses.getJSONObject(i)
                val endSec = c.getInt("endSection")
                require(endSec in 1..30) { "结束节次无效：$endSec" }
                maximum = maxOf(maximum, endSec)
                val converted = JSONObject().apply {
                    put("title", c.getString("name"))
                    put("weekday", c.getInt("weekday"))
                    put("start_period", c.getInt("startSection"))
                    put("end_period", endSec)
                    put("weeks", c.get("weeks"))
                    put("location", joinStringArray(c.optJSONArray("rooms")))
                    put("teacher", joinStringArray(c.optJSONArray("teachers")))
                }
                rawCourseObjects.add(converted)
            }
        } else {
            for (i in 0 until baseCourses.length()) {
                val obj = baseCourses.getJSONObject(i)
                rawCourseObjects.add(obj)
                val endP = readIntAlias(obj, "end_period", "结束节次", fallback = readSectionEnd(obj))
                maximum = maxOf(maximum, endP)
            }
        }

        val rangesJson = (if (normalized) root.optJSONArray("sectionTimes") else root.optJSONArray("section_time_ranges"))
            ?: JSONArray()
        val ranges = mutableListOf<SectionRange>()
        for (i in 0 until rangesJson.length()) {
            val r = rangesJson.getJSONObject(i)
            val first = r.getInt("startSection")
            val last = r.getInt("endSection")
            require(first in 1..30 && last in first..30) { "课段时间节次范围无效" }
            val sMin = parseMinutes(r.getString("startTime"))
            val eMin = parseMinutes(r.getString("endTime"))
            require(eMin > sMin) { "课段结束时间必须晚于开始时间" }
            ranges.add(SectionRange(first, last, sMin, eMin))
            maximum = maxOf(maximum, last)
        }

        val periodsList = mutableListOf<Triple<Int, String, String>>()
        when {
            root.has("periods") && !root.isNull("periods") -> {
                val arr = root.getJSONArray("periods")
                val seen = linkedMapOf<Int, Triple<Int, String, String>>()
                for (i in 0 until arr.length()) {
                    val p = arr.getJSONObject(i)
                    val num = p.getInt("number")
                    if (!seen.containsKey(num)) {
                        seen[num] = Triple(num, p.optString("start", ""), p.optString("end", ""))
                    }
                }
                if (normalized) {
                    for (n in 1..maximum) {
                        seen.putIfAbsent(n, Triple(n, "", ""))
                    }
                }
                periodsList.addAll(seen.values.sortedBy { it.first })
            }
            normalized && (ranges.isNotEmpty() || rawCourseObjects.isNotEmpty()) -> {
                val starts = mutableMapOf<Int, Int>()
                val ends = mutableMapOf<Int, Int>()
                for (r in ranges) {
                    starts[r.startSection] = r.startMinutes
                    ends[r.endSection] = r.endMinutes
                }
                for (n in 1..maxOf(maximum, 12)) {
                    val s = starts[n]
                    val e = ends[n]
                    val fallback = DEFAULT_COLLEGE_PERIODS[n]
                    when {
                        s != null && e != null -> periodsList.add(Triple(n, formatMinutes(s), formatMinutes(e)))
                        fallback != null -> periodsList.add(Triple(n, formatMinutes(fallback.startMinutes), formatMinutes(fallback.endMinutes)))
                        else -> periodsList.add(Triple(n, "", ""))
                    }
                }
            }
            else -> {
                DEFAULT_PERIOD_STARTS.forEachIndexed { idx, min ->
                    periodsList.add(Triple(idx + 1, formatMinutes(min), formatMinutes(min + 45)))
                }
            }
        }

        val lookup = linkedMapOf<Int, PeriodTime>()
        var previousEnd = -1
        for ((num, startText, endText) in periodsList) {
            require(num in 1..30 && !lookup.containsKey(num)) { "节次编号无效或重复：$num" }
            val unknown = ranges.isNotEmpty() && startText.isEmpty() && endText.isEmpty()
            val a = if (unknown) -1 else parseMinutes(startText)
            val b = if (unknown) -1 else parseMinutes(endText)
            if (!unknown) {
                require(b > a && a >= previousEnd) { "作息时间顺序冲突：第${num}节" }
                previousEnd = b
            }
            lookup[num] = PeriodTime(num, a, b)
        }

        val parsedCourses = rawCourseObjects.map { c ->
            val periodRaw = readAnyAlias(c, "period", "节次")?.toString().orEmpty()
            val periodParts = periodRaw.split("-")
            val title = readStringAlias(c, "title", "课程名称", readStringAlias(c, "course", "课程", ""))
            val room = readStringAlias(c, "location", "教室", readStringAlias(c, "room", "教室", ""))
            val teacher = readStringAlias(c, "teacher", "教师", "")
            val first = readIntAlias(
                c, "start_period", "开始节次",
                fallback = periodParts.getOrNull(0)?.toIntOrNull() ?: 1
            )
            val last = readIntAlias(
                c, "end_period", "结束节次",
                fallback = periodParts.getOrNull(1)?.toIntOrNull() ?: first
            )
            require(first in 1..30 && last in first..30) { "课程节次范围无效：$title" }
            val weekday = readIntAlias(c, "weekday", "星期", fallback = 1)
            require(weekday in 1..7) { "星期无效：$weekday" }
            val parityText = readStringAlias(
                c, "parity", "单双周",
                readStringAlias(c, "odd_even_week", "odd/even week", "all")
            )
            val parity = when (parityText) {
                "odd", "单", "单周" -> WeekParity.ODD
                "even", "双", "双周" -> WeekParity.EVEN
                "all", "weekly", "每周", "全部", "" -> WeekParity.ALL
                else -> throw IllegalArgumentException("无效单双周标识：$parityText")
            }
            require(title.isNotEmpty() && title.length <= 100) { "课程名长度无效" }
            require(room.length <= 100 && teacher.length <= 100) { "教室或教师名称超长" }
            val weeksVal = readAnyAlias(c, "weeks", "周次")
            CourseRule(
                title = title,
                room = room,
                teacher = teacher,
                startSection = first,
                endSection = last,
                weekday = weekday,
                weeks = parseWeeks(weeksVal, remote = false),
                parity = parity
            )
        }

        if (ranges.isEmpty()) {
            val maxNumber = maxOf(0, parsedCourses.maxOfOrNull { it.endSection } ?: 0)
            if (maxNumber > lookup.size) {
                var lastEnd = maxOf(470, lookup.values.maxOfOrNull { it.endMinutes } ?: 470)
                val extendedStarts = DEFAULT_PERIOD_STARTS
                for (n in 1..maxNumber) {
                    if (!lookup.containsKey(n)) {
                        var a = if (n <= extendedStarts.size) maxOf(extendedStarts[n - 1], lastEnd + 5) else lastEnd + 10
                        if (a > 1420) a = minOf(1434, lastEnd + 1)
                        val b = minOf(1439, a + 45)
                        lookup[n] = PeriodTime(n, a, b)
                        lastEnd = b
                    }
                }
            }
        }

        require(lookup.isNotEmpty() && lookup.size <= 30) { "节次配置无效" }
        for (c in parsedCourses) {
            require(lookup.containsKey(c.startSection) && lookup.containsKey(c.endSection)) {
                "课程节次超出作息表：${c.title}"
            }
            val range = ranges.firstOrNull { it.startSection == c.startSection && it.endSection == c.endSection }
            val startMin = lookup[c.startSection]?.startMinutes ?: -1
            val endMin = lookup[c.endSection]?.endMinutes ?: -1
            require(range != null || (startMin >= 0 && endMin > startMin)) {
                "课程缺少对应作息时间：${c.title}"
            }
        }

        return ParsedSchedule(
            semesterStart = start,
            courses = parsedCourses,
            periods = lookup,
            ranges = ranges,
            lastSyncTimeMillis = parseSyncTime(root.optString("lastSyncTime", "")),
            semesterCode = root.optString("semesterCode", "")
        )
    }

    fun parseSyncTime(text: String): Long {
        if (text.isBlank()) return 0L
        return try {
            val normalized = text.replace(
                Regex("""^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}:\d{2}) UTC$"""),
                "$1T$2Z"
            )
            val instant = Instant.parse(normalized)
            val ms = instant.toEpochMilli()
            if (ms <= System.currentTimeMillis() + 60_000L) ms else 0L
        } catch (_: Exception) {
            0L
        }
    }

    /**
     * Extracts raw JSON text for a top-level member (such as "overrides") so unknown nested keys
     * and large integers are preserved verbatim across syncs.
     */
    fun rawMember(text: String, name: String): String? {
        val span = memberSpan(text, name) ?: return null
        return text.substring(span.first, span.second)
    }

    fun setRawMember(text: String, name: String, rawValue: String): String {
        val span = memberSpan(text, name)
        if (span != null) {
            return text.substring(0, span.first) + rawValue + text.substring(span.second)
        }
        val end = text.lastIndexOf('}')
        if (end < 0) return text
        val hasKeys = JSONObject(text).length() > 0
        val prefix = if (hasKeys) "," else ""
        return text.substring(0, end) + prefix + JSONObject.quote(name) + ":" + rawValue + text.substring(end)
    }

    private fun memberSpan(text: String, targetName: String): Pair<Int, Int>? {
        var i = 0
        var result: Pair<Int, Int>? = null
        fun skipSpaces() {
            while (i < text.length && text[i].isWhitespace()) i++
        }
        fun skipQuoted() {
            i++ // skip opening '"'
            while (i < text.length) {
                when (text[i]) {
                    '\\' -> i += 2
                    '"' -> {
                        i++
                        return
                    }
                    else -> i++
                }
            }
            throw IllegalArgumentException("Unterminated JSON string")
        }
        skipSpaces()
        if (i >= text.length || text[i] != '{') return null
        i++
        while (i < text.length) {
            skipSpaces()
            if (i < text.length && text[i] == '}') return result
            val keyStart = i
            if (i >= text.length || text[i] != '"') return result
            skipQuoted()
            val key = JSONArray("[" + text.substring(keyStart, i) + "]").getString(0)
            skipSpaces()
            if (i >= text.length || text[i] != ':') return result
            i++
            skipSpaces()
            val begin = i
            var depth = 0
            while (i < text.length) {
                when (text[i]) {
                    '"' -> {
                        skipQuoted()
                        continue
                    }
                    '{', '[' -> depth++
                    '}', ']' -> {
                        if (depth == 0) break
                        depth--
                        if (depth == 0) {
                            i++
                            break
                        }
                    }
                    ',' -> if (depth == 0) break
                }
                i++
            }
            if (key == targetName) {
                var end = i
                while (end > begin && text[end - 1].isWhitespace()) end--
                result = begin to end
            }
            skipSpaces()
            if (i >= text.length || text[i] != ',') return result
            i++
        }
        return result
    }

    private fun joinStringArray(arr: JSONArray?): String {
        if (arr == null) return ""
        val items = mutableListOf<String>()
        for (i in 0 until arr.length()) {
            val s = arr.optString(i, "")
            if (s.isNotEmpty()) items.add(s)
        }
        return items.joinToString("、")
    }

    private fun readAnyAlias(obj: JSONObject, en: String, cn: String): Any? {
        return when {
            obj.has(en) && !obj.isNull(en) -> obj.get(en)
            obj.has(cn) && !obj.isNull(cn) -> obj.get(cn)
            else -> null
        }
    }

    private fun readStringAlias(obj: JSONObject, en: String, cn: String, fallback: String): String {
        val v = readAnyAlias(obj, en, cn) ?: return fallback
        return v.toString()
    }

    private fun readIntAlias(obj: JSONObject, en: String, cn: String, fallback: Int): Int {
        val v = readAnyAlias(obj, en, cn) ?: return fallback
        return when (v) {
            is Number -> v.toInt()
            is String -> v.trim().toIntOrNull() ?: fallback
            else -> fallback
        }
    }

    private fun readSectionEnd(obj: JSONObject): Int {
        val period = readAnyAlias(obj, "period", "节次")?.toString().orEmpty()
        val parts = period.split("-")
        return parts.getOrNull(1)?.toIntOrNull()
            ?: parts.getOrNull(0)?.toIntOrNull()
            ?: obj.optInt("endSection", 1)
    }
}
