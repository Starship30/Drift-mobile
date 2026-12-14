import Foundation
import UIKit
import WidgetKit

/// App Groups shared storage used by both the main app and WidgetKit extensions (iOS 18+).
public final class SharedDataStore: @unchecked Sendable {
    public static let shared = SharedDataStore()

    public let defaults: UserDefaults
    public let containerURL: URL
    public let activeAppGroupID: String
    public let isUsingSharedAppGroup: Bool

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private init() {
        let resolved = Self.resolveActiveAppGroup()
        self.activeAppGroupID = resolved.groupId
        self.isUsingSharedAppGroup = resolved.isShared

        if let groupDefaults = UserDefaults(suiteName: resolved.groupId) {
            self.defaults = groupDefaults
        } else {
            self.defaults = .standard
        }
        self.containerURL = resolved.containerURL
    }

    /// Dynamically discovers the active App Group ID so WidgetKit stays in sync even when
    /// sideload signing tools (AltStore / SideStore / Sideloadly / ESign) rewrite entitlements.
    private static func resolveActiveAppGroup() -> (groupId: String, containerURL: URL, isShared: Bool) {
        let fm = FileManager.default
        var candidates: [String] = []

        // 1. Default configured App Group ID
        candidates.append(AppConstants.appGroupID)

        // 2. Parse embedded.mobileprovision for the exact signed com.apple.security.application-groups
        if let provisionURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let rawData = try? Data(contentsOf: provisionURL),
           let text = String(data: rawData, encoding: .isoLatin1),
           let plistStart = text.range(of: "<?xml"),
           let plistEnd = text.range(of: "</plist>") {
            let xmlSlice = String(text[plistStart.lowerBound..<plistEnd.upperBound])
            if let plistData = xmlSlice.data(using: .utf8),
               let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
               let entitlements = plist["Entitlements"] as? [String: Any],
               let groups = entitlements["com.apple.security.application-groups"] as? [String] {
                for g in groups where !g.isEmpty && !candidates.contains(g) {
                    candidates.append(g)
                }
            }
        }

        // 3. Derive group.<mainBundleId> (stripping .widget when running in WidgetKit extension)
        if let bundleId = Bundle.main.bundleIdentifier, !bundleId.isEmpty {
            let mainId = bundleId.hasSuffix(".widget")
                ? String(bundleId.dropLast(".widget".count))
                : bundleId
            let derived = "group.\(mainId)"
            if !candidates.contains(derived) {
                candidates.append(derived)
            }
        }

        for candidate in candidates {
            if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: candidate) {
                return (candidate, url, true)
            }
        }

        let fallback = fm.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return (AppConstants.appGroupID, fallback, false)
    }

    // MARK: - Visual & Appearance Preferences

    public var liquidGlassEnabled: Bool {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.liquidGlassEnabled) == nil { return true }
            return defaults.bool(forKey: AppConstants.PrefKey.liquidGlassEnabled)
        }
        set {
            defaults.set(newValue, forKey: AppConstants.PrefKey.liquidGlassEnabled)
            syncWidgetPayloadToKeychain()
            reloadWidgets()
        }
    }

    public var appBgDimAlpha: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.appBgDimAlpha) == nil { return 0.25 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.appBgDimAlpha), 0.0), 0.78)
        }
        set {
            defaults.set(min(max(newValue, 0.0), 0.78), forKey: AppConstants.PrefKey.appBgDimAlpha)
        }
    }

    public var appBgBlurRadius: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.appBgBlurRadius) == nil { return 0.0 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.appBgBlurRadius), 0.0), 24.0)
        }
        set {
            defaults.set(min(max(newValue, 0.0), 24.0), forKey: AppConstants.PrefKey.appBgBlurRadius)
        }
    }

    public var widgetBgDimAlpha: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.widgetBgDimAlpha) == nil { return 0.30 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.widgetBgDimAlpha), 0.0), 0.78)
        }
        set {
            defaults.set(min(max(newValue, 0.0), 0.78), forKey: AppConstants.PrefKey.widgetBgDimAlpha)
            syncWidgetPayloadToKeychain()
            reloadWidgets()
        }
    }

    public var bgBlurRadius: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.bgBlurRadius) == nil { return 0.0 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.bgBlurRadius), 0.0), 24.0)
        }
        set {
            defaults.set(min(max(newValue, 0.0), 24.0), forKey: AppConstants.PrefKey.bgBlurRadius)
            syncWidgetPayloadToKeychain()
            reloadWidgets()
        }
    }

    public var courseColorThemeKey: String {
        get {
            let val = defaults.string(forKey: AppConstants.PrefKey.courseColorTheme) ?? "apple"
            return val.isEmpty ? "apple" : val
        }
        set {
            defaults.set(newValue, forKey: AppConstants.PrefKey.courseColorTheme)
            reloadWidgets()
        }
    }

    public var themeMode: String {
        get {
            let val = defaults.string(forKey: AppConstants.PrefKey.themeMode) ?? "system"
            return val.isEmpty ? "system" : val
        }
        set {
            defaults.set(newValue, forKey: AppConstants.PrefKey.themeMode)
        }
    }

    public var manualSemesterStartOverride: String? {
        get {
            let val = defaults.string(forKey: AppConstants.PrefKey.manualSemesterStartOverride)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (val?.isEmpty == false) ? val : nil
        }
        set {
            if let v = newValue?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                defaults.set(v, forKey: AppConstants.PrefKey.manualSemesterStartOverride)
            } else {
                defaults.removeObject(forKey: AppConstants.PrefKey.manualSemesterStartOverride)
            }
            syncWidgetPayloadToKeychain()
            reloadWidgets()
        }
    }

    // MARK: - Notification & Utility Preferences

    public var classReminderEnabled: Bool {
        get { defaults.bool(forKey: AppConstants.PrefKey.classReminderEnabled) }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.classReminderEnabled) }
    }

    public var classReminderMinutes: Int {
        get {
            let v = defaults.integer(forKey: AppConstants.PrefKey.classReminderMinutes)
            return v > 0 ? v : 15
        }
        set { defaults.set(min(max(newValue, 5), 60), forKey: AppConstants.PrefKey.classReminderMinutes) }
    }

    public var examReminderEnabled: Bool {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.examReminderEnabled) == nil { return true }
            return defaults.bool(forKey: AppConstants.PrefKey.examReminderEnabled)
        }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.examReminderEnabled) }
    }

    public var utilityLowAlertEnabled: Bool {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.utilityLowAlertEnabled) == nil { return true }
            return defaults.bool(forKey: AppConstants.PrefKey.utilityLowAlertEnabled)
        }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.utilityLowAlertEnabled) }
    }

    public var utilityLowThreshold: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.utilityLowThreshold) == nil { return 10.0 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.utilityLowThreshold), 1.0), 100.0)
        }
        set { defaults.set(min(max(newValue, 1.0), 100.0), forKey: AppConstants.PrefKey.utilityLowThreshold) }
    }

    public var utilityWaterLowThreshold: Double {
        get {
            if defaults.object(forKey: AppConstants.PrefKey.utilityWaterLowThreshold) == nil { return 3.0 }
            return min(max(defaults.double(forKey: AppConstants.PrefKey.utilityWaterLowThreshold), 0.5), 20.0)
        }
        set { defaults.set(min(max(newValue, 0.5), 20.0), forKey: AppConstants.PrefKey.utilityWaterLowThreshold) }
    }

    public var selectedDormRoomId: String {
        get { (defaults.string(forKey: AppConstants.PrefKey.selectedDormRoomId) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: AppConstants.PrefKey.selectedDormRoomId) }
    }

    public var customDormLabel: String {
        get { (defaults.string(forKey: AppConstants.PrefKey.customDormLabel) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: AppConstants.PrefKey.customDormLabel) }
    }

    // MARK: - Partner Share Preferences

    public var shareApiBaseUrl: String {
        get { ShareRelayProtocol.baseURL(defaults.string(forKey: AppConstants.PrefKey.shareApiBaseUrl) ?? "") }
        set { defaults.set(ShareRelayProtocol.baseURL(newValue), forKey: AppConstants.PrefKey.shareApiBaseUrl) }
    }

    public var partnerSyncId: String {
        get { (defaults.string(forKey: AppConstants.PrefKey.partnerSyncId) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
        set { defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), forKey: AppConstants.PrefKey.partnerSyncId) }
    }

    public var partnerUpdatedAt: Int64 {
        get { Int64(defaults.double(forKey: AppConstants.PrefKey.partnerUpdatedAt)) }
        set { defaults.set(Double(newValue), forKey: AppConstants.PrefKey.partnerUpdatedAt) }
    }

    public var partnerShareStopped: Bool {
        get { defaults.bool(forKey: AppConstants.PrefKey.partnerShareStopped) }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.partnerShareStopped) }
    }

    public var partnerPairStatus: String {
        get { defaults.string(forKey: AppConstants.PrefKey.partnerPairStatus) ?? "" }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.partnerPairStatus) }
    }

    public func getOrCreateDeviceId() -> String {
        let existing = (defaults.string(forKey: AppConstants.PrefKey.deviceId) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.count >= 16 { return existing }
        let generated = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        defaults.set(generated, forKey: AppConstants.PrefKey.deviceId)
        return generated
    }

    public var autoShareMyScheduleEnabled: Bool {
        get { defaults.bool(forKey: AppConstants.PrefKey.autoShareMySchedule) }
        set { defaults.set(newValue, forKey: AppConstants.PrefKey.autoShareMySchedule) }
    }

    // MARK: - Self & Partner Schedule JSON Persistence

    public var hasUserScheduleCache: Bool {
        FileManager.default.fileExists(atPath: scheduleFileURL().path)
    }

    public func scheduleFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.scheduleCache)
    }

    public func partnerScheduleFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.partnerScheduleCache)
    }

    public var hasPartnerSchedule: Bool {
        FileManager.default.fileExists(atPath: partnerScheduleFileURL().path)
    }

    public func loadScheduleRawJson() -> String? {
        guard let data = try? Data(contentsOf: scheduleFileURL()),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        return text
    }

    public func loadBaseSchedule() -> ParsedSchedule {
        let base: ParsedSchedule
        if let raw = loadScheduleRawJson(),
           let parsed = try? ScheduleParser.parseScheduleJson(raw) {
            base = applyManualSemesterOverrideIfNeeded(parsed)
        } else {
            base = .sample
        }
        return applyEffectivePeriods(to: base)
    }

    public func loadSchedule() -> ParsedSchedule {
        let base = loadBaseSchedule()
        let overrides = loadOverrides()
        return ScheduleOverrideEngine.apply(overrides: overrides, to: base)
    }

    // MARK: - Custom Period Timetable

    public var hasCustomPeriods: Bool {
        !loadCustomPeriods().isEmpty
    }

    public func loadCustomPeriods() -> [Int: PeriodTime] {
        guard let list = loadJSON([PeriodTime].self, fileName: AppConstants.StorageFile.customPeriods) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: list.map { ($0.number, $0) })
    }

    public func saveCustomPeriods(_ periods: [Int: PeriodTime]) {
        let sorted = periods.values.sorted { $0.number < $1.number }
        saveJSON(sorted, fileName: AppConstants.StorageFile.customPeriods)
        syncWidgetPayloadToKeychain()
        reloadWidgets()
    }

    public func clearCustomPeriods() {
        try? FileManager.default.removeItem(at: containerURL.appendingPathComponent(AppConstants.StorageFile.customPeriods))
        syncWidgetPayloadToKeychain()
        reloadWidgets()
    }

    private func applyEffectivePeriods(to schedule: ParsedSchedule) -> ParsedSchedule {
        // Priority: User Custom Periods > JWXT Derived/Explicit Periods > Official Default Periods
        var merged = PeriodTime.defaultCollegePeriods

        // Derive individual section start/end times from JWXT multi-section ranges (e.g., 1-2: 07:50-09:30)
        for range in schedule.ranges where range.startMinutes >= 0 && range.endMinutes > range.startMinutes {
            if range.startSection == range.endSection {
                merged[range.startSection] = PeriodTime(
                    number: range.startSection,
                    startMinutes: range.startMinutes,
                    endMinutes: range.endMinutes
                )
            } else if range.endSection == range.startSection + 1 {
                let total = range.endMinutes - range.startMinutes
                let breakMin = total >= 95 ? 10 : max(0, total - 90)
                let each = max(30, (total - breakMin) / 2)
                merged[range.startSection] = PeriodTime(
                    number: range.startSection,
                    startMinutes: range.startMinutes,
                    endMinutes: range.startMinutes + each
                )
                merged[range.endSection] = PeriodTime(
                    number: range.endSection,
                    startMinutes: range.endMinutes - each,
                    endMinutes: range.endMinutes
                )
            }
        }

        for (k, v) in schedule.periods where v.startMinutes >= 0 && v.endMinutes > v.startMinutes {
            merged[k] = v
        }
        for (k, v) in loadCustomPeriods() where v.startMinutes >= 0 && v.endMinutes > v.startMinutes {
            merged[k] = v
        }
        return ParsedSchedule(
            semesterStart: schedule.semesterStart,
            courses: schedule.courses,
            periods: merged,
            ranges: schedule.ranges,
            lastSyncTimeMillis: schedule.lastSyncTimeMillis,
            semesterCode: schedule.semesterCode
        )
    }

    // MARK: - Shared Keychain Fallback for Sideloaded Widgets

    public func syncWidgetPayloadToKeychain() {
        let utility = loadUtility()
        guard hasUserScheduleCache || hasUserExamsCache || utility.hasData else { return }
        let merged = loadSchedule()
        let exams = loadExams(fallbackToSample: false)
        let payload = WidgetSyncPayload(
            semesterStartYMD: ScheduleParser.formatDateOnly(merged.semesterStart),
            semesterCode: merged.semesterCode,
            courses: merged.courses,
            periods: merged.periods.values.sorted { $0.number < $1.number },
            exams: exams.exams,
            utility: utility.hasData ? utility : nil,
            electricThreshold: utilityLowThreshold,
            waterThreshold: utilityWaterLowThreshold,
            liquidGlassEnabled: liquidGlassEnabled,
            widgetBgDimAlpha: widgetBgDimAlpha,
            bgBlurRadius: bgBlurRadius,
            shareApiBaseUrl: shareApiBaseUrl,
            updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        _ = WidgetSyncKeychain.shared.save(payload)
    }

    public func loadUtilityForWidget() -> (utility: UtilitySnapshot, electricThreshold: Double, waterThreshold: Double, liquidGlass: Bool, dimAlpha: Double, blurRadius: Double)? {
        if isUsingSharedAppGroup {
            let u = loadUtility()
            if u.hasData {
                return (u, utilityLowThreshold, utilityWaterLowThreshold, liquidGlassEnabled, widgetBgDimAlpha, bgBlurRadius)
            }
        }
        if let kc = WidgetSyncKeychain.shared.load(), let u = kc.utility, u.hasData {
            return (
                u,
                kc.electricThreshold ?? utilityLowThreshold,
                kc.waterThreshold ?? utilityWaterLowThreshold,
                kc.liquidGlassEnabled,
                kc.widgetBgDimAlpha,
                kc.bgBlurRadius
            )
        }
        return nil
    }

    /// Reads widget data using Priority 1 (App Group) -> Priority 2 (Shared Keychain).
    public func loadWidgetSharedData() -> (schedule: ParsedSchedule, exams: ExamSnapshot, liquidGlass: Bool, dimAlpha: Double, blurRadius: Double, shareBaseUrl: String, source: WidgetDataSource)? {
        if isUsingSharedAppGroup && (hasUserScheduleCache || hasUserExamsCache) {
            return (
                schedule: loadSchedule(),
                exams: loadExams(fallbackToSample: false),
                liquidGlass: liquidGlassEnabled,
                dimAlpha: widgetBgDimAlpha,
                blurRadius: bgBlurRadius,
                shareBaseUrl: shareApiBaseUrl,
                source: .appGroup
            )
        }
        if let kc = WidgetSyncKeychain.shared.load() {
            return (
                schedule: kc.toParsedSchedule(),
                exams: kc.toExamSnapshot(),
                liquidGlass: kc.liquidGlassEnabled,
                dimAlpha: kc.widgetBgDimAlpha,
                blurRadius: kc.bgBlurRadius,
                shareBaseUrl: kc.shareApiBaseUrl,
                source: .keychain
            )
        }
        return nil
    }

    public func mergedCourses(forWeek week: Int) -> [CourseRule] {
        ScheduleOverrideEngine.mergedCourses(forWeek: week, in: loadSchedule())
    }

    @discardableResult
    public func saveScheduleRawJson(_ rawJson: String, importOverrides: Bool = false) throws -> ParsedSchedule {
        let parsed = try ScheduleParser.parseScheduleJson(rawJson)
        guard let data = rawJson.data(using: .utf8) else {
            throw ScheduleParserError.invalidData("无法编码课表 JSON")
        }
        try data.write(to: scheduleFileURL(), options: .atomic)

        if importOverrides,
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let overridesRaw = obj["overrides"],
           let overridesData = try? JSONSerialization.data(withJSONObject: overridesRaw),
           let decoded = try? decoder.decode([ScheduleOverride].self, from: overridesData) {
            saveOverrides(decoded)
        }

        syncWidgetPayloadToKeychain()
        reloadWidgets()
        let base = applyEffectivePeriods(to: applyManualSemesterOverrideIfNeeded(parsed))
        return ScheduleOverrideEngine.apply(overrides: loadOverrides(), to: base)
    }

    // MARK: - Local Schedule Overrides (Isolated from Campus Sync)

    public func overridesFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.scheduleOverrides)
    }

    public func loadOverrides() -> [ScheduleOverride] {
        loadJSON([ScheduleOverride].self, fileName: AppConstants.StorageFile.scheduleOverrides) ?? []
    }

    public func saveOverrides(_ overrides: [ScheduleOverride]) {
        saveJSON(overrides, fileName: AppConstants.StorageFile.scheduleOverrides)
        syncWidgetPayloadToKeychain()
        reloadWidgets()
    }

    @discardableResult
    public func addOverride(_ overrideItem: ScheduleOverride) -> [ScheduleOverride] {
        var list = loadOverrides()
        // Replace existing same-scope same-type override for the same courseKey if modifying the same target
        if overrideItem.overrideType == .custom {
            list.removeAll { $0.id == overrideItem.id }
        }
        list.append(overrideItem)
        saveOverrides(list)
        return list
    }

    @discardableResult
    public func removeOverride(id: String) -> [ScheduleOverride] {
        var list = loadOverrides()
        list.removeAll { $0.id == id }
        saveOverrides(list)
        return list
    }

    @discardableResult
    public func removeOverrides(forCourseKey courseKey: String) -> [ScheduleOverride] {
        var list = loadOverrides()
        list.removeAll { $0.courseKey == courseKey }
        saveOverrides(list)
        return list
    }

    public func clearAllOverrides() {
        saveOverrides([])
    }

    /// Exports the base schedule JSON together with the unified `overrides` array for Android/iOS transfer.
    public func exportMergedScheduleJson() -> String {
        let overrides = loadOverrides()
        let baseRaw = loadScheduleRawJson()
        if let raw = baseRaw,
           let rawData = raw.data(using: .utf8),
           var dict = (try? JSONSerialization.jsonObject(with: rawData)) as? [String: Any] {
            if !overrides.isEmpty,
               let ovData = try? encoder.encode(overrides),
               let ovJson = try? JSONSerialization.jsonObject(with: ovData) {
                dict["overrides"] = ovJson
            }
            if let outData = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]),
               let outStr = String(data: outData, encoding: .utf8) {
                return outStr
            }
            return raw
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(loadSchedule()), let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "{}"
    }

    public func loadPartnerSchedule() -> ParsedSchedule? {
        guard let data = try? Data(contentsOf: partnerScheduleFileURL()),
              let raw = String(data: data, encoding: .utf8),
              let parsed = try? ScheduleParser.parseScheduleJson(raw) else {
            return nil
        }
        return parsed
    }

    @discardableResult
    public func savePartnerScheduleRawJson(_ rawJson: String) throws -> ParsedSchedule {
        let parsed = try ScheduleParser.parseScheduleJson(rawJson)
        guard let data = rawJson.data(using: .utf8) else {
            throw ScheduleParserError.invalidData("无法编码对方课表 JSON")
        }
        try data.write(to: partnerScheduleFileURL(), options: .atomic)
        reloadWidgets()
        return parsed
    }

    public func clearPartnerSchedule() {
        try? FileManager.default.removeItem(at: partnerScheduleFileURL())
        partnerSyncId = ""
        partnerUpdatedAt = 0
        partnerShareStopped = false
        partnerPairStatus = ""
        reloadWidgets()
    }

    private func applyManualSemesterOverrideIfNeeded(_ schedule: ParsedSchedule) -> ParsedSchedule {
        guard let overrideStr = manualSemesterStartOverride,
              let overrideDate = try? ScheduleParser.parseAndAlignMonday(overrideStr) else {
            return schedule
        }
        return ParsedSchedule(
            semesterStart: overrideDate,
            courses: schedule.courses,
            periods: schedule.periods,
            ranges: schedule.ranges,
            lastSyncTimeMillis: schedule.lastSyncTimeMillis,
            semesterCode: schedule.semesterCode
        )
    }

    // MARK: - Custom Wallpaper Storage (App Schedule vs Desktop Widget)

    public func appBackgroundFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.appBackground)
    }

    public func loadAppBackgroundImage() -> UIImage? {
        guard let data = try? Data(contentsOf: appBackgroundFileURL()) else { return nil }
        return UIImage(data: data)
    }

    public func saveAppBackgroundImage(_ image: UIImage) throws {
        try saveDownscaledJPEG(image, to: appBackgroundFileURL(), maxEdge: 1600)
    }

    public func clearAppBackgroundImage() {
        try? FileManager.default.removeItem(at: appBackgroundFileURL())
    }

    public func widgetBackgroundFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.widgetBackground)
    }

    public var hasCustomBackgroundImage: Bool {
        FileManager.default.fileExists(atPath: widgetBackgroundFileURL().path)
    }

    public func loadCustomBackgroundImage() -> UIImage? {
        guard let data = try? Data(contentsOf: widgetBackgroundFileURL()) else { return nil }
        return UIImage(data: data)
    }

    public func saveCustomBackgroundImage(_ image: UIImage) throws {
        try saveDownscaledJPEG(image, to: widgetBackgroundFileURL(), maxEdge: 1280)
        reloadWidgets()
    }

    public func clearCustomBackgroundImage() {
        try? FileManager.default.removeItem(at: widgetBackgroundFileURL())
        reloadWidgets()
    }

    // MARK: - User Avatar Storage

    public func userAvatarFileURL() -> URL {
        containerURL.appendingPathComponent(AppConstants.StorageFile.userAvatar)
    }

    public func loadUserAvatarImage() -> UIImage? {
        guard let data = try? Data(contentsOf: userAvatarFileURL()) else { return nil }
        return UIImage(data: data)
    }

    public func saveUserAvatarImage(_ image: UIImage) throws {
        let side: CGFloat = 512
        let src = image.size
        let minSide = max(1, min(src.width, src.height))
        let scale = side / minSide
        let scaledW = src.width * scale
        let scaledH = src.height * scale
        let origin = CGPoint(x: (side - scaledW) / 2.0, y: (side - scaledH) / 2.0)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let cropped = renderer.image { _ in
            image.draw(in: CGRect(origin: origin, size: CGSize(width: scaledW, height: scaledH)))
        }
        guard let jpeg = cropped.jpegData(compressionQuality: 0.9) else {
            throw ScheduleParserError.invalidData("无法处理头像图片")
        }
        try jpeg.write(to: userAvatarFileURL(), options: .atomic)
    }

    public func clearUserAvatarImage() {
        try? FileManager.default.removeItem(at: userAvatarFileURL())
    }

    private func saveDownscaledJPEG(_ image: UIImage, to url: URL, maxEdge: CGFloat) throws {
        let size = image.size
        let scale = min(1.0, maxEdge / max(size.width, size.height, 1.0))
        let targetSize = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let downscaled = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let jpeg = downscaled.jpegData(compressionQuality: 0.88) else {
            throw ScheduleParserError.invalidData("无法压缩背景图片")
        }
        try jpeg.write(to: url, options: .atomic)
    }

    // MARK: - Exams, Grades, Utility

    public var hasUserExamsCache: Bool {
        FileManager.default.fileExists(atPath: containerURL.appendingPathComponent(AppConstants.StorageFile.exams).path)
    }

    public var lastAutoSyncMillis: Int64 {
        get { Int64(defaults.double(forKey: "last_auto_sync_millis")) }
        set { defaults.set(Double(newValue), forKey: "last_auto_sync_millis") }
    }

    public var gradeHideScores: Bool {
        get { defaults.bool(forKey: "grade_hide_scores") }
        set { defaults.set(newValue, forKey: "grade_hide_scores") }
    }

    public func loadExams(fallbackToSample: Bool = false) -> ExamSnapshot {
        if let loaded = loadJSON(ExamSnapshot.self, fileName: AppConstants.StorageFile.exams) {
            return loaded
        }
        return fallbackToSample ? .sample : ExamSnapshot()
    }

    public func upsertManualExam(_ exam: ExamItem) -> ExamSnapshot {
        let existing = loadExams(fallbackToSample: false)
        var list = existing.exams.filter { $0.id != exam.id }
        list.append(
            ExamItem(
                id: exam.id,
                courseCode: exam.courseCode,
                courseName: exam.courseName,
                examTypeName: exam.examTypeName,
                date: exam.date,
                timeStart: exam.timeStart,
                timeEnd: exam.timeEnd,
                placeName: exam.placeName,
                seatNo: exam.seatNo,
                remark: exam.remark,
                finished: exam.finished,
                source: ExamItem.sourceManual
            )
        )
        let snapshot = ExamSnapshot(
            semesterId: existing.semesterId,
            exams: list,
            updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        saveExams(snapshot)
        return snapshot
    }

    public func deleteExam(id: String) -> ExamSnapshot {
        let existing = loadExams(fallbackToSample: false)
        let snapshot = ExamSnapshot(
            semesterId: existing.semesterId,
            exams: existing.exams.filter { $0.id != id },
            updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        saveExams(snapshot)
        return snapshot
    }

    public func saveExams(_ snapshot: ExamSnapshot) {
        saveJSON(snapshot, fileName: AppConstants.StorageFile.exams)
        syncWidgetPayloadToKeychain()
        reloadWidgets()
    }

    public func mergeSyncedExams(semesterId: String, synced: [ExamItem]) -> ExamSnapshot {
        let existing = hasUserExamsCache ? loadExams() : ExamSnapshot()
        let existingById = Dictionary(uniqueKeysWithValues: existing.exams.map { ($0.id, $0) })
        let manualExams = existing.exams.filter { $0.source == ExamItem.sourceManual }

        let mergedSync = synced.map { incoming -> ExamItem in
            let prev = existingById[incoming.id]
            return ExamItem(
                id: incoming.id,
                courseCode: incoming.courseCode,
                courseName: incoming.courseName,
                examTypeName: incoming.examTypeName,
                date: incoming.date,
                timeStart: incoming.timeStart,
                timeEnd: incoming.timeEnd,
                placeName: incoming.placeName,
                seatNo: incoming.seatNo.isEmpty ? (prev?.seatNo ?? "") : incoming.seatNo,
                remark: incoming.remark.isEmpty ? (prev?.remark ?? "") : incoming.remark,
                finished: incoming.finished,
                source: ExamItem.sourceSync
            )
        }
        let snapshot = ExamSnapshot(
            semesterId: semesterId.isEmpty ? existing.semesterId : semesterId,
            exams: mergedSync + manualExams,
            updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
        )
        saveExams(snapshot)
        return snapshot
    }

    public func loadGrades() -> GradeSnapshot {
        loadJSON(GradeSnapshot.self, fileName: AppConstants.StorageFile.grades) ?? GradeSnapshot()
    }

    public func saveGrades(_ snapshot: GradeSnapshot) {
        saveJSON(snapshot, fileName: AppConstants.StorageFile.grades)
    }

    public func loadUtility() -> UtilitySnapshot {
        loadJSON(UtilitySnapshot.self, fileName: AppConstants.StorageFile.utility) ?? UtilitySnapshot()
    }

    public func saveUtility(_ snapshot: UtilitySnapshot) {
        saveJSON(snapshot, fileName: AppConstants.StorageFile.utility)
        syncWidgetPayloadToKeychain()
        reloadWidgets()
    }

    public func reloadWidgets() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func loadJSON<T: Decodable>(_ type: T.Type, fileName: String) -> T? {
        let url = containerURL.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func saveJSON<T: Encodable>(_ value: T, fileName: String) {
        let url = containerURL.appendingPathComponent(fileName)
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
