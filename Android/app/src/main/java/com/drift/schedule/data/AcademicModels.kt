package com.drift.schedule.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.temporal.ChronoUnit

data class ExamItem(
    val id: String,
    val courseCode: String = "",
    val courseName: String,
    val examTypeName: String = "期末考试",
    val date: String,
    val timeStart: String = "",
    val timeEnd: String = "",
    val placeName: String = "",
    val seatNo: String = "",
    val remark: String = "",
    val finished: Boolean = false,
    val source: String = SOURCE_SYNC
) {
    fun parsedDate(): LocalDate? = runCatching { LocalDate.parse(date.take(10)) }.getOrNull()

    fun startDateTime(): LocalDateTime? {
        val d = parsedDate() ?: return null
        val t = parseHm(timeStart) ?: LocalTime.of(8, 0)
        return LocalDateTime.of(d, t)
    }

    fun endDateTime(): LocalDateTime? {
        val d = parsedDate() ?: return null
        val t = parseHm(timeEnd) ?: parseHm(timeStart)?.plusHours(2) ?: LocalTime.of(23, 59)
        return LocalDateTime.of(d, t)
    }

    fun isEndedAt(now: LocalDateTime = LocalDateTime.now()): Boolean {
        if (finished && source == SOURCE_SYNC) {
            val end = endDateTime()
            if (end == null || !end.isAfter(now)) return true
        }
        val end = endDateTime() ?: return finished
        return !end.isAfter(now)
    }

    fun daysRemainingFrom(today: LocalDate = LocalDate.now()): Long? {
        val d = parsedDate() ?: return null
        return ChronoUnit.DAYS.between(today, d)
    }

    fun timeRangeLabel(): String {
        return when {
            timeStart.isNotBlank() && timeEnd.isNotBlank() -> "$timeStart – $timeEnd"
            timeStart.isNotBlank() -> timeStart
            else -> "时间待定"
        }
    }

    companion object {
        const val SOURCE_SYNC = "sync"
        const val SOURCE_MANUAL = "manual"

        private fun parseHm(raw: String): LocalTime? {
            val clean = raw.trim()
            if (clean.isBlank()) return null
            val parts = clean.split(":")
            if (parts.size < 2) return null
            val h = parts[0].toIntOrNull() ?: return null
            val m = parts[1].toIntOrNull() ?: return null
            return runCatching { LocalTime.of(h, m) }.getOrNull()
        }
    }
}

data class ExamSnapshot(
    val semesterId: String = "",
    val exams: List<ExamItem> = emptyList(),
    val updatedAtMillis: Long = 0L
) {
    fun upcoming(now: LocalDateTime = LocalDateTime.now()): List<ExamItem> {
        return exams
            .filter { !it.isEndedAt(now) }
            .sortedWith(compareBy({ it.startDateTime() ?: LocalDateTime.MAX }, { it.courseName }))
    }

    fun ended(now: LocalDateTime = LocalDateTime.now()): List<ExamItem> {
        return exams
            .filter { it.isEndedAt(now) }
            .sortedByDescending { it.startDateTime() ?: LocalDateTime.MIN }
    }
}

class ExamRepository(context: Context) {

    private val cacheFile = File(context.applicationContext.filesDir, FILE_NAME)

    fun load(): ExamSnapshot {
        if (!cacheFile.exists()) return ExamSnapshot()
        return runCatching {
            val root = JSONObject(cacheFile.readText(Charsets.UTF_8))
            val semesterId = root.optString("semesterId", "")
            val updatedAt = root.optLong("updatedAtMillis", 0L)
            val arr = root.optJSONArray("exams") ?: JSONArray()
            val list = buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.optJSONObject(i) ?: continue
                    add(
                        ExamItem(
                            id = o.optString("id", ""),
                            courseCode = o.optString("courseCode", ""),
                            courseName = o.optString("courseName", ""),
                            examTypeName = o.optString("examTypeName", "期末考试"),
                            date = o.optString("date", ""),
                            timeStart = o.optString("timeStart", ""),
                            timeEnd = o.optString("timeEnd", ""),
                            placeName = o.optString("placeName", ""),
                            seatNo = o.optString("seatNo", ""),
                            remark = o.optString("remark", ""),
                            finished = o.optBoolean("finished", false),
                            source = o.optString("source", ExamItem.SOURCE_SYNC)
                        )
                    )
                }
            }
            ExamSnapshot(semesterId = semesterId, exams = list, updatedAtMillis = updatedAt)
        }.getOrDefault(ExamSnapshot())
    }

    fun mergeSyncedExams(semesterId: String, synced: List<ExamItem>): ExamSnapshot {
        val existing = load()
        val existingById = existing.exams.associateBy { it.id }
        val manualExams = existing.exams.filter { it.source == ExamItem.SOURCE_MANUAL }

        val mergedSync = synced.map { incoming ->
            val prev = existingById[incoming.id]
            incoming.copy(
                seatNo = incoming.seatNo.ifBlank { prev?.seatNo.orEmpty() },
                remark = incoming.remark.ifBlank { prev?.remark.orEmpty() }
            )
        }
        val combined = mergedSync + manualExams
        val snapshot = ExamSnapshot(
            semesterId = semesterId.ifBlank { existing.semesterId },
            exams = combined,
            updatedAtMillis = System.currentTimeMillis()
        )
        persist(snapshot)
        return snapshot
    }

    fun upsertManualExam(exam: ExamItem): ExamSnapshot {
        val existing = load()
        val updated = existing.exams.filterNot { it.id == exam.id } + exam.copy(source = ExamItem.SOURCE_MANUAL)
        val snapshot = existing.copy(
            exams = updated,
            updatedAtMillis = if (existing.updatedAtMillis > 0L) existing.updatedAtMillis else System.currentTimeMillis()
        )
        persist(snapshot)
        return snapshot
    }

    fun updateLocalMeta(examId: String, seatNo: String, remark: String): ExamSnapshot {
        val existing = load()
        val updated = existing.exams.map { item ->
            if (item.id == examId) {
                item.copy(seatNo = seatNo.trim(), remark = remark.trim())
            } else {
                item
            }
        }
        val snapshot = existing.copy(exams = updated)
        persist(snapshot)
        return snapshot
    }

    fun deleteExam(examId: String): ExamSnapshot {
        val existing = load()
        val snapshot = existing.copy(exams = existing.exams.filterNot { it.id == examId })
        persist(snapshot)
        return snapshot
    }

    fun clear() {
        runCatching { cacheFile.delete() }
    }

    private fun persist(snapshot: ExamSnapshot) {
        runCatching {
            val arr = JSONArray()
            for (e in snapshot.exams) {
                arr.put(
                    JSONObject().apply {
                        put("id", e.id)
                        put("courseCode", e.courseCode)
                        put("courseName", e.courseName)
                        put("examTypeName", e.examTypeName)
                        put("date", e.date)
                        put("timeStart", e.timeStart)
                        put("timeEnd", e.timeEnd)
                        put("placeName", e.placeName)
                        put("seatNo", e.seatNo)
                        put("remark", e.remark)
                        put("finished", e.finished)
                        put("source", e.source)
                    }
                )
            }
            val root = JSONObject().apply {
                put("semesterId", snapshot.semesterId)
                put("updatedAtMillis", snapshot.updatedAtMillis)
                put("exams", arr)
            }
            val tmp = File(cacheFile.parentFile, "$FILE_NAME.tmp")
            tmp.writeText(root.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(cacheFile)) {
                cacheFile.writeText(root.toString(), Charsets.UTF_8)
                tmp.delete()
            }
        }
    }

    companion object {
        private const val FILE_NAME = "exams.json"
    }
}

data class GradeSubItem(
    val type: String,
    val scoreText: String,
    val passed: Boolean
)

data class GradeLesson(
    val id: String,
    val courseCode: String,
    val courseName: String,
    val credit: Double,
    val creditText: String,
    val gp: Double,
    val gpText: String,
    val scoreText: String,
    val passed: Boolean,
    val courseType: String = "",
    val subGrades: List<GradeSubItem> = emptyList()
) {
    val diffKey: String
        get() = "${id.ifBlank { courseCode }}|${courseName}"

    val hasRetake: Boolean
        get() = subGrades.any { it.type.contains("补考") || it.type.contains("重修") }
}

data class GradeSemester(
    val id: String,
    val code: String,
    val semesterCredits: String,
    val semesterGp: String,
    val lessons: List<GradeLesson>
) {
    fun displayCredits(): String {
        if (semesterCredits.isNotBlank()) return semesterCredits
        val sum = lessons.filter { it.passed }.sumOf { it.credit }
        return String.format("%.1f", sum)
    }

    fun displayGp(): String {
        if (semesterGp.isNotBlank()) return semesterGp
        val totalCr = lessons.sumOf { it.credit }
        if (totalCr <= 0.0) return "0.00"
        val weighted = lessons.sumOf { it.credit * it.gp } / totalCr
        return String.format("%.2f", weighted)
    }
}

data class GradeSnapshot(
    val totalCredits: String = "",
    val totalGp: String = "",
    val semesters: List<GradeSemester> = emptyList(),
    val updatedAtMillis: Long = 0L
) {
    fun allLessons(): List<GradeLesson> = semesters.flatMap { it.lessons }

    fun displayTotalCredits(): String {
        if (totalCredits.isNotBlank()) return totalCredits
        val sum = allLessons().filter { it.passed }.sumOf { it.credit }
        return String.format("%.1f", sum)
    }

    fun displayTotalGp(): String {
        if (totalGp.isNotBlank()) return totalGp
        val all = allLessons()
        val totalCr = all.sumOf { it.credit }
        if (totalCr <= 0.0) return "0.00"
        val weighted = all.sumOf { it.credit * it.gp } / totalCr
        return String.format("%.2f", weighted)
    }
}

data class GradeSaveResult(
    val snapshot: GradeSnapshot,
    val newlyPublished: List<GradeLesson>,
    val hadPreviousCache: Boolean
)

class GradeRepository(context: Context) {

    private val cacheFile = File(context.applicationContext.filesDir, FILE_NAME)

    fun load(): GradeSnapshot {
        if (!cacheFile.exists()) return GradeSnapshot()
        return runCatching {
            val root = JSONObject(cacheFile.readText(Charsets.UTF_8))
            val totalCredits = root.optString("totalCredits", "")
            val totalGp = root.optString("totalGp", "")
            val updatedAt = root.optLong("updatedAtMillis", 0L)
            val semArr = root.optJSONArray("semesters") ?: JSONArray()
            val semesters = buildList {
                for (i in 0 until semArr.length()) {
                    val so = semArr.optJSONObject(i) ?: continue
                    val lesArr = so.optJSONArray("lessons") ?: JSONArray()
                    val lessons = buildList {
                        for (j in 0 until lesArr.length()) {
                            val lo = lesArr.optJSONObject(j) ?: continue
                            val subArr = lo.optJSONArray("subGrades") ?: JSONArray()
                            val subs = buildList {
                                for (k in 0 until subArr.length()) {
                                    val sub = subArr.optJSONObject(k) ?: continue
                                    add(
                                        GradeSubItem(
                                            type = sub.optString("type", ""),
                                            scoreText = sub.optString("scoreText", ""),
                                            passed = parseFlexibleBoolean(sub, "passed", true)
                                        )
                                    )
                                }
                            }
                            val creditText = lo.optString("creditText", "0")
                            val gpText = lo.optString("gpText", "0")
                            add(
                                GradeLesson(
                                    id = lo.optString("id", ""),
                                    courseCode = lo.optString("courseCode", ""),
                                    courseName = lo.optString("courseName", ""),
                                    credit = lo.optDouble("credit", creditText.toDoubleOrNull() ?: 0.0),
                                    creditText = creditText,
                                    gp = lo.optDouble("gp", gpText.toDoubleOrNull() ?: 0.0),
                                    gpText = gpText,
                                    scoreText = lo.optString("scoreText", ""),
                                    passed = parseFlexibleBoolean(lo, "passed", true),
                                    courseType = lo.optString("courseType", ""),
                                    subGrades = subs
                                )
                            )
                        }
                    }
                    add(
                        GradeSemester(
                            id = so.optString("id", ""),
                            code = so.optString("code", ""),
                            semesterCredits = so.optString("semesterCredits", ""),
                            semesterGp = so.optString("semesterGp", ""),
                            lessons = lessons
                        )
                    )
                }
            }
            GradeSnapshot(
                totalCredits = totalCredits,
                totalGp = totalGp,
                semesters = semesters,
                updatedAtMillis = updatedAt
            )
        }.getOrDefault(GradeSnapshot())
    }

    fun saveAndDiff(incoming: GradeSnapshot): GradeSaveResult {
        val hadCache = cacheFile.exists()
        val previous = if (hadCache) load() else GradeSnapshot()
        val previousKeys = previous.allLessons().map { it.diffKey }.toSet()
        val newlyPublished = if (hadCache && previousKeys.isNotEmpty()) {
            incoming.allLessons().filter { it.diffKey !in previousKeys }
        } else {
            emptyList()
        }
        persist(incoming)
        return GradeSaveResult(
            snapshot = incoming,
            newlyPublished = newlyPublished,
            hadPreviousCache = hadCache && previousKeys.isNotEmpty()
        )
    }

    fun clear() {
        runCatching { cacheFile.delete() }
    }

    private fun persist(snapshot: GradeSnapshot) {
        runCatching {
            val semArr = JSONArray()
            for (s in snapshot.semesters) {
                val lesArr = JSONArray()
                for (l in s.lessons) {
                    val subArr = JSONArray()
                    for (sub in l.subGrades) {
                        subArr.put(
                            JSONObject().apply {
                                put("type", sub.type)
                                put("scoreText", sub.scoreText)
                                put("passed", sub.passed)
                            }
                        )
                    }
                    lesArr.put(
                        JSONObject().apply {
                            put("id", l.id)
                            put("courseCode", l.courseCode)
                            put("courseName", l.courseName)
                            put("credit", l.credit)
                            put("creditText", l.creditText)
                            put("gp", l.gp)
                            put("gpText", l.gpText)
                            put("scoreText", l.scoreText)
                            put("passed", l.passed)
                            put("courseType", l.courseType)
                            put("subGrades", subArr)
                        }
                    )
                }
                semArr.put(
                    JSONObject().apply {
                        put("id", s.id)
                        put("code", s.code)
                        put("semesterCredits", s.semesterCredits)
                        put("semesterGp", s.semesterGp)
                        put("lessons", lesArr)
                    }
                )
            }
            val root = JSONObject().apply {
                put("totalCredits", snapshot.totalCredits)
                put("totalGp", snapshot.totalGp)
                put("updatedAtMillis", snapshot.updatedAtMillis)
                put("semesters", semArr)
            }
            val tmp = File(cacheFile.parentFile, "$FILE_NAME.tmp")
            tmp.writeText(root.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(cacheFile)) {
                cacheFile.writeText(root.toString(), Charsets.UTF_8)
                tmp.delete()
            }
        }
    }

    companion object {
        private const val FILE_NAME = "grades.json"

        fun parseFlexibleBoolean(obj: JSONObject, key: String, default: Boolean = true): Boolean {
            if (!obj.has(key) || obj.isNull(key)) return default
            return when (val v = obj.opt(key)) {
                is Boolean -> v
                is Number -> v.toInt() != 0
                is String -> when (v.trim().lowercase()) {
                    "true", "1", "yes" -> true
                    "false", "0", "no" -> false
                    else -> default
                }
                else -> default
            }
        }
    }
}
