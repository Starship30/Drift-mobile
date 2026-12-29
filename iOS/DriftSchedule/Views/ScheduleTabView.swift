import SwiftUI
import UIKit

struct ScheduleTabView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var weekdayNamespace
    @State private var selectedEvent: CourseEvent? = nil
    @State private var pagedWeek: Int = 1
    @State private var pagedDayOffset: Int = 0
    @State private var isSyncingSelection: Bool = false

    // Week Grid Drag-to-Reschedule & Context Edit State
    @State private var draggingEvent: CourseEvent? = nil
    @State private var draggingWeek: Int = 1
    @State private var dragTranslation: CGSize = .zero
    @State private var dropTargetDay: Int? = nil
    @State private var dropTargetSection: Int? = nil
    @State private var pendingDrop: PendingDragDrop? = nil
    @State private var pendingEmptyAdd: EmptySlotTarget? = nil
    @State private var editingCourseTarget: CourseEditTarget? = nil
    @State private var showPeriodEditor: Bool = false

    private let weekdayLabels = ["一", "二", "三", "四", "五", "六", "日"]
    private let haptic = UISelectionFeedbackGenerator()
    private let impactHaptic = UIImpactFeedbackGenerator(style: .medium)

    private var hasWallpaper: Bool {
        viewModel.appBackgroundImage != nil
    }

    private var showTodayButton: Bool {
        !Calendar.current.isDateInToday(viewModel.selectedDate) || !viewModel.isViewingCurrentWeek
    }

    var body: some View {
        VStack(spacing: 0) {
            unifiedStickyHeader

            if viewModel.isSyncing {
                syncProgressBanner
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            if viewModel.isWeekGridView {
                pagedWeekGridView
            } else {
                pagedDayListView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(item: $selectedEvent) { event in
            CourseDetailSheet(event: event, viewModel: viewModel)
        }
        .sheet(item: $pendingEmptyAdd) { slot in
            AddCustomCourseSheet(target: slot, viewModel: viewModel)
        }
        .sheet(item: $editingCourseTarget) { target in
            EditCourseSheet(target: target, viewModel: viewModel)
        }
        .sheet(isPresented: $showPeriodEditor) {
            PeriodTimetableEditorSheet(viewModel: viewModel)
        }
        .confirmationDialog(
            pendingDrop.map { "调整「\($0.event.title)」上课时间" } ?? "调整上课时间",
            isPresented: Binding(
                get: { pendingDrop != nil },
                set: { if !$0 { pendingDrop = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let drop = pendingDrop {
                Button("仅第 \(drop.week) 周临时调课") {
                    viewModel.rescheduleCourse(
                        drop.event,
                        toDayOfWeek: drop.targetDay,
                        startSection: drop.targetSection,
                        scope: .singleWeek,
                        targetWeek: drop.week
                    )
                    pendingDrop = nil
                }
                Button("修改该课程全部周次") {
                    viewModel.rescheduleCourse(
                        drop.event,
                        toDayOfWeek: drop.targetDay,
                        startSection: drop.targetSection,
                        scope: .allWeeks,
                        targetWeek: drop.week
                    )
                    pendingDrop = nil
                }
                Button("取消", role: .cancel) {
                    pendingDrop = nil
                }
            }
        } message: {
            if let drop = pendingDrop {
                let dayName = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"][min(max(drop.targetDay - 1, 0), 6)]
                Text("目标位置：\(dayName) 第 \(drop.targetSection) 节起")
            }
        }
        .onAppear {
            syncPagingStateFromViewModel()
        }
        .onChange(of: viewModel.selectedDate) { newDate in
            guard !isSyncingSelection else { return }
            isSyncingSelection = true
            let w = min(max(viewModel.activeSchedule.weekNumber(at: newDate), 1), viewModel.totalSemesterWeeks)
            let d = viewModel.dayOffset(for: newDate)
            if pagedWeek != w { pagedWeek = w }
            if pagedDayOffset != d { pagedDayOffset = d }
            isSyncingSelection = false
        }
        .onChange(of: pagedWeek) { newWeek in
            guard !isSyncingSelection else { return }
            isSyncingSelection = true
            haptic.selectionChanged()
            viewModel.selectWeekPreservingWeekday(newWeek)
            pagedDayOffset = viewModel.dayOffset(for: viewModel.selectedDate)
            isSyncingSelection = false
        }
        .onChange(of: pagedDayOffset) { newOffset in
            guard !isSyncingSelection else { return }
            isSyncingSelection = true
            let targetDate = viewModel.date(forDayOffset: newOffset)
            viewModel.selectedDate = targetDate
            let w = min(max(viewModel.activeSchedule.weekNumber(at: targetDate), 1), viewModel.totalSemesterWeeks)
            if pagedWeek != w {
                pagedWeek = w
            }
            isSyncingSelection = false
        }
    }

    private func syncPagingStateFromViewModel() {
        isSyncingSelection = true
        pagedWeek = min(max(viewModel.selectedWeekNumber, 1), viewModel.totalSemesterWeeks)
        pagedDayOffset = viewModel.dayOffset(for: viewModel.selectedDate)
        isSyncingSelection = false
    }

    // MARK: - Unified Sticky Header (Top Bar + Left-Aligned Week Row + Paged Weekday Strip)

    private var unifiedStickyHeader: some View {
        VStack(spacing: 0) {
            customTopBar
                .padding(.horizontal, 16)
                .padding(.top, 6)

            weekControlRow
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, viewModel.isWeekGridView ? 10 : 8)

            if !viewModel.isWeekGridView {
                TabView(selection: $pagedWeek) {
                    ForEach(1...viewModel.totalSemesterWeeks, id: \.self) { weekNum in
                        weekdayStripRow(forWeek: weekNum)
                            .padding(.horizontal, 12)
                            .tag(weekNum)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 62)
                .padding(.bottom, 8)
            }

            Rectangle()
                .fill(Color(uiColor: .separator).opacity(0.45))
                .frame(height: 0.5)
        }
        .background {
            if hasWallpaper {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea(edges: .top)
            } else {
                Color(uiColor: .secondarySystemGroupedBackground)
                    .ignoresSafeArea(edges: .top)
            }
        }
    }

    // MARK: - Enlarged Top Action Bar (>=44x44pt Hit Areas)

    private var customTopBar: some View {
        ZStack {
            if viewModel.hasPartnerSchedule {
                Button {
                    haptic.selectionChanged()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        viewModel.viewingPartnerSchedule.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(viewModel.viewingPartnerSchedule ? "Ta 的课表" : "我的课表")
                            .font(.system(size: 16, weight: .semibold))
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(uiColor: .secondarySystemFill)))
                }
                .buttonStyle(.plain)
            } else {
                Text("课表")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
            }

            HStack {
                // Left View Toggle Icon Button (36x36pt circle, 44x44pt hit area)
                Button {
                    haptic.selectionChanged()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        viewModel.isWeekGridView.toggle()
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                            .frame(width: 36, height: 36)
                        Image(systemName: viewModel.isWeekGridView ? "list.bullet" : "square.grid.2x2")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viewModel.isWeekGridView ? "切换为日列表" : "切换为周网格")

                Spacer()

                // Right Refresh & Account Circular Buttons (19-20pt icon inside 36x36pt circle, 44x44pt hit target)
                HStack(spacing: 6) {
                    Button {
                        if viewModel.credentials.hasActiveToken {
                            viewModel.synchronizeNow()
                        } else {
                            showLoginSheet = true
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                                .frame(width: 36, height: 36)
                            if viewModel.isSyncing {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 19, weight: .medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSyncing)

                    Button {
                        showLoginSheet = true
                    } label: {
                        ZStack {
                            Circle()
                                .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                                .frame(width: 36, height: 36)
                            Image(systemName: viewModel.credentials.hasActiveToken ? "person.crop.circle.fill" : "person.crop.circle")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 46)
    }

    // MARK: - Left-Aligned Week Row + Dynamic Today Pill

    private var weekControlRow: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("第 \(viewModel.selectedWeekNumber) 周")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.primary)
                    if viewModel.isViewingCurrentWeek {
                        Text("本周")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    }
                }
                Text(subtitleDateText)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer(minLength: 6)

            HStack(spacing: 6) {
                if showTodayButton {
                    Button {
                        haptic.selectionChanged()
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                            viewModel.jumpToToday()
                        }
                    } label: {
                        Text("今天")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.accentColor))
                    }
                    .buttonStyle(.plain)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }

                Button {
                    haptic.selectionChanged()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        viewModel.shiftWeek(by: -1)
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(uiColor: .tertiarySystemFill)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    haptic.selectionChanged()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        viewModel.shiftWeek(by: 1)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(uiColor: .tertiarySystemFill)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: showTodayButton)
        }
    }

    private var subtitleDateText: String {
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        let base = f.string(from: viewModel.selectedDate)
        if viewModel.isDemoSchedule && !viewModel.viewingPartnerSchedule {
            return "\(base) · 未同步课表（点击右上角登录）"
        }
        return viewModel.activeSchedule.semesterCode.isEmpty ? base : "\(base) · \(viewModel.activeSchedule.semesterCode)"
    }

    // MARK: - Single Week Strip (Inside Paged TabView)

    private func weekdayStripRow(forWeek weekNum: Int) -> some View {
        let days = viewModel.weekDays(forWeekNumber: weekNum)
        let cal = Calendar.current
        return HStack(spacing: 4) {
            ForEach(0..<days.count, id: \.self) { idx in
                let date = days[idx]
                let isSelected = cal.isDate(date, inSameDayAs: viewModel.selectedDate)
                let isToday = cal.isDateInToday(date)
                let hasCourses = !viewModel.events(on: date).isEmpty
                Button {
                    haptic.selectionChanged()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                        viewModel.selectedDate = date
                    }
                } label: {
                    VStack(spacing: 4) {
                        Text(weekdayLabels[idx])
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(isSelected ? .white : .secondary)
                        Text("\(cal.component(.day, from: date))")
                            .font(.system(size: 15, weight: isSelected || isToday ? .bold : .medium))
                            .foregroundStyle(isSelected ? .white : (isToday ? Color.accentColor : .primary))
                        Circle()
                            .fill(hasCourses ? (isSelected ? Color.white : Color.accentColor) : Color.clear)
                            .frame(width: 4, height: 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.accentColor)
                                .matchedGeometryEffect(id: "SelectedWeekdayPill", in: weekdayNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var syncProgressBanner: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(viewModel.syncProgress.isEmpty ? "正在同步..." : viewModel.syncProgress)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            if !hasWallpaper {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            }
        }
        .adaptiveGlass(
            in: RoundedRectangle(cornerRadius: 14, style: .continuous),
            enabled: viewModel.liquidGlassEnabled && hasWallpaper
        )
    }

    // MARK: - Native Horizontal Paging Day View + Next-Day Preview

    private var pagedDayListView: some View {
        let totalDays = viewModel.totalSemesterWeeks * 7
        return TabView(selection: $pagedDayOffset) {
            ForEach(0..<totalDays, id: \.self) { offset in
                dayContentPage(for: viewModel.date(forDayOffset: offset))
                    .tag(offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private func dayContentPage(for date: Date) -> some View {
        let cal = Calendar.current
        let dayEvents = viewModel.events(on: date)
        let isToday = cal.isDateInToday(date)
        let now = Date()
        let remainingToday = dayEvents.filter { $0.end > now }
        let shouldShowNextDayPreview = isToday && remainingToday.isEmpty
        let tomorrowDate = cal.date(byAdding: .day, value: 1, to: date) ?? date
        let tomorrowEvents = shouldShowNextDayPreview ? viewModel.events(on: tomorrowDate) : []

        return ScrollView {
            VStack(spacing: 10) {
                if dayEvents.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "sun.max")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary)
                        Text(isToday ? "今日无课，好好休息" : "这一天没有排课")
                            .font(.system(size: 15, weight: .semibold))
                        Text("左右滑动即可翻看前一天或后一天安排")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34)
                    .background {
                        if !hasWallpaper {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        }
                    }
                    .adaptiveGlass(
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous),
                        enabled: viewModel.liquidGlassEnabled && hasWallpaper
                    )
                } else {
                    let pageWeek = max(1, viewModel.activeSchedule.weekNumber(at: date))
                    ForEach(dayEvents) { event in
                        dayCourseCard(event, dimmed: isToday && event.end <= now)
                            .onTapGesture {
                                selectedEvent = event
                            }
                            .contextMenu {
                                if !viewModel.viewingPartnerSchedule {
                                    dayCourseContextMenu(event: event, week: pageWeek)
                                }
                            }
                    }
                }

                // Next-Day Preview (次日预告) when today's classes have ended or today is free
                if shouldShowNextDayPreview {
                    nextDayPreviewSection(tomorrowDate: tomorrowDate, tomorrowEvents: tomorrowEvents)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 86)
        }
        .refreshable {
            if viewModel.credentials.hasActiveToken {
                viewModel.synchronizeNow()
            } else {
                showLoginSheet = true
            }
        }
    }

    private func nextDayPreviewSection(tomorrowDate: Date, tomorrowEvents: [CourseEvent]) -> some View {
        let f = DateFormatter()
        f.dateFormat = "M月d日"
        let cal = Calendar.current
        let rawW = cal.component(.weekday, from: tomorrowDate)
        let isoIdx = (rawW == 1 ? 7 : rawW - 1) - 1
        let weekdayStr = weekdayLabels.indices.contains(isoIdx) ? "周\(weekdayLabels[isoIdx])" : ""

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                    Text("明日预告 · \(f.string(from: tomorrowDate)) \(weekdayStr)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)
                }
                Spacer()
                Text(tomorrowEvents.isEmpty ? "明日无课" : "共 \(tomorrowEvents.count) 节")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            if tomorrowEvents.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "moon.stars")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.accentColor)
                    Text("明天没有排课，可以安心睡个懒觉。")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(14)
                .background {
                    if !hasWallpaper {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    }
                }
                .adaptiveGlass(
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous),
                    enabled: viewModel.liquidGlassEnabled && hasWallpaper
                )
            } else {
                ForEach(tomorrowEvents) { event in
                    dayCourseCard(event, dimmed: false)
                        .onTapGesture {
                            selectedEvent = event
                        }
                }
            }
        }
    }

    @ViewBuilder
    private func dayCourseContextMenu(event: CourseEvent, week: Int) -> some View {
        Button {
            editingCourseTarget = CourseEditTarget(event: event, week: week, mode: .metadata)
        } label: {
            Label("编辑简称与教室", systemImage: "pencil")
        }

        Menu {
            Button("恢复自动配色") {
                viewModel.editCourseColor(event, colorIndex: nil)
            }
            ForEach(0..<8, id: \.self) { idx in
                let colorNames = ["海蓝", "翠绿", "暖橙", "丁香紫", "绯红", "天青", "靛蓝", "薄荷青"]
                Button(colorNames[idx]) {
                    viewModel.editCourseColor(event, colorIndex: idx)
                }
            }
        } label: {
            Label("更换卡片配色", systemImage: "paintpalette")
        }

        Button {
            editingCourseTarget = CourseEditTarget(event: event, week: week, mode: .time)
        } label: {
            Label("调整上课时间", systemImage: "clock.arrow.2.circlepath")
        }

        Divider()

        if !event.rule.isCustom || event.rule.weeks.count > 1 {
            Button {
                viewModel.skipCourse(event, scope: .singleWeek, targetWeek: week)
            } label: {
                Label("仅第 \(week) 周停课", systemImage: "calendar.badge.minus")
            }

            Button {
                viewModel.skipCourse(event, scope: .fromWeek, targetWeek: week)
            } label: {
                Label("从第 \(week) 周起不再显示（结课）", systemImage: "calendar.badge.exclamationmark")
            }
        }

        Button(role: .destructive) {
            viewModel.skipCourse(event, scope: .allWeeks, targetWeek: nil)
        } label: {
            Label(event.rule.isCustom ? "删除自定义日程" : "彻底隐藏整门课", systemImage: "eye.slash")
        }

        if viewModel.hasOverride(for: event) && !event.rule.isCustom {
            Divider()
            Button {
                viewModel.restoreCourseToDefault(event)
            } label: {
                Label("恢复教务默认", systemImage: "arrow.uturn.backward")
            }
        }
    }

    private func dayCourseCard(_ event: CourseEvent, dimmed: Bool) -> some View {
        let isDark = colorScheme == .dark
        let accent = CoursePalette.accentColor(
            for: event.title,
            theme: viewModel.courseColorTheme,
            isDark: isDark,
            colorIndexOverride: event.rule.colorIndexOverride
        )
        let resolvedNote = viewModel.notes.resolve(for: event)

        return HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(accent)
                .frame(width: 4)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(event.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Spacer()
                    Text(event.sectionLabel)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(accent.opacity(0.14)))
                }

                HStack(spacing: 12) {
                    Text(event.timeRangeLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    if !event.room.isEmpty {
                        Text(event.room)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if !event.teacher.isEmpty {
                        Text(event.teacher)
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                if let note = resolvedNote {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 11))
                            .foregroundStyle(accent)
                        Text(note.text)
                            .font(.system(size: 12))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(dimmed ? 0.58 : 1.0)
        .background {
            if !hasWallpaper {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            }
        }
        .adaptiveGlass(
            in: RoundedRectangle(cornerRadius: 18, style: .continuous),
            enabled: viewModel.liquidGlassEnabled && hasWallpaper
        )
    }

    // MARK: - Native Horizontal Paging Week Grid View

    private var pagedWeekGridView: some View {
        TabView(selection: $pagedWeek) {
            ForEach(1...viewModel.totalSemesterWeeks, id: \.self) { weekNum in
                singleWeekGridPage(forWeek: weekNum)
                    .tag(weekNum)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private func singleWeekGridPage(forWeek weekNum: Int) -> some View {
        let days = viewModel.weekDays(forWeekNumber: weekNum)
        let cal = Calendar.current
        let totalSections = viewModel.maxDisplaySection
        let timeColWidth: CGFloat = 38
        let horizontalMargin: CGFloat = 4
        let isDark = colorScheme == .dark
        let bottomBarClearance: CGFloat = 78

        return VStack(spacing: 2) {
            HStack(spacing: 1) {
                Button {
                    showPeriodEditor = true
                } label: {
                    VStack(spacing: 1) {
                        Text("节次")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Text("时间")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: timeColWidth, height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ForEach(0..<days.count, id: \.self) { idx in
                    let d = days[idx]
                    let isToday = cal.isDateInToday(d)
                    VStack(spacing: 1) {
                        Text(weekdayLabels[idx])
                            .font(.system(size: 11, weight: isToday ? .bold : .medium))
                            .foregroundStyle(isToday ? Color.accentColor : .secondary)
                        Text("\(cal.component(.day, from: d))")
                            .font(.system(size: 10.5, weight: isToday ? .bold : .regular))
                            .foregroundStyle(isToday ? Color.accentColor : .primary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isToday ? Color.accentColor.opacity(0.13) : Color.clear)
                    )
                }
            }
            .padding(.horizontal, horizontalMargin)
            .padding(.top, 4)

            GeometryReader { outerGeo in
                let usableHeight = max(360, outerGeo.size.height - bottomBarClearance)
                let rowHeight = max(38, floor(usableHeight / CGFloat(totalSections)))
                let gridHeight = CGFloat(totalSections) * rowHeight
                let dayColWidth = max(20, (outerGeo.size.width - timeColWidth - horizontalMargin * 2) / 7.0)
                let needsScroll = gridHeight > usableHeight + 1

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ZStack(alignment: .topLeading) {
                            // Gridlines & Time Column (tap time column to customize period times)
                            VStack(spacing: 0) {
                                ForEach(1...totalSections, id: \.self) { sec in
                                    let period = viewModel.activeSchedule.periods[sec] ?? PeriodTime.defaultCollegePeriods[sec]
                                    HStack(spacing: 0) {
                                        Button {
                                            showPeriodEditor = true
                                        } label: {
                                            VStack(spacing: 0.5) {
                                                Text("\(sec)")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(.primary)
                                                if let p = period, p.startMinutes >= 0 {
                                                    Text(p.startText)
                                                        .font(.system(size: 7.5, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                        .minimumScaleFactor(0.75)
                                                    if p.endMinutes > p.startMinutes {
                                                        Text(p.endText)
                                                            .font(.system(size: 7.5))
                                                            .foregroundStyle(.secondary.opacity(0.78))
                                                            .lineLimit(1)
                                                            .minimumScaleFactor(0.75)
                                                    }
                                                }
                                            }
                                            .frame(width: timeColWidth, height: rowHeight)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Rectangle()
                                            .fill(Color(uiColor: .separator).opacity(0.28))
                                            .frame(height: 0.5)
                                            .frame(maxWidth: .infinity, maxHeight: rowHeight, alignment: .top)
                                    }
                                }
                            }

                            // Interactive Empty Cells (Long-press to add custom schedule)
                            if !viewModel.viewingPartnerSchedule {
                                ForEach(0..<7, id: \.self) { dayIdx in
                                    ForEach(1...totalSections, id: \.self) { sec in
                                        Color.clear
                                            .contentShape(Rectangle())
                                            .frame(width: dayColWidth, height: rowHeight)
                                            .offset(
                                                x: timeColWidth + CGFloat(dayIdx) * dayColWidth,
                                                y: CGFloat(sec - 1) * rowHeight
                                            )
                                            .onLongPressGesture(minimumDuration: 0.42) {
                                                impactHaptic.impactOccurred()
                                                pendingEmptyAdd = EmptySlotTarget(
                                                    week: weekNum,
                                                    dayOfWeek: dayIdx + 1,
                                                    startSection: sec
                                                )
                                            }
                                    }
                                }
                            }

                            // Dashed Snap Drop Highlight while Dragging
                            if let dragged = draggingEvent,
                               draggingWeek == weekNum,
                               let tDay = dropTargetDay,
                               let tSec = dropTargetSection {
                                let span = max(1, dragged.endSection - dragged.startSection + 1)
                                let clampedSpan = min(span, totalSections - tSec + 1)
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.12))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .stroke(
                                                Color.accentColor,
                                                style: StrokeStyle(lineWidth: 2, dash: [5, 3])
                                            )
                                    )
                                    .frame(
                                        width: max(16, dayColWidth - 3),
                                        height: max(20, CGFloat(clampedSpan) * rowHeight - 3)
                                    )
                                    .offset(
                                        x: timeColWidth + CGFloat(tDay - 1) * dayColWidth + 1.5,
                                        y: CGFloat(tSec - 1) * rowHeight + 1.5
                                    )
                                    .allowsHitTesting(false)
                            }

                            // Course Blocks (Tap for Detail, Long-Press + Drag to Reschedule)
                            ForEach(0..<days.count, id: \.self) { dayIdx in
                                let dayEvents = viewModel.events(on: days[dayIdx])
                                ForEach(dayEvents) { event in
                                    let startIdx = max(1, event.startSection)
                                    let span = max(1, event.endSection - startIdx + 1)
                                    let yOffset = CGFloat(startIdx - 1) * rowHeight + 1.5
                                    let blockHeight = CGFloat(span) * rowHeight - 3
                                    let xOffset = timeColWidth + CGFloat(dayIdx) * dayColWidth + 1.5
                                    let isBeingDragged = draggingEvent?.id == event.id && draggingWeek == weekNum
                                    let accent = CoursePalette.accentColor(
                                        for: event.title,
                                        theme: viewModel.courseColorTheme,
                                        isDark: isDark,
                                        colorIndexOverride: event.rule.colorIndexOverride
                                    )
                                    let tint = CoursePalette.cardTintColor(
                                        for: event.title,
                                        theme: viewModel.courseColorTheme,
                                        isDark: isDark,
                                        colorIndexOverride: event.rule.colorIndexOverride
                                    )
                                    let hasNote = viewModel.notes.resolve(for: event) != nil

                                    let titleMaxLines = max(1, Int((blockHeight - 10) / 12.5))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(event.title)
                                            .font(.system(size: 10.5, weight: .bold))
                                            .foregroundStyle(accent)
                                            .lineLimit(titleMaxLines)
                                            .minimumScaleFactor(0.85)
                                            .layoutPriority(0)
                                        if !event.room.isEmpty {
                                            Text(event.room)
                                                .font(.system(size: 9))
                                                .foregroundStyle(.primary.opacity(0.8))
                                                .lineLimit(nil)
                                                .minimumScaleFactor(0.85)
                                                .fixedSize(horizontal: false, vertical: true)
                                                .layoutPriority(1)
                                        }
                                        Spacer(minLength: 0)
                                        if hasNote || event.rule.isLocallyModified {
                                            HStack(spacing: 3) {
                                                if hasNote {
                                                    Circle()
                                                        .fill(accent)
                                                        .frame(width: 4, height: 4)
                                                }
                                                if event.rule.isLocallyModified {
                                                    Image(systemName: "pencil")
                                                        .font(.system(size: 7, weight: .bold))
                                                        .foregroundStyle(accent.opacity(0.8))
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 3.5)
                                    .padding(.vertical, 3.5)
                                    .frame(width: max(16, dayColWidth - 3), height: max(20, blockHeight), alignment: .topLeading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(tint)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(accent.opacity(isBeingDragged ? 0.85 : 0.32), lineWidth: isBeingDragged ? 1.5 : 0.7)
                                    )
                                    .overlay(
                                        CourseBlockInteractionOverlay(
                                            isDragEnabled: !viewModel.viewingPartnerSchedule,
                                            onTap: {
                                                if draggingEvent == nil {
                                                    selectedEvent = event
                                                }
                                            },
                                            onDragBegan: {
                                                impactHaptic.impactOccurred()
                                                withAnimation(.spring(response: 0.22, dampingFraction: 0.8)) {
                                                    draggingEvent = event
                                                    draggingWeek = weekNum
                                                    dragTranslation = .zero
                                                }
                                            },
                                            onDragChanged: { t in
                                                dragTranslation = t
                                                let centerX = (xOffset + t.width) + dayColWidth / 2 - timeColWidth
                                                let centerY = (yOffset + t.height) + rowHeight / 2
                                                let computedDay = min(max(Int(floor(centerX / dayColWidth)) + 1, 1), 7)
                                                let computedSec = min(max(Int(floor(centerY / rowHeight)) + 1, 1), totalSections)
                                                if dropTargetDay != computedDay || dropTargetSection != computedSec {
                                                    haptic.selectionChanged()
                                                    dropTargetDay = computedDay
                                                    dropTargetSection = computedSec
                                                }
                                            },
                                            onDragEnded: {
                                                let finalDay = dropTargetDay
                                                let finalSec = dropTargetSection
                                                let wasDragging = draggingEvent?.id == event.id
                                                withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                                                    draggingEvent = nil
                                                    dragTranslation = .zero
                                                    dropTargetDay = nil
                                                    dropTargetSection = nil
                                                }
                                                if wasDragging, let tDay = finalDay, let tSec = finalSec,
                                                   (tDay != (dayIdx + 1) || tSec != startIdx) {
                                                    pendingDrop = PendingDragDrop(
                                                        event: event,
                                                        week: weekNum,
                                                        targetDay: tDay,
                                                        targetSection: tSec
                                                    )
                                                }
                                            }
                                        )
                                    )
                                    .scaleEffect(isBeingDragged ? 1.06 : 1.0)
                                    .opacity(isBeingDragged ? 0.84 : 1.0)
                                    .zIndex(isBeingDragged ? 50 : 1)
                                    .offset(
                                        x: xOffset + (isBeingDragged ? dragTranslation.width : 0),
                                        y: yOffset + (isBeingDragged ? dragTranslation.height : 0)
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, horizontalMargin)
                        .frame(height: gridHeight)

                        Color.clear
                            .frame(height: bottomBarClearance)
                    }
                }
                .scrollDisabled(draggingEvent != nil || !needsScroll)
            }
        }
    }
}

// MARK: - Course Detail & Notes Sheet

private struct CourseDetailSheet: View {
    let event: CourseEvent
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var noteScope: NoteScope = .session
    @State private var noteDraft: String = ""
    @State private var showDeleteDialog: Bool = false

    private var eventWeek: Int {
        max(1, viewModel.activeSchedule.weekNumber(at: event.start))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(event.title)
                                .font(.system(size: 20, weight: .bold))
                            Spacer()
                            if viewModel.viewingPartnerSchedule {
                                Text("Ta 的课程")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.pink)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.pink.opacity(0.14)))
                            }
                        }
                        detailRow(icon: "clock", text: "\(event.sectionLabel) · \(event.timeRangeLabel)")
                        if !event.room.isEmpty {
                            detailRow(icon: "mappin.and.ellipse", text: event.room)
                        }
                        if !event.teacher.isEmpty {
                            detailRow(icon: "person", text: event.teacher)
                        }
                        let weeksText = event.rule.weeks.map(String.init).joined(separator: ", ")
                        detailRow(icon: "calendar", text: "上课周次：第 \(weeksText) 周")

                        if !viewModel.viewingPartnerSchedule {
                            Divider()
                                .padding(.vertical, 2)
                            HStack(spacing: 10) {
                                Button(role: .destructive) {
                                    showDeleteDialog = true
                                } label: {
                                    Label(
                                        event.rule.isCustom ? "删除日程" : "删除 / 停课",
                                        systemImage: "trash"
                                    )
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color.red.opacity(0.10))
                                    )
                                }
                                .buttonStyle(.plain)

                                if viewModel.hasOverride(for: event) && !event.rule.isCustom {
                                    Button {
                                        viewModel.restoreCourseToDefault(event)
                                        dismiss()
                                    } label: {
                                        Label("恢复教务默认", systemImage: "arrow.uturn.backward")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 9)
                                            .background(
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .fill(Color.accentColor.opacity(0.12))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Text("课程笔记（独立存储，同步不覆盖）")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)

                        HStack(spacing: 4) {
                            ForEach(NoteScope.allCases, id: \.self) { scope in
                                let selected = noteScope == scope
                                Button {
                                    noteScope = scope
                                    loadDraft(for: scope)
                                } label: {
                                    Text(scope.label)
                                        .font(.system(size: 13, weight: selected ? .semibold : .medium))
                                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 7)
                                        .background {
                                            if selected {
                                                Capsule().fill(Color.accentColor.opacity(0.15))
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(3)
                        .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))

                        TextEditor(text: $noteDraft)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(height: 120)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(uiColor: .tertiarySystemFill))
                            )

                        HStack(spacing: 12) {
                            Button {
                                viewModel.deleteNote(for: event, scope: noteScope)
                                noteDraft = ""
                            } label: {
                                Text("清空")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.red)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color.red.opacity(0.10))
                                    )
                            }

                            Button {
                                viewModel.saveNote(for: event, scope: noteScope, text: noteDraft)
                                dismiss()
                            } label: {
                                Text("保存笔记")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color.accentColor)
                                    )
                            }
                        }
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("课程详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                loadDraft(for: noteScope)
            }
            .confirmationDialog(
                event.rule.isCustom ? "删除日程" : "删除 / 停课",
                isPresented: $showDeleteDialog,
                titleVisibility: .visible
            ) {
                if !event.rule.isCustom || event.rule.weeks.count > 1 {
                    Button("仅删除第 \(eventWeek) 周（本周停课）") {
                        viewModel.skipCourse(event, scope: .singleWeek, targetWeek: eventWeek)
                        dismiss()
                    }
                    Button("从第 \(eventWeek) 周起不再显示（结课）", role: .destructive) {
                        viewModel.skipCourse(event, scope: .fromWeek, targetWeek: eventWeek)
                        dismiss()
                    }
                }
                Button(event.rule.isCustom ? "删除整条自建日程" : "彻底隐藏整门课（全部周次）", role: .destructive) {
                    viewModel.skipCourse(event, scope: .allWeeks, targetWeek: nil)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                if event.rule.isCustom {
                    Text("\(event.title) · 第 \(eventWeek) 周")
                } else {
                    Text("\(event.title) · 第 \(eventWeek) 周\n删除后教务同步不会恢复，可在「设置 → 课表与数据 → 手动调整管理」随时还原。")
                }
            }
        }
    }

    private func detailRow(icon: String, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(.primary)
        }
    }

    private func loadDraft(for scope: NoteScope) {
        switch scope {
        case .session:
            noteDraft = viewModel.notes.sessionNote(for: event)
        case .course:
            noteDraft = viewModel.notes.courseNote(for: event)
        }
    }
}

private struct PendingDragDrop {
    let event: CourseEvent
    let week: Int
    let targetDay: Int
    let targetSection: Int
}

/// UIKit gesture bridge for week-grid course blocks:
/// Uses `UILongPressGestureRecognizer` (no Pan/DragGesture) so horizontal swipes starting on a course
/// block pass immediately to `TabView(.page)` with zero lag, while holding still 0.35s lifts and drags.
private struct CourseBlockInteractionOverlay: UIViewRepresentable {
    let isDragEnabled: Bool
    let onTap: () -> Void
    let onDragBegan: () -> Void
    let onDragChanged: (CGSize) -> Void
    let onDragEnded: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:)))
        longPress.minimumPressDuration = 0.35
        longPress.allowableMovement = 8
        longPress.cancelsTouchesInView = false
        longPress.delegate = context.coordinator
        view.addGestureRecognizer(longPress)
        context.coordinator.longPress = longPress

        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.longPress?.isEnabled = isDragEnabled
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: CourseBlockInteractionOverlay
        weak var longPress: UILongPressGestureRecognizer?
        private var startPointInWindow: CGPoint?

        init(_ parent: CourseBlockInteractionOverlay) {
            self.parent = parent
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // Once long-press drag has begun, block scroll/page gestures so dragging stays smooth
            if gestureRecognizer === longPress,
               (gestureRecognizer.state == .began || gestureRecognizer.state == .changed) {
                return false
            }
            return true
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            if recognizer.state == .ended {
                parent.onTap()
            }
        }

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard parent.isDragEnabled else { return }
            let loc = recognizer.location(in: nil)
            switch recognizer.state {
            case .began:
                startPointInWindow = loc
                parent.onDragBegan()
            case .changed:
                guard let start = startPointInWindow else { return }
                let dx = loc.x - start.x
                let dy = loc.y - start.y
                parent.onDragChanged(CGSize(width: dx, height: dy))
            case .ended, .cancelled, .failed:
                if startPointInWindow != nil {
                    startPointInWindow = nil
                    parent.onDragEnded()
                }
            default:
                break
            }
        }
    }
}
