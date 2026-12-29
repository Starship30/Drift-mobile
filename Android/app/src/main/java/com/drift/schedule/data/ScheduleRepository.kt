package com.drift.schedule.data

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.temporal.TemporalAdjusters

class ScheduleRepository(private val context: Context) {

    private val cacheFile: File
        get() = File(context.filesDir, CACHE_FILE_NAME)

    private val partnerCacheFile: File
        get() = File(context.filesDir, PARTNER_CACHE_FILE_NAME)

    private val customPeriodsFile: File
        get() = File(context.filesDir, CUSTOM_PERIODS_FILE_NAME)

    private val overrideRepo: ScheduleOverrideRepository
        get() = ScheduleOverrideRepository(context)

    fun hasCustomPeriods(): Boolean = customPeriodsFile.exists()

    fun loadCustomPeriods(): Map<Int, PeriodTime> {
        val file = customPeriodsFile
        if (!file.exists()) return emptyMap()
        return runCatching {
            val arr = org.json.JSONArray(file.readText(Charsets.UTF_8))
            val map = linkedMapOf<Int, PeriodTime>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val num = obj.optInt("number", -1)
                val s = obj.optInt("startMinutes", -1)
                val e = obj.optInt("endMinutes", -1)
                if (num in 1..30 && s in 0 until 1440 && e in (s + 1)..1440) {
                    map[num] = PeriodTime(num, s, e)
                }
            }
            map
        }.getOrDefault(emptyMap())
    }

    fun saveCustomPeriods(periods: Map<Int, PeriodTime>) {
        val arr = org.json.JSONArray()
        periods.toSortedMap().values.forEach { pt ->
            if (pt.number in 1..30 && pt.startMinutes in 0 until 1440 && pt.endMinutes > pt.startMinutes) {
                arr.put(
                    JSONObject().apply {
                        put("number", pt.number)
                        put("startMinutes", pt.startMinutes)
                        put("endMinutes", pt.endMinutes)
                    }
                )
            }
        }
        customPeriodsFile.writeText(arr.toString(), Charsets.UTF_8)
    }

    fun clearCustomPeriods() {
        customPeriodsFile.delete()
    }

    private fun applyPeriodsWithDefaultsAndCustom(schedule: ParsedSchedule): ParsedSchedule {
        val custom = loadCustomPeriods()
        val merged = linkedMapOf<Int, PeriodTime>()
        for ((k, v) in DEFAULT_COLLEGE_PERIODS) {
            merged[k] = v
        }
        for ((k, v) in schedule.periods) {
            if (v.startMinutes >= 0 && v.endMinutes > v.startMinutes) {
                merged[k] = v
            }
        }
        for ((k, v) in custom) {
            merged[k] = v
        }
        return schedule.copy(periods = merged)
    }

    fun loadSchedule(source: String = SOURCE_SELF): CachedSchedule {
        if (source == SOURCE_PARTNER) {
            val pFile = partnerCacheFile
            if (pFile.exists()) {
                runCatching {
                    val text = pFile.readText(Charsets.UTF_8)
                    val parsed = applyPeriodsWithDefaultsAndCustom(ScheduleParser.parseScheduleJson(text))
                    return CachedSchedule(
                        rawJson = text,
                        schedule = parsed,
                        rawOverrides = ScheduleParser.rawMember(text, "overrides"),
                        isDemo = false
                    )
                }
            }
        }
        val file = cacheFile
        if (file.exists()) {
            runCatching {
                val text = file.readText(Charsets.UTF_8)
                val baseParsed = ScheduleParser.parseScheduleJson(text)
                val overrides = overrideRepo.load()
                val merged = applyPeriodsWithDefaultsAndCustom(ScheduleOverrideEngine.apply(overrides, baseParsed))
                return CachedSchedule(
                    rawJson = text,
                    schedule = merged,
                    rawOverrides = ScheduleParser.rawMember(text, "overrides"),
                    isDemo = false
                )
            }
        }
        val empty = loadEmptySchedule()
        val overrides = overrideRepo.load()
        val finalSched = applyPeriodsWithDefaultsAndCustom(
            if (overrides.isNotEmpty()) ScheduleOverrideEngine.apply(overrides, empty.schedule) else empty.schedule
        )
        return empty.copy(schedule = finalSched)
    }

    fun exportMergedJson(): String {
        val current = loadSchedule(SOURCE_SELF)
        val overrides = overrideRepo.load()
        return runCatching {
            val root = JSONObject(current.rawJson)
            if (overrides.isNotEmpty()) {
                root.put("scheduleOverrides", ScheduleOverrideRepository.toJsonArray(overrides))
            }
            root.toString(2)
        }.getOrElse { current.rawJson }
    }

    fun hasPartnerSchedule(): Boolean = partnerCacheFile.exists()

    fun loadPartnerScheduleOrNull(): ParsedSchedule? {
        val pFile = partnerCacheFile
        if (!pFile.exists()) return null
        return runCatching {
            applyPeriodsWithDefaultsAndCustom(ScheduleParser.parseScheduleJson(pFile.readText(Charsets.UTF_8)))
        }.getOrNull()
    }

    fun savePartnerJson(rawJson: String): Result<CachedSchedule> {
        return runCatching {
            val parsed = ScheduleParser.parseScheduleJson(rawJson)
            val target = partnerCacheFile
            val tmp = File(context.filesDir, "$PARTNER_CACHE_FILE_NAME.tmp")
            tmp.writeText(rawJson, Charsets.UTF_8)
            if (!tmp.renameTo(target)) {
                target.writeText(rawJson, Charsets.UTF_8)
                tmp.delete()
            }
            CachedSchedule(
                rawJson = rawJson,
                schedule = parsed,
                rawOverrides = ScheduleParser.rawMember(rawJson, "overrides"),
                isDemo = false
            )
        }
    }

    fun clearPartnerSchedule() {
        partnerCacheFile.delete()
    }

    fun loadEmptySchedule(): CachedSchedule {
        val monday = LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        val mondayIso = monday.format(DateTimeFormatter.ISO_LOCAL_DATE)
        val rawJson = """{"semesterCode":"","semesterStartDate":"$mondayIso","courses":[]}"""
        val emptySchedule = applyPeriodsWithDefaultsAndCustom(
            ParsedSchedule(
                semesterStart = monday,
                courses = emptyList(),
                periods = DEFAULT_COLLEGE_PERIODS,
                ranges = emptyList(),
                lastSyncTimeMillis = 0L,
                semesterCode = ""
            )
        )
        return CachedSchedule(
            rawJson = rawJson,
            schedule = emptySchedule,
            rawOverrides = null,
            isDemo = false
        )
    }

    fun hasUserCache(): Boolean = cacheFile.exists()

    fun saveJson(rawJson: String, preserveRawOverrides: String? = null): Result<CachedSchedule> {
        return runCatching {
            val finalText = if (preserveRawOverrides != null) {
                ScheduleParser.setRawMember(rawJson, "overrides", preserveRawOverrides)
            } else {
                rawJson
            }
            val parsedBase = ScheduleParser.parseScheduleJson(finalText)
            // If imported JSON includes cross-platform `scheduleOverrides` array, import them too
            runCatching {
                val rootObj = JSONObject(finalText)
                val importedOverridesArr = rootObj.optJSONArray("scheduleOverrides")
                    ?: (rootObj.opt("overrides") as? org.json.JSONArray)
                if (importedOverridesArr != null) {
                    val parsedOverrides = ScheduleOverrideRepository.parseJsonArray(importedOverridesArr)
                    overrideRepo.save(parsedOverrides)
                }
            }
            val merged = applyPeriodsWithDefaultsAndCustom(ScheduleOverrideEngine.apply(overrideRepo.load(), parsedBase))
            val target = cacheFile
            val tmp = File(context.filesDir, "$CACHE_FILE_NAME.tmp")
            tmp.writeText(finalText, Charsets.UTF_8)
            if (target.exists() && !target.delete()) {
                // Fallback direct overwrite if delete fails
                target.writeText(finalText, Charsets.UTF_8)
                tmp.delete()
            } else if (!tmp.renameTo(target)) {
                target.writeText(finalText, Charsets.UTF_8)
                tmp.delete()
            }
            CachedSchedule(
                rawJson = finalText,
                schedule = merged,
                rawOverrides = ScheduleParser.rawMember(finalText, "overrides"),
                isDemo = false
            )
        }
    }

    fun updateSemesterStartDate(newMonday: String): Result<CachedSchedule> {
        return runCatching {
            val aligned = ScheduleParser.parseAndAlignMonday(newMonday)
                .format(java.time.format.DateTimeFormatter.ISO_LOCAL_DATE)
            val current = loadSchedule()
            val root = JSONObject(current.rawJson)
            val updatedText = if (root.has("semesterStartDate")) {
                val overridesObj = root.optJSONObject("overrides") ?: JSONObject()
                overridesObj.put("semesterStartDate", aligned)
                root.put("overrides", overridesObj)
                var raw = current.rawOverrides
                if (raw != null && raw.trimStart().startsWith("{")) {
                    raw = ScheduleParser.setRawMember(raw, "semesterStartDate", JSONObject.quote(aligned))
                    ScheduleParser.setRawMember(root.toString(), "overrides", raw)
                } else {
                    root.toString()
                }
            } else {
                root.put("semester_start", aligned)
                root.toString()
            }
            saveJson(updatedText).getOrThrow()
        }
    }

    fun clearSemesterStartOverride(): Result<CachedSchedule> {
        return runCatching {
            val current = loadSchedule()
            val cleaned = ScheduleParser.removeOverrideSemesterStart(current.rawJson)
            saveJson(cleaned).getOrThrow()
        }
    }

    fun hasSemesterStartOverride(): Boolean {
        if (!cacheFile.exists()) return false
        return runCatching {
            val root = JSONObject(cacheFile.readText(Charsets.UTF_8))
            val overrides = root.optJSONObject("overrides")
            overrides != null && overrides.has("semesterStartDate") && !overrides.isNull("semesterStartDate")
        }.getOrDefault(false)
    }

    fun clearUserCache() {
        cacheFile.delete()
    }

    companion object {
        const val SOURCE_SELF = "self"
        const val SOURCE_PARTNER = "partner"
        const val SOURCE_FLIP = "flip"
        private const val CACHE_FILE_NAME = "hsnu_schedule_cache.json"
        private const val PARTNER_CACHE_FILE_NAME = "partner_schedule.json"
        private const val CUSTOM_PERIODS_FILE_NAME = "custom_periods.json"
    }
}
