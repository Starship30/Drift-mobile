import SwiftUI
import UIKit

struct ExamsTabView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var segmentNS
    @State private var subTab: Int = 0 // 0 = 考试倒计时, 1 = 成绩总览
    @State private var selectedSemesterId: String? = nil // nil = 全部学期
    @State private var expandedLessonIds: Set<String> = []
    @State private var showEndedExams: Bool = true
    @State private var showAddExamSheet: Bool = false
    private let haptic = UISelectionFeedbackGenerator()

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        VStack(spacing: 10) {
            customTopBar
                .padding(.horizontal, 16)

            capsuleSegmentBar
                .padding(.horizontal, 16)

            Group {
                if subTab == 0 {
                    examsScrollContent
                        .transition(.opacity)
                } else {
                    gradesScrollContent
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.22), value: subTab)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showAddExamSheet) {
            AddExamSheet(viewModel: viewModel)
        }
    }

    // MARK: - Unified Top Bar (Enlarged >=44x44pt Hit Areas)

    private var customTopBar: some View {
        ZStack {
            Text("学业")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            HStack {
                if subTab == 0 {
                    Button {
                        showAddExamSheet = true
                    } label: {
                        ZStack {
                            Circle()
                                .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                                .frame(width: 36, height: 36)
                            Image(systemName: "plus")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        viewModel.gradeHideScores.toggle()
                    } label: {
                        ZStack {
                            Circle()
                                .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                                .frame(width: 36, height: 36)
                            Image(systemName: viewModel.gradeHideScores ? "eye.slash" : "eye")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()
                Button(action: {
                    if viewModel.credentials.hasActiveToken {
                        viewModel.syncAcademicNow()
                    } else {
                        showLoginSheet = true
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                            .frame(width: 36, height: 36)
                        if viewModel.isSyncingAcademic {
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
                .disabled(viewModel.isSyncingAcademic)
            }
        }
        .frame(height: 46)
    }

    // MARK: - Capsule Segmented Switcher (Larger + Smooth Sliding Pill)

    private var capsuleSegmentBar: some View {
        HStack(spacing: 4) {
            segmentButton(title: "考试倒计时", index: 0)
            segmentButton(title: "成绩总览", index: 1)
        }
        .padding(4)
        .adaptiveGlass(in: Capsule(), enabled: viewModel.liquidGlassEnabled, interactive: true)
    }

    private func segmentButton(title: String, index: Int) -> some View {
        let selected = subTab == index
        return Button(action: {
            guard subTab != index else { return }
            haptic.selectionChanged()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
                subTab = index
            }
        }) {
            Text(title)
                .font(.system(size: 15, weight: selected ? .semibold : .medium))
                .foregroundColor(selected ? Color.accentColor : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background {
                    if selected {
                        Capsule()
                            .fill(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.18)
                                    : Color.black.opacity(0.075)
                            )
                            .matchedGeometryEffect(id: "academicSegmentPill", in: segmentNS)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(PlainButtonStyle())
    }

    // MARK: - Exams Countdown List

    private var examsScrollContent: some View {
        let upcoming = viewModel.exams.upcoming()
        let ended = viewModel.exams.ended()

        return ScrollView {
            VStack(spacing: 12) {
                if upcoming.isEmpty && ended.isEmpty {
                    emptyCard(
                        icon: "calendar",
                        title: "暂无考试安排",
                        subtitle: viewModel.credentials.hasActiveToken
                            ? "点击右上角刷新，同步教务最新考试安排"
                            : "登录校园账号后自动拉取考试日程与考场座位"
                    )
                } else {
                    if upcoming.isEmpty {
                        emptyCard(
                            icon: "checkmark.seal",
                            title: "近期没有待考科目",
                            subtitle: "本学期已安排的考试均已结束"
                        )
                    } else {
                        ForEach(upcoming) { exam in
                            examCard(exam, isEnded: false)
                        }
                    }

                    if !ended.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showEndedExams.toggle()
                            }
                        }) {
                            HStack {
                                Text("已结束考试（\(ended.count)）")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Image(systemName: showEndedExams ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 6)
                            .padding(.top, 6)
                        }
                        .buttonStyle(PlainButtonStyle())

                        if showEndedExams {
                            ForEach(ended) { exam in
                                examCard(exam, isEnded: true)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 110)
        }
        .refreshable {
            if viewModel.credentials.hasActiveToken {
                viewModel.syncAcademicNow()
            } else {
                showLoginSheet = true
            }
        }
    }

    private func examCard(_ exam: ExamItem, isEnded: Bool) -> some View {
        let days = exam.daysRemaining()
        let urgent = !isEnded && (days ?? 99) <= 3

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(exam.courseName)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                    Text(exam.examTypeName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(isEnded ? .secondary : Color.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill((isEnded ? Color.secondary : Color.accentColor).opacity(0.14))
                        )
                }

                HStack(spacing: 10) {
                    Text(exam.date.isEmpty ? "日期待定" : exam.date)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                    Text(exam.timeRangeLabel)
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }

                if !exam.displayPlaceName.isEmpty || !exam.seatNo.isEmpty {
                    HStack(spacing: 8) {
                        if !exam.displayPlaceName.isEmpty {
                            Text(exam.displayPlaceName)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        if !exam.seatNo.isEmpty {
                            Text("座位 \(exam.seatNo)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Color.accentColor)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                        }
                    }
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 2) {
                if isEnded {
                    Text("已结束")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                } else if let d = days {
                    if d == 0 {
                        Text("今天")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.red)
                    } else {
                        Text("\(d)")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(urgent ? .orange : Color.accentColor)
                        Text("天后")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                } else {
                    Text("待定")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            .frame(minWidth: 48, alignment: .trailing)
        }
        .padding(14)
        .opacity(isEnded ? 0.55 : 1.0)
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
        .contextMenu {
            if exam.source == ExamItem.sourceManual {
                Button(role: .destructive) {
                    viewModel.deleteExam(id: exam.id)
                } label: {
                    Label("删除手动考试", systemImage: "trash")
                }
            }
        }
    }

    // MARK: - Grades Overview List

    private var gradesScrollContent: some View {
        let grades = viewModel.grades
        let activeSemester: GradeSemester? = selectedSemesterId.flatMap { sid in
            grades.semesters.first { $0.id == sid }
        }
        let displayedSemesters: [GradeSemester] = activeSemester.map { [$0] } ?? grades.semesters
        let displayedLessonsCount = activeSemester?.lessons.count ?? grades.allLessons.count
        let summaryGp = activeSemester?.displayGp ?? grades.displayTotalGp
        let summaryCredits = activeSemester?.displayCredits ?? grades.displayTotalCredits

        return ScrollView {
            VStack(spacing: 12) {
                if grades.semesters.isEmpty {
                    emptyCard(
                        icon: "doc.text",
                        title: "暂无成绩数据",
                        subtitle: viewModel.credentials.hasActiveToken
                            ? "点击右上角刷新，同步历年全部学期成绩与绩点"
                            : "登录校园账号后自动拉取全部成绩单"
                    )
                } else {
                    // Horizontal Semester Filter Pills (全部学期 / 各学期)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            semesterFilterChip(
                                title: "全部学期",
                                selected: activeSemester == nil
                            ) {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                    selectedSemesterId = nil
                                }
                            }

                            ForEach(grades.semesters) { sem in
                                semesterFilterChip(
                                    title: sem.code.isEmpty ? "学期 \(sem.id)" : sem.code,
                                    selected: activeSemester?.id == sem.id
                                ) {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                        selectedSemesterId = sem.id
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    }
                    .padding(.horizontal, -16)

                    // Dynamic GPA, Credits & Subject Count Overview Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(activeSemester?.code ?? "全部学期概览")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button {
                                viewModel.gradeHideScores.toggle()
                            } label: {
                                Image(systemName: viewModel.gradeHideScores ? "eye.slash" : "eye")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        HStack(spacing: 0) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("平均绩点")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Text(viewModel.gradeHideScores ? "•••" : summaryGp)
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(Color.accentColor)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .center, spacing: 4) {
                                Text("已修学分")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Text(viewModel.gradeHideScores ? "••" : summaryCredits)
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .center)

                            VStack(alignment: .trailing, spacing: 4) {
                                Text("科目数")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Text("\(displayedLessonsCount)")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.primary)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                    .padding(16)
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

                    ForEach(displayedSemesters) { semester in
                        VStack(alignment: .leading, spacing: 8) {
                            if activeSemester == nil {
                                HStack {
                                    Text(semester.code.isEmpty ? "学期 \(semester.id)" : semester.code)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text(
                                        viewModel.gradeHideScores
                                            ? "\(semester.lessons.count) 门"
                                            : "绩点 \(semester.displayGp) · 学分 \(semester.displayCredits)"
                                    )
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(.secondary)
                                }
                                .padding(.horizontal, 4)
                            }

                            VStack(spacing: 0) {
                                ForEach(0..<semester.lessons.count, id: \.self) { idx in
                                    let lesson = semester.lessons[idx]
                                    gradeLessonRow(lesson)
                                    if idx < semester.lessons.count - 1 {
                                        Divider().padding(.leading, 14)
                                    }
                                }
                            }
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
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 110)
        }
        .refreshable {
            if viewModel.credentials.hasActiveToken {
                viewModel.syncAcademicNow()
            } else {
                showLoginSheet = true
            }
        }
    }

    private func semesterFilterChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background {
                    if selected {
                        Capsule().fill(Color.accentColor)
                    } else if !hasWallpaper {
                        Capsule().fill(Color(uiColor: .secondarySystemGroupedBackground))
                    }
                }
                .adaptiveGlass(
                    in: Capsule(),
                    enabled: !selected && viewModel.liquidGlassEnabled && hasWallpaper,
                    interactive: true
                )
        }
        .buttonStyle(.plain)
    }

    private func gradeLessonRow(_ lesson: GradeLesson) -> some View {
        let isExpanded = expandedLessonIds.contains(lesson.id)
        let hasSub = !lesson.subGrades.isEmpty

        return VStack(alignment: .leading, spacing: 8) {
            Button(action: {
                if hasSub {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isExpanded {
                            expandedLessonIds.remove(lesson.id)
                        } else {
                            expandedLessonIds.insert(lesson.id)
                        }
                    }
                }
            }) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lesson.courseName)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Text("学分 \(lesson.creditText)")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text("绩点 \(lesson.gpText)")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            if !lesson.courseType.isEmpty {
                                Text(lesson.courseType)
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    Spacer(minLength: 6)

                    Text(viewModel.gradeHideScores ? "***" : (lesson.scoreText.isEmpty ? "--" : lesson.scoreText))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(lesson.passed ? Color.accentColor : .red)

                    if hasSub {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PlainButtonStyle())

            if isExpanded && hasSub {
                VStack(spacing: 6) {
                    ForEach(0..<lesson.subGrades.count, id: \.self) { idx in
                        let sub = lesson.subGrades[idx]
                        HStack {
                            Text(sub.type.isEmpty ? "子项成绩" : sub.type)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Spacer()
                            Text(viewModel.gradeHideScores ? "***" : (sub.scoreText.isEmpty ? "--" : sub.scoreText))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(sub.passed ? .primary : .red)
                        }
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.secondary.opacity(0.08))
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func emptyCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundColor(.secondary)
            Text(title)
                .font(.system(size: 16, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background {
            if !hasWallpaper {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            }
        }
        .adaptiveGlass(
            in: RoundedRectangle(cornerRadius: 22, style: .continuous),
            enabled: viewModel.liquidGlassEnabled && hasWallpaper
        )
    }
}

private struct AddExamSheet: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var courseName: String = ""
    @State private var examTypeName: String = "期末考试"
    @State private var date: Date = Date()
    @State private var timeStart: String = "09:00"
    @State private var timeEnd: String = "11:00"
    @State private var placeName: String = ""
    @State private var seatNo: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("考试信息") {
                    TextField("科目名称（必填）", text: $courseName)
                    TextField("考试类型（如 期末考试 / 期中）", text: $examTypeName)
                    DatePicker("考试日期", selection: $date, displayedComponents: .date)
                    HStack {
                        TextField("开始时间 (09:00)", text: $timeStart)
                        Text("–").foregroundStyle(.secondary)
                        TextField("结束时间 (11:00)", text: $timeEnd)
                    }
                }
                Section("考场与座位") {
                    TextField("考场地点（选填）", text: $placeName)
                    TextField("座位号（选填）", text: $seatNo)
                }
            }
            .navigationTitle("手动添加考试")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        viewModel.addManualExam(
                            courseName: courseName,
                            examTypeName: examTypeName,
                            date: date,
                            timeStart: timeStart,
                            timeEnd: timeEnd,
                            placeName: placeName,
                            seatNo: seatNo
                        )
                        dismiss()
                    }
                    .disabled(courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
