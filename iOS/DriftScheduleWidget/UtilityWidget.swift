import SwiftUI
import UIKit
import WidgetKit

struct UtilityWidgetEntry: TimelineEntry {
    let date: Date
    let utility: UtilitySnapshot?
    let electricThreshold: Double
    let waterThreshold: Double
    let backgroundImage: UIImage?
    let dimAlpha: Double
    let blurRadius: Double
    let liquidGlassEnabled: Bool
    var transparentEnabled: Bool = true
    var bgOpacity: Double = 0.62
    var diagnosticCode: String? = nil

    static func previewPlaceholder(now: Date = Date()) -> UtilityWidgetEntry {
        UtilityWidgetEntry(
            date: now,
            utility: UtilitySnapshot(
                roomLabel: "南二 · 720",
                meters: [
                    UtilityMeter(areaName: "南二", roomId: "1", eqptId: "e1", categoryName: "照明插座", shortLabel: "照明插座", eqptName: "照明插座", surplus: 42.5, surplusText: "42.50", unit: "度", isWater: false),
                    UtilityMeter(areaName: "南二", roomId: "2", eqptId: "e2", categoryName: "空调电费", shortLabel: "空调电费", eqptName: "空调电费", surplus: 28.0, surplusText: "28.00", unit: "度", isWater: false),
                    UtilityMeter(areaName: "南二", roomId: "1", eqptId: "w1", categoryName: "生活用水", shortLabel: "生活用水", eqptName: "生活用水", surplus: 6.8, surplusText: "6.80", unit: "吨", isWater: true)
                ],
                netFee: nil,
                availableRooms: [],
                updatedAtMillis: Int64(now.timeIntervalSince1970 * 1000)
            ),
            electricThreshold: 10.0,
            waterThreshold: 3.0,
            backgroundImage: nil,
            dimAlpha: 0.30,
            blurRadius: 0,
            liquidGlassEnabled: true
        )
    }
}

struct UtilityWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> UtilityWidgetEntry {
        UtilityWidgetEntry.previewPlaceholder()
    }

    func getSnapshot(in context: Context, completion: @escaping (UtilityWidgetEntry) -> Void) {
        if context.isPreview {
            completion(UtilityWidgetEntry.previewPlaceholder())
            return
        }
        completion(buildEntry(now: Date(), recordHeartbeat: false))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UtilityWidgetEntry>) -> Void) {
        let now = Date()
        let entry = buildEntry(now: now, recordHeartbeat: true)
        let nextRefresh = Calendar.current.date(byAdding: .hour, value: 2, to: now) ?? now.addingTimeInterval(7200)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func buildEntry(now: Date, recordHeartbeat: Bool) -> UtilityWidgetEntry {
        let store = SharedDataStore.shared
        let appearance = store.resolveWidgetAppearance()
        let bgImage = store.loadWidgetBackgroundImage(maxPixelSize: 720)
        let result = store.loadUtilityForWidgetDetailed()
        if let shared = result.data, shared.utility.hasData {
            if recordHeartbeat {
                store.recordWidgetHeartbeat(
                    kind: "utility",
                    dataSource: shared.source,
                    keychainStatus: result.diagnostics.keychainStatus,
                    errorSummary: nil
                )
            }
            return UtilityWidgetEntry(
                date: now,
                utility: shared.utility,
                electricThreshold: shared.electricThreshold,
                waterThreshold: shared.waterThreshold,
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
                kind: "utility",
                dataSource: .none,
                keychainStatus: result.diagnostics.keychainStatus,
                errorSummary: result.diagnostics.shortCode
            )
        }
        return UtilityWidgetEntry(
            date: now,
            utility: nil,
            electricThreshold: store.utilityLowThreshold,
            waterThreshold: store.utilityWaterLowThreshold,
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

struct UtilityWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UtilityWidgetEntry

    private var hasBg: Bool { entry.backgroundImage != nil }

    var body: some View {
        Group {
            if let utility = entry.utility, utility.hasData {
                if family == .systemMedium {
                    mediumBody(utility)
                } else {
                    smallBody(utility)
                }
            } else {
                emptyBody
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

    private var emptyBody: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white : .orange)
                Text("宿舍水电")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                Spacer()
            }
            Spacer(minLength: 2)
            Text("未读取到水电，请打开 Drift 刷新")
                .font(family == .systemSmall ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(hasBg ? .white : .primary)
                .lineLimit(2)
            Text("进入「生活」页刷新宿舍水电余额")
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
        }
    }

    private func smallBody(_ utility: UtilitySnapshot) -> some View {
        let light = utility.meters.first { !$0.isWater && !$0.shortLabel.contains("空调") }
        let ac = utility.meters.first { !$0.isWater && $0.shortLabel.contains("空调") }
        let water = utility.meters.first { $0.isWater }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(hasBg ? .white : .orange)
                Text(utility.roomLabel.isEmpty ? "宿舍水电" : utility.roomLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                    .lineLimit(1)
                Spacer()
            }

            compactRow(icon: "bolt.fill", color: .orange, title: "照明", meter: light, fallbackUnit: "度")
            compactRow(icon: "snowflake", color: .green, title: "空调", meter: ac, fallbackUnit: "度")
            compactRow(icon: "drop.fill", color: .blue, title: "用水", meter: water, fallbackUnit: "吨")
            Spacer(minLength: 0)
        }
    }

    private func mediumBody(_ utility: UtilitySnapshot) -> some View {
        let light = utility.meters.first { !$0.isWater && !$0.shortLabel.contains("空调") }
        let ac = utility.meters.first { !$0.isWater && $0.shortLabel.contains("空调") }
        let water = utility.meters.first { $0.isWater }
        let net = utility.netFee

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(hasBg ? .white : .orange)
                    Text(utility.roomLabel.isEmpty ? "宿舍水电与校园网" : utility.roomLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(hasBg ? .white.opacity(0.9) : .secondary)
                        .lineLimit(1)
                }
                Spacer()
                if utility.updatedAtMillis > 0 {
                    Text(shortTime(utility.updatedAtMillis))
                        .font(.caption2)
                        .foregroundStyle(hasBg ? .white.opacity(0.75) : .secondary)
                }
            }

            HStack(spacing: 8) {
                metricTile(icon: "bolt.fill", color: .orange, title: light?.shortLabel ?? "照明插座", meter: light, fallbackUnit: "度")
                metricTile(icon: "snowflake", color: .green, title: ac?.shortLabel ?? "空调电费", meter: ac, fallbackUnit: "度")
            }

            HStack(spacing: 8) {
                metricTile(icon: "drop.fill", color: .blue, title: water?.shortLabel ?? "生活用水", meter: water, fallbackUnit: "吨")
                netTile(net)
            }
        }
    }

    private func compactRow(icon: String, color: Color, title: String, meter: UtilityMeter?, fallbackUnit: String) -> some View {
        let warn = warnColor(for: meter)
        return HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(warn ?? (hasBg ? .white : color))
                .frame(width: 12)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 2)
            HStack(alignment: .firstTextBaseline, spacing: 1.5) {
                Text(meter?.surplusText ?? "--")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(warn ?? (hasBg ? .white : .primary))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .fixedSize(horizontal: true, vertical: false)
                Text(meter?.unit ?? fallbackUnit)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(hasBg ? .white.opacity(0.75) : .secondary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .layoutPriority(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .adaptiveGlass(in: RoundedRectangle(cornerRadius: 9, style: .continuous), enabled: entry.liquidGlassEnabled)
    }

    private func metricTile(icon: String, color: Color, title: String, meter: UtilityMeter?, fallbackUnit: String) -> some View {
        let warn = warnColor(for: meter)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(warn ?? (hasBg ? .white : color))
                Text(title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(meter?.surplusText ?? "--")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(warn ?? (hasBg ? .white : .primary))
                    .monospacedDigit()
                Text(meter == nil ? "未绑定" : (meter?.unit ?? fallbackUnit))
                    .font(.caption2)
                    .foregroundStyle(hasBg ? .white.opacity(0.75) : .secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .adaptiveGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous), enabled: entry.liquidGlassEnabled)
    }

    private func netTile(_ net: NetFeeInfo?) -> some View {
        let isExpiring = net?.isExpiringSoon == true
        let value: String = {
            guard let n = net else { return "--" }
            if n.expireDate.count >= 10 { return String(n.expireDate.dropFirst(5).prefix(5)) }
            return "¥\(n.leftMoneyText)"
        }()
        let unit: String = (net?.expireDate.count ?? 0) >= 10 ? "到期" : ""
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "wifi")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(isExpiring ? .red : (hasBg ? .white : Color.accentColor))
                Text("校园网")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(hasBg ? .white.opacity(0.85) : .secondary)
                    .lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(isExpiring ? .red : (hasBg ? .white : .primary))
                    .monospacedDigit()
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2)
                        .foregroundStyle(hasBg ? .white.opacity(0.75) : .secondary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .adaptiveGlass(in: RoundedRectangle(cornerRadius: 11, style: .continuous), enabled: entry.liquidGlassEnabled)
    }

    private func warnColor(for meter: UtilityMeter?) -> Color? {
        guard let m = meter else { return nil }
        if m.isCriticalBalance(electricThreshold: entry.electricThreshold, waterThreshold: entry.waterThreshold) {
            return .red
        }
        if m.isLowBalance(electricThreshold: entry.electricThreshold, waterThreshold: entry.waterThreshold) {
            return .orange
        }
        return nil
    }

    private func shortTime(_ millis: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
}

struct UtilityWidget: Widget {
    let kind: String = "DriftUtilityWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: UtilityWidgetProvider()) { entry in
            UtilityWidgetView(entry: entry)
        }
        .configurationDisplayName("宿舍水电")
        .description("实时查看照明插座、空调电费、生活用水与校园网余量。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
