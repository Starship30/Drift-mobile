import Foundation

public struct ExamItem: Codable, Hashable, Identifiable {
    public let id: String
    public let courseCode: String
    public let courseName: String
    public let examTypeName: String
    public let date: String // YYYY-MM-DD
    public let timeStart: String // HH:mm
    public let timeEnd: String // HH:mm
    public let placeName: String
    public let seatNo: String
    public let remark: String
    public let finished: Bool
    public let source: String

    public static let sourceSync = "sync"
    public static let sourceManual = "manual"

    public init(
        id: String = UUID().uuidString,
        courseCode: String = "",
        courseName: String,
        examTypeName: String = "期末考试",
        date: String,
        timeStart: String = "",
        timeEnd: String = "",
        placeName: String = "",
        seatNo: String = "",
        remark: String = "",
        finished: Bool = false,
        source: String = ExamItem.sourceSync
    ) {
        self.id = id
        self.courseCode = courseCode
        self.courseName = courseName
        self.examTypeName = examTypeName
        self.date = date
        self.timeStart = timeStart
        self.timeEnd = timeEnd
        self.placeName = placeName
        self.seatNo = seatNo
        self.remark = remark
        self.finished = finished
        self.source = source
    }

    public func parsedDate() -> Date? {
        Self.dateFormatter.date(from: String(date.prefix(10)))
    }

    public func daysRemaining(from today: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let examDay = parsedDate() else { return nil }
        let start = calendar.startOfDay(for: today)
        let target = calendar.startOfDay(for: examDay)
        return calendar.dateComponents([.day], from: start, to: target).day
    }

    public var displayPlaceName: String {
        Self.cleanPlaceName(placeName)
    }

    /// Deduplicates repeated campus/district/building prefixes from JWXT
    /// (e.g. "南（三）区 南三区教学实验楼 南（三）区教学楼405" -> "南（三）区教学楼405").
    public static func cleanPlaceName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let tokens = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return trimmed }

        func stripParens(_ s: String) -> String {
            s.replacingOccurrences(of: "（", with: "")
                .replacingOccurrences(of: "）", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: ")", with: "")
        }

        func districtPrefix(_ norm: String) -> String? {
            guard let idx = norm.firstIndex(of: "区") else { return nil }
            let dist = norm.distance(from: norm.startIndex, to: idx)
            guard dist >= 1 && dist <= 5 else { return nil }
            return String(norm[...idx])
        }

        // Step 1: Drop tokens dominated (strictly contained, ignoring parentheses) by another token
        var step1: [String] = []
        let normTokens = tokens.map(stripParens)
        for (i, tok) in tokens.enumerated() {
            let nt = normTokens[i]
            let dominated = normTokens.enumerated().contains { j, other in
                j != i && other.count > nt.count && other.contains(nt)
            }
            if !dominated && !step1.contains(where: { stripParens($0).caseInsensitiveCompare(nt) == .orderedSame }) {
                step1.append(tok)
            }
        }

        // Step 2: When multiple tokens repeat the same district prefix (e.g. "南三区教学实验楼" & "南（三）区教学楼405"),
        // drop earlier generic building-group tokens that have no room digits if a later same-district token has digits.
        var step2: [String] = []
        let step1Norm = step1.map(stripParens)
        for (i, tok) in step1.enumerated() {
            let nt = step1Norm[i]
            let hasDigit = nt.rangeOfCharacter(from: .decimalDigits) != nil
            if !hasDigit, let pref = districtPrefix(nt) {
                let supersededByRoom = step1Norm.enumerated().contains { j, other in
                    j > i && other.hasPrefix(pref) && other.rangeOfCharacter(from: .decimalDigits) != nil
                }
                if supersededByRoom { continue }
            }
            step2.append(tok)
        }

        var joined = (step2.isEmpty ? step1 : step2).joined(separator: " ")
        if let regex = try? NSRegularExpression(pattern: #"((?:[^\s]{1,6}区))\s*\1"#) {
            let range = NSRange(joined.startIndex..., in: joined)
            joined = regex.stringByReplacingMatches(in: joined, range: range, withTemplate: "$1")
        }
        return joined.isEmpty ? trimmed : joined
    }

    public var timeRangeLabel: String {
        if !timeStart.isEmpty && !timeEnd.isEmpty {
            return "\(timeStart) – \(timeEnd)"
        }
        return timeStart.isEmpty ? "时间待定" : timeStart
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
}

public struct ExamSnapshot: Codable {
    public let semesterId: String
    public let exams: [ExamItem]
    public let updatedAtMillis: Int64

    public init(semesterId: String = "", exams: [ExamItem] = [], updatedAtMillis: Int64 = 0) {
        self.semesterId = semesterId
        self.exams = exams
        self.updatedAtMillis = updatedAtMillis
    }

    public func upcoming(from now: Date = Date()) -> [ExamItem] {
        exams
            .filter { ($0.daysRemaining(from: now) ?? -1) >= 0 && !$0.finished }
            .sorted { ($0.parsedDate() ?? .distantFuture) < ($1.parsedDate() ?? .distantFuture) }
    }

    public func ended(from now: Date = Date()) -> [ExamItem] {
        exams
            .filter { ($0.daysRemaining(from: now) ?? -1) < 0 || $0.finished }
            .sorted { ($0.parsedDate() ?? .distantPast) > ($1.parsedDate() ?? .distantPast) }
    }

    public static var sample: ExamSnapshot {
        let cal = Calendar.current
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        let d1 = f.string(from: cal.date(byAdding: .day, value: 6, to: Date()) ?? Date())
        let d2 = f.string(from: cal.date(byAdding: .day, value: 12, to: Date()) ?? Date())
        return ExamSnapshot(
            semesterId: "2026-1",
            exams: [
                ExamItem(
                    id: "sample-1",
                    courseName: "数据结构与算法",
                    examTypeName: "期末考试",
                    date: d1,
                    timeStart: "09:00",
                    timeEnd: "11:00",
                    placeName: "教学楼 A-301",
                    seatNo: "18"
                ),
                ExamItem(
                    id: "sample-2",
                    courseName: "高等数学 A",
                    examTypeName: "期末考试",
                    date: d2,
                    timeStart: "14:30",
                    timeEnd: "16:30",
                    placeName: "教学楼 B-105",
                    seatNo: "07"
                )
            ],
            updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
    }
}

public struct GradeSubItem: Codable, Hashable {
    public let type: String
    public let scoreText: String
    public let passed: Bool
}

public struct GradeLesson: Codable, Hashable, Identifiable {
    public let id: String
    public let courseCode: String
    public let courseName: String
    public let credit: Double
    public let creditText: String
    public let gp: Double
    public let gpText: String
    public let scoreText: String
    public let passed: Bool
    public let courseType: String
    public let subGrades: [GradeSubItem]
}

public struct GradeSemester: Codable, Hashable, Identifiable {
    public let id: String
    public let code: String
    public let semesterCredits: String
    public let semesterGp: String
    public let lessons: [GradeLesson]

    public var displayCredits: String {
        if !semesterCredits.isEmpty { return semesterCredits }
        let sum = lessons.filter { $0.passed }.reduce(0.0) { $0 + $1.credit }
        return String(format: "%.1f", sum)
    }

    public var displayGp: String {
        if !semesterGp.isEmpty { return semesterGp }
        let totalCr = lessons.reduce(0.0) { $0 + $1.credit }
        guard totalCr > 0 else { return "0.00" }
        let weighted = lessons.reduce(0.0) { $0 + $1.credit * $1.gp } / totalCr
        return String(format: "%.2f", weighted)
    }
}

public struct GradeSnapshot: Codable {
    public let totalCredits: String
    public let totalGp: String
    public let semesters: [GradeSemester]
    public let updatedAtMillis: Int64

    public init(
        totalCredits: String = "",
        totalGp: String = "",
        semesters: [GradeSemester] = [],
        updatedAtMillis: Int64 = 0
    ) {
        self.totalCredits = totalCredits
        self.totalGp = totalGp
        self.semesters = semesters
        self.updatedAtMillis = updatedAtMillis
    }

    public var allLessons: [GradeLesson] {
        semesters.flatMap { $0.lessons }
    }

    public var displayTotalCredits: String {
        if !totalCredits.isEmpty { return totalCredits }
        let sum = allLessons.filter { $0.passed }.reduce(0.0) { $0 + $1.credit }
        return String(format: "%.1f", sum)
    }

    public var displayTotalGp: String {
        if !totalGp.isEmpty { return totalGp }
        let all = allLessons
        let totalCr = all.reduce(0.0) { $0 + $1.credit }
        guard totalCr > 0 else { return "0.00" }
        let weighted = all.reduce(0.0) { $0 + $1.credit * $1.gp } / totalCr
        return String(format: "%.2f", weighted)
    }
}
