import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct ScheduleWidgetEntry: TimelineEntry {
    let date: Date
    let dayView: WidgetDayView?
    let backgroundImage: UIImage?
    let dimAlpha: Double
    let blurRadius: Double
    let liquidGlassEnabled: Bool
    var transparentEnabled: Bool = true
    var bgOpacity: Double = 0.62
    let dataSource: WidgetDataSource
    var syncError: String? = nil
    var diagnosticCode: String? = nil

    static func previewPlaceholder(now: Date = Date()) -> ScheduleWidgetEntry {
        ScheduleWidgetEntry(
            date: now,
            dayView: WidgetDayView.compute(schedule: .sample, now: now),
            backgroundImage: nil,
            dimAlpha: 0.30,
            blurRadius: 0,
            liquidGlassEnabled: true,
            dataSource: .appGroup
        )
    }
}

@available(iOS 17.0, *)
struct ScheduleWidgetConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "漂流课表配置"
    static var description = IntentDescription("无 App Group 时自动走共享 Keychain，也可手动填入 8 位同步码或 DRIFT1: 离线口令。")

    @Parameter(title: "同步码 / DRIFT1: 口令", default: "")
    var syncInput: String

    @Parameter(title: "中转服务器地址（可选）", default: "")
    var workerBaseUrl: String
}

@available(iOS 17.0, *)
struct ScheduleIntentWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ScheduleWidgetEntry {
        ScheduleWidgetEntry.previewPlaceholder()
    }

    func snapshot(for configuration: ScheduleWidgetConfigIntent, in context: Context) async -> ScheduleWidgetEntry {
        if context.isPreview {
            return ScheduleWidgetEntry.previewPlaceholder()
        }
        return buildLocalEntry(now: Date(), recordHeartbeat: false)
    }

    func timeline(for configuration: ScheduleWidgetConfigIntent, in context: Context) async -> Timeline<ScheduleWidgetEntry> {
        let now = Date()
        let entry = await buildTimelineEntry(configuration: configuration, now: now)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }

    private func buildLocalEntry(now: Date, recordHeartbeat: Bool) -> ScheduleWidgetEntry {
        let store = SharedDataStore.shared
        let appearance = store.resolveWidgetAppearance()
        let bgImage = store.loadWidgetBackgroundImage(maxPixelSize: 720)
        let result = store.loadScheduleForWidgetDetailed()

        if let shared = result.data {
            if recordHeartbeat {
                store.recordWidgetHeartbeat(
                    kind: "schedule",
                    dataSource: shared.source,
                    keychainStatus: result.diagnostics.keychainStatus,
                    errorSummary: nil
                )
            }
            return ScheduleWidgetEntry(
                date: now,
                dayView: WidgetDayView.compute(schedule: shared.schedule, now: now),
                backgroundImage: bgImage,
                dimAlpha: shared.dimAlpha,
                blurRadius: shared.blurRadius,
                liquidGlassEnabled: shared.liquidGlass,
                transparentEnabled: appearance.transparentEnabled,
                bgOpacity: appearance.bgOpacity,
                dataSource: shared.source
            )
        }

        if recordHeartbeat {
            store.recordWidgetHeartbeat(
                kind: "schedule",
                dataSource: .none,
                keychainStatus: result.diagnostics.keychainStatus,
                errorSummary: result.diagnostics.shortCode
            )
        }
        return ScheduleWidgetEntry(
            date: now,
            dayView: nil,
            backgroundImage: bgImage,
            dimAlpha: store.widgetBgDimAlpha,
            blurRadius: store.bgBlurRadius,
            liquidGlassEnabled: store.liquidGlassEnabled,
            transparentEnabled: appearance.transparentEnabled,
            bgOpacity: appearance.bgOpacity,
            dataSource: .none,
            diagnosticCode: result.diagnostics.shortCode
        )
    }

    private func buildTimelineEntry(configuration: ScheduleWidgetConfigIntent, now: Date) async -> ScheduleWidgetEntry {
        let store = SharedDataStore.shared
        let appearance = store.resolveWidgetAppearance()
        let bgImage = store.loadWidgetBackgroundImage(maxPixelSize: 720)

        // Priority 1 (App Group) -> Priority 2 (Shared Keychain)
        let result = store.loadScheduleForWidgetDetailed()
        if let shared = result.data {
            store.recordWidgetHeartbeat(
                kind: "schedule",
                dataSource: shared.source,
                keychainStatus: result.diagnostics.keychainStatus,
                errorSummary: nil
            )
            return ScheduleWidgetEntry(
                date: now,
                dayView: WidgetDayView.compute(schedule: shared.schedule, now: now),
                backgroundImage: bgImage,
                dimAlpha: shared.dimAlpha,
                blurRadius: shared.blurRadius,
                liquidGlassEnabled: shared.liquidGlass,
                transparentEnabled: appearance.transparentEnabled,
                bgOpacity: appearance.bgOpacity,
                dataSource: shared.source
            )
        }

        // Priority 3: Widget Edit Sheet Sync Code / DRIFT1: Offline Token
        let input = configuration.syncInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !input.isEmpty {
            let baseUrl = configuration.workerBaseUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? store.shareApiBaseUrl
                : configuration.workerBaseUrl
            do {
                if let resolved = try await WidgetSyncCodeResolver.resolve(input: input, baseUrl: baseUrl) {
                    store.recordWidgetHeartbeat(
                        kind: "schedule",
                        dataSource: .widgetConfig,
                        keychainStatus: result.diagnostics.keychainStatus,
                        errorSummary: nil
                    )
                    return ScheduleWidgetEntry(
                        date: now,
                        dayView: WidgetDayView.compute(schedule: resolved, now: now),
                        backgroundImage: bgImage,
                        dimAlpha: store.widgetBgDimAlpha,
                        blurRadius: store.bgBlurRadius,
                        liquidGlassEnabled: store.liquidGlassEnabled,
                        transparentEnabled: appearance.transparentEnabled,
                        bgOpacity: appearance.bgOpacity,
                        dataSource: .widgetConfig
                    )
                }
            } catch {
                let errMsg = ShareRelayProtocol.message(error)
                store.recordWidgetHeartbeat(
                    kind: "schedule",
                    dataSource: .none,
                    keychainStatus: result.diagnostics.keychainStatus,
                    errorSummary: "cfg_err: \(errMsg)"
                )
                return ScheduleWidgetEntry(
                    date: now,
                    dayView: nil,
                    backgroundImage: bgImage,
                    dimAlpha: store.widgetBgDimAlpha,
                    blurRadius: store.bgBlurRadius,
                    liquidGlassEnabled: store.liquidGlassEnabled,
                    transparentEnabled: appearance.transparentEnabled,
                    bgOpacity: appearance.bgOpacity,
                    dataSource: .none,
                    syncError: errMsg,
                    diagnosticCode: result.diagnostics.shortCode
                )
            }
        }

        // Priority 4: Diagnostic fallback card
        store.recordWidgetHeartbeat(
            kind: "schedule",
            dataSource: .none,
            keychainStatus: result.diagnostics.keychainStatus,
            errorSummary: result.diagnostics.shortCode
        )
        return ScheduleWidgetEntry(
            date: now,
            dayView: nil,
            backgroundImage: bgImage,
            dimAlpha: store.widgetBgDimAlpha,
            blurRadius: store.bgBlurRadius,
            liquidGlassEnabled: store.liquidGlassEnabled,
            transparentEnabled: appearance.transparentEnabled,
            bgOpacity: appearance.bgOpacity,
            dataSource: .none,
            diagnosticCode: result.diagnostics.shortCode
        )
    }
}

struct ScheduleStaticWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScheduleWidgetEntry {
        ScheduleWidgetEntry.previewPlaceholder()
    }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleWidgetEntry) -> Void) {
        if context.isPreview {
            completion(ScheduleWidgetEntry.previewPlaceholder())
            return
        }
        completion(buildEntry(now: Date(), recordHeartbeat: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleWidgetEntry>) -> Void) {
        let now = Date()
        let entry = buildEntry(now: now, recordHeartbeat: true)
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func buildEntry(now: Date, recordHeartbeat: Bool) -> ScheduleWidgetEntry {
        let store = SharedDataStore.shared
        let appearance = store.resolveWidgetAppearance()
        let bgImage = store.loadWidgetBackgroundImage(maxPixelSize: 720)
        let result = store.loadScheduleForWidgetDetailed()
        if let shared = result.data {
            if recordHeartbeat {
                store.recordWidgetHeartbeat(
                    kind: "schedule",
                    dataSource: shared.source,
                    keychainStatus: result.diagnostics.keychainStatus,
                    errorSummary: nil
                )
            }
            return ScheduleWidgetEntry(
                date: now,
                dayView: WidgetDayView.compute(schedule: shared.schedule, now: now),
                backgroundImage: bgImage,
                dimAlpha: shared.dimAlpha,
                blurRadius: shared.blurRadius,
                liquidGlassEnabled: shared.liquidGlass,
                transparentEnabled: appearance.transparentEnabled,
                bgOpacity: appearance.bgOpacity,
                dataSource: shared.source
            )
        }
        if recordHeartbeat {
            store.recordWidgetHeartbeat(
                kind: "schedule",
                dataSource: .none,
                keychainStatus: result.diagnostics.keychainStatus,
                errorSummary: result.diagnostics.shortCode
            )
        }
        return ScheduleWidgetEntry(
            date: now,
            dayView: nil,
            backgroundImage: bgImage,
            dimAlpha: store.widgetBgDimAlpha,
            blurRadius: store.bgBlurRadius,
            liquidGlassEnabled: store.liquidGlassEnabled,
            transparentEnabled: appearance.transparentEnabled,
            bgOpacity: appearance.bgOpacity,
            dataSource: .none,
            diagnosticCode: result.diagnostics.shortCode
        )
    }
}

struct ScheduleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ScheduleWidgetEntry

    private var hasBg: Bool { entry.backgroundImage != nil }

    var body: some View {
        Group {
            if let dayView = entry.dayView {
                if family == .systemMedium {
                    mediumBody(dayView: dayView)
                } else {
                    standardBody(dayView: dayView)
                }
            } else {
                unconfiguredBody
            }
        }
        .adaptiveWidgetBackground {
            let effectiveOpacity = entry.transparentEnabled ? entry.bgOpacity : 1.0
            if let img = entry.backgroundImage {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: entry.blurRadius * 0.5)
                    .overlay(Color.black.opacity(entry.dimAlpha))
                    .opacity(effectiveOpacity)
            } else {
                Color(uiColor: .secondarySystemBackground)
                    .opacity(effectiveOpacity)
            }
        }
    }

    private var unconfiguredBody: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white : Color.accentColor)
                Text("Drift 课表")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                Spacer()
            }
            Spacer(minLength: 2)
            Text(entry.syncError == nil ? "未读取到课表，请打开 Drift 刷新" : "课表同步失败")
                .font(family == .systemSmall ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(hasBg ? .white : .primary)
                .lineLimit(2)
            Text(entry.syncError ?? "若侧载无共享权限，可长按编辑小组件填入同步码或 DRIFT1: 口令。")
                .font(.caption2)
                .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                .lineLimit(family == .systemSmall ? 2 : 3)
            Spacer(minLength: 2)
            if let diag = entry.diagnosticCode, !diag.isEmpty {
                HStack {
                    Spacer(minLength: 0)
                    Text(diag)
                        .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(hasBg ? Color.white.opacity(0.65) : Color.secondary.opacity(0.75))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }

    private func mediumBody(dayView: WidgetDayView) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(dayView.isTomorrow ? "明日课表" : "今日课表")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)

                Text("第\(dayView.weekNumber)周")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(hasBg ? .white : Color.accentColor)

                Text(dayView.dateLabel)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(dayView.courses.isEmpty ? "今日无课" : "共 \(dayView.courses.count) 节课")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(hasBg ? .white : Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill((hasBg ? Color.white : Color.accentColor).opacity(hasBg ? 0.2 : 0.14))
                    )
            }
            .frame(width: 96, alignment: .leading)

            VStack(alignment: .leading, spacing: 6) {
                if dayView.courses.isEmpty {
                    Spacer()
                    Text(dayView.statusText)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                    Spacer()
                } else {
                    ForEach(dayView.courses.prefix(3)) { course in
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(hasBg ? Color.white.opacity(0.85) : Color.accentColor)
                                .frame(width: 3, height: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(course.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(hasBg ? .white : .primary)
                                    .lineLimit(1)
                                Text("\(course.timeRangeLabel) · \(course.room)")
                                    .font(.caption2)
                                    .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .adaptiveGlass(
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous),
                            enabled: entry.liquidGlassEnabled
                        )
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func standardBody(dayView: WidgetDayView) -> some View {
        let maxCount = family == .systemSmall ? 2 : 5
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(dayView.isTomorrow ? "明日课表" : "今日课表")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                Spacer()
                Text("第\(dayView.weekNumber)周")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(hasBg ? .white : Color.accentColor)
            }

            if dayView.courses.isEmpty {
                Spacer()
                Text(dayView.statusText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                Spacer()
            } else {
                ForEach(dayView.courses.prefix(maxCount)) { course in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(course.title)
                            .font(family == .systemSmall ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                            .foregroundStyle(hasBg ? .white : .primary)
                            .lineLimit(1)
                        Text("\(course.timeRangeLabel) · \(course.room)")
                            .font(.caption2)
                            .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, family == .systemSmall ? 4 : 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .adaptiveGlass(
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous),
                        enabled: entry.liquidGlassEnabled
                    )
                }
                Spacer(minLength: 0)
            }
        }
    }
}

@available(iOS 17.0, *)
struct ScheduleIntentWidget: Widget {
    let kind: String = "DriftScheduleWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: ScheduleWidgetConfigIntent.self,
            provider: ScheduleIntentWidgetProvider()
        ) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .configurationDisplayName("漂流课表")
        .description("在桌面查看今日与明日课程安排，支持 2×2、2×4 与 4×4 尺寸。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct ScheduleStaticWidget: Widget {
    let kind: String = "DriftScheduleWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleStaticWidgetProvider()) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .configurationDisplayName("漂流课表")
        .description("在桌面查看今日与明日课程安排，支持 2×2、2×4 与 4×4 尺寸。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

extension View {
    @ViewBuilder
    func adaptiveWidgetBackground<BG: View>(@ViewBuilder _ bg: () -> BG) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                bg()
            }
        } else {
            self.padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(bg())
        }
    }
}
