import Combine
import Foundation
import SwiftUI
import UIKit

public enum AppAppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
public final class ScheduleViewModel: ObservableObject {
    @Published public var schedule: ParsedSchedule
    @Published public var scheduleOverrides: [ScheduleOverride]
    @Published public var partnerSchedule: ParsedSchedule?
    @Published public var viewingPartnerSchedule: Bool = false
    @Published public var isDemoSchedule: Bool
    @Published public var notes: CourseNotesSnapshot
    @Published public var exams: ExamSnapshot
    @Published public var grades: GradeSnapshot
    @Published public var utility: UtilitySnapshot
    @Published public var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @Published public var isWeekGridView: Bool = false
    @Published public var credentials: AccountCredentials

    // Visual & Wallpaper (App Schedule vs Desktop Widget)
    @Published public var appearanceMode: AppAppearanceMode {
        didSet { SharedDataStore.shared.themeMode = appearanceMode.rawValue }
    }
    @Published public var liquidGlassEnabled: Bool {
        didSet { SharedDataStore.shared.liquidGlassEnabled = liquidGlassEnabled }
    }
    @Published public var courseColorTheme: CourseColorTheme {
        didSet { SharedDataStore.shared.courseColorThemeKey = courseColorTheme.rawValue }
    }
    @Published public var appBackgroundImage: UIImage?
    @Published public var appBgDimAlpha: Double {
        didSet { SharedDataStore.shared.appBgDimAlpha = appBgDimAlpha }
    }
    @Published public var appBgBlurRadius: Double {
        didSet { SharedDataStore.shared.appBgBlurRadius = appBgBlurRadius }
    }
    @Published public var customBackgroundImage: UIImage?
    @Published public var userAvatarImage: UIImage?
    @Published public var widgetBgDimAlpha: Double {
        didSet { SharedDataStore.shared.widgetBgDimAlpha = widgetBgDimAlpha }
    }
    @Published public var widgetTransparentEnabled: Bool {
        didSet { SharedDataStore.shared.widgetTransparentEnabled = widgetTransparentEnabled }
    }
    @Published public var widgetBgOpacity: Double {
        didSet { SharedDataStore.shared.widgetBgOpacity = widgetBgOpacity }
    }
    @Published public var bgBlurRadius: Double {
        didSet { SharedDataStore.shared.bgBlurRadius = bgBlurRadius }
    }

    // Notifications & Utility Alerts
    @Published public var classReminderEnabled: Bool {
        didSet {
            SharedDataStore.shared.classReminderEnabled = classReminderEnabled
            rescheduleNotifications()
        }
    }
    @Published public var classReminderMinutes: Int {
        didSet {
            SharedDataStore.shared.classReminderMinutes = classReminderMinutes
            rescheduleNotifications()
        }
    }
    @Published public var examReminderEnabled: Bool {
        didSet {
            SharedDataStore.shared.examReminderEnabled = examReminderEnabled
            rescheduleNotifications()
        }
    }
    @Published public var utilityLowAlertEnabled: Bool {
        didSet { SharedDataStore.shared.utilityLowAlertEnabled = utilityLowAlertEnabled }
    }
    @Published public var utilityLowThreshold: Double {
        didSet { SharedDataStore.shared.utilityLowThreshold = utilityLowThreshold }
    }
    @Published public var utilityWaterLowThreshold: Double {
        didSet { SharedDataStore.shared.utilityWaterLowThreshold = utilityWaterLowThreshold }
    }

    // Partner Sync & Share
    @Published public var shareApiBaseUrl: String {
        didSet { SharedDataStore.shared.shareApiBaseUrl = shareApiBaseUrl }
    }
    @Published public var myShareSyncId: String
    @Published public var partnerSyncId: String {
        didSet { SharedDataStore.shared.partnerSyncId = partnerSyncId }
    }
    @Published public var partnerPairStatus: String {
        didSet { SharedDataStore.shared.partnerPairStatus = partnerPairStatus }
    }
    @Published public var generatedShareValue: String = ""
    @Published public var generatedShareNote: String = ""
    @Published public var isSharingBusy: Bool = false

    // Semester Start Override & Academic Privacy
    @Published public var hasManualSemesterOverride: Bool
    @Published public var gradeHideScores: Bool {
        didSet { SharedDataStore.shared.gradeHideScores = gradeHideScores }
    }

    // Sync & Sheet State
    @Published public var isSyncing: Bool = false
    @Published public var isSyncingAcademic: Bool = false
    @Published public var isRefreshingUtility: Bool = false
    @Published public var syncProgress: String = ""
    @Published public var isSendingSms: Bool = false
    @Published public var smsCooldownSeconds: Int = 0
    @Published public var bannerMessage: String? = nil
    @Published public var loginErrorMessage: String? = nil
    @Published public var showLoginSheet: Bool = false

    // Dorm cascading picker state
    @Published public var dormPickerStep: Int = 0
    @Published public var dormPickerItems: [DormCascadeItem] = []
    @Published public var dormPickerLoading: Bool = false
    @Published public var dormPickerError: String? = nil
    @Published public var dormSelectedArea: DormCascadeItem? = nil
    @Published public var dormSelectedBuilding: DormCascadeItem? = nil
    @Published public var dormSelectedFloor: DormCascadeItem? = nil
    private var rawDormRooms: [DormCascadeItem] = []

    private let syncClient = SchoolSyncClient.shared
    private let utilityClient = UtilitySyncClient.shared
    private let credentialStore = CredentialStore.shared
    private let dataStore = SharedDataStore.shared
    private let noteStore = CourseNoteStore.shared
    private var smsNonce: String = ""
    private var smsTimer: Timer?

    public init() {
        let store = SharedDataStore.shared
        self.schedule = store.loadSchedule()
        self.scheduleOverrides = store.loadOverrides()
        self.partnerSchedule = store.loadPartnerSchedule()
        self.isDemoSchedule = !store.hasUserScheduleCache
        self.notes = CourseNoteStore.shared.loadAll()
        self.exams = store.loadExams()
        self.grades = store.loadGrades()
        self.utility = store.loadUtility()
        self.credentials = CredentialStore.shared.getCredentials()
        self.appearanceMode = AppAppearanceMode(rawValue: store.themeMode) ?? .system
        self.liquidGlassEnabled = store.liquidGlassEnabled
        self.courseColorTheme = CourseColorTheme.fromKey(store.courseColorThemeKey)
        self.appBackgroundImage = store.loadAppBackgroundImage()
        self.appBgDimAlpha = store.appBgDimAlpha
        self.appBgBlurRadius = store.appBgBlurRadius
        self.customBackgroundImage = store.loadCustomBackgroundImage()
        self.userAvatarImage = store.loadUserAvatarImage()
        self.widgetBgDimAlpha = store.widgetBgDimAlpha
        self.widgetTransparentEnabled = store.widgetTransparentEnabled
        self.widgetBgOpacity = store.widgetBgOpacity
        self.bgBlurRadius = store.bgBlurRadius
        self.classReminderEnabled = store.classReminderEnabled
        self.classReminderMinutes = store.classReminderMinutes
        self.examReminderEnabled = store.examReminderEnabled
        self.utilityLowAlertEnabled = store.utilityLowAlertEnabled
        self.utilityLowThreshold = store.utilityLowThreshold
        self.utilityWaterLowThreshold = store.utilityWaterLowThreshold
        self.shareApiBaseUrl = store.shareApiBaseUrl
        self.myShareSyncId = CredentialStore.shared.myShareSyncId
        self.partnerSyncId = store.partnerSyncId
        self.partnerPairStatus = store.partnerPairStatus
        self.hasManualSemesterOverride = store.manualSemesterStartOverride != nil
        self.gradeHideScores = store.gradeHideScores
        store.syncWidgetPayloadToKeychain()
    }

    // MARK: - Active Schedule (Self vs Partner)

    public var hasPartnerSchedule: Bool {
        partnerSchedule != nil
    }

    public var activeSchedule: ParsedSchedule {
        if viewingPartnerSchedule, let partner = partnerSchedule {
            return partner
        }
        return schedule
    }

    public var currentWeekNumber: Int {
        max(1, activeSchedule.weekNumber(at: Date()))
    }

    public var selectedWeekNumber: Int {
        max(1, activeSchedule.weekNumber(at: selectedDate))
    }

    public var isViewingCurrentWeek: Bool {
        selectedWeekNumber == currentWeekNumber
    }

    public var totalSemesterWeeks: Int {
        let maxCourseWeek = activeSchedule.courses.flatMap(\.weeks).max() ?? 18
        return max(20, min(26, max(maxCourseWeek + 2, currentWeekNumber + 2)))
    }

    public func weekDays(forWeekNumber week: Int) -> [Date] {
        let cal = Calendar.current
        let baseMonday = ScheduleParser.alignToMonday(activeSchedule.semesterStart, calendar: cal)
        let targetMonday = cal.date(byAdding: .day, value: (week - 1) * 7, to: baseMonday) ?? baseMonday
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: targetMonday) }
    }

    public func date(forDayOffset offset: Int) -> Date {
        let cal = Calendar.current
        let baseMonday = ScheduleParser.alignToMonday(activeSchedule.semesterStart, calendar: cal)
        return cal.date(byAdding: .day, value: offset, to: baseMonday) ?? baseMonday
    }

    public func dayOffset(for date: Date) -> Int {
        let cal = Calendar.current
        let baseMonday = ScheduleParser.alignToMonday(activeSchedule.semesterStart, calendar: cal)
        let target = cal.startOfDay(for: date)
        let raw = cal.dateComponents([.day], from: baseMonday, to: target).day ?? 0
        return min(max(raw, 0), totalSemesterWeeks * 7 - 1)
    }

    public func selectWeekPreservingWeekday(_ week: Int) {
        let clampedWeek = min(max(week, 1), totalSemesterWeeks)
        let cal = Calendar.current
        let rawWeekday = cal.component(.weekday, from: selectedDate)
        let isoIdx = (rawWeekday == 1 ? 7 : rawWeekday - 1) - 1
        let days = weekDays(forWeekNumber: clampedWeek)
        if days.indices.contains(isoIdx) {
            selectedDate = days[isoIdx]
        }
    }

    public func weekDays(for date: Date) -> [Date] {
        let cal = Calendar.current
        let monday = ScheduleParser.alignToMonday(date, calendar: cal)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: monday) }
    }

    public func shiftWeek(by delta: Int) {
        if let next = Calendar.current.date(byAdding: .day, value: delta * 7, to: selectedDate) {
            selectedDate = next
        }
    }

    public func jumpToToday() {
        selectedDate = Calendar.current.startOfDay(for: Date())
    }

    public func events(on date: Date) -> [CourseEvent] {
        activeSchedule.events(on: date)
    }

    public var maxDisplaySection: Int {
        let maxCourse = activeSchedule.courses.map { $0.endSection }.max() ?? 10
        let maxPeriod = activeSchedule.periods.keys.max() ?? 10
        return max(10, min(14, max(maxCourse, maxPeriod)))
    }

    // MARK: - Semester Start Override

    public func setManualSemesterStart(_ date: Date) {
        let monday = ScheduleParser.alignToMonday(date)
        dataStore.manualSemesterStartOverride = ScheduleParser.formatDateOnly(monday)
        hasManualSemesterOverride = true
        schedule = dataStore.loadSchedule()
        rescheduleNotifications()
        showBanner("已手动设置开学周一为 \(ScheduleParser.formatDateOnly(monday))")
    }

    public func resetSemesterStartToAuto() {
        dataStore.manualSemesterStartOverride = nil
        hasManualSemesterOverride = false
        schedule = dataStore.loadSchedule()
        rescheduleNotifications()
        showBanner("已恢复自动识别开学日期")
    }

    // MARK: - Wallpaper Customization (App Schedule vs Desktop Widget)

    public func saveAppBackground(_ image: UIImage) {
        do {
            try dataStore.saveAppBackgroundImage(image)
            appBackgroundImage = dataStore.loadAppBackgroundImage()
            showBanner("主课表壁纸已更新")
        } catch {
            showBanner("保存主课表壁纸失败：\(error.localizedDescription)")
        }
    }

    public func clearAppBackground() {
        dataStore.clearAppBackgroundImage()
        appBackgroundImage = nil
        showBanner("已清除主课表壁纸")
    }

    public func saveCroppedBackground(_ image: UIImage) {
        do {
            try dataStore.saveCustomBackgroundImage(image)
            customBackgroundImage = dataStore.loadCustomBackgroundImage()
            showBanner("小组件壁纸已保存并同步")
        } catch {
            showBanner("保存小组件壁纸失败：\(error.localizedDescription)")
        }
    }

    public func clearCustomBackground() {
        dataStore.clearCustomBackgroundImage()
        customBackgroundImage = nil
        showBanner("已清除小组件壁纸")
    }

    public func saveUserAvatar(_ image: UIImage) {
        do {
            try dataStore.saveUserAvatarImage(image)
            userAvatarImage = dataStore.loadUserAvatarImage()
            showBanner("头像已更新")
        } catch {
            showBanner("保存头像失败：\(error.localizedDescription)")
        }
    }

    public func clearUserAvatar() {
        dataStore.clearUserAvatarImage()
        userAvatarImage = nil
        showBanner("已恢复默认头像")
    }

    // MARK: - JSON Import / Export

    public func exportScheduleJsonString() -> String {
        dataStore.exportMergedScheduleJson()
    }

    public func importScheduleJson(_ jsonText: String) {
        do {
            let parsed = try dataStore.saveScheduleRawJson(jsonText, importOverrides: true)
            schedule = parsed
            scheduleOverrides = dataStore.loadOverrides()
            isDemoSchedule = false
            rescheduleNotifications()
            showBanner("已成功导入课表（\(parsed.courses.count) 组课程）")
        } catch {
            showBanner("导入失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Local Schedule Overrides (Drag Reschedule / Edit / Skip / Custom / Revert)

    public func hasOverride(for event: CourseEvent) -> Bool {
        if event.rule.isLocallyModified { return true }
        let key = event.rule.stableCourseKey
        return scheduleOverrides.contains { $0.courseKey == key || $0.id == event.rule.overrideId }
    }

    public func rescheduleCourse(
        _ event: CourseEvent,
        toDayOfWeek dayOfWeek: Int,
        startSection: Int,
        scope: ScheduleOverrideScope,
        targetWeek: Int
    ) {
        let span = max(1, event.endSection - event.startSection + 1)
        let clampedStart = min(max(startSection, 1), maxDisplaySection)
        let clampedEnd = min(maxDisplaySection, clampedStart + span - 1)
        let clampedDay = min(max(dayOfWeek, 1), 7)

        if event.rule.isCustom, let oid = event.rule.overrideId,
           let existing = scheduleOverrides.first(where: { $0.id == oid }) {
            let updated = ScheduleOverride(
                id: existing.id,
                type: .custom,
                courseKey: existing.courseKey,
                scope: scope,
                targetWeek: scope == .singleWeek ? targetWeek : existing.targetWeek,
                name: existing.name,
                location: existing.location,
                teacher: existing.teacher,
                dayOfWeek: clampedDay,
                startSection: clampedStart,
                endSection: clampedEnd,
                weeks: scope == .singleWeek ? [targetWeek] : existing.weeks,
                colorIndex: existing.colorIndex
            )
            _ = dataStore.addOverride(updated)
        } else {
            let patch = ScheduleOverride(
                type: .modify,
                courseKey: event.rule.stableCourseKey,
                scope: scope,
                targetWeek: scope == .singleWeek ? targetWeek : nil,
                dayOfWeek: clampedDay,
                startSection: clampedStart,
                endSection: clampedEnd
            )
            _ = dataStore.addOverride(patch)
        }
        reloadMergedSchedule()
        showBanner(scope == .singleWeek ? "已调整第 \(targetWeek) 周上课时间" : "已调整该课程全部周次时间")
    }

    public func editCourseMetadata(
        _ event: CourseEvent,
        name: String,
        location: String,
        teacher: String,
        scope: ScheduleOverrideScope,
        targetWeek: Int?
    ) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        if event.rule.isCustom, let oid = event.rule.overrideId,
           let existing = scheduleOverrides.first(where: { $0.id == oid }) {
            let updated = ScheduleOverride(
                id: existing.id,
                type: .custom,
                courseKey: existing.courseKey,
                scope: existing.overrideScope,
                targetWeek: existing.targetWeek,
                name: trimmedName,
                location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines),
                dayOfWeek: existing.dayOfWeek,
                startSection: existing.startSection,
                endSection: existing.endSection,
                weeks: existing.weeks,
                colorIndex: existing.colorIndex
            )
            _ = dataStore.addOverride(updated)
        } else {
            let patch = ScheduleOverride(
                type: .modify,
                courseKey: event.rule.stableCourseKey,
                scope: scope,
                targetWeek: scope == .singleWeek ? targetWeek : nil,
                name: trimmedName,
                location: location.trimmingCharacters(in: .whitespacesAndNewlines),
                teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            _ = dataStore.addOverride(patch)
        }
        reloadMergedSchedule()
        showBanner("已保存课程信息修改")
    }

    public func editCourseColor(_ event: CourseEvent, colorIndex: Int?) {
        if event.rule.isCustom, let oid = event.rule.overrideId,
           let existing = scheduleOverrides.first(where: { $0.id == oid }) {
            let updated = ScheduleOverride(
                id: existing.id,
                type: .custom,
                courseKey: existing.courseKey,
                scope: existing.overrideScope,
                targetWeek: existing.targetWeek,
                name: existing.name,
                location: existing.location,
                teacher: existing.teacher,
                dayOfWeek: existing.dayOfWeek,
                startSection: existing.startSection,
                endSection: existing.endSection,
                weeks: existing.weeks,
                colorIndex: colorIndex
            )
            _ = dataStore.addOverride(updated)
        } else {
            let patch = ScheduleOverride(
                type: .modify,
                courseKey: event.rule.stableCourseKey,
                scope: .allWeeks,
                colorIndex: colorIndex
            )
            _ = dataStore.addOverride(patch)
        }
        reloadMergedSchedule()
        showBanner("已更新课程卡片配色")
    }

    public func editCourseTime(
        _ event: CourseEvent,
        dayOfWeek: Int,
        startSection: Int,
        endSection: Int,
        scope: ScheduleOverrideScope,
        targetWeek: Int?
    ) {
        let clampedDay = min(max(dayOfWeek, 1), 7)
        let clampedStart = min(max(startSection, 1), maxDisplaySection)
        let clampedEnd = min(max(clampedStart, endSection), maxDisplaySection)
        if event.rule.isCustom, let oid = event.rule.overrideId,
           let existing = scheduleOverrides.first(where: { $0.id == oid }) {
            let updated = ScheduleOverride(
                id: existing.id,
                type: .custom,
                courseKey: existing.courseKey,
                scope: existing.overrideScope,
                targetWeek: existing.targetWeek,
                name: existing.name,
                location: existing.location,
                teacher: existing.teacher,
                dayOfWeek: clampedDay,
                startSection: clampedStart,
                endSection: clampedEnd,
                weeks: existing.weeks,
                colorIndex: existing.colorIndex
            )
            _ = dataStore.addOverride(updated)
        } else {
            let patch = ScheduleOverride(
                type: .modify,
                courseKey: event.rule.stableCourseKey,
                scope: scope,
                targetWeek: scope == .singleWeek ? targetWeek : nil,
                dayOfWeek: clampedDay,
                startSection: clampedStart,
                endSection: clampedEnd
            )
            _ = dataStore.addOverride(patch)
        }
        reloadMergedSchedule()
        showBanner("已更新上课时间")
    }

    public func skipCourse(_ event: CourseEvent, scope: ScheduleOverrideScope, targetWeek: Int?) {
        if event.rule.isCustom, let oid = event.rule.overrideId {
            let existing = scheduleOverrides.first(where: { $0.id == oid })
            let currentWeeks = (existing?.weeks?.isEmpty == false ? existing?.weeks : nil) ?? event.rule.weeks
            let remaining: [Int]
            switch scope {
            case .singleWeek:
                if let tw = targetWeek {
                    remaining = currentWeeks.filter { $0 != tw }
                } else {
                    remaining = []
                }
            case .fromWeek:
                if let tw = targetWeek {
                    remaining = currentWeeks.filter { $0 < tw }
                } else {
                    remaining = []
                }
            case .allWeeks:
                remaining = []
            }

            if remaining.isEmpty {
                _ = dataStore.removeOverride(id: oid)
                reloadMergedSchedule()
                showBanner("已删除自定义日程")
            } else if let existing = existing {
                let updated = ScheduleOverride(
                    id: existing.id,
                    type: .custom,
                    courseKey: existing.courseKey,
                    scope: remaining.count == 1 ? .singleWeek : .allWeeks,
                    targetWeek: remaining.count == 1 ? remaining.first : nil,
                    name: existing.name,
                    location: existing.location,
                    teacher: existing.teacher,
                    dayOfWeek: existing.dayOfWeek,
                    startSection: existing.startSection,
                    endSection: existing.endSection,
                    weeks: remaining,
                    colorIndex: existing.colorIndex
                )
                _ = dataStore.addOverride(updated)
                reloadMergedSchedule()
                if scope == .fromWeek, let tw = targetWeek {
                    showBanner("已删除第 \(tw) 周及后续日程")
                } else if let tw = targetWeek {
                    showBanner("已删除第 \(tw) 周日程")
                } else {
                    showBanner("已更新自定义日程")
                }
            }
            return
        }

        let patch = ScheduleOverride(
            type: .skip,
            courseKey: event.rule.stableCourseKey,
            scope: scope,
            targetWeek: scope == .allWeeks ? nil : targetWeek,
            name: event.title
        )
        _ = dataStore.addOverride(patch)
        reloadMergedSchedule()
        switch scope {
        case .singleWeek:
            if let tw = targetWeek {
                showBanner("已设置第 \(tw) 周停课")
            } else {
                showBanner("已设置本周停课")
            }
        case .fromWeek:
            if let tw = targetWeek {
                showBanner("已隐藏第 \(tw) 周及后续周次")
            } else {
                showBanner("已隐藏后续周次")
            }
        case .allWeeks:
            showBanner("已隐藏整门课程")
        }
    }

    public func addCustomCourse(
        name: String,
        location: String,
        teacher: String,
        dayOfWeek: Int,
        startSection: Int,
        endSection: Int,
        weeks: [Int],
        colorIndex: Int?
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showBanner("请填写日程名称")
            return
        }
        let cleanWeeks = weeks.isEmpty ? [selectedWeekNumber] : weeks
        let item = ScheduleOverride(
            type: .custom,
            scope: cleanWeeks.count == 1 ? .singleWeek : .allWeeks,
            targetWeek: cleanWeeks.count == 1 ? cleanWeeks.first : nil,
            name: trimmed,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            teacher: teacher.trimmingCharacters(in: .whitespacesAndNewlines),
            dayOfWeek: min(max(dayOfWeek, 1), 7),
            startSection: max(1, startSection),
            endSection: max(startSection, endSection),
            weeks: cleanWeeks,
            colorIndex: colorIndex
        )
        _ = dataStore.addOverride(item)
        reloadMergedSchedule()
        showBanner("已添加日程：\(trimmed)")
    }

    public func restoreCourseToDefault(_ event: CourseEvent) {
        if event.rule.isCustom, let oid = event.rule.overrideId {
            _ = dataStore.removeOverride(id: oid)
            reloadMergedSchedule()
            showBanner("已删除自定义日程")
        } else {
            _ = dataStore.removeOverrides(forCourseKey: event.rule.stableCourseKey)
            reloadMergedSchedule()
            showBanner("已恢复教务默认安排")
        }
    }

    public func removeScheduleOverride(id: String) {
        _ = dataStore.removeOverride(id: id)
        reloadMergedSchedule()
        showBanner("已还原该项手动调整")
    }

    public func clearAllScheduleOverrides() {
        dataStore.clearAllOverrides()
        reloadMergedSchedule()
        showBanner("已清空全部手动调整，恢复教务底表")
    }

    // MARK: - Custom Period Timetable

    public var hasCustomPeriods: Bool {
        dataStore.hasCustomPeriods
    }

    public func saveCustomPeriods(_ periods: [Int: PeriodTime]) {
        dataStore.saveCustomPeriods(periods)
        reloadMergedSchedule()
        showBanner("作息时间已更新")
    }

    public func resetCustomPeriods() {
        dataStore.clearCustomPeriods()
        reloadMergedSchedule()
        showBanner("已恢复默认作息时间")
    }

    private func reloadMergedSchedule() {
        schedule = dataStore.loadSchedule()
        scheduleOverrides = dataStore.loadOverrides()
        rescheduleNotifications()
    }

    // MARK: - Partner Share & Sync

    /// Privacy boundary (api-contract.md §5): strips local overrides & custom events before cloud/token sharing.
    public func exportShareableScheduleJson() -> String {
        if let raw = dataStore.loadScheduleRawJson(),
           let data = raw.data(using: .utf8),
           var dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            dict.removeValue(forKey: "overrides")
            dict.removeValue(forKey: "scheduleOverrides")
            if let cleanData = try? JSONSerialization.data(withJSONObject: dict),
               let cleanStr = String(data: cleanData, encoding: .utf8) {
                return cleanStr
            }
        }
        return exportScheduleJsonString()
    }

    public func generateOneWayOfflineToken() {
        let safeJson = exportShareableScheduleJson()
        let token = ScheduleShareClient.encodeLocalToken(safeJson)
        generatedShareValue = token
        generatedShareNote = "单向离线口令（已剥离个人笔记与自建日程），安卓/iOS/鸿蒙好友粘贴即可单向导入查看。"
        UIPasteboard.general.string = token
        showBanner("已生成单向口令并复制到剪贴板")
    }

    public func importOneWayInput(_ rawInput: String) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showBanner("请输入 DRIFT1: 离线口令、6 位短码或 8 位同步码")
            return
        }
        guard !isSharingBusy else { return }

        if ScheduleShareClient.isOfflineToken(trimmed) {
            do {
                let json = try ScheduleShareClient.decodeLocalToken(trimmed)
                partnerSchedule = try dataStore.savePartnerScheduleRawJson(json)
                partnerPairStatus = "oneway"
                showBanner("已单向导入对方课表（未上传你的课表）")
            } catch {
                showBanner(error.localizedDescription)
            }
            return
        }

        if ScheduleShareClient.isShortCode(trimmed) {
            isSharingBusy = true
            let baseUrl = shareApiBaseUrl
            Task {
                do {
                    let json = try await ScheduleShareClient.fetchByShortCode(trimmed, configuredBaseUrl: baseUrl)
                    partnerSchedule = try dataStore.savePartnerScheduleRawJson(json)
                    partnerPairStatus = "oneway"
                    isSharingBusy = false
                    showBanner("已单向导入对方课表（未上传你的课表）")
                } catch {
                    isSharingBusy = false
                    showBanner(error.localizedDescription)
                }
            }
            return
        }

        if ScheduleShareClient.isSyncId(trimmed) {
            partnerSyncId = trimmed.uppercased()
            partnerPairStatus = "oneway"
            refreshPartnerSchedule()
            return
        }

        showBanner("无法识别格式，请输入 DRIFT1: 口令、6 位短码或 8 位同步码")
    }

    public func generateShareCode() {
        guard !isSharingBusy else { return }
        isSharingBusy = true
        let rawJson = exportShareableScheduleJson()
        let baseUrl = shareApiBaseUrl
        let deviceId = dataStore.getOrCreateDeviceId()
        Task {
            let res = await ScheduleShareClient.createShareCode(
                rawJson: rawJson,
                configuredBaseUrl: baseUrl,
                deviceId: deviceId
            )
            isSharingBusy = false
            switch res {
            case .shortCode(let code, _, let syncCode, let status):
                generatedShareValue = code
                if !syncCode.isEmpty {
                    credentialStore.myShareSyncId = syncCode
                    myShareSyncId = syncCode
                    partnerSyncId = syncCode
                    partnerPairStatus = status.isEmpty ? "pending" : status
                    dataStore.partnerShareStopped = false
                    generatedShareNote = "6 位邀请短码（已绑定长期同步码 \(syncCode)，等待对方配对中…）"
                    showBanner("已生成邀请码 \(code) 并复制，等待对方配对")
                } else {
                    generatedShareNote = "6 位邀请短码（24 小时有效），已准备好复制发送给对方。"
                    showBanner("已生成 6 位分享码并复制到剪贴板")
                }
                UIPasteboard.general.string = code
            case .offlineToken(let token, let reason):
                generatedShareValue = token
                generatedShareNote = reason
                UIPasteboard.general.string = token
                showBanner("已生成离线口令并复制到剪贴板")
            }
        }
    }

    /// Lightweight poll used every 3s while Partner share view is open and during foreground refreshes.
    public func pollPairedSyncStatusOnce() async -> Bool {
        let code = partnerSyncId.isEmpty ? myShareSyncId : partnerSyncId
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard ScheduleShareClient.isSyncId(clean) else { return false }
        let deviceId = dataStore.getOrCreateDeviceId()
        let result = await ScheduleShareClient.fetchSyncSchedule(
            syncId: clean,
            since: dataStore.partnerUpdatedAt,
            configuredBaseUrl: shareApiBaseUrl,
            deviceId: deviceId
        )
        switch result {
        case .updated(let rawJson, let updatedAt):
            if let saved = try? dataStore.savePartnerScheduleRawJson(rawJson) {
                let wasPending = partnerPairStatus == "pending" || partnerSchedule == nil
                partnerSchedule = saved
                partnerSyncId = clean
                dataStore.partnerUpdatedAt = updatedAt
                dataStore.partnerShareStopped = false
                partnerPairStatus = "paired"
                if wasPending {
                    showBanner("双向配对成功！已同步对方课表")
                }
                return true
            }
            return false
        case .pending:
            partnerPairStatus = "pending"
            return false
        case .notModified:
            if partnerSchedule != nil { partnerPairStatus = "paired" }
            return true
        case .stopped:
            dataStore.partnerShareStopped = true
            return true
        case .error:
            return false
        }
    }

    public func syncPairedScheduleSilently() {
        let code = partnerSyncId.isEmpty ? myShareSyncId : partnerSyncId
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard ScheduleShareClient.isSyncId(clean) else { return }
        let rawJson = exportShareableScheduleJson()
        let baseUrl = shareApiBaseUrl
        let deviceId = dataStore.getOrCreateDeviceId()
        let writeToken = credentialStore.myShareWriteToken
        Task {
            _ = try? await ScheduleShareClient.pushSyncSchedule(
                syncId: clean,
                writeToken: writeToken,
                rawJson: rawJson,
                configuredBaseUrl: baseUrl,
                deviceId: deviceId
            )
            _ = await pollPairedSyncStatusOnce()
        }
    }

    public func publishMySyncSchedule() {
        guard !isSharingBusy else { return }
        isSharingBusy = true
        var syncId = credentialStore.myShareSyncId
        var writeToken = credentialStore.myShareWriteToken
        if !ScheduleShareClient.isSyncId(syncId) || writeToken.count < 16 {
            syncId = ScheduleShareClient.generateSyncId()
            writeToken = ScheduleShareClient.generateWriteToken()
            credentialStore.myShareSyncId = syncId
            credentialStore.myShareWriteToken = writeToken
            myShareSyncId = syncId
        }
        let rawJson = exportShareableScheduleJson()
        let baseUrl = shareApiBaseUrl
        let deviceId = dataStore.getOrCreateDeviceId()
        Task {
            do {
                _ = try await ScheduleShareClient.pushSyncSchedule(
                    syncId: syncId,
                    writeToken: writeToken,
                    rawJson: rawJson,
                    configuredBaseUrl: baseUrl,
                    deviceId: deviceId
                )
                if partnerSyncId.isEmpty {
                    partnerSyncId = syncId
                    partnerPairStatus = "pending"
                }
                isSharingBusy = false
                UIPasteboard.general.string = syncId
                showBanner("已推送课表，8 位同步码 \(syncId) 已复制")
            } catch {
                isSharingBusy = false
                showBanner(error.localizedDescription)
            }
        }
    }

    public func importPartnerInput(_ rawInput: String) {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showBanner("请输入 6 位邀请码、8 位同步码或 DRIFT1: 离线口令")
            return
        }
        guard !isSharingBusy else { return }

        if ScheduleShareClient.isOfflineToken(trimmed) {
            do {
                let json = try ScheduleShareClient.decodeLocalToken(trimmed)
                partnerSchedule = try dataStore.savePartnerScheduleRawJson(json)
                showBanner("已导入对方离线课表，可在课表页顶部切换查看")
            } catch {
                showBanner(error.localizedDescription)
            }
            return
        }

        if ScheduleShareClient.isShortCode(trimmed) {
            isSharingBusy = true
            let baseUrl = shareApiBaseUrl
            let myRawJson = exportScheduleJsonString()
            let deviceId = dataStore.getOrCreateDeviceId()
            Task {
                do {
                    let redeemed = try await ScheduleShareClient.redeemShareCode(
                        trimmed,
                        myRawJson: myRawJson,
                        deviceId: deviceId,
                        configuredBaseUrl: baseUrl
                    )
                    partnerSchedule = try dataStore.savePartnerScheduleRawJson(redeemed.partnerScheduleJson)
                    if !redeemed.syncCode.isEmpty {
                        partnerSyncId = redeemed.syncCode
                        credentialStore.myShareSyncId = redeemed.syncCode
                        myShareSyncId = redeemed.syncCode
                        dataStore.partnerUpdatedAt = redeemed.partnerUpdatedAt
                        dataStore.partnerShareStopped = false
                        partnerPairStatus = "paired"
                        // Ensure B's latest schedule is pushed into B's slot
                        _ = try? await ScheduleShareClient.pushSyncSchedule(
                            syncId: redeemed.syncCode,
                            writeToken: credentialStore.myShareWriteToken,
                            rawJson: myRawJson,
                            configuredBaseUrl: baseUrl,
                            deviceId: deviceId
                        )
                    }
                    isSharingBusy = false
                    showBanner(redeemed.syncCode.isEmpty ? "已通过短码导入对方课表" : "双向配对成功！同步码 \(redeemed.syncCode)")
                } catch {
                    isSharingBusy = false
                    showBanner(error.localizedDescription)
                }
            }
            return
        }

        if ScheduleShareClient.isSyncId(trimmed) {
            let cleanId = trimmed.uppercased()
            partnerSyncId = cleanId
            credentialStore.myShareSyncId = cleanId
            myShareSyncId = cleanId
            let myRawJson = exportScheduleJsonString()
            let baseUrl = shareApiBaseUrl
            let deviceId = dataStore.getOrCreateDeviceId()
            Task {
                _ = try? await ScheduleShareClient.pushSyncSchedule(
                    syncId: cleanId,
                    writeToken: credentialStore.myShareWriteToken,
                    rawJson: myRawJson,
                    configuredBaseUrl: baseUrl,
                    deviceId: deviceId
                )
                refreshPartnerSchedule()
            }
            return
        }

        showBanner("无法识别格式，请输入 6 位短码、8 位同步码或 DRIFT1: 口令")
    }

    public func refreshPartnerSchedule() {
        let code = partnerSyncId.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard ScheduleShareClient.isSyncId(code), !isSharingBusy else { return }
        isSharingBusy = true
        let since = dataStore.partnerUpdatedAt
        let baseUrl = shareApiBaseUrl
        let deviceId = dataStore.getOrCreateDeviceId()
        Task {
            let result = await ScheduleShareClient.fetchSyncSchedule(
                syncId: code,
                since: since,
                configuredBaseUrl: baseUrl,
                deviceId: deviceId
            )
            isSharingBusy = false
            switch result {
            case .updated(let rawJson, let updatedAt):
                do {
                    partnerSchedule = try dataStore.savePartnerScheduleRawJson(rawJson)
                    dataStore.partnerUpdatedAt = updatedAt
                    dataStore.partnerShareStopped = false
                    partnerPairStatus = "paired"
                    showBanner("对方课表已同步更新")
                } catch {
                    showBanner("解析对方课表失败：\(error.localizedDescription)")
                }
            case .pending:
                partnerPairStatus = "pending"
                showBanner("等待对方输入邀请码完成配对")
            case .notModified:
                showBanner("对方课表已是最新")
            case .stopped:
                dataStore.partnerShareStopped = true
                showBanner("对方已停止同步分享")
            case .error(let msg):
                showBanner(msg)
            }
        }
    }

    public func clearPartnerSchedule() {
        dataStore.clearPartnerSchedule()
        partnerSchedule = nil
        partnerSyncId = ""
        partnerPairStatus = ""
        viewingPartnerSchedule = false
        showBanner("已解绑对方课表")
    }

    // MARK: - Course Notes (Isolated from Sync)

    public func saveNote(for event: CourseEvent, scope: NoteScope, text: String) {
        notes = noteStore.saveNote(for: event, scope: scope, text: text)
        showBanner(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "已删除备注" : "备注已保存")
    }

    public func saveNoteByKey(scope: NoteScope, key: String, text: String) {
        notes = noteStore.saveNoteByKey(scope: scope, key: key, text: text)
        showBanner(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "已删除备注" : "备注已保存")
    }

    public func deleteNote(for event: CourseEvent, scope: NoteScope) {
        notes = noteStore.deleteNote(for: event, scope: scope)
        showBanner("已删除笔记")
    }

    // MARK: - Notifications

    public func rescheduleNotifications() {
        let currentSchedule = schedule
        let currentExams = exams
        let classOn = classReminderEnabled
        let minutes = classReminderMinutes
        let examOn = examReminderEnabled
        Task {
            await LocalNotificationManager.shared.rescheduleClassReminders(
                schedule: currentSchedule,
                enabled: classOn,
                minutesBefore: minutes
            )
            await LocalNotificationManager.shared.rescheduleExamReminders(
                exams: currentExams,
                enabled: examOn
            )
        }
    }

    // MARK: - CAS Login & Sync

    public func clearLoginError() {
        loginErrorMessage = nil
    }

    public func loginWithPasswordAndSync(username: String, password: String) {
        guard !isSyncing else { return }
        loginErrorMessage = nil
        isSyncing = true
        syncProgress = "准备登录..."
        syncClient.loginWithPasswordAndSync(
            username: username,
            password: password,
            onProgress: { [weak self] progress in
                Task { @MainActor in self?.syncProgress = progress }
            },
            completion: { [weak self] result in
                Task { @MainActor in self?.handleSyncResult(result, fromLoginSheet: true) }
            }
        )
    }

    public func requestSmsCode(mobile: String) {
        guard !isSendingSms && smsCooldownSeconds == 0 else { return }
        loginErrorMessage = nil
        isSendingSms = true
        syncClient.requestSmsCode(mobile: mobile) { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.isSendingSms = false
                switch result {
                case .success(let nonce):
                    self.smsNonce = nonce
                    self.startSmsCooldown()
                    self.showBanner("短信验证码已发送")
                case .failure(let error):
                    let msg = error.localizedDescription
                    self.loginErrorMessage = msg
                    self.showBanner(msg)
                }
            }
        }
    }

    public func loginWithSmsCode(mobile: String, smsCode: String) {
        guard !isSyncing else { return }
        let activeNonce = smsNonce
        loginErrorMessage = nil
        isSyncing = true
        syncProgress = "正在校验短信验证码..."
        syncClient.loginWithSmsCode(
            mobile: mobile,
            smsCode: smsCode,
            nonce: activeNonce,
            onProgress: { [weak self] progress in
                Task { @MainActor in self?.syncProgress = progress }
            },
            completion: { [weak self] result in
                Task { @MainActor in self?.handleSyncResult(result, fromLoginSheet: true) }
            }
        )
    }

    public func synchronizeNow(fullSemester: Bool = false) {
        guard !isSyncing else { return }
        loginErrorMessage = nil
        isSyncing = true
        syncProgress = fullSemester ? "正在全量同步整学期课表..." : "正在从当前周同步课表..."
        syncClient.synchronize(
            manual: true,
            fullSemester: fullSemester,
            onProgress: { [weak self] progress in
                Task { @MainActor in self?.syncProgress = progress }
            },
            completion: { [weak self] result in
                Task { @MainActor in self?.handleSyncResult(result, fromLoginSheet: false) }
            }
        )
    }

    public func syncAcademicNow() {
        guard !isSyncingAcademic else { return }
        isSyncingAcademic = true
        syncClient.synchronizeAcademic(
            manual: true,
            onProgress: { _ in },
            completion: { [weak self] result in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.isSyncingAcademic = false
                    switch result {
                    case .success(let exams, let grades, let note):
                        self.exams = exams
                        self.grades = grades
                        self.rescheduleNotifications()
                        self.showBanner(note)
                    case .failure(_, let message):
                        self.showBanner(message)
                    }
                }
            }
        )
    }

    public func refreshUtilityNow() {
        guard !isRefreshingUtility else { return }
        isRefreshingUtility = true
        utilityClient.fetchAndCache { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.isRefreshingUtility = false
                switch result {
                case .success(let snapshot):
                    self.utility = snapshot
                    self.showBanner("水电与校园网数据已更新")
                    let alertOn = self.utilityLowAlertEnabled
                    let electricThreshold = self.utilityLowThreshold
                    let waterThreshold = self.utilityWaterLowThreshold
                    Task {
                        await LocalNotificationManager.shared.notifyUtilityLowBalanceIfNeeded(
                            snapshot: snapshot,
                            enabled: alertOn,
                            electricThreshold: electricThreshold,
                            waterThreshold: waterThreshold
                        )
                    }
                case .failure(let error):
                    self.showBanner(error.localizedDescription)
                }
            }
        }
    }

    public func bindDormRoom(roomId: String, label: String) {
        dataStore.selectedDormRoomId = roomId
        dataStore.customDormLabel = label
        showBanner("已绑定宿舍：\(label)")
        refreshUtilityNow()
    }

    public var dormPickerTitle: String {
        switch dormPickerStep {
        case 0: return "选择校区 / 区域"
        case 1: return "选择楼栋（\(dormSelectedArea?.name ?? "")）"
        case 2: return "选择楼层（\(dormSelectedBuilding?.name ?? "")）"
        default: return "选择宿舍（\(dormSelectedFloor?.name ?? "")）"
        }
    }

    public func startDormPicker() {
        dormPickerStep = 0
        dormSelectedArea = nil
        dormSelectedBuilding = nil
        dormSelectedFloor = nil
        dormPickerError = nil
        loadDormAreas()
    }

    public func selectDormCascadeItem(_ item: DormCascadeItem) -> Bool {
        switch dormPickerStep {
        case 0:
            dormSelectedArea = item
            dormPickerStep = 1
            loadDormBuildings(areaId: item.id)
            return false
        case 1:
            dormSelectedBuilding = item
            dormPickerStep = 2
            loadDormFloors(buildingId: item.id)
            return false
        case 2:
            dormSelectedFloor = item
            dormPickerStep = 3
            loadDormRooms(buildingId: dormSelectedBuilding?.id ?? "", floor: item.id)
            return false
        default:
            let baseName = item.name.hasSuffix("空调")
                ? String(item.name.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
                : item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let acPartner = rawDormRooms.first {
                $0.id != item.id && ($0.name == "\(baseName)空调" || $0.name == baseName)
            }
            var idList = [item.id]
            if let partnerId = acPartner?.id, !idList.contains(partnerId) {
                idList.append(partnerId)
            }
            let combinedIds = idList.joined(separator: ",")
            let fullLabel = [dormSelectedArea?.name, dormSelectedBuilding?.name, baseName]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            bindDormRoom(roomId: combinedIds, label: fullLabel)
            return true
        }
    }

    public func goBackDormPickerStep() {
        dormPickerError = nil
        if dormPickerStep == 3 {
            dormPickerStep = 2
            loadDormFloors(buildingId: dormSelectedBuilding?.id ?? "")
        } else if dormPickerStep == 2 {
            dormPickerStep = 1
            loadDormBuildings(areaId: dormSelectedArea?.id ?? "")
        } else if dormPickerStep == 1 {
            dormPickerStep = 0
            loadDormAreas()
        }
    }

    private func loadDormAreas() {
        dormPickerLoading = true
        dormPickerError = nil
        utilityClient.fetchPayAreas { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.dormPickerLoading = false
                switch result {
                case .success(let list): self.dormPickerItems = list
                case .failure(let err): self.dormPickerError = err.localizedDescription
                }
            }
        }
    }

    private func loadDormBuildings(areaId: String) {
        dormPickerLoading = true
        dormPickerError = nil
        utilityClient.fetchPayBuildings(areaId: areaId) { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.dormPickerLoading = false
                switch result {
                case .success(let list): self.dormPickerItems = list
                case .failure(let err): self.dormPickerError = err.localizedDescription
                }
            }
        }
    }

    private func loadDormFloors(buildingId: String) {
        dormPickerLoading = true
        dormPickerError = nil
        utilityClient.fetchPayFloors(buildingId: buildingId) { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.dormPickerLoading = false
                switch result {
                case .success(let list): self.dormPickerItems = list
                case .failure(let err): self.dormPickerError = err.localizedDescription
                }
            }
        }
    }

    private func loadDormRooms(buildingId: String, floor: String) {
        dormPickerLoading = true
        dormPickerError = nil
        utilityClient.fetchPayRooms(buildingId: buildingId, floor: floor) { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                self.dormPickerLoading = false
                switch result {
                case .success(let list):
                    self.rawDormRooms = list
                    let filtered = list.filter { !$0.name.hasSuffix("空调") }
                    self.dormPickerItems = filtered.isEmpty ? list : filtered
                case .failure(let err):
                    self.dormPickerError = err.localizedDescription
                }
            }
        }
    }

    public func logout() {
        credentialStore.clearAccountSession()
        syncClient.clearInMemorySession()
        utilityClient.clearInMemorySession()
        credentials = credentialStore.getCredentials()
        loginErrorMessage = nil
        showBanner("已退出校园账号登录")
    }

    public func addManualExam(
        courseName: String,
        examTypeName: String,
        date: Date,
        timeStart: String,
        timeEnd: String,
        placeName: String,
        seatNo: String
    ) {
        let trimmed = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showBanner("请填写考试科目名称")
            return
        }
        let item = ExamItem(
            id: "manual_\(UUID().uuidString)",
            courseName: trimmed,
            examTypeName: examTypeName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "期末考试" : examTypeName,
            date: ScheduleParser.formatDateOnly(date),
            timeStart: timeStart.trimmingCharacters(in: .whitespacesAndNewlines),
            timeEnd: timeEnd.trimmingCharacters(in: .whitespacesAndNewlines),
            placeName: placeName.trimmingCharacters(in: .whitespacesAndNewlines),
            seatNo: seatNo.trimmingCharacters(in: .whitespacesAndNewlines),
            source: ExamItem.sourceManual
        )
        exams = dataStore.upsertManualExam(item)
        rescheduleNotifications()
        showBanner("已添加考试：\(trimmed)")
    }

    public func deleteExam(id: String) {
        exams = dataStore.deleteExam(id: id)
        rescheduleNotifications()
        showBanner("已删除该场考试")
    }

    /// Silent foreground startup sync (>20 min cooldown, never blocks local cache).
    public func triggerSilentStartupSyncIfNeeded() {
        // Always check paired partner sync on foreground launch if a sync_code is bound
        syncPairedScheduleSilently()
        guard credentials.hasActiveToken, !isSyncing else { return }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let cooldownMs: Int64 = 20 * 60 * 1000
        if nowMs - dataStore.lastAutoSyncMillis < cooldownMs { return }
        dataStore.lastAutoSyncMillis = nowMs
        synchronizeNow()
        syncAcademicNow()
        refreshUtilityNow()
    }

    private func handleSyncResult(_ result: SyncResult, fromLoginSheet: Bool) {
        isSyncing = false
        syncProgress = ""
        credentials = credentialStore.getCredentials()
        switch result {
        case .success(let parsed, let note):
            schedule = parsed
            isDemoSchedule = false
            loginErrorMessage = nil
            dataStore.lastAutoSyncMillis = Int64(Date().timeIntervalSince1970 * 1000)
            rescheduleNotifications()
            syncPairedScheduleSilently()
            showBanner(note ?? "课表同步成功")
            if fromLoginSheet {
                showLoginSheet = false
                // Cascade sync exams, grades, and dorm utility right after login!
                syncAcademicNow()
                refreshUtilityNow()
            }
        case .failure(_, let message):
            if fromLoginSheet {
                loginErrorMessage = message
            }
            showBanner(message)
        }
    }

    private func startSmsCooldown() {
        smsTimer?.invalidate()
        smsCooldownSeconds = 60
        smsTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            Task { @MainActor in
                guard let self = self else {
                    timer.invalidate()
                    return
                }
                if self.smsCooldownSeconds > 1 {
                    self.smsCooldownSeconds -= 1
                } else {
                    self.smsCooldownSeconds = 0
                    timer.invalidate()
                }
            }
        }
    }

    public func showBanner(_ message: String) {
        bannerMessage = message
        Task {
            try? await Task.sleep(for: .seconds(3.2))
            if bannerMessage == message {
                bannerMessage = nil
            }
        }
    }
}
