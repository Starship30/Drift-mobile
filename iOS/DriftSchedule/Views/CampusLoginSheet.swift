import SwiftUI

struct CampusLoginSheet: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.presentationMode) private var presentationMode

    @State private var loginMode: Int = 0 // 0 = 学号密码, 1 = 短信验证码
    @State private var username: String = ""
    @State private var password: String = ""
    @State private var mobile: String = ""
    @State private var smsCode: String = ""
    @State private var lastCrashStep: String = ""

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    if viewModel.credentials.isConfigured {
                        accountStatusCard
                    }

                    Picker("登录方式", selection: Binding(
                        get: { loginMode },
                        set: { newMode in
                            loginMode = newMode
                            viewModel.clearLoginError()
                        }
                    )) {
                        Text("学号密码").tag(0)
                        Text("短信验证码").tag(1)
                    }
                    .pickerStyle(SegmentedPickerStyle())

                    VStack(spacing: 12) {
                        if loginMode == 0 {
                            fieldRow(title: "学号", icon: "person") {
                                TextField("请输入学校学号", text: $username)
                                    .keyboardType(.asciiCapable)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)
                            }
                            Divider()
                            fieldRow(title: "密码", icon: "lock") {
                                SecureField("仅用于换取凭证，本地不存明文", text: $password)
                            }
                        } else {
                            fieldRow(title: "手机号", icon: "phone") {
                                TextField("请输入 11 位手机号", text: $mobile)
                                    .keyboardType(.numberPad)
                            }
                            Divider()
                            HStack(spacing: 10) {
                                Image(systemName: "number")
                                    .foregroundColor(.secondary)
                                    .frame(width: 20)
                                TextField("短信验证码", text: $smsCode)
                                    .keyboardType(.numberPad)
                                Button(action: {
                                    viewModel.requestSmsCode(mobile: mobile)
                                }) {
                                    if viewModel.isSendingSms {
                                        ProgressView()
                                    } else {
                                        Text(viewModel.smsCooldownSeconds > 0 ? "\(viewModel.smsCooldownSeconds)s" : "获取验证码")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(viewModel.smsCooldownSeconds > 0 ? .secondary : Color.accentColor)
                                    }
                                }
                                .disabled(viewModel.isSendingSms || viewModel.smsCooldownSeconds > 0)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                    .adaptiveGlass(
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous),
                        enabled: viewModel.liquidGlassEnabled
                    )

                    if !lastCrashStep.isEmpty && lastCrashStep != "done" && !lastCrashStep.hasPrefix("err:") && !lastCrashStep.hasPrefix("sys_err:") {
                        Text("上次中断位置：\(lastCrashStep)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let errorMessage = viewModel.loginErrorMessage, !errorMessage.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.red)
                                .padding(.top, 1)
                            Text(errorMessage)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.red)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        .adaptiveGlass(
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                            enabled: viewModel.liquidGlassEnabled
                        )
                    }

                    if viewModel.isSyncing {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(viewModel.syncProgress.isEmpty ? "正在同步..." : viewModel.syncProgress)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                        .padding(14)
                        .adaptiveGlass(
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous),
                            enabled: viewModel.liquidGlassEnabled
                        )
                    }

                    Button(action: submitLogin) {
                        HStack {
                            Spacer()
                            Text(viewModel.isSyncing ? "同步中..." : "登录并立即同步课表")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.accentColor.opacity(viewModel.isSyncing ? 0.5 : 1.0))
                        )
                    }
                    .disabled(viewModel.isSyncing)

                    Text("支持校内直连教务与公网 WebVPN 自动回退。登录凭证仅存于系统 Keychain，本地不会保存明文密码。")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(16)
            }
            .navigationBarTitle(Text("校园账号"), displayMode: .inline)
            .navigationBarItems(trailing: Button("关闭") {
                presentationMode.wrappedValue.dismiss()
            })
            .onAppear {
                viewModel.clearLoginError()
                lastCrashStep = UserDefaults.standard.string(forKey: "drift_last_login_breadcrumb") ?? ""
                if username.isEmpty { username = viewModel.credentials.username }
                if mobile.isEmpty { mobile = viewModel.credentials.mobile }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var accountStatusCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("当前已登录：\(viewModel.credentials.displayAccount)")
                    .font(.system(size: 14, weight: .semibold))
                Text(viewModel.credentials.hasActiveToken ? "CAS 凭证有效，可直接同步" : "凭证待刷新，请重新登录")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Button("立即同步") {
                viewModel.synchronizeNow()
            }
            .font(.system(size: 13, weight: .semibold))
            .disabled(viewModel.isSyncing)

            Button("退出") {
                viewModel.logout()
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.red)
            .padding(.leading, 8)
        }
        .padding(14)
        .adaptiveGlass(
            in: RoundedRectangle(cornerRadius: 18, style: .continuous),
            enabled: viewModel.liquidGlassEnabled
        )
    }

    private func fieldRow<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(.secondary)
                .frame(width: 20)
            content()
        }
        .padding(.vertical, 4)
    }

    private func submitLogin() {
        if loginMode == 0 {
            let pwd = password
            password = ""
            viewModel.loginWithPasswordAndSync(username: username, password: pwd)
        } else {
            let code = smsCode
            smsCode = ""
            viewModel.loginWithSmsCode(mobile: mobile, smsCode: code)
        }
    }
}
