import Foundation

public enum WeekParity: Int, Codable, Hashable {
    case all = 0
    case odd = 1
    case even = 2
}

public struct PeriodTime: Codable, Hashable {
    public let number: Int
    public let startMinutes: Int
    public let endMinutes: Int

    public init(number: Int, startMinutes: Int, endMinutes: Int) {
        self.number = number
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
    }

    public var startText: String {
        ScheduleParser.formatMinutes(startMinutes)
    }

    public var endText: String {
        ScheduleParser.formatMinutes(endMinutes)
    }

    /// HanShan Normal University official 1–12 section timetable (verified from JWXT get-course-tables).
    public static let defaultCollegePeriods: [Int: PeriodTime] = [
        1:  PeriodTime(number: 1,  startMinutes: 7 * 60 + 50,  endMinutes: 8 * 60 + 35),
        2:  PeriodTime(number: 2,  startMinutes: 8 * 60 + 45,  endMinutes: 9 * 60 + 30),
        3:  PeriodTime(number: 3,  startMinutes: 9 * 60 + 50,  endMinutes: 10 * 60 + 35),
        4:  PeriodTime(number: 4,  startMinutes: 10 * 60 + 45, endMinutes: 11 * 60 + 30),
        5:  PeriodTime(number: 5,  startMinutes: 11 * 60 + 40, endMinutes: 12 * 60 + 25),
        6:  PeriodTime(number: 6,  startMinutes: 14 * 60 + 0,  endMinutes: 14 * 60 + 45),
        7:  PeriodTime(number: 7,  startMinutes: 14 * 60 + 55, endMinutes: 15 * 60 + 40),
        8:  PeriodTime(number: 8,  startMinutes: 16 * 60 + 0,  endMinutes: 16 * 60 + 45),
        9:  PeriodTime(number: 9,  startMinutes: 16 * 60 + 55, endMinutes: 17 * 60 + 40),
        10: PeriodTime(number: 10, startMinutes: 19 * 60 + 15, endMinutes: 20 * 60 + 0),
        11: PeriodTime(number: 11, startMinutes: 20 * 60 + 10, endMinutes: 20 * 60 + 55),
        12: PeriodTime(number: 12, startMinutes: 21 * 60 + 5,  endMinutes: 21 * 60 + 50)
    ]
}

public struct SectionRange: Codable, Hashable {
    public let startSection: Int
    public let endSection: Int
    public let startMinutes: Int
    public let endMinutes: Int

    public init(startSection: Int, endSection: Int, startMinutes: Int, endMinutes: Int) {
        self.startSection = startSection
        self.endSection = endSection
        self.startMinutes = startMinutes
        self.endMinutes = endMinutes
    }
}

public struct CourseRule: Codable, Hashable, Identifiable {
    public var id: String {
        let base = "\(weekday)-\(startSection)-\(endSection)-\(title)-\(room)"
        if let oid = overrideId {
            return "\(base)-\(oid)"
        }
        return base
    }

    public let title: String
    public let room: String
    public let teacher: String
    public let startSection: Int
    public let endSection: Int
    public let weekday: Int // 1 = Monday ... 7 = Sunday
    public let weeks: [Int]
    public let parity: WeekParity
    public let originCourseKey: String?
    public let colorIndexOverride: Int?
    public let overrideId: String?
    public let isCustom: Bool

    public var stableCourseKey: String {
        originCourseKey ?? "\(title)|\(weekday)|\(startSection)"
    }

    public var isLocallyModified: Bool {
        overrideId != nil || isCustom
    }

    public init(
        title: String,
        room: String,
        teacher: String,
        startSection: Int,
        endSection: Int,
        weekday: Int,
        weeks: [Int],
        parity: WeekParity = .all,
        originCourseKey: String? = nil,
        colorIndexOverride: Int? = nil,
        overrideId: String? = nil,
        isCustom: Bool = false
    ) {
        self.title = title
        self.room = room
        self.teacher = teacher
        self.startSection = startSection
        self.endSection = endSection
        self.weekday = weekday
        self.weeks = weeks
        self.parity = parity
        self.originCourseKey = originCourseKey
        self.colorIndexOverride = colorIndexOverride
        self.overrideId = overrideId
        self.isCustom = isCustom
    }

    private enum CodingKeys: String, CodingKey {
        case title, room, teacher, startSection, endSection, weekday, weeks, parity
        case originCourseKey, colorIndexOverride, overrideId, isCustom
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try c.decode(String.self, forKey: .title)
        self.room = try c.decode(String.self, forKey: .room)
        self.teacher = try c.decode(String.self, forKey: .teacher)
        self.startSection = try c.decode(Int.self, forKey: .startSection)
        self.endSection = try c.decode(Int.self, forKey: .endSection)
        self.weekday = try c.decode(Int.self, forKey: .weekday)
        self.weeks = try c.decode([Int].self, forKey: .weeks)
        self.parity = (try? c.decode(WeekParity.self, forKey: .parity)) ?? .all
        self.originCourseKey = try? c.decode(String.self, forKey: .originCourseKey)
        self.colorIndexOverride = try? c.decode(Int.self, forKey: .colorIndexOverride)
        self.overrideId = try? c.decode(String.self, forKey: .overrideId)
        self.isCustom = (try? c.decode(Bool.self, forKey: .isCustom)) ?? false
    }
}

public struct CourseEvent: Hashable, Identifiable {
    public var id: String {
        "\(rule.id)-\(Int(start.timeIntervalSince1970))"
    }

    public let rule: CourseRule
    public let start: Date
    public let end: Date

    public var title: String { rule.title }
    public var room: String { rule.room }
    public var teacher: String { rule.teacher }
    public var startSection: Int { rule.startSection }
    public var endSection: Int { rule.endSection }

    public init(rule: CourseRule, start: Date, end: Date) {
        self.rule = rule
        self.start = start
        self.end = end
    }

    public var sectionLabel: String {
        startSection == endSection ? "第\(startSection)节" : "第\(startSection)–\(endSection)节"
    }

    public var timeRangeLabel: String {
        "\(Self.timeFormatter.string(from: start))-\(Self.timeFormatter.string(from: end))"
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}

public struct ParsedSchedule: Codable {
    public let semesterStart: Date
    public let courses: [CourseRule]
    public let periods: [Int: PeriodTime]
    public let ranges: [SectionRange]
    public let lastSyncTimeMillis: Int64
    public let semesterCode: String

    public init(
        semesterStart: Date,
        courses: [CourseRule],
        periods: [Int: PeriodTime],
        ranges: [SectionRange],
        lastSyncTimeMillis: Int64,
        semesterCode: String = ""
    ) {
        self.semesterStart = semesterStart
        self.courses = courses
        self.periods = periods
        self.ranges = ranges
        self.lastSyncTimeMillis = lastSyncTimeMillis
        self.semesterCode = semesterCode
    }

    public func weekNumber(at date: Date, calendar: Calendar = .current) -> Int {
        let startDay = calendar.startOfDay(for: semesterStart)
        let targetDay = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: startDay, to: targetDay).day ?? 0
        return Int(floor(Double(days) / 7.0)) + 1
    }

    public func events(on date: Date, calendar: Calendar = .current) -> [CourseEvent] {
        let startDay = calendar.startOfDay(for: semesterStart)
        let targetDay = calendar.startOfDay(for: date)
        guard targetDay >= startDay else { return [] }

        let week = weekNumber(at: targetDay, calendar: calendar)
        // Convert Calendar weekday (1=Sun..7=Sat) to ISO weekday (1=Mon..7=Sun)
        let rawWeekday = calendar.component(.weekday, from: targetDay)
        let isoWeekday = rawWeekday == 1 ? 7 : rawWeekday - 1

        return courses
            .filter { course in
                guard course.weekday == isoWeekday, course.weeks.contains(week) else {
                    return false
                }
                switch course.parity {
                case .all: return true
                case .odd: return week % 2 == 1
                case .even: return week % 2 == 0
                }
            }
            .compactMap { course in
                var startMin = periods[course.startSection]?.startMinutes ?? -1
                var endMin = periods[course.endSection]?.endMinutes ?? -1
                if startMin < 0 || endMin < 0 {
                    if let matched = ranges.first(where: {
                        $0.startSection == course.startSection && $0.endSection == course.endSection
                    }) {
                        startMin = matched.startMinutes
                        endMin = matched.endMinutes
                    }
                }
                guard startMin >= 0, endMin > startMin,
                      let startDate = calendar.date(byAdding: .minute, value: startMin, to: targetDay),
                      let endDate = calendar.date(byAdding: .minute, value: endMin, to: targetDay) else {
                    return nil
                }
                return CourseEvent(rule: course, start: startDate, end: endDate)
            }
            .sorted { $0.start < $1.start }
    }

    public static var sample: ParsedSchedule {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let isoWeekday = weekday == 1 ? 7 : weekday - 1
        let monday = cal.date(byAdding: .day, value: -(isoWeekday - 1), to: today) ?? today

        let periods: [Int: PeriodTime] = [
            1: PeriodTime(number: 1, startMinutes: 8 * 60, endMinutes: 8 * 60 + 45),
            2: PeriodTime(number: 2, startMinutes: 8 * 60 + 55, endMinutes: 9 * 60 + 40),
            3: PeriodTime(number: 3, startMinutes: 10 * 60, endMinutes: 10 * 60 + 45),
            4: PeriodTime(number: 4, startMinutes: 10 * 60 + 55, endMinutes: 11 * 60 + 40),
            5: PeriodTime(number: 5, startMinutes: 14 * 60 + 30, endMinutes: 15 * 60 + 15),
            6: PeriodTime(number: 6, startMinutes: 15 * 60 + 25, endMinutes: 16 * 60 + 10)
        ]

        let weeks = Array(1...18)
        let courses: [CourseRule] = [
            CourseRule(
                title: "高等数学 A",
                room: "教学楼 B-204",
                teacher: "陈教授",
                startSection: 1,
                endSection: 2,
                weekday: isoWeekday,
                weeks: weeks
            ),
            CourseRule(
                title: "数据结构与算法",
                room: "实验楼 308",
                teacher: "林老师",
                startSection: 3,
                endSection: 4,
                weekday: isoWeekday,
                weeks: weeks
            ),
            CourseRule(
                title: "移动应用开发",
                room: "信息楼 502",
                teacher: "周老师",
                startSection: 5,
                endSection: 6,
                weekday: isoWeekday,
                weeks: weeks
            )
        ]

        return ParsedSchedule(
            semesterStart: monday,
            courses: courses,
            periods: periods,
            ranges: [],
            lastSyncTimeMillis: Int64(Date().timeIntervalSince1970 * 1000),
            semesterCode: "2026-2027-1"
        )
    }
}

public struct WidgetDayView {
    public let displayDate: Date
    public let courses: [CourseEvent]
    public let isTomorrow: Bool
    public let weekNumber: Int
    public let statusText: String

    public var dateLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEE"
        return f.string(from: displayDate)
    }

    public static func compute(schedule: ParsedSchedule, now: Date = Date(), calendar: Calendar = .current) -> WidgetDayView {
        let today = calendar.startOfDay(for: now)
        let todayEvents = schedule.events(on: today, calendar: calendar)
        let remaining = todayEvents.filter { $0.end > now }
        let isTomorrow = remaining.isEmpty
        let displayDate = isTomorrow ? (calendar.date(byAdding: .day, value: 1, to: today) ?? today) : today
        let courses = isTomorrow ? schedule.events(on: displayDate, calendar: calendar) : remaining
        let statusText: String
        if !remaining.isEmpty {
            statusText = "今日剩余 \(remaining.count) 节"
        } else if !todayEvents.isEmpty {
            statusText = "今日已结课"
        } else {
            statusText = "今日无课"
        }
        return WidgetDayView(
            displayDate: displayDate,
            courses: courses,
            isTomorrow: isTomorrow,
            weekNumber: max(1, schedule.weekNumber(at: displayDate, calendar: calendar)),
            statusText: statusText
        )
    }
}
