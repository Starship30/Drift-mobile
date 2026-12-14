import SwiftUI

/// Unified adaptive glass surface for the entire app:
/// - iOS 26.0+ (when `enabled` is true): Native Liquid Glass (`.glassEffect`)
/// - iOS 18.0–25.x (or when user switches to Classic Frosted Glass): `.ultraThinMaterial` + specular border
public struct AdaptiveGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let enabled: Bool
    let isInteractive: Bool
    let floatingShadow: Bool

    @Environment(\.colorScheme) private var colorScheme

    public init(shape: S, enabled: Bool = true, isInteractive: Bool = false, floatingShadow: Bool = false) {
        self.shape = shape
        self.enabled = enabled
        self.isInteractive = isInteractive
        self.floatingShadow = floatingShadow
    }

    public func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if enabled, #available(iOS 26.0, *) {
            if isInteractive {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            frostedGlass(content)
        }
        #else
        frostedGlass(content)
        #endif
    }

    private func frostedGlass(_ content: Content) -> some View {
        content
            .background(enabled ? Material.ultraThinMaterial : Material.regularMaterial, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.24 : 0.68),
                            Color.white.opacity(colorScheme == .dark ? 0.05 : 0.16)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
            )
            .shadow(
                color: floatingShadow ? Color.black.opacity(colorScheme == .dark ? 0.28 : 0.08) : .clear,
                radius: floatingShadow ? 10 : 0,
                x: 0,
                y: floatingShadow ? 4 : 0
            )
    }
}

public extension View {
    func adaptiveGlass<S: InsettableShape>(
        in shape: S,
        enabled: Bool = true,
        interactive: Bool = false,
        floatingShadow: Bool = false
    ) -> some View {
        modifier(AdaptiveGlassModifier(shape: shape, enabled: enabled, isInteractive: interactive, floatingShadow: floatingShadow))
    }
}

public enum CourseColorTheme: String, CaseIterable, Identifiable, Sendable {
    case classic
    case apple
    case morandi
    case monochrome

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .classic: return "纯蓝"
        case .apple: return "柔彩"
        case .morandi: return "莫兰迪"
        case .monochrome: return "素墨"
        }
    }

    public static func fromKey(_ key: String) -> CourseColorTheme {
        CourseColorTheme(rawValue: key) ?? .apple
    }
}

public enum CoursePalette {
    private static let appleLight: [Color] = [
        Color(red: 0.00, green: 0.48, blue: 1.00),
        Color(red: 0.20, green: 0.78, blue: 0.35),
        Color(red: 1.00, green: 0.58, blue: 0.00),
        Color(red: 0.69, green: 0.32, blue: 0.87),
        Color(red: 1.00, green: 0.18, blue: 0.33),
        Color(red: 0.20, green: 0.68, blue: 0.90),
        Color(red: 0.35, green: 0.34, blue: 0.84),
        Color(red: 0.00, green: 0.78, blue: 0.75)
    ]

    private static let appleDark: [Color] = [
        Color(red: 0.04, green: 0.52, blue: 1.00),
        Color(red: 0.19, green: 0.82, blue: 0.35),
        Color(red: 1.00, green: 0.62, blue: 0.04),
        Color(red: 0.75, green: 0.35, blue: 0.95),
        Color(red: 1.00, green: 0.22, blue: 0.37),
        Color(red: 0.39, green: 0.82, blue: 1.00),
        Color(red: 0.37, green: 0.36, blue: 0.90),
        Color(red: 0.25, green: 0.78, blue: 0.88)
    ]

    private static let morandiLight: [Color] = [
        Color(red: 0.43, green: 0.53, blue: 0.60),
        Color(red: 0.49, green: 0.60, blue: 0.55),
        Color(red: 0.71, green: 0.57, blue: 0.45),
        Color(red: 0.58, green: 0.48, blue: 0.61),
        Color(red: 0.71, green: 0.48, blue: 0.48),
        Color(red: 0.45, green: 0.58, blue: 0.65),
        Color(red: 0.55, green: 0.54, blue: 0.48),
        Color(red: 0.63, green: 0.53, blue: 0.50)
    ]

    private static let morandiDark: [Color] = [
        Color(red: 0.54, green: 0.64, blue: 0.71),
        Color(red: 0.60, green: 0.71, blue: 0.65),
        Color(red: 0.79, green: 0.66, blue: 0.54),
        Color(red: 0.68, green: 0.59, blue: 0.71),
        Color(red: 0.79, green: 0.58, blue: 0.58),
        Color(red: 0.56, green: 0.68, blue: 0.75),
        Color(red: 0.65, green: 0.64, blue: 0.58),
        Color(red: 0.73, green: 0.62, blue: 0.60)
    ]

    private static let monoLight: [Color] = [
        Color(white: 0.17),
        Color(white: 0.28),
        Color(white: 0.39),
        Color(white: 0.23)
    ]

    private static let monoDark: [Color] = [
        Color(white: 0.90),
        Color(white: 0.82),
        Color(white: 0.68),
        Color(white: 0.78)
    ]

    public static func swatches(theme: CourseColorTheme, isDark: Bool) -> [Color] {
        switch theme {
        case .classic: return isDark ? appleDark : appleLight
        case .apple: return isDark ? appleDark : appleLight
        case .morandi: return isDark ? morandiDark : morandiLight
        case .monochrome: return isDark ? monoDark : monoLight
        }
    }

    public static func accentColor(
        for title: String,
        theme: CourseColorTheme,
        isDark: Bool,
        colorIndexOverride: Int? = nil
    ) -> Color {
        if let idx = colorIndexOverride {
            let list = swatches(theme: theme, isDark: isDark)
            return list[abs(idx) % list.count]
        }
        if theme == .classic {
            return isDark
                ? Color(red: 0.04, green: 0.52, blue: 1.00)
                : Color(red: 0.00, green: 0.48, blue: 1.00)
        }
        let palette = swatches(theme: theme, isDark: isDark)
        let stableHash = title.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return palette[abs(stableHash) % palette.count]
    }

    public static func cardTintColor(
        for title: String,
        theme: CourseColorTheme,
        isDark: Bool,
        colorIndexOverride: Int? = nil
    ) -> Color {
        let accent = accentColor(for: title, theme: theme, isDark: isDark, colorIndexOverride: colorIndexOverride)
        let alpha: Double
        switch theme {
        case .classic: alpha = isDark ? 0.16 : 0.10
        case .apple: alpha = isDark ? 0.22 : 0.13
        case .morandi: alpha = isDark ? 0.24 : 0.16
        case .monochrome: alpha = isDark ? 0.14 : 0.08
        }
        return accent.opacity(alpha)
    }
}
