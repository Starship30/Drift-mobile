import SwiftUI
import UIKit

enum DriftTab: String, CaseIterable, Identifiable {
    case schedule
    case life
    case exam
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .schedule: return "课表"
        case .life: return "生活"
        case .exam: return "学业"
        case .settings: return "设置"
        }
    }

    var systemImage: String {
        switch self {
        case .schedule: return "calendar"
        case .life: return "bolt.fill"
        case .exam: return "graduationcap"
        case .settings: return "gearshape"
        }
    }
}

struct RootTabView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @State private var selectedTab: DriftTab = .schedule
    @State private var isInSettingsSubpage: Bool = false

    private var shouldHideTabBar: Bool {
        selectedTab == .settings && isInSettingsSubpage
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            wallpaperBackdrop

            Group {
                switch selectedTab {
                case .schedule:
                    ScheduleTabView(viewModel: viewModel, showLoginSheet: $viewModel.showLoginSheet)
                case .exam:
                    ExamsTabView(viewModel: viewModel, showLoginSheet: $viewModel.showLoginSheet)
                case .life:
                    LifeTabView(viewModel: viewModel, showLoginSheet: $viewModel.showLoginSheet)
                case .settings:
                    SettingsTabView(
                        viewModel: viewModel,
                        showLoginSheet: $viewModel.showLoginSheet,
                        isInSubpage: $isInSettingsSubpage
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 10) {
                if let message = viewModel.bannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Text(message)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(minHeight: 44)
                    .adaptiveGlass(in: Capsule(), enabled: viewModel.liquidGlassEnabled, floatingShadow: true)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if !shouldHideTabBar {
                    FloatingCapsuleTabBar(
                        selectedTab: $selectedTab,
                        liquidGlassEnabled: viewModel.liquidGlassEnabled
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: shouldHideTabBar)
        }
        .sheet(isPresented: $viewModel.showLoginSheet) {
            CampusLoginSheet(viewModel: viewModel)
        }
        .onAppear {
            viewModel.triggerSilentStartupSyncIfNeeded()
        }
    }

    @ViewBuilder
    private var wallpaperBackdrop: some View {
        if let bg = viewModel.appBackgroundImage {
            GeometryReader { geo in
                Image(uiImage: bg)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .blur(radius: viewModel.appBgBlurRadius)
                    .overlay(Color.black.opacity(viewModel.appBgDimAlpha))
            }
            .ignoresSafeArea()
        } else {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
        }
    }
}

private struct FloatingCapsuleTabBar: View {
    @Binding var selectedTab: DriftTab
    let liquidGlassEnabled: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var dragPillCenterX: CGFloat? = nil
    @State private var isDragging: Bool = false
    @State private var grabOffsetFromCenter: CGFloat = 0
    @State private var hasCapturedGrab: Bool = false
    @State private var lastHoverIndex: Int? = nil
    private let haptic = UISelectionFeedbackGenerator()

    private var pillFillColor: Color {
        if colorScheme == .dark {
            return Color.white.opacity(isDragging ? 0.26 : 0.18)
        } else {
            return Color.black.opacity(isDragging ? 0.11 : 0.075)
        }
    }

    private var pillBorderColor: Color {
        if colorScheme == .dark {
            return Color.white.opacity(isDragging ? 0.42 : 0.24)
        } else {
            return Color.black.opacity(isDragging ? 0.08 : 0.04)
        }
    }

    var body: some View {
        let tabs = DriftTab.allCases
        let selectedIndex = tabs.firstIndex(of: selectedTab) ?? 0

        GeometryReader { geo in
            let inset: CGFloat = 6
            let innerWidth = max(1, geo.size.width - inset * 2)
            let tabWidth = innerWidth / CGFloat(tabs.count)
            let pillHeight = geo.size.height - 10
            let defaultCenterX = (CGFloat(selectedIndex) + 0.5) * tabWidth

            let pillX: CGFloat = {
                let cx = dragPillCenterX ?? defaultCenterX
                let raw = cx - tabWidth / 2
                return min(max(raw, 0), innerWidth - tabWidth)
            }()

            ZStack(alignment: .leading) {
                // 1. Draggable translucent lens capsule (Light: soft gray; Dark: luminous highlight)
                Capsule()
                    .fill(pillFillColor)
                    .overlay(
                        Capsule()
                            .strokeBorder(pillBorderColor, lineWidth: isDragging ? 0.9 : 0.5)
                    )
                    .frame(width: tabWidth, height: pillHeight)
                    .scaleEffect(isDragging ? 1.04 : 1.0)
                    .offset(x: pillX)
                    .animation(
                        isDragging
                            ? .interactiveSpring(response: 0.12, dampingFraction: 0.88)
                            : .spring(response: 0.34, dampingFraction: 0.78),
                        value: pillX
                    )
                    .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isDragging)
                    .allowsHitTesting(false)

                // 2. Base unselected layer
                tabLabelsRow(
                    tabs: tabs,
                    tabWidth: tabWidth,
                    height: pillHeight,
                    color: colorScheme == .dark ? Color.white.opacity(0.68) : Color.primary.opacity(0.75)
                )
                .allowsHitTesting(false)

                // 3. Masked blue layer: wherever the draggable capsule overlaps an icon or text, it turns blue!
                tabLabelsRow(tabs: tabs, tabWidth: tabWidth, height: pillHeight, color: Color.accentColor)
                    .mask(
                        HStack(spacing: 0) {
                            Capsule()
                                .frame(width: tabWidth, height: pillHeight)
                                .scaleEffect(isDragging ? 1.04 : 1.0)
                                .offset(x: pillX)
                                .animation(
                                    isDragging
                                        ? .interactiveSpring(response: 0.12, dampingFraction: 0.88)
                                        : .spring(response: 0.34, dampingFraction: 0.78),
                                    value: pillX
                                )
                                .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isDragging)
                            Spacer(minLength: 0)
                        }
                    )
                    .allowsHitTesting(false)
            }
            .padding(.horizontal, inset)
            .padding(.vertical, 5)
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { value in
                        let localX = min(max(value.location.x - inset, 0), innerWidth)
                        if !hasCapturedGrab {
                            hasCapturedGrab = true
                            haptic.prepare()
                            // If finger started inside the active pill, preserve grab offset so it doesn't jump
                            let activeMin = CGFloat(selectedIndex) * tabWidth
                            let activeMax = activeMin + tabWidth
                            if localX >= activeMin && localX <= activeMax {
                                grabOffsetFromCenter = localX - defaultCenterX
                            } else {
                                grabOffsetFromCenter = 0
                            }
                        }

                        let distance = hypot(value.translation.width, value.translation.height)
                        if distance >= 5 || isDragging {
                            isDragging = true
                            let targetCenter = min(max(localX - grabOffsetFromCenter, tabWidth / 2), innerWidth - tabWidth / 2)
                            dragPillCenterX = targetCenter
                            let idx = min(max(Int(targetCenter / tabWidth), 0), tabs.count - 1)
                            if idx != (lastHoverIndex ?? selectedIndex) {
                                haptic.selectionChanged()
                                lastHoverIndex = idx
                            }
                        }
                    }
                    .onEnded { value in
                        let localX = min(max(value.location.x - inset, 0), innerWidth)
                        let targetCenter: CGFloat
                        if isDragging {
                            targetCenter = min(max(localX - grabOffsetFromCenter, tabWidth / 2), innerWidth - tabWidth / 2)
                        } else {
                            targetCenter = localX
                        }
                        let idx = min(max(Int(targetCenter / tabWidth), 0), tabs.count - 1)
                        let newTab = tabs[idx]
                        if newTab != selectedTab && !isDragging {
                            haptic.selectionChanged()
                        }
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                            selectedTab = newTab
                            dragPillCenterX = nil
                            isDragging = false
                        }
                        hasCapturedGrab = false
                        grabOffsetFromCenter = 0
                        lastHoverIndex = nil
                    }
            )
        }
        .frame(height: 60)
        .adaptiveGlass(in: Capsule(), enabled: liquidGlassEnabled, interactive: true, floatingShadow: true)
    }

    private func tabLabelsRow(tabs: [DriftTab], tabWidth: CGFloat, height: CGFloat, color: Color) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                VStack(spacing: 3) {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 19, weight: .semibold))
                    Text(tab.title)
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(color)
                .frame(width: tabWidth, height: height)
            }
        }
    }
}
