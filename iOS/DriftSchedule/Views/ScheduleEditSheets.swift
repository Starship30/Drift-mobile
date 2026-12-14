import SwiftUI

struct EmptySlotTarget: Identifiable {
    let id = UUID()
    let week: Int
    let dayOfWeek: Int
    let startSection: Int
}

enum CourseEditMode {
    case metadata
    case time
}

struct CourseEditTarget: Identifiable {
    let id = UUID()
    let event: CourseEvent
    let week: Int
    let mode: CourseEditMode
}

struct AddCustomCourseSheet: View {
    let target: EmptySlotTarget
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var name: String = ""
    @State private var location: String = ""
    @State private var teacher: String = ""
    @State private var dayOfWeek: Int
    @State private var startSection: Int
    @State private var endSection: Int
    @State private var repeatAllWeeks: Bool = false
    @State private var selectedColorIndex: Int? = nil

    private let weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    init(target: EmptySlotTarget, viewModel: ScheduleViewModel) {
        self.target = target
        self.viewModel = viewModel
        _dayOfWeek = State(initialValue: target.dayOfWeek)
        _startSection = State(initialValue: target.startSection)
        _endSection = State(initialValue: min(viewModel.maxDisplaySection, target.startSection + 1))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("日程内容") {
                    TextField("课程或日程名称（必填）", text: $name)
                    TextField("地点 / 教室（选填）", text: $location)
                    TextField("教师 / 备注（选填）", text: $teacher)
                }

                Section("时间与周次") {
                    Picker("星期", selection: $dayOfWeek) {
                        ForEach(1...7, id: \.self) { d in
                            Text(weekdayNames[d - 1]).tag(d)
                        }
                    }
                    Picker("开始节次", selection: $startSection) {
                        ForEach(1...viewModel.maxDisplaySection, id: \.self) { s in
                            Text("第 \(s) 节").tag(s)
                        }
                    }
                    .onChange(of: startSection) { newStart in
                        if endSection < newStart { endSection = newStart }
                    }
                    Picker("结束节次", selection: $endSection) {
                        ForEach(startSection...viewModel.maxDisplaySection, id: \.self) { e in
                            Text("第 \(e) 节").tag(e)
                        }
                    }
                    Toggle("应用到全部周次（否则仅第 \(target.week) 周）", isOn: $repeatAllWeeks)
                }

                Section("卡片配色") {
                    colorSwatchPicker
                }
            }
            .navigationTitle("添加日程")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let weeks = repeatAllWeeks ? Array(1...viewModel.totalSemesterWeeks) : [target.week]
                        viewModel.addCustomCourse(
                            name: name,
                            location: location,
                            teacher: teacher,
                            dayOfWeek: dayOfWeek,
                            startSection: startSection,
                            endSection: endSection,
                            weeks: weeks,
                            colorIndex: selectedColorIndex
                        )
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var colorSwatchPicker: some View {
        let swatches = CoursePalette.swatches(theme: viewModel.courseColorTheme, isDark: colorScheme == .dark)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    selectedColorIndex = nil
                } label: {
                    Text("自动")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selectedColorIndex == nil ? .white : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(selectedColorIndex == nil ? Color.accentColor : Color(uiColor: .tertiarySystemFill)))
                }
                .buttonStyle(.plain)

                ForEach(Array(swatches.enumerated()), id: \.offset) { idx, color in
                    Button {
                        selectedColorIndex = idx
                    } label: {
                        Circle()
                            .fill(color)
                            .frame(width: 26, height: 26)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.primary, lineWidth: selectedColorIndex == idx ? 2.5 : 0)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }
}

struct EditCourseSheet: View {
    let target: CourseEditTarget
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var location: String
    @State private var teacher: String
    @State private var dayOfWeek: Int
    @State private var startSection: Int
    @State private var endSection: Int
    @State private var scope: ScheduleOverrideScope = .allWeeks

    private let weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    init(target: CourseEditTarget, viewModel: ScheduleViewModel) {
        self.target = target
        self.viewModel = viewModel
        _name = State(initialValue: target.event.title)
        _location = State(initialValue: target.event.room)
        _teacher = State(initialValue: target.event.teacher)
        _dayOfWeek = State(initialValue: target.event.rule.weekday)
        _startSection = State(initialValue: target.event.startSection)
        _endSection = State(initialValue: target.event.endSection)
    }

    var body: some View {
        NavigationStack {
            Form {
                if target.mode == .metadata {
                    Section("课程简称与教室") {
                        TextField("课程名称 / 简称", text: $name)
                        TextField("教室地点", text: $location)
                        TextField("授课教师", text: $teacher)
                    }
                } else {
                    Section("上课时间") {
                        Picker("星期", selection: $dayOfWeek) {
                            ForEach(1...7, id: \.self) { d in
                                Text(weekdayNames[d - 1]).tag(d)
                            }
                        }
                        Picker("开始节次", selection: $startSection) {
                            ForEach(1...viewModel.maxDisplaySection, id: \.self) { s in
                                Text("第 \(s) 节").tag(s)
                            }
                        }
                        .onChange(of: startSection) { newStart in
                            if endSection < newStart { endSection = newStart }
                        }
                        Picker("结束节次", selection: $endSection) {
                            ForEach(startSection...viewModel.maxDisplaySection, id: \.self) { e in
                                Text("第 \(e) 节").tag(e)
                            }
                        }
                    }
                }

                if !target.event.rule.isCustom {
                    Section("生效范围") {
                        Picker("作用周次", selection: $scope) {
                            Text("仅第 \(target.week) 周").tag(ScheduleOverrideScope.singleWeek)
                            Text("全部周次").tag(ScheduleOverrideScope.allWeeks)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            .navigationTitle(target.mode == .metadata ? "编辑课程信息" : "调整上课时间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if target.mode == .metadata {
                            viewModel.editCourseMetadata(
                                target.event,
                                name: name,
                                location: location,
                                teacher: teacher,
                                scope: scope,
                                targetWeek: target.week
                            )
                        } else {
                            viewModel.editCourseTime(
                                target.event,
                                dayOfWeek: dayOfWeek,
                                startSection: startSection,
                                endSection: endSection,
                                scope: scope,
                                targetWeek: target.week
                            )
                        }
                        dismiss()
                    }
                }
            }
        }
    }
}

struct PeriodTimetableEditorSheet: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var draftPeriods: [Int: PeriodTime] = [:]

    private let sectionCount = 12

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("若教务课表未返回节次时间，系统会使用默认作息表；你可以在此按本校实际情况自定义每节课的起止时间。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("节次时间表（1–\(sectionCount) 节）") {
                    ForEach(1...sectionCount, id: \.self) { sec in
                        let current = draftPeriods[sec] ?? PeriodTime.defaultCollegePeriods[sec] ?? PeriodTime(number: sec, startMinutes: 480, endMinutes: 525)
                        HStack(spacing: 10) {
                            Text("第 \(sec) 节")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 52, alignment: .leading)

                            DatePicker(
                                "",
                                selection: Binding(
                                    get: { minutesToDate(current.startMinutes) },
                                    set: { newDate in
                                        let m = dateToMinutes(newDate)
                                        let endM = max(m + 5, current.endMinutes)
                                        draftPeriods[sec] = PeriodTime(number: sec, startMinutes: m, endMinutes: endM)
                                    }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()

                            Text("–")
                                .foregroundStyle(.secondary)

                            DatePicker(
                                "",
                                selection: Binding(
                                    get: { minutesToDate(current.endMinutes) },
                                    set: { newDate in
                                        let m = max(current.startMinutes + 5, dateToMinutes(newDate))
                                        draftPeriods[sec] = PeriodTime(number: sec, startMinutes: current.startMinutes, endMinutes: m)
                                    }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()

                            Spacer(minLength: 0)
                        }
                    }
                }

                if viewModel.hasCustomPeriods {
                    Section {
                        Button("恢复默认作息时间", role: .destructive) {
                            viewModel.resetCustomPeriods()
                            dismiss()
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
            }
            .navigationTitle("作息时间设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        viewModel.saveCustomPeriods(draftPeriods)
                        dismiss()
                    }
                }
            }
            .onAppear {
                var initial = PeriodTime.defaultCollegePeriods
                for (k, v) in viewModel.activeSchedule.periods {
                    initial[k] = v
                }
                draftPeriods = initial
            }
        }
    }

    private func minutesToDate(_ minutes: Int) -> Date {
        let cal = Calendar.current
        let h = min(max(minutes / 60, 0), 23)
        let m = min(max(minutes % 60, 0), 59)
        return cal.date(bySettingHour: h, minute: m, second: 0, of: Date()) ?? Date()
    }

    private func dateToMinutes(_ date: Date) -> Int {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 8) * 60 + (comps.minute ?? 0)
    }
}
