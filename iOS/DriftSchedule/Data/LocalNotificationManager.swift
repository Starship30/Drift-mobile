import Foundation
import UserNotifications

/// Local notification manager replacing Android's auto-mute / background alerts (zero private APIs).
public final class LocalNotificationManager {
    public static let shared = LocalNotificationManager()
    private let center = UNUserNotificationCenter.current()

    private init() {}

    public func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    public func rescheduleClassReminders(schedule: ParsedSchedule, enabled: Bool, minutesBefore: Int) async {
        let pending = await center.pendingNotificationRequests()
        let oldIds = pending.map(\.identifier).filter { $0.hasPrefix("drift_class_") }
        if !oldIds.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIds)
        }
        guard enabled else { return }
        guard await requestAuthorization() else { return }

        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        var scheduledCount = 0

        for dayOffset in 0..<7 {
            guard let targetDay = cal.date(byAdding: .day, value: dayOffset, to: today) else { continue }
            for event in schedule.events(on: targetDay, calendar: cal) {
                guard let fireDate = cal.date(byAdding: .minute, value: -minutesBefore, to: event.start),
                      fireDate > now else { continue }
                if scheduledCount >= 40 { break }

                let content = UNMutableNotificationContent()
                content.title = "即将上课：\(event.title)"
                let roomPart = event.room.isEmpty ? "" : " · \(event.room)"
                content.body = "\(minutesBefore) 分钟后开始（\(event.timeRangeLabel)\(roomPart)）"
                content.sound = .default

                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let id = "drift_class_\(Int(event.start.timeIntervalSince1970))_\(event.startSection)"
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                scheduledCount += 1
            }
        }
    }

    public func rescheduleExamReminders(exams: ExamSnapshot, enabled: Bool) async {
        let pending = await center.pendingNotificationRequests()
        let oldIds = pending.map(\.identifier).filter { $0.hasPrefix("drift_exam_") }
        if !oldIds.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIds)
        }
        guard enabled else { return }
        guard await requestAuthorization() else { return }

        let cal = Calendar.current
        let now = Date()

        for exam in exams.upcoming(from: now).prefix(10) {
            guard let examDate = exam.parsedDate() else { continue }
            for leadDays in [3, 1] {
                guard let remindDay = cal.date(byAdding: .day, value: -leadDays, to: examDate),
                      let fireDate = cal.date(bySettingHour: 8, minute: 30, second: 0, of: remindDay),
                      fireDate > now else { continue }

                let content = UNMutableNotificationContent()
                content.title = "考试倒计时 \(leadDays) 天：\(exam.courseName)"
                let placePart = exam.placeName.isEmpty ? "" : " · \(exam.placeName)"
                content.body = "\(exam.date) \(exam.timeRangeLabel)\(placePart)"
                content.sound = .default

                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let id = "drift_exam_\(exam.id)_\(leadDays)d"
                try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }

    public func notifyUtilityLowBalanceIfNeeded(
        snapshot: UtilitySnapshot,
        enabled: Bool,
        electricThreshold: Double,
        waterThreshold: Double
    ) async {
        guard enabled else { return }
        let lowMeters = snapshot.meters.filter { meter in
            meter.isLowBalance(electricThreshold: electricThreshold, waterThreshold: waterThreshold)
        }
        let netExpiring = snapshot.netFee?.isExpiringSoon == true
        guard !lowMeters.isEmpty || netExpiring else { return }
        guard await requestAuthorization() else { return }

        var parts = lowMeters.map { "\($0.shortLabel)仅剩 \($0.surplusText)\($0.unit)" }
        if netExpiring, let exp = snapshot.netFee?.expireDate {
            parts.append("校园网将于 \(exp) 到期")
        }

        let content = UNMutableNotificationContent()
        content.title = "校园生活余额预警"
        content.body = parts.joined(separator: "；")
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "drift_utility_low_alert", content: content, trigger: trigger))
    }
}
