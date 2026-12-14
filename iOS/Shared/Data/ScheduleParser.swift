import Foundation

public enum ScheduleParserError: LocalizedError {
    case invalidData(String)

    public var errorDescription: String? {
        switch self {
        case .invalidData(let message): return message
        }
    }
}

public enum ScheduleParser {
    public static let defaultSemesterStart = "2026-09-07"
    public static let maxCacheBytes = 8 * 1024 * 1024

    private static let defaultPeriodStarts = [
        480, 535, 600, 655, 840, 895, 960, 1015, 1140, 1195
    ]

    private static let isoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        return f
    }()

    public static func formatDateOnly(_ date: Date) -> String {
        isoDateFormatter.string(from: date)
    }

    public static func parseDateOnly(_ text: String) throws -> Date {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 10,
              trimmed.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              let date = isoDateFormatter.date(from: trimmed) else {
            throw ScheduleParserError.invalidData("日期格式须为 YYYY-MM-DD：\(text)")
        }
        return Calendar.current.startOfDay(for: date)
    }

    public static func alignToMonday(_ date: Date, calendar: Calendar = .current) -> Date {
        let dayStart = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: dayStart) // 1=Sun, 2=Mon, ..., 7=Sat
        let isoWeekday = weekday == 1 ? 7 : weekday - 1
        return calendar.date(byAdding: .day, value: -(isoWeekday - 1), to: dayStart) ?? dayStart
    }

    public static func parseAndAlignMonday(_ text: String) throws -> Date {
        let prefix = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
        return alignToMonday(try parseDateOnly(prefix))
    }

    public static func parseMinutes(_ text: String) throws -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.range(of: #"^\d{2}:\d{2}$"#, options: .regularExpression) != nil else {
            throw ScheduleParserError.invalidData("时间格式须为 HH:mm：\(text)")
        }
        let parts = trimmed.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else {
            throw ScheduleParserError.invalidData("无效时间：\(text)")
        }
        return h * 60 + m
    }

    public static func formatMinutes(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    public static func parseWeeks(_ value: Any?, remote: Bool = false) throws -> [Int] {
        if let arr = value as? [Any] {
            guard !arr.isEmpty else {
                throw ScheduleParserError.invalidData("周次数组不能为空")
            }
            var set = Set<Int>()
            for item in arr {
                guard let w = intValue(item), (1...54).contains(w) else {
                    throw ScheduleParserError.invalidData("无效周次")
                }
                set.insert(w)
            }
            return set.sorted()
        }

        guard var text = value as? String else {
            throw ScheduleParserError.invalidData("周次必须是数组或字符串")
        }
        text = text.replacingOccurrences(of: "，", with: ",")
        if remote {
            text = text
                .replacingOccurrences(of: #"\s"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: "、", with: ",")
                .replacingOccurrences(of: "（", with: "(")
                .replacingOccurrences(of: "）", with: ")")
        }

        let pattern = remote
            ? #"^(\d+)(?:-(\d+))?(?:周)?(?:\(([单双])(?:周)?\)|([单双])(?:周)?)?$"#
            : #"^(\d+)(?:-(\d+))?$"#
        let regex = try NSRegularExpression(pattern: pattern)
        var set = Set<Int>()

        for rawPart in text.split(separator: ",") {
            let part = rawPart.trimmingCharacters(in: .whitespacesAndNewlines)
            let nsPart = part as NSString
            let range = NSRange(location: 0, length: nsPart.length)
            guard let match = regex.firstMatch(in: part, range: range) else {
                throw ScheduleParserError.invalidData("无法解析周次片段：\(part)")
            }
            let firstStr = nsPart.substring(with: match.range(at: 1))
            let lastStr = match.range(at: 2).location != NSNotFound
                ? nsPart.substring(with: match.range(at: 2))
                : firstStr
            guard let first = Int(firstStr), let last = Int(lastStr),
                  (1...54).contains(first), first <= last, last <= 54 else {
                throw ScheduleParserError.invalidData("周次范围无效：\(part)")
            }

            var parity = ""
            if remote {
                if match.range(at: 3).location != NSNotFound {
                    parity = nsPart.substring(with: match.range(at: 3))
                } else if match.range(at: 4).location != NSNotFound {
                    parity = nsPart.substring(with: match.range(at: 4))
                }
            }

            for w in first...last {
                if parity.isEmpty || (w % 2 == (parity == "单" ? 1 : 0)) {
                    set.insert(w)
                }
            }
        }
        guard !set.isEmpty else {
            throw ScheduleParserError.invalidData("解析周次结果为空")
        }
        return set.sorted()
    }

    public static func inferSemesterMonday(from rows: [[String: Any]]) -> Date? {
        let cal = Calendar.current
        for row in rows {
            guard let dateStr = (row["date"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10),
                  let rowDate = try? parseDateOnly(String(dateStr)) else {
                continue
            }
            let weeksRaw = row["weeks"] ?? row["weekstate"]
            if let parsedWeeks = try? parseWeeks(weeksRaw, remote: true), parsedWeeks.count == 1,
               let weekNum = parsedWeeks.first,
               let inferred = cal.date(byAdding: .day, value: -(weekNum - 1) * 7, to: rowDate) {
                return alignToMonday(inferred, calendar: cal)
            }
        }

        var earliest: (Date, Int)?
        for row in rows {
            guard let dateStr = (row["date"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10),
                  let d = try? parseDateOnly(String(dateStr)) else {
                continue
            }
            let w = (try? parseWeeks(row["weeks"] ?? row["weekstate"], remote: true).first) ?? 1
            if let cur = earliest {
                if d < cur.0 { earliest = (d, w) }
            } else {
                earliest = (d, w)
            }
        }
        if let (d, w) = earliest,
           let inferred = cal.date(byAdding: .day, value: -(w - 1) * 7, to: d) {
            return alignToMonday(inferred, calendar: cal)
        }
        return nil
    }

    public static func parseScheduleJson(_ jsonText: String) throws -> ParsedSchedule {
        guard let data = jsonText.data(using: .utf8) else {
            throw ScheduleParserError.invalidData("无效 UTF-8 编码")
        }
        guard data.count <= maxCacheBytes else {
            throw ScheduleParserError.invalidData("课表文件超过 8 MiB 上限")
        }

        // First try direct Swift Codable format if previously saved via JSONEncoder
        if let direct = try? JSONDecoder().decode(ParsedSchedule.self, from: data),
           !direct.periods.isEmpty {
            return direct
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ScheduleParserError.invalidData("课表 JSON 根节点不是对象")
        }

        if let coverage = root["coverage"] as? [String: Any],
           let complete = coverage["complete"] as? Bool, !complete {
            throw ScheduleParserError.invalidData("缓存缺少完整学期标记")
        }

        let normalized = root["semesterStartDate"] != nil
        let overrides = normalized ? (root["overrides"] as? [String: Any]) : nil

        let startStr: String
        if normalized {
            if let ovStart = overrides?["semesterStartDate"] as? String, !ovStart.isEmpty {
                startStr = ovStart
            } else if let rootStart = root["semesterStartDate"] as? String {
                startStr = rootStart
            } else {
                throw ScheduleParserError.invalidData("缺少 semesterStartDate 字段")
            }
        } else if let legacyStart = root["semester_start"] as? String {
            startStr = legacyStart
        } else {
            throw ScheduleParserError.invalidData("缺少开学日期字段")
        }
        let start = try parseAndAlignMonday(startStr)

        guard let baseCourses = root["courses"] as? [[String: Any]] else {
            throw ScheduleParserError.invalidData("缺少 courses 数组")
        }
        guard baseCourses.count <= 300 else {
            throw ScheduleParserError.invalidData("课程数量超出上限")
        }

        var maximum = 1
        var rawCourseObjects: [[String: Any]] = []

        if normalized, let ovCourses = overrides?["courses"] as? [[String: Any]] {
            guard ovCourses.count <= 300 else {
                throw ScheduleParserError.invalidData("调课课程数量超出上限")
            }
            for obj in ovCourses {
                rawCourseObjects.append(obj)
                let endP = readIntAlias(obj, en: "end_period", cn: "结束节次", fallback: readSectionEnd(obj))
                maximum = max(maximum, endP)
            }
        } else if normalized {
            for c in baseCourses {
                let endSec = intValue(c["endSection"]) ?? 1
                guard (1...30).contains(endSec) else {
                    throw ScheduleParserError.invalidData("结束节次无效：\(endSec)")
                }
                maximum = max(maximum, endSec)
                var converted: [String: Any] = [
                    "title": (c["name"] as? String) ?? "",
                    "weekday": intValue(c["weekday"]) ?? 1,
                    "start_period": intValue(c["startSection"]) ?? 1,
                    "end_period": endSec,
                    "location": joinStringArray(c["rooms"]),
                    "teacher": joinStringArray(c["teachers"])
                ]
                if let w = c["weeks"] { converted["weeks"] = w }
                rawCourseObjects.append(converted)
            }
        } else {
            for obj in baseCourses {
                rawCourseObjects.append(obj)
                let endP = readIntAlias(obj, en: "end_period", cn: "结束节次", fallback: readSectionEnd(obj))
                maximum = max(maximum, endP)
            }
        }

        let rangesJson = (normalized ? root["sectionTimes"] : root["section_time_ranges"]) as? [[String: Any]] ?? []
        var ranges: [SectionRange] = []
        for r in rangesJson {
            guard let first = intValue(r["startSection"]),
                  let last = intValue(r["endSection"]),
                  (1...30).contains(first), first <= last, last <= 30,
                  let sText = r["startTime"] as? String,
                  let eText = r["endTime"] as? String else {
                throw ScheduleParserError.invalidData("课段时间节次范围无效")
            }
            let sMin = try parseMinutes(sText)
            let eMin = try parseMinutes(eText)
            guard eMin > sMin else {
                throw ScheduleParserError.invalidData("课段结束时间必须晚于开始时间")
            }
            ranges.append(SectionRange(startSection: first, endSection: last, startMinutes: sMin, endMinutes: eMin))
            maximum = max(maximum, last)
        }

        var periodsList: [(Int, String, String)] = []
        if let arr = root["periods"] as? [[String: Any]] {
            var seen: [Int: (Int, String, String)] = [:]
            for p in arr {
                if let num = intValue(p["number"]), seen[num] == nil {
                    seen[num] = (num, (p["start"] as? String) ?? "", (p["end"] as? String) ?? "")
                }
            }
            if normalized {
                for n in 1...maximum where seen[n] == nil {
                    seen[n] = (n, "", "")
                }
            }
            periodsList = seen.values.sorted { $0.0 < $1.0 }
        } else if normalized && (!ranges.isEmpty || !rawCourseObjects.isEmpty) {
            var starts: [Int: Int] = [:]
            var ends: [Int: Int] = [:]
            for r in ranges {
                starts[r.startSection] = r.startMinutes
                ends[r.endSection] = r.endMinutes
            }
            for n in 1...maximum {
                if let s = starts[n], let e = ends[n] {
                    periodsList.append((n, formatMinutes(s), formatMinutes(e)))
                } else {
                    periodsList.append((n, "", ""))
                }
            }
        } else {
            for (idx, minVal) in defaultPeriodStarts.enumerated() {
                periodsList.append((idx + 1, formatMinutes(minVal), formatMinutes(minVal + 45)))
            }
        }

        var lookup: [Int: PeriodTime] = [:]
        var previousEnd = -1
        for (num, startText, endText) in periodsList {
            guard (1...30).contains(num), lookup[num] == nil else {
                throw ScheduleParserError.invalidData("节次编号无效或重复：\(num)")
            }
            let unknown = !ranges.isEmpty && startText.isEmpty && endText.isEmpty
            let a = unknown ? -1 : try parseMinutes(startText)
            let b = unknown ? -1 : try parseMinutes(endText)
            if !unknown {
                guard b > a && a >= previousEnd else {
                    throw ScheduleParserError.invalidData("作息时间顺序冲突：第\(num)节")
                }
                previousEnd = b
            }
            lookup[num] = PeriodTime(number: num, startMinutes: a, endMinutes: b)
        }

        var parsedCourses: [CourseRule] = []
        for c in rawCourseObjects {
            let periodRaw = (readAnyAlias(c, en: "period", cn: "节次").map { "\($0)" }) ?? ""
            let periodParts = periodRaw.split(separator: "-")
            let title = readStringAlias(
                c, en: "title", cn: "课程名称",
                fallback: readStringAlias(c, en: "course", cn: "课程", fallback: "")
            )
            let room = readStringAlias(
                c, en: "location", cn: "教室",
                fallback: readStringAlias(c, en: "room", cn: "教室", fallback: "")
            )
            let teacher = readStringAlias(c, en: "teacher", cn: "教师", fallback: "")
            let first = readIntAlias(
                c, en: "start_period", cn: "开始节次",
                fallback: periodParts.first.flatMap { Int($0) } ?? 1
            )
            let last = readIntAlias(
                c, en: "end_period", cn: "结束节次",
                fallback: (periodParts.count > 1 ? Int(periodParts[1]) : nil) ?? first
            )
            guard (1...30).contains(first), first <= last, last <= 30 else {
                throw ScheduleParserError.invalidData("课程节次范围无效：\(title)")
            }
            let weekday = readIntAlias(c, en: "weekday", cn: "星期", fallback: 1)
            guard (1...7).contains(weekday) else {
                throw ScheduleParserError.invalidData("星期无效：\(weekday)")
            }
            let parityText = readStringAlias(
                c, en: "parity", cn: "单双周",
                fallback: readStringAlias(c, en: "odd_even_week", cn: "odd/even week", fallback: "all")
            )
            let parity: WeekParity
            switch parityText {
            case "odd", "单", "单周": parity = .odd
            case "even", "双", "双周": parity = .even
            case "all", "weekly", "每周", "全部", "": parity = .all
            default: throw ScheduleParserError.invalidData("无效单双周标识：\(parityText)")
            }
            guard !title.isEmpty && title.count <= 100 else {
                throw ScheduleParserError.invalidData("课程名长度无效")
            }
            let weeksVal = readAnyAlias(c, en: "weeks", cn: "周次")
            let weeks = try parseWeeks(weeksVal, remote: false)
            parsedCourses.append(
                CourseRule(
                    title: title,
                    room: room,
                    teacher: teacher,
                    startSection: first,
                    endSection: last,
                    weekday: weekday,
                    weeks: weeks,
                    parity: parity
                )
            )
        }

        if ranges.isEmpty {
            let maxNumber = parsedCourses.map { $0.endSection }.max() ?? 0
            if maxNumber > lookup.count {
                var lastEnd = max(470, lookup.values.map { $0.endMinutes }.max() ?? 470)
                let extendedStarts = defaultPeriodStarts + [1250, 1305]
                for n in 1...maxNumber where lookup[n] == nil {
                    var a = n <= 12 ? max(extendedStarts[n - 1], lastEnd + 5) : lastEnd + 10
                    if a > 1420 { a = min(1434, lastEnd + 1) }
                    let b = min(1439, a + 45)
                    lookup[n] = PeriodTime(number: n, startMinutes: a, endMinutes: b)
                    lastEnd = b
                }
            }
        }

        guard !lookup.isEmpty && lookup.count <= 30 else {
            throw ScheduleParserError.invalidData("节次配置无效")
        }

        let syncMillis = parseSyncTime((root["lastSyncTime"] as? String) ?? "")
        let semesterCode = (root["semesterCode"] as? String) ?? ""

        return ParsedSchedule(
            semesterStart: start,
            courses: parsedCourses,
            periods: lookup,
            ranges: ranges,
            lastSyncTimeMillis: syncMillis,
            semesterCode: semesterCode
        )
    }

    public static func parseSyncTime(_ text: String) -> Int64 {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: trimmed) {
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        f.formatOptions = [.withInternetDateTime]
        if let date = f.date(from: trimmed) {
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        return 0
    }

    private static func joinStringArray(_ value: Any?) -> String {
        guard let arr = value as? [Any] else { return "" }
        return arr.compactMap { ($0 as? String)?.isEmpty == false ? ($0 as? String) : nil }.joined(separator: "、")
    }

    private static func readAnyAlias(_ obj: [String: Any], en: String, cn: String) -> Any? {
        if let v = obj[en], !(v is NSNull) { return v }
        if let v = obj[cn], !(v is NSNull) { return v }
        return nil
    }

    private static func readStringAlias(_ obj: [String: Any], en: String, cn: String, fallback: String) -> String {
        guard let v = readAnyAlias(obj, en: en, cn: cn) else { return fallback }
        return "\(v)"
    }

    private static func readIntAlias(_ obj: [String: Any], en: String, cn: String, fallback: Int) -> Int {
        guard let v = readAnyAlias(obj, en: en, cn: cn) else { return fallback }
        return intValue(v) ?? fallback
    }

    private static func readSectionEnd(_ obj: [String: Any]) -> Int {
        let period = (readAnyAlias(obj, en: "period", cn: "节次").map { "\($0)" }) ?? ""
        let parts = period.split(separator: "-")
        if parts.count > 1, let v = Int(parts[1]) { return v }
        if let first = parts.first, let v = Int(first) { return v }
        return intValue(obj["endSection"]) ?? 1
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }
}
