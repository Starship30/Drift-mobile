import PhotosUI
import Security
import SwiftUI
import UniformTypeIdentifiers

enum SettingsRoute: Hashable {
    case account
    case utility
    case scheduleData
    case notes
    case partner
    case appearance
    case notifications
    case about
}

struct SettingsTabView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool
    @Binding var isInSubpage: Bool

    @State private var navPath: [SettingsRoute] = []
    @State private var pickedAvatarItem: PhotosPickerItem? = nil
    @State private var pendingAvatarCrop: AvatarCropPayload? = nil

    private var hasWallpaper: Bool {
        viewModel.appBackgroundImage != nil
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            List {
                // Section 1: Apple Account + Family Sharing style Profile Card
                Section {
                    HStack(spacing: 14) {
                        PhotosPicker(selection: $pickedAvatarItem, matching: .images) {
                            ZStack(alignment: .bottomTrailing) {
                                Group {
                                    if let avatar = viewModel.userAvatarImage {
                                        Image(uiImage: avatar)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 56, height: 56)
                                            .clipShape(Circle())
                                    } else {
                                        ZStack {
                                            Circle()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [Color.blue, Color.indigo],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                                .frame(width: 56, height: 56)
                                            if viewModel.credentials.isConfigured {
                                                Text(avatarInitials)
                                                    .font(.system(size: 20, weight: .bold, design: .rounded))
                                                    .foregroundStyle(.white)
                                            } else {
                                                Image(systemName: "person.fill")
                                                    .font(.system(size: 24, weight: .semibold))
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                    }
                                }

                                Image(systemName: "camera.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(Color.accentColor))
                                    .overlay(Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 1.5))
                            }
                        }
                        .buttonStyle(.borderless)

                        Button {
                            if viewModel.credentials.isConfigured {
                                navPath.append(.account)
                            } else {
                                showLoginSheet = true
                            }
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(viewModel.credentials.isConfigured ? viewModel.credentials.displayAccount : "登录校园账号")
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(profileSubtitle)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 4)

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                    .contextMenu {
                        if viewModel.userAvatarImage != nil {
                            Button(role: .destructive) {
                                viewModel.clearUserAvatar()
                            } label: {
                                Label("恢复默认头像", systemImage: "arrow.uturn.backward")
                            }
                        }
                    }

                    NavigationLink(value: SettingsRoute.partner) {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.pink, Color.purple],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 30, height: 30)
                                Image(systemName: "person.2.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            Text("双人课表")
                                .font(.body)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(viewModel.hasPartnerSchedule ? "已绑定" : "未绑定")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .listRowBackground(rowBackground)

                // Section 2: Campus Utility & Data
                Section {
                    NavigationLink(value: SettingsRoute.utility) {
                        SettingsListRow(
                            icon: "bolt.fill",
                            color: .orange,
                            title: "宿舍水电与网费",
                            value: viewModel.utility.roomLabel.isEmpty ? "未绑定" : viewModel.utility.roomLabel
                        )
                    }

                    NavigationLink(value: SettingsRoute.scheduleData) {
                        SettingsListRow(
                            icon: "arrow.up.arrow.down",
                            color: .teal,
                            title: "课表与数据",
                            value: "\(viewModel.schedule.courses.count) 组课程"
                        )
                    }

                    NavigationLink(value: SettingsRoute.notes) {
                        SettingsListRow(
                            icon: "note.text",
                            color: .yellow,
                            title: "课程备注",
                            value: viewModel.notes.totalCount == 0 ? "无" : "\(viewModel.notes.totalCount) 条"
                        )
                    }
                }
                .listRowBackground(rowBackground)

                // Section 3: Appearance & Notifications
                Section {
                    NavigationLink(value: SettingsRoute.appearance) {
                        SettingsListRow(
                            icon: "sparkles",
                            color: .purple,
                            title: "外观与小组件",
                            value: viewModel.liquidGlassEnabled ? "液态玻璃" : "经典毛玻璃"
                        )
                    }

                    NavigationLink(value: SettingsRoute.notifications) {
                        SettingsListRow(
                            icon: "bell.badge.fill",
                            color: .red,
                            title: "通知与提醒",
                            value: viewModel.classReminderEnabled ? "课前 \(viewModel.classReminderMinutes) 分" : "未开启"
                        )
                    }
                }
                .listRowBackground(rowBackground)

                // Section 4: About
                Section {
                    NavigationLink(value: SettingsRoute.about) {
                        SettingsListRow(
                            icon: "gearshape.fill",
                            color: .gray,
                            title: "关于与反馈",
                            value: "v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.4")"
                        )
                    }
                }
                .listRowBackground(rowBackground)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(hasWallpaper ? .hidden : .visible)
            .adaptiveBottomListPadding(96)
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: SettingsRoute.self) { route in
                destinationView(for: route)
            }
        }
        .onChange(of: navPath) { newPath in
            isInSubpage = !newPath.isEmpty
        }
        .onChange(of: pickedAvatarItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    pendingAvatarCrop = AvatarCropPayload(image: img)
                }
                pickedAvatarItem = nil
            }
        }
        .sheet(item: $pendingAvatarCrop) { payload in
            WallpaperCropSheet(
                sourceImage: payload.image,
                liquidGlassEnabled: viewModel.liquidGlassEnabled,
                style: .avatar
            ) { cropped in
                viewModel.saveUserAvatar(cropped)
            }
        }
    }

    @ViewBuilder
    private func destinationView(for route: SettingsRoute) -> some View {
        switch route {
        case .account:
            AccountSettingsView(viewModel: viewModel, showLoginSheet: $showLoginSheet)
        case .utility:
            UtilitySettingsView(viewModel: viewModel, showLoginSheet: $showLoginSheet)
        case .scheduleData:
            ScheduleDataSettingsView(viewModel: viewModel)
        case .notes:
            NotesManagementView(viewModel: viewModel)
        case .partner:
            PartnerScheduleSettingsView(viewModel: viewModel)
        case .appearance:
            AppearanceWidgetSettingsView(viewModel: viewModel)
        case .notifications:
            NotificationSettingsView(viewModel: viewModel)
        case .about:
            AboutSettingsView(viewModel: viewModel)
        }
    }

    @ViewBuilder
    private var rowBackground: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }

    private var avatarInitials: String {
        let acct = viewModel.credentials.displayAccount
        if acct.count >= 2 {
            return String(acct.suffix(2))
        }
        return acct
    }

    private var profileSubtitle: String {
        if !viewModel.credentials.isConfigured {
            return "登录同步课表、考试成绩与宿舍水电"
        }
        return viewModel.credentials.hasActiveToken
            ? "韩山师范学院 · 教务凭证有效"
            : "韩山师范学院 · 登录态待刷新"
    }
}

// MARK: - Shared iOS 18 Settings Components

private struct SettingsListRow: View {
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(color.gradient)
                    .frame(width: 29, height: 29)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// iOS 18 General-style centered sub-page header card (60x60 rounded icon + bold title + 1-2 line subtitle).
private struct SettingsSubpageHeaderCard: View {
    let icon: String
    let color: Color
    let title: String
    let description: String

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(color.gradient)
                    .frame(width: 60, height: 60)
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.primary)
            Text(description)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
    }
}

// MARK: - 1. Campus Account & Semester Start

private struct AvatarCropPayload: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct AccountSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool
    @State private var pickedSemesterDate: Date = Date()
    @State private var pickedAvatarItem: PhotosPickerItem? = nil
    @State private var pendingAvatarCrop: AvatarCropPayload? = nil

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    private var avatarInitials: String {
        let acct = viewModel.credentials.displayAccount
        return acct.count >= 2 ? String(acct.suffix(2)) : acct
    }

    var body: some View {
        List {
            // Centered Apple Account Style Profile Header
            Section {
                VStack(spacing: 10) {
                    PhotosPicker(selection: $pickedAvatarItem, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            if let avatar = viewModel.userAvatarImage {
                                Image(uiImage: avatar)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 78, height: 78)
                                    .clipShape(Circle())
                            } else {
                                ZStack {
                                    Circle()
                                        .fill(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 78, height: 78)
                                    if viewModel.credentials.isConfigured {
                                        Text(avatarInitials)
                                            .font(.system(size: 26, weight: .bold, design: .rounded))
                                            .foregroundStyle(.white)
                                    } else {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 32, weight: .semibold))
                                            .foregroundStyle(.white)
                                    }
                                }
                            }

                            Image(systemName: "camera.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.accentColor))
                                .overlay(Circle().stroke(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 2))
                        }
                    }
                    .buttonStyle(.borderless)

                    Text(viewModel.credentials.isConfigured ? viewModel.credentials.displayAccount : "未登录校园账号")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.primary)

                    Text(
                        viewModel.credentials.hasActiveToken
                            ? "韩山师范学院 · 凭证有效"
                            : "点击下方登录以同步课表、学业与宿舍水电"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                    if viewModel.userAvatarImage != nil {
                        Button("恢复默认头像") {
                            viewModel.clearUserAvatar()
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .listRowBackground(rowBg)

            Section("账号与同步") {
                Button {
                    if viewModel.credentials.hasActiveToken {
                        viewModel.synchronizeNow(fullSemester: true)
                        viewModel.syncAcademicNow()
                        viewModel.refreshUtilityNow()
                    } else {
                        showLoginSheet = true
                    }
                } label: {
                    HStack {
                        Label("全量同步整学期数据", systemImage: "arrow.clockwise")
                        Spacer()
                        if viewModel.isSyncing || viewModel.isSyncingAcademic {
                            ProgressView()
                        }
                    }
                }
                .disabled(viewModel.isSyncing)

                Button {
                    showLoginSheet = true
                } label: {
                    Label(
                        viewModel.credentials.isConfigured ? "切换校园账号" : "登录校园账号",
                        systemImage: "person.badge.key"
                    )
                }
            }
            .listRowBackground(rowBg)

            Section {
                DatePicker("第 1 周周一", selection: $pickedSemesterDate, displayedComponents: .date)
                Button("应用开学日期") {
                    viewModel.setManualSemesterStart(pickedSemesterDate)
                }
                if viewModel.hasManualSemesterOverride {
                    Button("恢复教务自动识别") {
                        viewModel.resetSemesterStartToAuto()
                    }
                }
            } header: {
                Text("开学日期")
            } footer: {
                let current = ScheduleParser.formatDateOnly(viewModel.schedule.semesterStart)
                let mode = viewModel.hasManualSemesterOverride ? "手动固定" : "教务自动识别"
                Text("当前第 1 周基准日为 \(current)，识别方式：\(mode)。选择任意日期后会自动对齐到该周周一。")
            }
            .listRowBackground(rowBg)

            if viewModel.credentials.isConfigured {
                Section {
                    Button("退出登录", role: .destructive) {
                        viewModel.logout()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .listRowBackground(rowBg)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("校园账号")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            pickedSemesterDate = viewModel.schedule.semesterStart
        }
        .onChange(of: pickedAvatarItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    pendingAvatarCrop = AvatarCropPayload(image: img)
                }
                pickedAvatarItem = nil
            }
        }
        .sheet(item: $pendingAvatarCrop) { payload in
            WallpaperCropSheet(
                sourceImage: payload.image,
                liquidGlassEnabled: viewModel.liquidGlassEnabled,
                style: .avatar
            ) { cropped in
                viewModel.saveUserAvatar(cropped)
            }
        }
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

// MARK: - 2. Dorm Utility Settings

private struct UtilitySettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool
    @State private var showDormPicker: Bool = false

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "bolt.fill",
                    color: .orange,
                    title: "宿舍水电与网费",
                    description: "绑定所在楼栋与宿舍水电表具，自动查询智慧能源余额与校园网套餐，并在低余额时推送预警。"
                )
            }
            .listRowBackground(rowBg)

            Section("宿舍绑定") {
                Button {
                    if viewModel.credentials.hasActiveToken {
                        showDormPicker = true
                    } else {
                        showLoginSheet = true
                    }
                } label: {
                    HStack {
                        Text("当前宿舍")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(viewModel.utility.roomLabel.isEmpty ? "点击绑定" : viewModel.utility.roomLabel)
                            .foregroundStyle(viewModel.utility.roomLabel.isEmpty ? Color.accentColor : .secondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                Button {
                    if viewModel.credentials.hasActiveToken {
                        viewModel.refreshUtilityNow()
                    } else {
                        showLoginSheet = true
                    }
                } label: {
                    HStack {
                        Text("立即刷新水电与校园网")
                        Spacer()
                        if viewModel.isRefreshingUtility { ProgressView() }
                    }
                }
                .disabled(viewModel.isRefreshingUtility)
            }
            .listRowBackground(rowBg)

            Section("低余额提醒阈值") {
                Toggle("开启低余额本地通知预警", isOn: $viewModel.utilityLowAlertEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("电费预警阈值")
                        Spacer()
                        Text("\(Int(viewModel.utilityLowThreshold)) 度")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.utilityLowThreshold, in: 5...50, step: 1)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("水费预警阈值")
                        Spacer()
                        Text(String(format: "%.1f 吨", viewModel.utilityWaterLowThreshold))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.utilityWaterLowThreshold, in: 0.5...20.0, step: 0.5)
                }
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("宿舍水电与网费")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showDormPicker) {
            DormPickerSheet(viewModel: viewModel)
        }
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

// MARK: - 3. Schedule JSON Import & Export

private struct ScheduleDataSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @State private var showFileImporter: Bool = false
    @State private var showPeriodEditor: Bool = false
    @State private var exportURL: URL? = nil

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "arrow.up.arrow.down",
                    color: .teal,
                    title: "课表与数据",
                    description: "导入或导出标准课表 JSON 文件，与安卓版 DriftSchedule 导出格式完全互通。"
                )
            }
            .listRowBackground(rowBg)

            Section("导入与导出") {
                Button {
                    showFileImporter = true
                } label: {
                    Label("从文件导入课表 JSON", systemImage: "square.and.arrow.down")
                }

                if let url = exportURL {
                    ShareLink(item: url) {
                        Label("导出 / 分享课表 JSON", systemImage: "square.and.arrow.up")
                    }
                }

                Button {
                    UIPasteboard.general.string = viewModel.exportScheduleJsonString()
                    viewModel.showBanner("课表 JSON 已复制到剪贴板")
                } label: {
                    Label("复制课表 JSON 到剪贴板", systemImage: "doc.on.doc")
                }
            }
            .listRowBackground(rowBg)

            Section("本地缓存信息") {
                LabeledContent("课程组数", value: "\(viewModel.schedule.courses.count) 组")
                LabeledContent("学期代码", value: viewModel.schedule.semesterCode.isEmpty ? "本地 / 示例" : viewModel.schedule.semesterCode)
                LabeledContent("手动调整", value: viewModel.scheduleOverrides.isEmpty ? "无" : "\(viewModel.scheduleOverrides.count) 条")
                Button {
                    showPeriodEditor = true
                } label: {
                    HStack {
                        Text("作息时间表")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(viewModel.hasCustomPeriods ? "已自定义" : "默认")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            .listRowBackground(rowBg)

            Section("手动调整管理") {
                if viewModel.scheduleOverrides.isEmpty {
                    Text("暂无调课、停课或自建日程。长按周网格课程可拖拽调课，长按空白格可添加日程。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(viewModel.scheduleOverrides) { item in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.summaryTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text(item.summaryBadge)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                }
                                Text(item.summarySubtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button("还原") {
                                viewModel.removeScheduleOverride(id: item.id)
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                        }
                    }

                    Button("清空全部手动调整", role: .destructive) {
                        viewModel.clearAllScheduleOverrides()
                    }
                }
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("课表与数据")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { prepareExportFile() }
        .sheet(isPresented: $showPeriodEditor) {
            PeriodTimetableEditorSheet(viewModel: viewModel)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.json, .plainText],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url),
                   let text = String(data: data, encoding: .utf8) {
                    viewModel.importScheduleJson(text)
                    prepareExportFile()
                } else {
                    viewModel.showBanner("无法读取选中的 JSON 文件")
                }
            case .failure(let error):
                viewModel.showBanner("选择文件失败：\(error.localizedDescription)")
            }
        }
    }

    private func prepareExportFile() {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("drift_schedule_export.json")
        if let data = viewModel.exportScheduleJsonString().data(using: .utf8) {
            try? data.write(to: tmp, options: .atomic)
            exportURL = tmp
        }
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

// MARK: - 4. Partner / Couple Schedule Sync

private enum PartnerShareMode: String, CaseIterable, Identifiable {
    case dual = "双人共享"
    case oneWay = "单向共享"
    var id: String { rawValue }
}

private struct PartnerScheduleSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @State private var partnerInput: String = ""
    @State private var shareMode: PartnerShareMode = .dual

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    private var statusBadgeText: String {
        if viewModel.partnerPairStatus == "paired" && viewModel.hasPartnerSchedule {
            return "已双向配对"
        }
        if viewModel.partnerPairStatus == "pending" {
            return "等待对方加入…"
        }
        if viewModel.hasPartnerSchedule {
            return "已单向导入"
        }
        return "未绑定"
    }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "person.2.fill",
                    color: .pink,
                    title: "双人课表",
                    description: "支持与安卓、鸿蒙端互通课表：可选择双向同步配对，或仅发送/导入单向课表，自动剥离个人备注与自建日程。"
                )
            }
            .listRowBackground(rowBg)

            Section("共享模式") {
                HStack(spacing: 4) {
                    ForEach(PartnerShareMode.allCases) { mode in
                        let selected = shareMode == mode
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                shareMode = mode
                            }
                        } label: {
                            Text(mode.rawValue)
                                .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? Color.accentColor : .secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule().fill(selected ? Color.accentColor.opacity(0.16) : Color.clear)
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .padding(3)
                .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))

                LabeledContent("当前状态", value: statusBadgeText)
                if !viewModel.partnerSyncId.isEmpty {
                    LabeledContent("同步码", value: viewModel.partnerSyncId)
                }
            }
            .listRowBackground(rowBg)

            if shareMode == .dual {
                Section("发起双人共享（双向配对）") {
                    Button {
                        viewModel.generateShareCode()
                    } label: {
                        HStack {
                            Label("生成 6 位双人配对邀请码", systemImage: "person.2.badge.gearshape")
                            Spacer()
                            if viewModel.isSharingBusy { ProgressView() }
                        }
                    }
                    .disabled(viewModel.isSharingBusy)

                    if !viewModel.generatedShareValue.isEmpty {
                        generatedShareBox
                    }

                    Button {
                        viewModel.publishMySyncSchedule()
                    } label: {
                        Label(
                            viewModel.myShareSyncId.isEmpty ? "创建并推送 8 位持久同步码" : "推送我的最新课表（\(viewModel.myShareSyncId)）",
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }
                    .disabled(viewModel.isSharingBusy)
                }
                .listRowBackground(rowBg)

                Section("加入对方双人共享") {
                    TextField("输入对方 6 位邀请码或 8 位同步码", text: $partnerInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    Button("双向配对并同步对方课表") {
                        viewModel.importPartnerInput(partnerInput)
                    }
                    .disabled(viewModel.isSharingBusy)

                    if viewModel.hasPartnerSchedule || !viewModel.partnerSyncId.isEmpty {
                        if !viewModel.partnerSyncId.isEmpty {
                            Button("立即拉取对方最新课表（\(viewModel.partnerSyncId)）") {
                                viewModel.refreshPartnerSchedule()
                            }
                            .disabled(viewModel.isSharingBusy)
                        }
                        Button("解绑对方课表", role: .destructive) {
                            viewModel.clearPartnerSchedule()
                        }
                    }
                }
                .listRowBackground(rowBg)
            } else {
                Section("单向分享给对方") {
                    Button {
                        viewModel.generateOneWayOfflineToken()
                    } label: {
                        Label("生成单向离线口令（DRIFT1:）", systemImage: "paperplane.fill")
                    }

                    if !viewModel.generatedShareValue.isEmpty {
                        generatedShareBox
                    }
                }
                .listRowBackground(rowBg)

                Section("单向导入对方课表（不上传我的课表）") {
                    TextField("粘贴 DRIFT1: 口令、6 位短码或 8 位同步码", text: $partnerInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    Button("仅单向导入查看") {
                        viewModel.importOneWayInput(partnerInput)
                    }
                    .disabled(viewModel.isSharingBusy)

                    if viewModel.hasPartnerSchedule {
                        Button("清除已导入的对方课表", role: .destructive) {
                            viewModel.clearPartnerSchedule()
                        }
                    }
                }
                .listRowBackground(rowBg)
            }

            Section("同步中转服务器") {
                TextField("https://starbase401.top/api/drift", text: $viewModel.shareApiBaseUrl)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("双人课表")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(viewModel.partnerSyncId)-\(viewModel.partnerPairStatus)-\(viewModel.hasPartnerSchedule)") {
            guard !viewModel.partnerSyncId.isEmpty,
                  (viewModel.partnerPairStatus == "pending" || (!viewModel.hasPartnerSchedule && viewModel.partnerPairStatus != "oneway")) else {
                return
            }
            while !Task.isCancelled {
                let paired = await viewModel.pollPairedSyncStatusOnce()
                if paired { break }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var generatedShareBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(viewModel.generatedShareValue)
                .font(.system(.footnote, design: .monospaced))
                .lineLimit(3)
            if !viewModel.generatedShareNote.isEmpty {
                Text(viewModel.generatedShareNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button("复制分享内容") {
                UIPasteboard.general.string = viewModel.generatedShareValue
                viewModel.showBanner("已复制到剪贴板")
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

// MARK: - 5. Appearance, Wallpaper & Live 2x2 / 4x4 Widget Preview

private enum WidgetPreviewSize: String, CaseIterable, Identifiable {
    case small = "2×2"
    case medium = "2×4"
    case large = "4×4"

    var id: String { rawValue }
}

private struct AppearanceWidgetSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel

    @State private var appPhotoItem: PhotosPickerItem? = nil
    @State private var widgetPhotoItem: PhotosPickerItem? = nil
    @State private var pendingCropTarget: WallpaperCropTarget? = nil
    @State private var previewSize: WidgetPreviewSize = .medium

    private var hasAppWallpaper: Bool { viewModel.appBackgroundImage != nil }
    private var hasWidgetWallpaper: Bool { viewModel.customBackgroundImage != nil }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "sparkles",
                    color: .purple,
                    title: "外观与小组件",
                    description: "切换浅色与深色模式，分别定制主课表壁纸与小组件壁纸，并实时预览不同尺寸的小组件。"
                )
            }
            .listRowBackground(rowBg)

            Section("主题与材质") {
                Picker("外观模式", selection: $viewModel.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                Toggle("液态玻璃效果", isOn: $viewModel.liquidGlassEnabled)
                Picker("课程配色主题", selection: $viewModel.courseColorTheme) {
                    ForEach(CourseColorTheme.allCases) { theme in
                        Text(theme.label).tag(theme)
                    }
                }
            }
            .listRowBackground(rowBg)

            Section("主页面课程表壁纸") {
                PhotosPicker(selection: $appPhotoItem, matching: .images) {
                    Label(
                        hasAppWallpaper ? "更换主课表壁纸并裁剪" : "从相册选择主课表壁纸",
                        systemImage: "photo.on.rectangle"
                    )
                }

                if hasAppWallpaper {
                    Button("清除主课表壁纸", role: .destructive) {
                        viewModel.clearAppBackground()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("主课表遮罩透明度")
                        Spacer()
                        Text("\(Int(viewModel.appBgDimAlpha * 100))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.appBgDimAlpha, in: 0...0.78)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("主课表背景模糊度")
                        Spacer()
                        Text("\(Int(viewModel.appBgBlurRadius)) pt")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.appBgBlurRadius, in: 0...24)
                }
            }
            .listRowBackground(rowBg)

            Section("桌面小组件透明度与壁纸") {
                Toggle("小组件透明效果", isOn: $viewModel.widgetTransparentEnabled)

                if viewModel.widgetTransparentEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("背景不透明度")
                            Spacer()
                            Text("\(Int(viewModel.widgetBgOpacity * 100))%")
                                .foregroundStyle(.secondary)
                            Text(
                                viewModel.widgetBgOpacity <= 0.15
                                    ? "全透玻璃"
                                    : (viewModel.widgetBgOpacity >= 0.92 ? "实底卡片" : "磨砂玻璃")
                            )
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.accentColor)
                        }
                        Slider(value: $viewModel.widgetBgOpacity, in: 0...1)
                    }
                }

                PhotosPicker(selection: $widgetPhotoItem, matching: .images) {
                    Label(
                        hasWidgetWallpaper ? "更换小组件壁纸并裁剪" : "从相册选择小组件壁纸",
                        systemImage: "photo.on.rectangle.angled"
                    )
                }

                if hasWidgetWallpaper {
                    Button("清除小组件壁纸", role: .destructive) {
                        viewModel.clearCustomBackground()
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("小组件遮罩透明度")
                        Spacer()
                        Text("\(Int(viewModel.widgetBgDimAlpha * 100))%")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.widgetBgDimAlpha, in: 0...0.78)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("小组件背景模糊度")
                        Spacer()
                        Text("\(Int(viewModel.bgBlurRadius)) pt")
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $viewModel.bgBlurRadius, in: 0...24)
                }
            }
            .listRowBackground(rowBg)

            Section("桌面小组件预览") {
                VStack(spacing: 14) {
                    HStack(spacing: 4) {
                        ForEach(WidgetPreviewSize.allCases) { size in
                            let selected = previewSize == size
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                    previewSize = size
                                }
                            } label: {
                                Text(size.rawValue)
                                    .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(selected ? Color.accentColor.opacity(0.16) : Color.clear)
                                    )
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))

                    Group {
                        switch previewSize {
                        case .small:
                            widgetPreviewCard(isLarge: false)
                                .frame(width: 162, height: 162)
                        case .medium:
                            widgetMediumPreviewCard
                                .frame(maxWidth: .infinity)
                                .frame(height: 158)
                        case .large:
                            widgetPreviewCard(isLarge: true)
                                .frame(maxWidth: .infinity)
                                .frame(height: 290)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .animation(.spring(response: 0.32, dampingFraction: 0.84), value: previewSize)
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasAppWallpaper ? .hidden : .visible)
        .navigationTitle("外观与小组件")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: appPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    pendingCropTarget = WallpaperCropTarget(isWidget: false, image: uiImage)
                }
                appPhotoItem = nil
            }
        }
        .onChange(of: widgetPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    pendingCropTarget = WallpaperCropTarget(isWidget: true, image: uiImage)
                }
                widgetPhotoItem = nil
            }
        }
        .sheet(item: $pendingCropTarget) { target in
            WallpaperCropSheet(
                sourceImage: target.image,
                liquidGlassEnabled: viewModel.liquidGlassEnabled
            ) { cropped in
                if target.isWidget {
                    viewModel.saveCroppedBackground(cropped)
                } else {
                    viewModel.saveAppBackground(cropped)
                }
            }
        }
    }

    private var widgetPreviewBackdrop: some View {
        let effectiveOpacity = viewModel.widgetTransparentEnabled ? viewModel.widgetBgOpacity : 1.0
        return GeometryReader { geo in
            ZStack {
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.32), Color.purple.opacity(0.28), Color.mint.opacity(0.24)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let img = viewModel.customBackgroundImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: viewModel.bgBlurRadius * 0.5)
                        .overlay(Color.black.opacity(viewModel.widgetBgDimAlpha))
                        .opacity(effectiveOpacity)
                } else {
                    Color(uiColor: .secondarySystemGroupedBackground)
                        .opacity(effectiveOpacity)
                }
            }
        }
    }

    private var widgetMediumPreviewCard: some View {
        let dayView = WidgetDayView.compute(schedule: viewModel.activeSchedule)
        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(dayView.isTomorrow ? "明日课表" : "今日课表")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.85) : .secondary)
                Text("第\(dayView.weekNumber)周")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(hasWidgetWallpaper ? .white : Color.accentColor)
                Text(dayView.dateLabel)
                    .font(.caption2)
                    .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.8) : .secondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(dayView.courses.isEmpty ? "今日无课" : "共 \(dayView.courses.count) 节课")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(hasWidgetWallpaper ? .white : Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill((hasWidgetWallpaper ? Color.white : Color.accentColor).opacity(hasWidgetWallpaper ? 0.2 : 0.14))
                    )
            }
            .frame(width: 92, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                if dayView.courses.isEmpty {
                    Spacer()
                    Text(dayView.statusText)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.9) : .secondary)
                    Spacer()
                } else {
                    ForEach(dayView.courses.prefix(3)) { course in
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(hasWidgetWallpaper ? Color.white.opacity(0.85) : Color.accentColor)
                                .frame(width: 3, height: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(course.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(hasWidgetWallpaper ? .white : .primary)
                                    .lineLimit(1)
                                Text("\(course.timeRangeLabel) · \(course.room)")
                                    .font(.caption2)
                                    .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.8) : .secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .adaptiveGlass(
                            in: RoundedRectangle(cornerRadius: 9, style: .continuous),
                            enabled: viewModel.liquidGlassEnabled
                        )
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(widgetPreviewBackdrop)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        )
    }

    private func widgetPreviewCard(isLarge: Bool) -> some View {
        let dayView = WidgetDayView.compute(schedule: viewModel.activeSchedule)
        let maxCount = isLarge ? 4 : 2

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(dayView.isTomorrow ? "明日课表" : "今日课表")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.85) : .secondary)
                Spacer()
                Text("第\(dayView.weekNumber)周")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(hasWidgetWallpaper ? .white : Color.accentColor)
            }

            if dayView.courses.isEmpty {
                Spacer()
                Text(dayView.statusText)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.9) : .secondary)
                Spacer()
            } else {
                ForEach(dayView.courses.prefix(maxCount)) { course in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(course.title)
                            .font(isLarge ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                            .foregroundStyle(hasWidgetWallpaper ? .white : .primary)
                            .lineLimit(1)
                        Text("\(course.timeRangeLabel) · \(course.room)")
                            .font(.caption2)
                            .foregroundStyle(hasWidgetWallpaper ? .white.opacity(0.8) : .secondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, isLarge ? 5 : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .adaptiveGlass(in: RoundedRectangle(cornerRadius: 10, style: .continuous), enabled: viewModel.liquidGlassEnabled)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .background(widgetPreviewBackdrop)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasAppWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

private struct WallpaperCropTarget: Identifiable {
    let id = UUID()
    let isWidget: Bool
    let image: UIImage
}

// MARK: - 6. Local Notifications

private struct NotificationSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "bell.badge.fill",
                    color: .red,
                    title: "通知与提醒",
                    description: "通过系统本地通知准时推送课前提醒、考试倒计时与水电低余额预警。"
                )
            }
            .listRowBackground(rowBg)

            Section("提醒开关") {
                Toggle("课前提醒", isOn: $viewModel.classReminderEnabled)
                if viewModel.classReminderEnabled {
                    Picker("提前提醒时间", selection: $viewModel.classReminderMinutes) {
                        ForEach([5, 10, 15, 20, 30, 45, 60], id: \.self) { min in
                            Text("课前 \(min) 分钟").tag(min)
                        }
                    }
                }
                Toggle("考试倒计时提醒", isOn: $viewModel.examReminderEnabled)
                Toggle("宿舍水电低余额预警", isOn: $viewModel.utilityLowAlertEnabled)
            }
            .listRowBackground(rowBg)

            Section {
                Button("立即重新排程未来 7 天本地通知") {
                    viewModel.rescheduleNotifications()
                    viewModel.showBanner("已更新课表与考试本地通知排程")
                }
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("通知与提醒")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

// MARK: - 7. About & Feedback

private struct AboutSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.openURL) private var openURL
    @State private var widgetHeartbeat: WidgetHeartbeat? = SharedDataStore.shared.loadLatestWidgetHeartbeat()
    @State private var keychainHasPayload: Bool = WidgetSyncKeychain.shared.hasPayload

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    private var mainAppContainerSummary: String {
        let store = SharedDataStore.shared
        return store.isUsingSharedAppGroup ? "App Group 可用" : "仅私有沙盒"
    }

    private var mainKeychainSummary: String {
        let kc = WidgetSyncKeychain.shared
        if keychainHasPayload {
            let grp = kc.detectedAccessGroup != nil ? "共享组" : "默认组"
            return "已写入（\(grp)）"
        }
        if kc.lastWriteStatus != errSecSuccess {
            return "写入异常（\(WidgetSyncKeychain.shortStatusLabel(kc.lastWriteStatus))）"
        }
        return "待写入"
    }

    private func formatHeartbeatTime(_ millis: Int64) -> String {
        let d = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss"
        return f.string(from: d)
    }

    private func heartbeatSourceLabel(_ key: String) -> String {
        switch key {
        case "app_group": return "App Group"
        case "keychain": return "共享 Keychain"
        case "widget_config": return "小组件同步码"
        default: return "未命中数据"
        }
    }

    var body: some View {
        List {
            Section {
                SettingsSubpageHeaderCard(
                    icon: "gearshape.fill",
                    color: .gray,
                    title: "Drift",
                    description: "原生校园课表、学业成绩与宿舍水电助手。"
                )
            }
            .listRowBackground(rowBg)

            Section("应用信息") {
                LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.4")
                LabeledContent("最低系统", value: "iOS 16.0")
            }
            .listRowBackground(rowBg)

            Section("小组件连通诊断") {
                LabeledContent("主 App 容器") {
                    Text(mainAppContainerSummary)
                        .foregroundStyle(SharedDataStore.shared.isUsingSharedAppGroup ? Color.secondary : Color.orange)
                }
                LabeledContent("主 App Group", value: SharedDataStore.shared.activeAppGroupID)
                LabeledContent("主 App Keychain", value: mainKeychainSummary)

                if let hb = widgetHeartbeat {
                    LabeledContent("小组件最近运行", value: formatHeartbeatTime(hb.timestampMillis))
                    LabeledContent("小组件数据源", value: "\(heartbeatSourceLabel(hb.dataSource))（\(hb.widgetKind)）")
                    LabeledContent("小组件 Group") {
                        let mismatch = hb.resolvedGroupId != SharedDataStore.shared.activeAppGroupID
                        Text(mismatch ? "\(hb.resolvedGroupId)（与主 App 不一致）" : hb.resolvedGroupId)
                            .foregroundStyle(mismatch ? Color.orange : Color.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                    if let err = hb.lastError, !err.isEmpty {
                        LabeledContent("最近诊断码", value: err)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("小组件最近运行", value: "尚未收到记录")
                        Text("可能尚未添加小组件，或当前签名证书不支持小组件扩展运行。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Button {
                    SharedDataStore.shared.syncWidgetPayloadToKeychain()
                    SharedDataStore.shared.reloadWidgets()
                    keychainHasPayload = WidgetSyncKeychain.shared.hasPayload
                    widgetHeartbeat = SharedDataStore.shared.loadLatestWidgetHeartbeat()
                    viewModel.showBanner("已触发双写与刷新；因系统异步调度，心跳需等 1–2 秒或返回桌面后再查看")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        keychainHasPayload = WidgetSyncKeychain.shared.hasPayload
                        widgetHeartbeat = SharedDataStore.shared.loadLatestWidgetHeartbeat()
                    }
                } label: {
                    Label("刷新小组件与诊断状态", systemImage: "arrow.clockwise")
                }
            }
            .listRowBackground(rowBg)

            Section("反馈与联系") {
                Button {
                    let subject = "Drift iOS 反馈".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Drift"
                    if let url = URL(string: "mailto:\(AppConstants.feedbackEmail)?subject=\(subject)") {
                        openURL(url) { accepted in
                            if !accepted {
                                UIPasteboard.general.string = AppConstants.feedbackEmail
                                viewModel.showBanner("未检测到邮箱应用，已复制地址：\(AppConstants.feedbackEmail)")
                            }
                        }
                    }
                } label: {
                    HStack {
                        LabeledContent("反馈邮箱", value: AppConstants.feedbackEmail)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = AppConstants.feedbackEmail
                        viewModel.showBanner("已复制反馈邮箱：\(AppConstants.feedbackEmail)")
                    } label: {
                        Label("复制邮箱地址", systemImage: "doc.on.doc")
                    }
                }

                Button {
                    let repoUrl = "https://github.com/Starship30/Drift-mobile"
                    if let url = URL(string: repoUrl) {
                        openURL(url)
                    }
                } label: {
                    HStack {
                        LabeledContent("开源地址", value: "GitHub")
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .contextMenu {
                    Button {
                        let repoUrl = "https://github.com/Starship30/Drift-mobile"
                        UIPasteboard.general.string = repoUrl
                        viewModel.showBanner("已复制开源地址：\(repoUrl)")
                    } label: {
                        Label("复制仓库地址", systemImage: "doc.on.doc")
                    }
                }
            }
            .listRowBackground(rowBg)

            Section("法律与声明") {
                NavigationLink {
                    DisclaimerSettingsView(viewModel: viewModel)
                } label: {
                    Label("免责声明", systemImage: "doc.text")
                }
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("关于与反馈")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            keychainHasPayload = WidgetSyncKeychain.shared.hasPayload
            widgetHeartbeat = SharedDataStore.shared.loadLatestWidgetHeartbeat()
        }
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

private struct DisclaimerSettingsView: View {
    @ObservedObject var viewModel: ScheduleViewModel

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        List {
            Section("非官方声明") {
                Text("Drift 为个人开发的第三方校园辅助工具，与韩山师范学院官方及教务、智慧能源、校园网等系统无任何隶属、合作或授权关系。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(rowBg)

            Section("数据与隐私") {
                Text("您的校园账号登录凭证仅存储于本机系统 Keychain，本应用不会保存明文密码，也不会向开发者或任何第三方服务器上传您的账号、课表、成绩或水电数据。启用「双人课表」云端同步时，仅在您主动点击推送后传输课表排课数据。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(rowBg)

            Section("信息准确性") {
                Text("应用内展示的课表、考试安排、考场座位、历年成绩及宿舍水电余额均来自校园系统接口或您本人的手动调整，仅供参考。如遇教务临时调课、系统维护、缓存延迟或通知未及时送达等情况，请一律以学校官方教务系统与学院通知为准。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(rowBg)

            Section("责任限制") {
                Text("使用本应用即表示您理解并同意自行承担相关风险。开发者不对因数据偏差、网络波动、系统推送受限或侧载环境限制导致的漏课、迟到、误考、欠费断电等任何直接或间接损失承担责任。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(rowBg)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("免责声明")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

private extension View {
    @ViewBuilder
    func adaptiveBottomListPadding(_ inset: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            self.contentMargins(.bottom, inset, for: .scrollContent)
        } else {
            self.safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: inset)
            }
        }
    }
}
