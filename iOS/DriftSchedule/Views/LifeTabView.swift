import SwiftUI

struct LifeTabView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Binding var showLoginSheet: Bool

    @State private var showDormPicker: Bool = false

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    var body: some View {
        VStack(spacing: 10) {
            customTopBar
                .padding(.horizontal, 16)

            ScrollView {
                VStack(spacing: 14) {
                    dormUtilitySection
                    campusNetSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
            .refreshable {
                if viewModel.credentials.hasActiveToken {
                    viewModel.refreshUtilityNow()
                } else {
                    showLoginSheet = true
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showDormPicker) {
            DormPickerSheet(viewModel: viewModel)
        }
    }

    // MARK: - Unified Top Bar (Enlarged >=44x44pt Hit Areas)

    private var customTopBar: some View {
        ZStack {
            Text("校园生活")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            HStack {
                Button(action: {
                    if viewModel.credentials.hasActiveToken {
                        showDormPicker = true
                    } else {
                        showLoginSheet = true
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                            .frame(width: 36, height: 36)
                        Image(systemName: "building.2")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("绑定宿舍")

                Spacer()

                Button(action: {
                    if viewModel.credentials.hasActiveToken {
                        viewModel.refreshUtilityNow()
                    } else {
                        showLoginSheet = true
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(hasWallpaper ? Color.white.opacity(0.18) : Color(uiColor: .secondarySystemFill))
                            .frame(width: 36, height: 36)
                        if viewModel.isRefreshingUtility {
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
                .disabled(viewModel.isRefreshingUtility)
            }
        }
        .frame(height: 46)
    }

    // MARK: - Dorm Water & Electricity Section

    private var dormUtilitySection: some View {
        let utility = viewModel.utility

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Color.accentColor)
                    Text(utility.roomLabel.isEmpty ? "宿舍水电" : utility.roomLabel)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer()
                if utility.updatedAtMillis > 0 {
                    Text(formatSyncTime(utility.updatedAtMillis))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if utility.meters.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "house")
                        .font(.system(size: 30))
                        .foregroundColor(.secondary)
                    Text("暂无宿舍水电数据")
                        .font(.system(size: 15, weight: .semibold))
                    Text("点击右上角刷新自动获取，或点击左上角手动绑定楼栋宿舍")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .padding(.horizontal, 16)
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
                ForEach(utility.meters) { meter in
                    meterCard(meter)
                }
                if !utility.meters.contains(where: { !$0.isWater && ($0.shortLabel.contains("空调") || $0.eqptName.contains("空调") || $0.eqptName.contains("末端")) }) {
                    missingAcMeterCard
                }
            }
        }
    }

    private var missingAcMeterCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.14))
                    .frame(width: 42, height: 42)
                Image(systemName: "snowflake")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.green)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("空调电费")
                    .font(.system(size: 15, weight: .semibold))
                Text("未查到绑定表具")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("--")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.secondary)
                Text("度")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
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
    }

    private func meterCard(_ meter: UtilityMeter) -> some View {
        let isLow = meter.isLowBalance(
            electricThreshold: viewModel.utilityLowThreshold,
            waterThreshold: viewModel.utilityWaterLowThreshold
        )
        let isCritical = meter.isCriticalBalance(
            electricThreshold: viewModel.utilityLowThreshold,
            waterThreshold: viewModel.utilityWaterLowThreshold
        )
        let isAC = !meter.isWater && (meter.shortLabel.contains("空调") || meter.eqptName.contains("空调"))
        let normalColor: Color = meter.isWater ? .blue : (isAC ? .green : .orange)
        let alertColor: Color = isCritical ? .red : (isLow ? .orange : normalColor)
        let iconName: String = meter.isWater ? "drop.fill" : (isAC ? "snowflake" : "bolt.fill")

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(alertColor.opacity(0.14))
                    .frame(width: 42, height: 42)
                Image(systemName: iconName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(alertColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(meter.shortLabel.isEmpty ? "表具" : meter.shortLabel)
                        .font(.system(size: 15, weight: .semibold))
                    if isLow {
                        Text(isCritical ? "急需充值" : "余额偏低")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(alertColor))
                    }
                }
                Text(meter.eqptName.isEmpty ? meter.categoryName : meter.eqptName)
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(meter.surplusText)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(isLow ? alertColor : .primary)
                Text(meter.unit)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }
        }
        .padding(14)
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
    }

    // MARK: - Campus Network (Dr.COM) Section

    private var campusNetSection: some View {
        let netFee = viewModel.utility.netFee

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "wifi")
                    .font(.system(size: 14))
                    .foregroundColor(Color.accentColor)
                Text("校园网自助面板")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
            }
            .padding(.horizontal, 4)

            if let net = netFee {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(net.planName)
                                .font(.system(size: 16, weight: .bold))
                            if !net.expireDate.isEmpty {
                                HStack(spacing: 6) {
                                    Text("到期日：\(net.expireDate)")
                                        .font(.system(size: 12))
                                        .foregroundColor(net.isExpiringSoon ? .red : .secondary)
                                    if net.isExpiringSoon {
                                        Text("即将到期")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.red))
                                    }
                                }
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("账户余额")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text("¥\(net.leftMoneyText)")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(net.leftMoney < 10.0 ? .orange : Color.accentColor)
                        }
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("已用流量")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text(net.usedFlowGbText.isEmpty ? "--" : net.usedFlowGbText)
                                .font(.system(size: 14, weight: .semibold))
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("在线终端")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Text("\(net.onlineCount) / \(net.maxOnlineCount)")
                                .font(.system(size: 14, weight: .semibold))
                        }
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
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary)
                    Text("暂未获取校园网信息")
                        .font(.system(size: 14, weight: .semibold))
                    Text("刷新时将自动同步 Dr.COM 套餐、余额与到期时间")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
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
            }
        }
    }

    private func formatSyncTime(_ millis: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return "更新于 \(f.string(from: date))"
    }
}

// MARK: - Cascading Dorm Picker Sheet (Area -> Building -> Floor -> Room)

struct DormPickerSheet: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.presentationMode) private var presentationMode

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                if let err = viewModel.dormPickerError {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .adaptiveGlass(
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                            enabled: viewModel.liquidGlassEnabled
                        )
                        .padding(.horizontal, 16)
                }

                if viewModel.dormPickerLoading {
                    Spacer()
                    ProgressView()
                    Text("正在加载宿舍列表...")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    Spacer()
                } else {
                    List(viewModel.dormPickerItems) { item in
                        Button(action: {
                            if viewModel.selectDormCascadeItem(item) {
                                presentationMode.wrappedValue.dismiss()
                            }
                        }) {
                            HStack {
                                Text(item.name)
                                    .foregroundColor(.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .listStyle(GroupedListStyle())
                }
            }
            .navigationBarTitle(Text(viewModel.dormPickerTitle), displayMode: .inline)
            .navigationBarItems(
                leading: Group {
                    if viewModel.dormPickerStep > 0 {
                        Button("上一步") { viewModel.goBackDormPickerStep() }
                    }
                },
                trailing: Button("关闭") {
                    presentationMode.wrappedValue.dismiss()
                }
            )
            .onAppear {
                viewModel.startDormPicker()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
