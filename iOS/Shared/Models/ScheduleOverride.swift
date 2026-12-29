import Foundation

public enum ScheduleOverrideType: String, Codable, CaseIterable {
    case modify
    case skip
    case custom
}

public enum ScheduleOverrideScope: String, Codable, CaseIterable {
    case singleWeek
    case fromWeek
    case allWeeks
}

/// Cross-platform unified local schedule override patch (identical JSON schema to Android & HarmonyOS).
/// Stored separately from the read-only JWXT base schedule so campus sync never overwrites user edits.
public struct ScheduleOverride: Codable, Hashable, Identifiable {
    public let id: String
    public let type: String // "modify" | "skip" | "custom"
    public let courseKey: String?
    public let scope: String // "singleWeek" | "fromWeek" | "allWeeks"
    public let targetWeek: Int?

    public let name: String?
    public let location: String?
    public let teacher: String?
    public let dayOfWeek: Int?
    public let startSection: Int?
    public let endSection: Int?
    public let weeks: [Int]?
    public let colorIndex: Int?

    public init(
        id: String = UUID().uuidString,
        type: ScheduleOverrideType,
        courseKey: String? = nil,
        scope: ScheduleOverrideScope = .allWeeks,
        targetWeek: Int? = nil,
        name: String? = nil,
        location: String? = nil,
        teacher: String? = nil,
        dayOfWeek: Int? = nil,
        startSection: Int? = nil,
        endSection: Int? = nil,
        weeks: [Int]? = nil,
        colorIndex: Int? = nil
    ) {
        self.id = id
        self.type = type.rawValue
        self.courseKey = courseKey
        self.scope = scope.rawValue
        self.targetWeek = targetWeek
        self.name = name
        self.location = location
        self.teacher = teacher
        self.dayOfWeek = dayOfWeek
        self.startSection = startSection
        self.endSection = endSection
        self.weeks = weeks
        self.colorIndex = colorIndex
    }

    public var overrideType: ScheduleOverrideType {
        ScheduleOverrideType(rawValue: type) ?? .modify
    }

    public var overrideScope: ScheduleOverrideScope {
        ScheduleOverrideScope(rawValue: scope) ?? .allWeeks
    }

    public var summaryTitle: String {
        if let n = name, !n.isEmpty { return n }
        if let key = courseKey, let first = key.split(separator: "|").first {
            return String(first)
        }
        return "未命名日程"
    }

    public var summaryBadge: String {
        switch overrideType {
        case .modify: return "已修改"
        case .skip:
            switch overrideScope {
            case .singleWeek: return "单周停课"
            case .fromWeek: return "后续停课"
            case .allWeeks: return "已隐藏"
            }
        case .custom: return "自建日程"
        }
    }

    public var summarySubtitle: String {
        var parts: [String] = []
        switch overrideScope {
        case .singleWeek:
            if let w = targetWeek {
                parts.append("仅第 \(w) 周")
            } else {
                parts.append("单周")
            }
        case .fromWeek:
            if let w = targetWeek {
                parts.append("第 \(w) 周及以后")
            } else {
                parts.append("后续周次")
            }
        case .allWeeks:
            parts.append("全部周次")
        }
        if let d = dayOfWeek, (1...7).contains(d) {
            let names = ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"]
            if let s = startSection, let e = endSection {
                parts.append("\(names[d]) 第\(s)-\(e)节")
            } else {
                parts.append(names[d])
            }
        }
        if let loc = location, !loc.isEmpty {
            parts.append(loc)
        }
        if colorIndex != nil {
            parts.append("自定义配色")
        }
        return parts.joined(separator: " · ")
    }
}

/// Pure merge engine combining the read-only JWXT base schedule with local `ScheduleOverride` patches.
public enum ScheduleOverrideEngine {
    public static func apply(overrides: [ScheduleOverride], to base: ParsedSchedule) -> ParsedSchedule {
        guard !overrides.isEmpty else { return base }

        var resultCourses: [CourseRule] = []

        for baseCourse in base.courses {
            let key = baseCourse.stableCourseKey
            let matching = overrides.filter { $0.courseKey == key && $0.overrideType != .custom }

            if matching.isEmpty {
                resultCourses.append(baseCourse)
                continue
            }

            // 1. Check allWeeks skip
            if matching.contains(where: { $0.overrideType == .skip && $0.overrideScope == .allWeeks }) {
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
            var appliedAllWeeksId: String? = nil

            for patch in matching where patch.overrideType == .modify && patch.overrideScope == .allWeeks {
                if let v = patch.name, !v.isEmpty { workingTitle = v }
                if let v = patch.location { workingRoom = v }
                if let v = patch.teacher { workingTeacher = v }
                if let v = patch.dayOfWeek, (1...7).contains(v) { workingDay = v }
                if let v = patch.startSection, v >= 1 { workingStart = v }
                if let v = patch.endSection, v >= workingStart { workingEnd = v }
                if let v = patch.weeks, !v.isEmpty { workingWeeks = v }
                if let v = patch.colorIndex { workingColor = v }
                appliedAllWeeksId = patch.id
            }

            // 3. Collect singleWeek skips, fromWeek skips & singleWeek modifies
            let skippedWeeks = Set(
                matching
                    .filter { $0.overrideType == .skip && $0.overrideScope == .singleWeek }
                    .compactMap(\.targetWeek)
            )
            let minSkipFromWeek = matching
                .filter { $0.overrideType == .skip && $0.overrideScope == .fromWeek }
                .compactMap(\.targetWeek)
                .min()

            let isWeekSkipped: (Int) -> Bool = { week in
                if skippedWeeks.contains(week) { return true }
                if let cutoff = minSkipFromWeek, week >= cutoff { return true }
                return false
            }

            let singleWeekMods = matching
                .filter { $0.overrideType == .modify && $0.overrideScope == .singleWeek && $0.targetWeek != nil }

            let overriddenWeeks = Set(singleWeekMods.compactMap(\.targetWeek))
            let remainingWeeks = workingWeeks.filter { !isWeekSkipped($0) && !overriddenWeeks.contains($0) }

            if !remainingWeeks.isEmpty {
                resultCourses.append(
                    CourseRule(
                        title: workingTitle,
                        room: workingRoom,
                        teacher: workingTeacher,
                        startSection: workingStart,
                        endSection: workingEnd,
                        weekday: workingDay,
                        weeks: remainingWeeks,
                        parity: baseCourse.parity,
                        originCourseKey: key,
                        colorIndexOverride: workingColor,
                        overrideId: appliedAllWeeksId,
                        isCustom: false
                    )
                )
            }

            // Emit single-week modified splits (group multiple patches targeting the same week)
            let groupedByWeek = Dictionary(grouping: singleWeekMods, by: { $0.targetWeek! })
            for (week, patches) in groupedByWeek.sorted(by: { $0.key < $1.key }) {
                if isWeekSkipped(week) { continue }
                var sTitle = workingTitle
                var sRoom = workingRoom
                var sTeacher = workingTeacher
                var sDay = workingDay
                var sStart = workingStart
                var sEnd = workingEnd
                var sColor = workingColor
                var lastId = patches.last?.id

                for p in patches {
                    if let v = p.name, !v.isEmpty { sTitle = v }
                    if let v = p.location { sRoom = v }
                    if let v = p.teacher { sTeacher = v }
                    if let v = p.dayOfWeek, (1...7).contains(v) { sDay = v }
                    if let v = p.startSection, v >= 1 { sStart = v }
                    if let v = p.endSection, v >= sStart { sEnd = v }
                    if let v = p.colorIndex { sColor = v }
                    lastId = p.id
                }

                resultCourses.append(
                    CourseRule(
                        title: sTitle,
                        room: sRoom,
                        teacher: sTeacher,
                        startSection: sStart,
                        endSection: sEnd,
                        weekday: sDay,
                        weeks: [week],
                        parity: .all,
                        originCourseKey: key,
                        colorIndexOverride: sColor,
                        overrideId: lastId,
                        isCustom: false
                    )
                )
            }
        }

        // 4. Append custom events
        for custom in overrides where custom.overrideType == .custom {
            let title = (custom.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let day = min(max(custom.dayOfWeek ?? 1, 1), 7)
            let startSec = max(1, custom.startSection ?? 1)
            let endSec = max(startSec, custom.endSection ?? startSec)
            let weeks: [Int]
            if let explicit = custom.weeks, !explicit.isEmpty {
                weeks = explicit
            } else if let tw = custom.targetWeek {
                weeks = [tw]
            } else {
                weeks = Array(1...20)
            }
            resultCourses.append(
                CourseRule(
                    title: title,
                    room: custom.location ?? "",
                    teacher: custom.teacher ?? "",
                    startSection: startSec,
                    endSection: endSec,
                    weekday: day,
                    weeks: weeks,
                    parity: .all,
                    originCourseKey: custom.courseKey ?? "custom|\(custom.id)",
                    colorIndexOverride: custom.colorIndex,
                    overrideId: custom.id,
                    isCustom: true
                )
            )
        }

        return ParsedSchedule(
            semesterStart: base.semesterStart,
            courses: resultCourses,
            periods: base.periods,
            ranges: base.ranges,
            lastSyncTimeMillis: base.lastSyncTimeMillis,
            semesterCode: base.semesterCode
        )
    }

    public static func mergedCourses(forWeek week: Int, in schedule: ParsedSchedule) -> [CourseRule] {
        schedule.courses.filter { $0.weeks.contains(week) }
    }
}
