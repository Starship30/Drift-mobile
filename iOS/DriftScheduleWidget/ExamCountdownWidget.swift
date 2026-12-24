import SwiftUI
import UIKit
import WidgetKit

struct ExamWidgetEntry: TimelineEntry {
    let date: Date
    let exams: [ExamItem]
    let isSynced: Bool
    let backgroundImage: UIImage?
    let dimAlpha: Double
    let blurRadius: Double
    let liquidGlassEnabled: Bool
    var transparentEnabled: Bool = true
    var bgOpacity: Double = 0.62
    var diagnosticCode: String? = nil

    static func previewPlaceholder(now: Date = Date()) -> ExamWidgetEntry {
        ExamWidgetEntry(
            date: now,
            exams: ExamSnapshot.sample.upcoming(from: now),
            isSynced: true,
            backgroundImage: nil,
            dimAlpha: 0.30,
            blurRadius: 0,
            liquidGlassEnabled: true
        )
    }
}

struct ExamWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ExamWidgetEntry {
        ExamWidgetEntry.previewPlaceholder()
    }

    func getSnapshot(in context: Context, completion: @escaping (ExamWidgetEntry) -> Void) {
        if context.isPreview {
            completion(ExamWidgetEntry.previewPlaceholder())
            return
        }
        completion(buildEntry(now: Date(), recordHeartbeat: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ExamWidgetEntry>) -> Void) {
        let now = Date()
        let entry = buildEntry(now: now, recordHeartbeat: true)
        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 3, to: now) ?? now.addingTimeInterval(10800)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func buildEntry(now: Date, recordHeartbeat: Bool) -> ExamWidgetEntry {
        let store = SharedDataStore.shared
        let appearance = store.resolveWidgetAppearance()
        let bgImage = store.loadWidgetBackgroundImage(maxPixelSize: 720)
        let result = store.loadExamsForWidgetDetailed()

        if let shared = result.data {
            if recordHeartbeat {
                store.recordWidgetHeartbeat(
                    kind: "exam",
                    dataSource: shared.source,
                    keychainStatus: result.diagnostics.keychainStatus,
                    errorSummary: nil
                )
            }
            return ExamWidgetEntry(
                date: now,
                exams: shared.exams.upcoming(from: now),
                isSynced: true,
                backgroundImage: bgImage,
                dimAlpha: shared.dimAlpha,
                blurRadius: shared.blurRadius,
                liquidGlassEnabled: shared.liquidGlass,
                transparentEnabled: appearance.transparentEnabled,
                bgOpacity: appearance.bgOpacity
            )
        }

        if recordHeartbeat {
            store.recordWidgetHeartbeat(
                kind: "exam",
                dataSource: .none,
                keychainStatus: result.diagnostics.keychainStatus,
                errorSummary: result.diagnostics.shortCode
            )
        }
        return ExamWidgetEntry(
            date: now,
            exams: [],
            isSynced: false,
            backgroundImage: bgImage,
            dimAlpha: store.widgetBgDimAlpha,
            blurRadius: store.bgBlurRadius,
            liquidGlassEnabled: store.liquidGlassEnabled,
            transparentEnabled: appearance.transparentEnabled,
            bgOpacity: appearance.bgOpacity,
            diagnosticCode: result.diagnostics.shortCode
        )
    }
}

struct ExamCountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ExamWidgetEntry

    private var hasBg: Bool { entry.backgroundImage != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 5) {
            Text("考试倒计时")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                .lineLimit(1)

            if !entry.isSynced {
                Spacer(minLength: 2)
                Text("未读取到考试，请打开 Drift 刷新")
                    .font(family == .systemSmall ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(hasBg ? .white : .primary)
                    .lineLimit(2)
                Text("打开 Drift 进入「学业」页同步考试安排")
                    .font(.caption2)
                    .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                    .lineLimit(2)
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
            } else if let first = entry.exams.first, family == .systemSmall {
                Spacer()
                Text(first.courseName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(hasBg ? .white : .primary)
                    .lineLimit(2)
                if let days = first.daysRemaining() {
                    Text(days == 0 ? "就在今天" : "还有 \(days) 天")
                        .font(.title2.bold())
                        .foregroundStyle(hasBg ? .white : Color.accentColor)
                }
                Text(first.date)
                    .font(.caption2)
                    .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
            } else if entry.exams.isEmpty {
                Spacer()
                Text("暂无待考科目")
                    .font(.subheadline)
                    .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                Spacer()
            } else {
                ForEach(entry.exams.prefix(3)) { exam in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(exam.courseName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(hasBg ? .white : .primary)
                                .lineLimit(1)
                            Text("\(exam.date) · \(exam.displayPlaceName)")
                                .font(.system(size: 10))
                                .foregroundStyle(hasBg ? .white.opacity(0.8) : .secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if let days = exam.daysRemaining() {
                            Text(days == 0 ? "今天" : "\(days)天")
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(hasBg ? .white : Color.accentColor)
                                .monospacedDigit()
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .adaptiveGlass(
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous),
                        enabled: entry.liquidGlassEnabled
                    )
                }
                Spacer(minLength: 0)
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
}

struct ExamCountdownWidget: Widget {
    let kind: String = "DriftExamCountdownWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ExamWidgetProvider()) { entry in
            ExamCountdownWidgetView(entry: entry)
        }
        .configurationDisplayName("考试倒计时")
        .description("随时查看近期考试日程与剩余天数。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
