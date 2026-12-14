import CommonCrypto
import Foundation

public enum SyncResult {
    case success(schedule: ParsedSchedule, note: String?)
    case failure(code: String, message: String)
}

public enum AcademicSyncResult {
    case success(exams: ExamSnapshot, grades: GradeSnapshot, note: String)
    case failure(code: String, message: String)
}

public struct SyncError: LocalizedError {
    public let code: String
    public let message: String

    public init(code: String, message: String) {
        self.code = code
        self.message = message
    }

    public var errorDescription: String? { message }
}

/// Prevents URLSession from auto-following 302 redirects so we can capture Set-Cookie headers
/// and inject CAS `idToken` during the WebVPN SSO handshake.
private final class NoRedirectSessionDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

/// Thread-safe in-memory cookie store for CAS (`hscas.hstc.edu.cn`) across `smsInit -> smsSend -> smsLogin`.
private final class InMemoryCookieJar {
    private let lock = NSLock()
    private var cookiesByHost: [String: [String: String]] = [:]

    func save(setCookieHeaders: [String], for host: String) {
        guard !setCookieHeaders.isEmpty, !host.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var map = cookiesByHost[host] ?? [:]
        for header in setCookieHeaders {
            let first = header.split(separator: ";", maxSplits: 1).first.map(String.init) ?? ""
            guard let eq = first.firstIndex(of: "=") else { continue }
            let name = String(first[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(first[first.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty && value.count <= 4096 {
                map[name] = value
            }
        }
        cookiesByHost[host] = map
    }

    func cookieHeader(for host: String) -> String {
        lock.lock()
        defer { lock.unlock() }
        guard let map = cookiesByHost[host], !map.isEmpty else { return "" }
        return map.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        cookiesByHost.removeAll()
    }
}

/// Ports Android's `SchoolSyncClient.kt` using GCD + URLSession for iOS 13+:
/// - CAS auth (passwordLogin + SMS OTP)
/// - Direct `jwmobile.hstc.edu.cn` with automatic fallback to `webvpn.hstc.edu.cn`
/// - Semester auto-detection (Monday alignment), weekly schedule fetch, vacation cache protection
public final class SchoolSyncClient {
    public static let shared = SchoolSyncClient()

    private let credentialStore: CredentialStore
    private let dataStore: SharedDataStore
    private let sessionDelegate = NoRedirectSessionDelegate()
    private let session: URLSession
    private let casCookieJar = InMemoryCookieJar()
    private let syncQueue = DispatchQueue(label: "com.drift.schedule.sync", qos: .userInitiated)
    private let routingLock = NSLock()
    private var routingCookie: String = ""

    private static let authHost = "https://hscas.hstc.edu.cn"
    private static let jwHost = "https://jwmobile.hstc.edu.cn"
    private static let apiBase = "\(jwHost)/app-ws/ws/app-service"
    private static let webVpnHost = "https://webvpn.hstc.edu.cn"
    private static let webVpnJwPrefix =
        "\(webVpnHost)/https/77726476706e69737468656265737421fae04c932539645530009ab89b1b26311d0d0c0e"
    private static let webVpnApi = "\(webVpnJwPrefix)/app-ws/ws/app-service"
    private static let webVpnQueryFlag = "vpn-12-o2-jwmobile.hstc.edu.cn"
    private static let publicBootstrapSecret = "supwisdom_eams_app_secret"
    private static let wechatReferer = "https://servicewechat.com/wx8512297e9286e958/25/page-frame.html"
    private static let casUserAgent =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) " +
        "Chrome/144.0.0.0 Safari/537.36 MicroMessenger/7.0.20.1781(0x6700143B) NetType/WIFI " +
        "MiniProgramEnv/Windows WindowsWechat/WMPF WindowsWechat(0x63090a13) " +
        "UnifiedPCWindowsWechat(0xf2542035) XWEB/26134"
    private static let userAgent = "\(casUserAgent) miniProgram/wx8512297e9286e958"
    private static let retryableStatusCodes: Set<Int> = [408, 429, 500, 502, 503, 504]

    public init(
        credentialStore: CredentialStore = .shared,
        dataStore: SharedDataStore = .shared
    ) {
        self.credentialStore = credentialStore
        self.dataStore = dataStore
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        self.session = URLSession(configuration: config, delegate: sessionDelegate, delegateQueue: nil)
    }

    public func clearInMemorySession() {
        routingLock.lock()
        routingCookie = ""
        routingLock.unlock()
        casCookieJar.clearAll()
    }

    // MARK: - Public GCD Entry Points (Callbacks always delivered on Main Queue)

    public func loginWithPasswordAndSync(
        username: String,
        password: String,
        onProgress: @escaping (String) -> Void = { _ in },
        completion: @escaping (SyncResult) -> Void
    ) {
        syncQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.loginWithPasswordAndSyncImpl(
                username: username,
                password: password,
                onProgress: { text in
                    DispatchQueue.main.async { onProgress(text) }
                }
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func requestSmsCode(
        mobile: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        syncQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.requestSmsCodeImpl(mobile: mobile)
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func loginWithSmsCode(
        mobile: String,
        smsCode: String,
        nonce: String,
        onProgress: @escaping (String) -> Void = { _ in },
        completion: @escaping (SyncResult) -> Void
    ) {
        syncQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.loginWithSmsCodeImpl(
                mobile: mobile,
                smsCode: smsCode,
                nonce: nonce,
                onProgress: { text in
                    DispatchQueue.main.async { onProgress(text) }
                }
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func synchronize(
        manual: Bool = true,
        fullSemester: Bool = false,
        onProgress: @escaping (String) -> Void = { _ in },
        completion: @escaping (SyncResult) -> Void
    ) {
        syncQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.synchronizeImpl(
                manual: manual,
                fullSemester: fullSemester,
                onProgress: { text in
                    DispatchQueue.main.async { onProgress(text) }
                }
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func synchronizeAcademic(
        manual: Bool = true,
        onProgress: @escaping (String) -> Void = { _ in },
        completion: @escaping (AcademicSyncResult) -> Void
    ) {
        syncQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.synchronizeAcademicImpl(
                manual: manual,
                onProgress: { text in
                    DispatchQueue.main.async { onProgress(text) }
                }
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Synchronous WebVPN cookie helper used by `UtilitySyncClient` on its background queue.
    public func ensureWebVpnCookie(idToken: String, forceRefresh: Bool = false) throws {
        try ensureWebVpnSession(idToken: idToken, forceRefresh: forceRefresh)
    }

    private func synchronizeAcademicImpl(
        manual: Bool,
        onProgress: (String) -> Void
    ) -> AcademicSyncResult {
        if manual {
            credentialStore.authBlocked = false
        } else if credentialStore.authBlocked {
            return .failure(code: "auth", message: "登录凭证已暂停自动重试。")
        }

        let creds = credentialStore.getCredentials()
        guard creds.isConfigured else {
            return .failure(code: "auth", message: "请先登录校园账号。")
        }

        var currentStage = "准备同步学业数据"
        var useWebVpn = false
        do {
            setRoutingCookie("")
            let activeIdToken = credentialStore.idToken
            guard Self.isJwtValid(activeIdToken) else {
                credentialStore.authBlocked = true
                throw SyncError(code: "auth", message: "校园账号登录态已过期，请重新登录。")
            }

            currentStage = "读取教务入口"
            onProgress(currentStage)
            var bootstrap = loadBootstrapSecret(useWebVpn: false)

            let sessionPair: (String, String)
            do {
                currentStage = "交换教务凭证（校内直连）"
                onProgress(currentStage)
                sessionPair = try exchangeLoginToken(
                    idToken: activeIdToken,
                    bootstrapSecret: bootstrap,
                    useWebVpn: false
                )
            } catch {
                if isFallbackableChannelError(error) {
                    useWebVpn = true
                    currentStage = "切换公网 WebVPN 通道"
                    onProgress(currentStage)
                    sessionPair = try exchangeViaWebVpnWithRetry(
                        idToken: activeIdToken,
                        initialBootstrap: bootstrap
                    ) { updated in
                        bootstrap = updated
                    }
                } else {
                    throw error
                }
            }

            let (token, secretKey) = sessionPair
            credentialStore.sessionToken = token

            let bizRaw = try apiCall(
                path: "/common/get-biz-types",
                params: ["identity": "0", "token": token],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            guard let bizArray = parseJSONArray(bizRaw),
                  let bizFirst = bizArray.first as? [String: Any] else {
                throw SyncError(code: "data", message: "无法获取教务业务类型。")
            }
            let bizId = try identifierOf(bizFirst["id"])

            let semRaw = try apiCall(
                path: "/common/get-semester",
                params: ["biz_type_id": bizId, "token": token],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            guard let semObj = parseJSONDict(semRaw),
                  let selectedSemester = selectActiveSemester(semObj: semObj, today: Calendar.current.startOfDay(for: Date())) else {
                throw SyncError(code: "data", message: "未找到当前学期信息。")
            }
            let semesterId = selectedSemester.id

            // 1. Fetch Exam Tasks
            currentStage = "获取考试安排"
            onProgress(currentStage)
            let examsRaw = try apiCall(
                path: "/student/exam/schedule/lesson/get-exam-tasks",
                params: [
                    "biz_type_id": bizId,
                    "semester_id": semesterId,
                    "token": token
                ],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            let examArr = parseJSONArray(examsRaw) ?? []
            var syncedExams: [ExamItem] = []
            for item in examArr {
                guard let o = item as? [String: Any] else { continue }
                let taskId = cleanString(o["exam_task_id"])
                let lessonId = cleanString(o["lesson_id"])
                let date = cleanString(o["date"])
                let id = !taskId.isEmpty ? "sync_\(taskId)" : "sync_\(lessonId)_\(date)"
                let courseName = cleanString(o["course_name"])
                let examType = cleanString(o["exam_type_name"])
                let seatNo = firstNonEmpty([cleanString(o["seat_no"]), cleanString(o["seat_number"])])
                syncedExams.append(
                    ExamItem(
                        id: id,
                        courseCode: cleanString(o["course_code"]),
                        courseName: courseName.isEmpty ? "未命名考试" : courseName,
                        examTypeName: examType.isEmpty ? "期末考试" : examType,
                        date: date,
                        timeStart: cleanString(o["time_start"]),
                        timeEnd: cleanString(o["time_end"]),
                        placeName: ExamItem.cleanPlaceName(cleanString(o["place_name"])),
                        seatNo: seatNo,
                        remark: cleanString(o["remark"]),
                        finished: boolValue(o["finished"]),
                        source: ExamItem.sourceSync
                    )
                )
            }
            let mergedExams = dataStore.mergeSyncedExams(semesterId: semesterId, synced: syncedExams)

            // 2. Fetch All-Semester Grades
            currentStage = "获取全部成绩"
            onProgress(currentStage)
            let gradesRaw = try apiCall(
                path: "/student/exam/grade/get-grades",
                params: [
                    "biz_type_id": bizId,
                    "kind": "all",
                    "token": token
                ],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            let gradesObj = parseJSONDict(gradesRaw) ?? [:]
            let totalCredits = cleanString(gradesObj["total_credits"])
            let totalGp = cleanString(gradesObj["total_gp"])
            let semLessonsArr = (gradesObj["semester_lessons"] as? [[String: Any]]) ?? []
            var semesters: [GradeSemester] = []
            for so in semLessonsArr {
                let semId = cleanString(so["id"])
                let semCode = cleanString(so["code"])
                let semCredits = cleanString(so["semester_credits"])
                let semGp = cleanString(so["semester_gp"])
                let lesArr = (so["lessons"] as? [[String: Any]]) ?? []
                var lessons: [GradeLesson] = []
                for lo in lesArr {
                    let creditStr = cleanString(lo["course_credit"])
                    let gpStr = cleanString(lo["course_gp"])
                    let subArr = (lo["exam_grades"] as? [[String: Any]]) ?? []
                    var subs: [GradeSubItem] = []
                    for sub in subArr {
                        subs.append(
                            GradeSubItem(
                                type: cleanString(sub["type"]),
                                scoreText: cleanString(sub["score_text"]),
                                passed: boolValueDefaultTrue(sub["passed"])
                            )
                        )
                    }
                    let lessonId = cleanString(lo["id"])
                    let courseCode = cleanString(lo["course_code"])
                    let courseName = cleanString(lo["course_name"])
                    lessons.append(
                        GradeLesson(
                            id: lessonId.isEmpty ? "\(semId)_\(courseCode)_\(courseName)" : lessonId,
                            courseCode: courseCode,
                            courseName: courseName,
                            credit: Double(creditStr) ?? 0.0,
                            creditText: creditStr.isEmpty ? "0" : creditStr,
                            gp: Double(gpStr) ?? 0.0,
                            gpText: gpStr.isEmpty ? "0.0" : gpStr,
                            scoreText: cleanString(lo["score_text"]),
                            passed: boolValueDefaultTrue(lo["passed"]),
                            courseType: cleanString(lo["course_type"]),
                            subGrades: subs
                        )
                    )
                }
                semesters.append(
                    GradeSemester(
                        id: semId.isEmpty ? semCode : semId,
                        code: semCode.isEmpty ? "学期 \(semId)" : semCode,
                        semesterCredits: semCredits,
                        semesterGp: semGp,
                        lessons: lessons
                    )
                )
            }

            let gradeSnapshot = GradeSnapshot(
                totalCredits: totalCredits,
                totalGp: totalGp,
                semesters: semesters,
                updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
            )
            dataStore.saveGrades(gradeSnapshot)

            let channel = useWebVpn ? "公网 WebVPN" : "校内直连"
            return .success(
                exams: mergedExams,
                grades: gradeSnapshot,
                note: "已通过\(channel)同步 \(syncedExams.count) 场考试、\(semesters.count) 个学期成绩。"
            )
        } catch let err as SyncError {
            if err.code == "auth" {
                credentialStore.authBlocked = true
            }
            return .failure(code: err.code, message: err.message)
        } catch {
            if case .failure(let code, let msg) = mapSystemError(error, stage: currentStage) {
                return .failure(code: code, message: msg)
            }
            return .failure(code: "data", message: "同步考试与成绩失败。")
        }
    }

    private func cleanString(_ value: Any?) -> String {
        guard let v = value, !(v is NSNull) else { return "" }
        let s = "\(v)".trimmingCharacters(in: .whitespacesAndNewlines)
        return s.lowercased() == "null" ? "" : s
    }

    private func boolValueDefaultTrue(_ any: Any?) -> Bool {
        guard let any = any, !(any is NSNull) else { return true }
        if let b = any as? Bool { return b }
        if let n = any as? NSNumber { return n.boolValue }
        if let s = any as? String {
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lower == "false" || lower == "0" || lower == "否" { return false }
            return true
        }
        return true
    }

    // MARK: - Synchronous Background Implementations (Executed on `syncQueue`)

    private func recordBreadcrumb(_ step: String) {
        UserDefaults.standard.set(step, forKey: "drift_last_login_breadcrumb")
        UserDefaults.standard.synchronize()
    }

    private func loginWithPasswordAndSyncImpl(
        username: String,
        password: String,
        onProgress: (String) -> Void
    ) -> SyncResult {
        recordBreadcrumb("1:enter_password_login")
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUser.isEmpty, !password.isEmpty else {
            return .failure(code: "auth", message: "请填写学号和密码。")
        }
        let stage = "换取登录凭证(passwordLogin)"
        do {
            onProgress("验证账号并换取凭证")
            recordBreadcrumb("2:call_cas_passwordLogin")
            let (idToken, refreshToken) = try passwordLogin(username: cleanUser, password: password)
            recordBreadcrumb("3:save_keychain_token")
            credentialStore.saveTokenSession(username: cleanUser, idToken: idToken, refreshToken: refreshToken)
            recordBreadcrumb("4:start_synchronize")
            let res = synchronizeImpl(manual: true, onProgress: onProgress)
            recordBreadcrumb("done")
            return res
        } catch let err as SyncError {
            recordBreadcrumb("err:\(err.code)")
            return .failure(code: err.code, message: err.message)
        } catch {
            recordBreadcrumb("sys_err:\(error.localizedDescription)")
            return mapSystemError(error, stage: stage)
        }
    }

    private func requestSmsCodeImpl(mobile: String) -> Result<String, Error> {
        var stage = "短信初始化(smsInit)"
        do {
            let cleanMobile = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
            guard cleanMobile.count == 11, cleanMobile.allSatisfy({ $0.isNumber }) else {
                throw SyncError(code: "auth", message: "请输入有效的 11 位手机号。")
            }
            let initRaw = try executeRequest(
                url: "\(Self.authHost)/token/passwordless/smsInit",
                formBody: nil,
                tokenHeader: "",
                isAuthEndpoint: true,
                isAsset: false,
                httpMethod: "GET",
                stageLabel: stage
            )
            guard let initJson = parseJSONDict(initRaw) else {
                throw SyncError(code: "json", message: "[\(stage)] 返回格式异常。")
            }
            guard intValue(initJson["code"]) == 0 else {
                throw SyncError(code: "auth", message: "[\(stage)] \(extractServerMessage(initRaw, fallback: "短信登录初始化失败。"))")
            }
            let initDataObj = initJson["data"] as? [String: Any]
            let initDataStr = (initJson["data"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let initNonce = firstNonEmpty([
                initDataObj?["nonce"] as? String,
                initJson["nonce"] as? String,
                initDataStr
            ])
            guard !initNonce.isEmpty else {
                throw SyncError(code: "data", message: "[\(stage)] 未能获取短信会话校验码。")
            }

            stage = "发送短信验证码(smsSend)"
            let sendQuery = Self.encodeFormOrdered([
                ("mobile", cleanMobile),
                ("nonce", initNonce)
            ])
            let sendRaw = try executeRequest(
                url: "\(Self.authHost)/token/passwordless/smsSend?\(sendQuery)",
                formBody: "{}",
                tokenHeader: "",
                isAuthEndpoint: true,
                isAsset: false,
                httpMethod: "POST",
                stageLabel: stage
            )
            guard let sendJson = parseJSONDict(sendRaw) else {
                throw SyncError(code: "json", message: "[\(stage)] 返回格式异常。")
            }
            guard intValue(sendJson["code"]) == 0 else {
                throw SyncError(code: "auth", message: "[\(stage)] \(extractServerMessage(sendRaw, fallback: "发送短信验证码失败。"))")
            }
            let sendData = sendJson["data"] as? [String: Any]
            if let successFlag = sendData?["success"] as? Bool, !successFlag {
                throw SyncError(code: "auth", message: "[\(stage)] \(extractServerMessage(sendRaw, fallback: "发送短信验证码失败。"))")
            }
            let sendDataStr = (sendJson["data"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let updatedNonce = firstNonEmpty([
                sendData?["nonce"] as? String,
                sendJson["nonce"] as? String,
                (sendDataStr.count >= 8 && !sendDataStr.contains(" ")) ? sendDataStr : nil,
                initNonce
            ])
            return .success(updatedNonce)
        } catch {
            return .failure(error)
        }
    }

    private func loginWithSmsCodeImpl(
        mobile: String,
        smsCode: String,
        nonce: String,
        onProgress: (String) -> Void
    ) -> SyncResult {
        let cleanMobile = mobile.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCode = smsCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanMobile.count == 11, !cleanCode.isEmpty, !nonce.isEmpty else {
            return .failure(code: "auth", message: "请填写手机号并先获取有效短信验证码。")
        }
        let stage = "短信验证码登录(smsLogin)"
        do {
            onProgress("校验短信验证码")
            func callSmsLogin(paramName: String) throws -> String {
                let query = Self.encodeFormOrdered([
                    ("mobile", cleanMobile),
                    (paramName, cleanCode),
                    ("appId", "APP_ID"),
                    ("deviceId", "DEVICE_ID"),
                    ("osType", "OS_TYPE"),
                    ("geo", "GEO"),
                    ("nonce", nonce)
                ])
                return try executeRequest(
                    url: "\(Self.authHost)/token/passwordless/smsLogin?\(query)",
                    formBody: "{}",
                    tokenHeader: "",
                    isAuthEndpoint: true,
                    isAsset: false,
                    httpMethod: "POST",
                    stageLabel: stage
                )
            }

            let raw: String
            do {
                raw = try callSmsLogin(paramName: "smscode")
            } catch let firstErr as SyncError where firstErr.code == "auth" {
                if let fallbackRaw = try? callSmsLogin(paramName: "smsCode"), !fallbackRaw.isEmpty {
                    raw = fallbackRaw
                } else {
                    throw firstErr
                }
            }

            guard let json = parseJSONDict(raw) else {
                throw SyncError(code: "json", message: "[\(stage)] 返回格式异常。")
            }
            let data = json["data"] as? [String: Any]
            let idToken = (data?["idToken"] as? String) ?? ""
            let refreshToken = (data?["refreshToken"] as? String) ?? ""
            guard intValue(json["code"]) == 0, Self.isJwtValid(idToken) else {
                throw SyncError(code: "auth", message: "[\(stage)] \(extractServerMessage(raw, fallback: "短信验证码错误或已过期。"))")
            }
            credentialStore.saveSmsSession(mobile: cleanMobile, idToken: idToken, refreshToken: refreshToken)
            return synchronizeImpl(manual: true, onProgress: onProgress)
        } catch let err as SyncError {
            return .failure(code: err.code, message: err.message)
        } catch {
            return mapSystemError(error, stage: stage)
        }
    }

    private func synchronizeImpl(
        manual: Bool,
        fullSemester: Bool = false,
        onProgress: (String) -> Void
    ) -> SyncResult {
        if manual {
            credentialStore.authBlocked = false
        } else if credentialStore.authBlocked {
            return .failure(code: "auth", message: "登录凭证已暂停自动重试，请在 App 内重新登录。")
        }

        let creds = credentialStore.getCredentials()
        guard creds.isConfigured else {
            return .failure(code: "auth", message: "请先登录学号或手机号。")
        }

        var currentStage = "准备同步"
        var useWebVpn = false
        do {
            setRoutingCookie("")

            let activeIdToken = credentialStore.idToken
            guard Self.isJwtValid(activeIdToken) else {
                credentialStore.authBlocked = true
                throw SyncError(code: "auth", message: "校园账号登录态已过期，请重新登录验证。")
            }

            currentStage = "读取教务入口"
            onProgress(currentStage)
            var bootstrap = loadBootstrapSecret(useWebVpn: false)

            let sessionPair: (String, String)
            do {
                currentStage = "交换教务凭证（校内直连）"
                onProgress(currentStage)
                sessionPair = try exchangeLoginToken(
                    idToken: activeIdToken,
                    bootstrapSecret: bootstrap,
                    useWebVpn: false
                )
            } catch {
                if isFallbackableChannelError(error) {
                    useWebVpn = true
                    currentStage = "切换公网 WebVPN 通道"
                    onProgress(currentStage)
                    sessionPair = try exchangeViaWebVpnWithRetry(
                        idToken: activeIdToken,
                        initialBootstrap: bootstrap
                    ) { updated in
                        bootstrap = updated
                    }
                } else {
                    throw error
                }
            }

            let (token, secretKey) = sessionPair
            credentialStore.sessionToken = token

            currentStage = useWebVpn ? "读取教务业务类型（公网）" : "读取教务业务类型"
            onProgress(currentStage)
            let bizRaw = try apiCall(
                path: "/common/get-biz-types",
                params: ["identity": "0", "token": token],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            guard let bizArray = parseJSONArray(bizRaw), bizArray.count == 1,
                  let bizFirst = bizArray.first as? [String: Any] else {
                throw SyncError(code: "data", message: "教务业务类型数量不唯一，已取消覆盖本地缓存。")
            }
            let bizId = try identifierOf(bizFirst["id"])

            currentStage = "读取当前学期"
            onProgress(currentStage)
            let semRaw = try apiCall(
                path: "/common/get-semester",
                params: ["biz_type_id": bizId, "token": token],
                signKey: secretKey,
                useWebVpn: useWebVpn
            )
            guard let semObj = parseJSONDict(semRaw) else {
                throw SyncError(code: "json", message: "学期数据格式异常。")
            }
            let today = Calendar.current.startOfDay(for: Date())
            guard let selectedCandidate = selectActiveSemester(semObj: semObj, today: today) else {
                throw SyncError(code: "data", message: "未在教务系统中找到可用的学期信息。")
            }
            let semesterId = selectedCandidate.id
            let semesterCode = (selectedCandidate.raw["code"] as? String) ?? ""

            let cal = Calendar.current
            var startDate = selectedCandidate.startDate.map { ScheduleParser.alignToMonday($0, calendar: cal) }
            let queryStart = startDate ?? ScheduleParser.alignToMonday(
                cal.date(byAdding: .day, value: -28, to: today) ?? today,
                calendar: cal
            )
            let queryEnd = selectedCandidate.endDate ?? (
                cal.date(byAdding: .day, value: 22 * 7, to: queryStart) ?? queryStart
            )
            let spanDays = cal.dateComponents([.day], from: queryStart, to: queryEnd).day ?? -1
            guard spanDays >= 0 && spanDays < 378 else {
                throw SyncError(code: "data", message: "学期起止日期范围异常。")
            }

            let currentWeekMonday = ScheduleParser.alignToMonday(today, calendar: cal)
            let fetchStart: Date = (!fullSemester && currentWeekMonday > queryStart && currentWeekMonday <= queryEnd)
                ? currentWeekMonday
                : queryStart
            let fetchStartWeek = (cal.dateComponents([.day], from: queryStart, to: fetchStart).day ?? 0) / 7 + 1

            var allRows: [[String: Any]] = []
            var cursor = fetchStart
            while cursor <= queryEnd {
                let daysFromStart = cal.dateComponents([.day], from: queryStart, to: cursor).day ?? 0
                let weekNum = daysFromStart / 7 + 1
                currentStage = useWebVpn ? "读取第 \(weekNum) 周课表（公网）" : "读取第 \(weekNum) 周课表"
                onProgress(currentStage)

                if cursor != fetchStart {
                    Thread.sleep(forTimeInterval: 0.3)
                }

                let weekEndCandidate = cal.date(byAdding: .day, value: 6, to: cursor) ?? cursor
                let weekEnd = min(weekEndCandidate, queryEnd)
                let weekRaw = try apiCall(
                    path: "/student/course/schedule/get-course-tables",
                    params: [
                        "biz_type_id": bizId,
                        "semester_id": semesterId,
                        "start_date": ScheduleParser.formatDateOnly(cursor),
                        "end_date": ScheduleParser.formatDateOnly(weekEnd),
                        "token": token
                    ],
                    signKey: secretKey,
                    useWebVpn: useWebVpn
                )
                guard let weekRows = parseJSONArray(weekRaw) else {
                    throw SyncError(code: "json", message: "第 \(weekNum) 周课表响应格式异常。")
                }
                for item in weekRows {
                    guard let row = item as? [String: Any],
                          let dateStr = row["date"] as? String else { continue }
                    let rowDate = try ScheduleParser.parseDateOnly(String(dateStr.prefix(10)))
                    guard rowDate >= cursor && rowDate <= weekEnd else {
                        throw SyncError(code: "data", message: "返回课程日期超出查询周范围。")
                    }
                    allRows.append(row)
                    if allRows.count > 10_000 {
                        throw SyncError(code: "data", message: "返回课程条数超出上限。")
                    }
                }
                guard let nextCursor = cal.date(byAdding: .day, value: 7, to: cursor) else { break }
                cursor = nextCursor
            }

            if allRows.isEmpty && dataStore.hasUserScheduleCache {
                let existing = dataStore.loadSchedule()
                if !existing.courses.isEmpty {
                    return .success(
                        schedule: existing,
                        note: "当前学期暂未发布课表（可能处于寒暑假），已保留本地有效课表。"
                    )
                }
            }

            if startDate == nil {
                startDate = ScheduleParser.inferSemesterMonday(from: allRows) ?? queryStart
            }
            let effectiveStart = startDate ?? queryStart
            let effectiveEnd = max(queryEnd, effectiveStart)

            currentStage = "解析并保存课表"
            onProgress(currentStage)
            var normalizedRoot = try normalize(
                semesterId: semesterId,
                semesterCode: semesterCode,
                startDate: effectiveStart,
                endDate: effectiveEnd,
                rows: allRows
            )
            normalizedRoot["lastSyncTime"] = ISO8601DateFormatter().string(from: Date())
            normalizedRoot["semesterMeta"] = selectedCandidate.raw

            // When starting from the current week, preserve already-cached past weeks (< fetchStartWeek) for the same semester
            if fetchStartWeek > 1,
               let oldRaw = dataStore.loadScheduleRawJson(),
               let oldData = oldRaw.data(using: .utf8),
               let oldObj = try? JSONSerialization.jsonObject(with: oldData) as? [String: Any],
               (oldObj["semesterCode"] as? String) == semesterCode,
               let oldCourses = oldObj["courses"] as? [[String: Any]],
               var newCourses = normalizedRoot["courses"] as? [[String: Any]] {
                for oldCourse in oldCourses {
                    guard let oldWeeks = oldCourse["weeks"] as? [Int] else { continue }
                    let pastWeeks = oldWeeks.filter { $0 < fetchStartWeek }
                    guard !pastWeeks.isEmpty else { continue }
                    var preserved = oldCourse
                    preserved["weeks"] = pastWeeks
                    newCourses.append(preserved)
                }
                normalizedRoot["courses"] = newCourses
            }

            let jsonData = try JSONSerialization.data(withJSONObject: normalizedRoot, options: [])
            guard let jsonText = String(data: jsonData, encoding: .utf8) else {
                throw SyncError(code: "storage", message: "无法序列化课表 JSON。")
            }
            let saved = try dataStore.saveScheduleRawJson(jsonText)
            let channelLabel = useWebVpn ? "公网 WebVPN" : "校内直连"
            let rangeLabel = fetchStartWeek > 1 ? "第 \(fetchStartWeek) 周起" : "整学期"
            return .success(
                schedule: saved,
                note: "已通过\(channelLabel)更新\(rangeLabel)课表（\(saved.courses.count) 组课程）。"
            )
        } catch let err as SyncError {
            if err.code == "auth" {
                credentialStore.authBlocked = true
            }
            return .failure(code: err.code, message: err.message)
        } catch {
            return mapSystemError(error, stage: currentStage)
        }
    }

    // MARK: - WebVPN Handshake

    private func isFallbackableChannelError(_ error: Error) -> Bool {
        if let syncErr = error as? SyncError {
            return ["redirect", "timeout", "dns", "offline", "gateway", "tls", "http"].contains(syncErr.code)
        }
        let nsErr = error as NSError
        return nsErr.domain == NSURLErrorDomain
    }

    private func exchangeViaWebVpnWithRetry(
        idToken: String,
        initialBootstrap: String,
        onBootstrapUpdated: (String) -> Void
    ) throws -> (String, String) {
        try ensureWebVpnSession(idToken: idToken, forceRefresh: !credentialStore.hasWebVpnSession())
        let vpnBootstrap = loadBootstrapSecret(useWebVpn: true)
        let activeBootstrap = vpnBootstrap.isEmpty ? initialBootstrap : vpnBootstrap
        onBootstrapUpdated(activeBootstrap)

        do {
            return try exchangeLoginToken(
                idToken: idToken,
                bootstrapSecret: activeBootstrap,
                useWebVpn: true
            )
        } catch let err as SyncError where ["redirect", "auth", "json", "http"].contains(err.code) {
            try ensureWebVpnSession(idToken: idToken, forceRefresh: true)
            return try exchangeLoginToken(
                idToken: idToken,
                bootstrapSecret: activeBootstrap,
                useWebVpn: true
            )
        }
    }

    private func ensureWebVpnSession(idToken: String, forceRefresh: Bool) throws {
        if !forceRefresh && credentialStore.hasWebVpnSession() { return }
        if forceRefresh {
            credentialStore.clearWebVpnSession()
        }

        let query = Self.encodeFormOrdered([
            ("redirectURI", "/student/course-table"),
            ("token", idToken)
        ])
        var currentUrl = "\(Self.webVpnApi)/super/app/index?\(query)"
        var lastCode = 0
        var lastDetail = ""
        var triedCasLoginEntry = false

        for _ in 0..<10 {
            guard let urlObj = URL(string: currentUrl) else { break }
            var req = URLRequest(url: urlObj)
            req.httpMethod = "GET"
            req.setValue(
                "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
                forHTTPHeaderField: "Accept"
            )
            req.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue(Self.wechatReferer, forHTTPHeaderField: "Referer")

            if currentUrl.hasPrefix(Self.webVpnHost) {
                let existingCookie = credentialStore.buildWebVpnCookieHeader()
                if !existingCookie.isEmpty {
                    req.setValue(existingCookie, forHTTPHeaderField: "Cookie")
                }
            } else if currentUrl.hasPrefix(Self.authHost), let host = urlObj.host {
                let casCookie = casCookieJar.cookieHeader(for: host)
                if !casCookie.isEmpty {
                    req.setValue(casCookie, forHTTPHeaderField: "Cookie")
                }
            }

            let (data, httpResp) = try performRequestSync(req)
            lastCode = httpResp.statusCode
            let setCookies = extractSetCookieHeaders(from: httpResp)
            if currentUrl.hasPrefix(Self.authHost), let host = urlObj.host {
                casCookieJar.save(setCookieHeaders: setCookies, for: host)
            }
            rememberWebVpnCookies(setCookies)

            let location = httpResp.value(forHTTPHeaderField: "Location")?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let nextResolved: String
            if (300...399).contains(lastCode), !location.isEmpty,
               let resolved = URL(string: location, relativeTo: urlObj)?.absoluteURL {
                nextResolved = resolved.absoluteString
            } else {
                nextResolved = ""
            }

            let redirectingToAuth = !nextResolved.isEmpty &&
                (nextResolved.hasPrefix(Self.authHost) || isLoginRedirect(nextResolved))
            let authenticatedOnWebVpn = credentialStore.hasWebVpnSession() && (
                (lastCode == 200 && currentUrl.hasPrefix(Self.webVpnHost) && !isLoginRedirect(currentUrl)) ||
                ((300...399).contains(lastCode) && !redirectingToAuth && nextResolved.hasPrefix(Self.webVpnHost) &&
                    (nextResolved.contains("/https/") || nextResolved.contains("/app-web/") || nextResolved == "\(Self.webVpnHost)/"))
            )
            if authenticatedOnWebVpn {
                return
            }

            let bodyText = (300...399).contains(lastCode) ? "" : (String(data: data, encoding: .utf8) ?? "")
            lastDetail = extractServerMessage(bodyText, fallback: String(location.prefix(80)))

            if (300...399).contains(lastCode), !nextResolved.isEmpty {
                var nextUrl = nextResolved
                if nextUrl.contains("/cas/login") && !nextUrl.contains("idToken=") {
                    let sep = nextUrl.contains("?") ? "&" : "?"
                    nextUrl = "\(nextUrl)\(sep)idToken=\(Self.percentEncode(idToken))"
                }
                currentUrl = nextUrl
            } else if !triedCasLoginEntry {
                triedCasLoginEntry = true
                currentUrl = "\(Self.webVpnHost)/login?cas_login=true"
            } else {
                break
            }
        }

        if !credentialStore.hasWebVpnSession() {
            let suffix = lastDetail.isEmpty ? "" : "：\(lastDetail)"
            throw SyncError(code: "auth", message: "公网 WebVPN 换票未获取到会话凭证（HTTP \(lastCode)）\(suffix)")
        }
    }

    // MARK: - Core Protocol Requests

    private func passwordLogin(username: String, password: String) throws -> (String, String) {
        let query = Self.encodeFormOrdered([
            ("username", username),
            ("password", password),
            ("appId", "APP_ID"),
            ("deviceId", "DEVICE_ID"),
            ("osType", "OS_TYPE"),
            ("geo", "GEO")
        ])
        let raw = try executeRequest(
            url: "\(Self.authHost)/token/password/passwordLogin?\(query)",
            formBody: "{}",
            tokenHeader: "",
            isAuthEndpoint: true,
            isAsset: false,
            httpMethod: "POST",
            stageLabel: "账号密码登录(passwordLogin)"
        )
        guard let json = parseJSONDict(raw) else {
            throw SyncError(code: "json", message: "登录接口未返回有效 JSON。")
        }
        let code = intValue(json["code"]) ?? -1
        let data = json["data"] as? [String: Any]
        let idToken = (data?["idToken"] as? String) ?? ""
        let refreshToken = (data?["refreshToken"] as? String) ?? ""
        guard code == 0, Self.isJwtValid(idToken) else {
            throw SyncError(code: "auth", message: extractServerMessage(raw, fallback: "学校拒绝了登录凭证，请检查学号、密码或验证要求。"))
        }
        return (idToken, refreshToken)
    }

    private func loadBootstrapSecret(useWebVpn: Bool) -> String {
        var value = credentialStore.bootstrapSecret.isEmpty ? Self.publicBootstrapSecret : credentialStore.bootstrapSecret
        let url = useWebVpn ? "\(Self.webVpnJwPrefix)/app-web/main.js" : "\(Self.jwHost)/app-web/main.js"
        if let script = try? executeRequest(
            url: url,
            formBody: nil,
            tokenHeader: "",
            isAuthEndpoint: false,
            isAsset: true,
            httpMethod: "GET"
        ),
           let regex = try? NSRegularExpression(pattern: #"BaseContants\.defaultSecret\s*=\s*['"]([^'"\r\n]+)['"]"#),
           let match = regex.firstMatch(in: script, range: NSRange(location: 0, length: (script as NSString).length)),
           match.numberOfRanges > 1 {
            let extracted = (script as NSString).substring(with: match.range(at: 1))
            if !extracted.isEmpty {
                value = extracted
                credentialStore.bootstrapSecret = extracted
            }
        }
        return value
    }

    private func exchangeLoginToken(
        idToken: String,
        bootstrapSecret: String,
        useWebVpn: Bool
    ) throws -> (String, String) {
        let raw = try apiCall(
            path: "/super/app/login-token",
            params: ["userToken": idToken],
            signKey: bootstrapSecret,
            isAuthentication: true,
            useWebVpn: useWebVpn
        )
        guard let obj = parseJSONDict(raw) else {
            throw SyncError(code: "json", message: "教务登录态响应格式异常。")
        }
        let identity = "\(obj["cur_identity"] ?? "")"
        let loginStatus = "\(obj["login_status"] ?? "")"
        let token = (obj["token"] as? String) ?? ""
        let secret = (obj["secret"] as? String) ?? ""
        guard identity == "0", loginStatus == "true", !token.isEmpty, !secret.isEmpty,
              !token.contains("\r"), !token.contains("\n") else {
            throw SyncError(code: "auth", message: "教务系统登录态交换失败。")
        }
        return (token, secret)
    }

    private func apiCall(
        path: String,
        params: [String: String],
        signKey: String,
        isAuthentication: Bool = false,
        useWebVpn: Bool = false
    ) throws -> String {
        let signed = Self.signParams(params, key: signKey)
        let body = Self.encodeForm(signed)
        let url = useWebVpn ? "\(Self.webVpnApi)\(path)?\(Self.webVpnQueryFlag)" : "\(Self.apiBase)\(path)"
        let raw = try executeRequest(
            url: url,
            formBody: body,
            tokenHeader: params["token"] ?? "",
            isAuthEndpoint: isAuthentication,
            isAsset: false,
            httpMethod: "POST"
        )
        guard let envelope = parseJSONDict(raw) else {
            throw SyncError(code: "json", message: "接口返回内容不是预期 JSON。")
        }
        let errCode = (envelope["err_code"] as? String) ?? ""
        guard errCode == "00000" else {
            throw SyncError(code: isAuthentication ? "auth" : "data", message: "教务接口返回异常码：\(errCode)")
        }
        let businessData = (envelope["business_data"] as? String) ?? ""
        return try Self.decodeBase64Utf8(businessData)
    }

    private func executeRequest(
        url: String,
        formBody: String?,
        tokenHeader: String,
        isAuthEndpoint: Bool,
        isAsset: Bool,
        httpMethod: String,
        stageLabel: String = ""
    ) throws -> String {
        let isCasHost = url.hasPrefix("\(Self.authHost)/")
        let isWebVpnHost = url.hasPrefix("\(Self.webVpnHost)/")
        guard isCasHost || isWebVpnHost || url.hasPrefix("\(Self.jwHost)/") else {
            throw SyncError(code: "data", message: "非受信任域名")
        }

        var targetUrl = url
        var redirects = 0
        var retries = 0

        while true {
            guard let urlObj = URL(string: targetUrl) else {
                throw SyncError(code: "data", message: "无效请求地址")
            }
            var req = URLRequest(url: urlObj)
            req.httpMethod = httpMethod
            req.setValue(
                isCasHost ? "application/json" : (isAsset ? "*/*" : "application/json, text/plain, */*"),
                forHTTPHeaderField: "Accept"
            )
            req.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
            req.setValue(isCasHost ? Self.casUserAgent : Self.userAgent, forHTTPHeaderField: "User-Agent")

            if isCasHost {
                req.setValue(Self.wechatReferer, forHTTPHeaderField: "Referer")
                req.setValue("1", forHTTPHeaderField: "xweb_xhr")
                req.setValue("cross-site", forHTTPHeaderField: "Sec-Fetch-Site")
                req.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
                req.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
                if httpMethod == "GET" {
                    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                }
                if let host = urlObj.host {
                    let cookie = casCookieJar.cookieHeader(for: host)
                    if !cookie.isEmpty {
                        req.setValue(cookie, forHTTPHeaderField: "Cookie")
                    }
                }
            } else if isWebVpnHost {
                req.setValue(Self.webVpnHost, forHTTPHeaderField: "Origin")
                req.setValue("\(Self.webVpnJwPrefix)/app-web/", forHTTPHeaderField: "Referer")
                if !tokenHeader.isEmpty {
                    req.setValue(tokenHeader, forHTTPHeaderField: "token")
                }
                var cookieParts: [String] = []
                let vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if !vpnCookie.isEmpty { cookieParts.append(vpnCookie) }
                let rc = getRoutingCookie()
                if !rc.isEmpty { cookieParts.append("SVRNAME=\(rc)") }
                if !cookieParts.isEmpty {
                    req.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")
                }
            } else {
                req.setValue(Self.jwHost, forHTTPHeaderField: "Origin")
                req.setValue("\(Self.jwHost)/app-web/", forHTTPHeaderField: "Referer")
                if !tokenHeader.isEmpty {
                    req.setValue(tokenHeader, forHTTPHeaderField: "token")
                }
                let rc = getRoutingCookie()
                if !rc.isEmpty {
                    req.setValue("SVRNAME=\(rc)", forHTTPHeaderField: "Cookie")
                }
            }

            if httpMethod != "GET" {
                req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                req.httpBody = Data((formBody ?? "").utf8)
            }

            let (data, httpResp) = try performRequestSync(req)
            let status = httpResp.statusCode
            let setCookies = extractSetCookieHeaders(from: httpResp)
            if isCasHost, let host = urlObj.host {
                casCookieJar.save(setCookieHeaders: setCookies, for: host)
            } else if isWebVpnHost {
                rememberWebVpnCookies(setCookies)
                rememberRoutingCookie(setCookies)
            } else {
                rememberRoutingCookie(setCookies)
            }

            if (300...399).contains(status) {
                let location = httpResp.value(forHTTPHeaderField: "Location") ?? ""
                if isAsset && redirects < 3, let resolved = URL(string: location, relativeTo: urlObj)?.absoluteURL,
                   resolved.absoluteString.hasPrefix("\(Self.jwHost)/") {
                    targetUrl = resolved.absoluteString
                    redirects += 1
                    continue
                }
                if !isAsset && isAuthEndpoint && !(!isWebVpnHost && location.hasPrefix("\(Self.webVpnHost)/")) && isLoginRedirect(location) {
                    throw SyncError(code: "auth", message: prefixStage(stageLabel, "登录态已失效，需重新验证。"))
                }
                throw SyncError(code: "redirect", message: prefixStage(stageLabel, "学校接口返回了跳转（HTTP \(status)），已中止发送凭证。"))
            }

            if Self.retryableStatusCodes.contains(status) && !isCasHost && !isAuthEndpoint && retries < 2 {
                retries += 1
                Thread.sleep(forTimeInterval: 0.6 * Double(retries))
                continue
            }

            let text = String(data: data, encoding: .utf8) ?? ""
            if status == 401 || status == 403 || (isCasHost && (400...499).contains(status) && status != 429) {
                let serverMsg = extractServerMessage(text)
                let detail = serverMsg.isEmpty ? "" : "：\(serverMsg)"
                throw SyncError(code: "auth", message: prefixStage(stageLabel, "鉴权被拒绝（HTTP \(status)）\(detail)"))
            }
            if status >= 500 || status == 429 {
                let serverMsg = extractServerMessage(text)
                let detail = serverMsg.isEmpty ? "" : "：\(serverMsg)"
                throw SyncError(code: "gateway", message: prefixStage(stageLabel, "学校网关暂时不可用（HTTP \(status)）\(detail)"))
            }
            if status == 408 {
                throw SyncError(code: "timeout", message: prefixStage(stageLabel, "请求超时（HTTP 408）。"))
            }
            guard status == 200 else {
                let serverMsg = extractServerMessage(text)
                let detail = serverMsg.isEmpty ? "" : "：\(serverMsg)"
                throw SyncError(code: "http", message: prefixStage(stageLabel, "非预期 HTTP 状态：\(status)\(detail)"))
            }
            guard data.count <= ScheduleParser.maxCacheBytes else {
                throw SyncError(code: "data", message: prefixStage(stageLabel, "接口响应体积超出限制。"))
            }
            return text
        }
    }

    /// Lock-guarded synchronous URLSession request executed strictly on `syncQueue`.
    private func performRequestSync(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let semaphore = DispatchSemaphore(value: 0)
        let stateLock = NSLock()
        var completed = false
        var capturedData: Data?
        var capturedResponse: URLResponse?
        var capturedError: Error?

        let task = session.dataTask(with: request) { data, response, error in
            stateLock.lock()
            if !completed {
                completed = true
                capturedData = data
                capturedResponse = response
                capturedError = error
                semaphore.signal()
            }
            stateLock.unlock()
        }
        task.resume()

        let waitResult = semaphore.wait(timeout: .now() + 20)
        if waitResult == .timedOut {
            stateLock.lock()
            completed = true
            stateLock.unlock()
            task.cancel()
            throw SyncError(code: "timeout", message: "网络请求超时，请稍后重试。")
        }

        if let error = capturedError {
            throw error
        }
        guard let http = capturedResponse as? HTTPURLResponse else {
            throw SyncError(code: "offline", message: "未收到有效 HTTP 响应。")
        }
        return (capturedData ?? Data(), http)
    }

    // MARK: - Normalize & Semester Selection

    private struct CourseKey: Hashable {
        let lessonId: String
        let courseCode: String
        let name: String
        let weekday: Int
        let startSection: Int
        let endSection: Int
        let rooms: [String]
        let teachers: [String]
    }

    private struct SectionPair: Hashable {
        let start: Int
        let end: Int
    }

    private func normalize(
        semesterId: String,
        semesterCode: String,
        startDate: Date,
        endDate: Date,
        rows: [[String: Any]]
    ) throws -> [String: Any] {
        let cal = Calendar.current
        var groups: [CourseKey: Set<Int>] = [:]
        var keyOrder: [CourseKey] = []
        var sectionTimes: [SectionPair: (String, String)] = [:]

        for row in rows {
            guard let dateStr = row["date"] as? String else { continue }
            let date = try ScheduleParser.parseDateOnly(String(dateStr.prefix(10)))
            guard date >= startDate && date <= endDate else {
                throw SyncError(code: "data", message: "课程日期超出学期范围。")
            }
            guard let startSec = intValue(row["start_unit"]),
                  let endSec = intValue(row["end_unit"]),
                  (1...30).contains(startSec), startSec <= endSec, endSec <= 30,
                  let startTime = row["start_time"] as? String,
                  let endTime = row["end_time"] as? String else {
                continue
            }
            let sMin = try ScheduleParser.parseMinutes(startTime)
            let eMin = try ScheduleParser.parseMinutes(endTime)
            guard eMin > sMin else { continue }

            let timeKey = SectionPair(start: startSec, end: endSec)
            sectionTimes[timeKey] = (startTime, endTime)

            let rawWeekday = cal.component(.weekday, from: date)
            let isoWeekday = rawWeekday == 1 ? 7 : rawWeekday - 1
            let key = CourseKey(
                lessonId: (try? identifierOf(row["lesson_id"])) ?? "",
                courseCode: "\(row["course_code"] ?? "")",
                name: (row["course_name"] as? String) ?? "",
                weekday: isoWeekday,
                startSection: startSec,
                endSection: endSec,
                rooms: extractNames(row["rooms"]),
                teachers: extractNames(row["teachers"])
            )
            let days = cal.dateComponents([.day], from: startDate, to: date).day ?? 0
            let weekNum = days / 7 + 1
            if groups[key] == nil {
                keyOrder.append(key)
                groups[key] = [weekNum]
            } else {
                groups[key]?.insert(weekNum)
            }
        }

        let coursesArray: [[String: Any]] = keyOrder.map { k in
            [
                "lessonId": k.lessonId,
                "courseCode": k.courseCode,
                "name": k.name,
                "weekday": k.weekday,
                "startSection": k.startSection,
                "endSection": k.endSection,
                "rooms": k.rooms,
                "teachers": k.teachers,
                "weeks": (groups[k] ?? []).sorted()
            ]
        }

        let sectionTimesArray: [[String: Any]] = sectionTimes
            .sorted { ($0.key.start, $0.key.end) < ($1.key.start, $1.key.end) }
            .map { pair, times in
                [
                    "startSection": pair.start,
                    "endSection": pair.end,
                    "startTime": times.0,
                    "endTime": times.1
                ]
            }

        return [
            "semesterId": semesterId,
            "semesterCode": semesterCode,
            "semesterStartDate": ScheduleParser.formatDateOnly(startDate),
            "semesterEndDate": ScheduleParser.formatDateOnly(endDate),
            "coverage": ["complete": true],
            "courses": coursesArray,
            "sectionTimes": sectionTimesArray,
            "overrides": [String: Any]()
        ]
    }

    private struct SemesterCandidate {
        let id: String
        let raw: [String: Any]
        let startDate: Date?
        let endDate: Date?
        let isMarkedCurrent: Bool
    }

    private func selectActiveSemester(semObj: [String: Any], today: Date) -> SemesterCandidate? {
        let curId = try? identifierOf(semObj["cur_semester_id"])
        guard let arr = semObj["semesters"] as? [[String: Any]] else { return nil }
        var candidates: [SemesterCandidate] = []
        for item in arr {
            guard let id = try? identifierOf(item["id"]) else { continue }
            let start = extractDateField(item, keys: ["start_date", "startDate", "begin_date", "beginDate"])
            let end = extractDateField(item, keys: ["end_date", "endDate"])
            let markedCurrent = (curId != nil && id == curId) ||
                boolValue(item["current"]) ||
                boolValue(item["is_current"]) ||
                boolValue(item["isCurrent"])
            candidates.append(SemesterCandidate(id: id, raw: item, startDate: start, endDate: end, isMarkedCurrent: markedCurrent))
        }
        guard !candidates.isEmpty else { return nil }

        let containingToday = candidates.filter { c in
            guard let s = c.startDate, let e = c.endDate else { return false }
            return today >= s && today <= e
        }
        if !containingToday.isEmpty {
            return containingToday.first(where: { $0.isMarkedCurrent }) ?? containingToday.last
        }
        if let marked = candidates.first(where: { $0.isMarkedCurrent }) {
            return marked
        }
        if let past = candidates
            .filter({ ($0.startDate ?? .distantFuture) <= today })
            .max(by: { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }) {
            return past
        }
        return candidates
            .filter { $0.startDate != nil }
            .min(by: { ($0.startDate ?? .distantFuture) < ($1.startDate ?? .distantFuture) })
            ?? candidates.last
    }

    // MARK: - Helpers & Crypto (iOS 13 Safe)

    private func extractSetCookieHeaders(from response: HTTPURLResponse) -> [String] {
        var result: [String] = []
        for (k, v) in response.allHeaderFields {
            if let keyStr = k as? String, keyStr.lowercased() == "set-cookie", let valStr = v as? String {
                let parts = valStr.components(separatedBy: ", ")
                var current = ""
                for part in parts {
                    if current.isEmpty {
                        current = part
                    } else if part.contains("=") && !part.lowercased().hasPrefix("expires=") {
                        let beforeEq = part.split(separator: "=", maxSplits: 1).first.map(String.init) ?? ""
                        if !beforeEq.contains(" ") {
                            result.append(current)
                            current = part
                            continue
                        }
                        current += ", " + part
                    } else {
                        current += ", " + part
                    }
                }
                if !current.isEmpty { result.append(current) }
            }
        }
        return result
    }

    private func rememberWebVpnCookies(_ setCookies: [String]) {
        for header in setCookies {
            let pair = header.split(separator: ";", maxSplits: 1).first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let eq = pair.firstIndex(of: "=") else { continue }
            let name = String(pair[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(pair[pair.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty && value.count <= 4096 else { continue }
            switch name {
            case "wengine_vpn_ticketwebvpn_hstc_edu_cn": credentialStore.webVpnTicket = value
            case "route": credentialStore.webVpnRoute = value
            case "refresh": credentialStore.webVpnRefresh = value
            default: break
            }
        }
    }

    private func rememberRoutingCookie(_ setCookies: [String]) {
        for header in setCookies {
            let pair = header.split(separator: ";", maxSplits: 1).first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if pair.hasPrefix("SVRNAME=") {
                let value = String(pair.dropFirst("SVRNAME=".count))
                if value.count <= 4096 {
                    setRoutingCookie(value)
                }
            }
        }
    }

    private func getRoutingCookie() -> String {
        routingLock.lock()
        defer { routingLock.unlock() }
        return routingCookie
    }

    private func setRoutingCookie(_ value: String) {
        routingLock.lock()
        routingCookie = value
        routingLock.unlock()
    }

    private func isLoginRedirect(_ location: String) -> Bool {
        let lower = location.lowercased()
        return lower.contains("/cas/login") ||
            lower.contains("/token/login") ||
            lower.contains("/authserver/login") ||
            lower.range(of: #"/login(?:[/?#]|$)"#, options: .regularExpression) != nil
    }

    private func extractNames(_ value: Any?) -> [String] {
        guard let arr = value as? [[String: Any]] else { return [] }
        let names = arr.compactMap { ($0["name"] as? String)?.isEmpty == false ? ($0["name"] as? String) : nil }
        return Array(Set(names)).sorted()
    }

    private func identifierOf(_ value: Any?) throws -> String {
        if let s = value as? String, !s.isEmpty { return s }
        if let n = value as? NSNumber { return String(n.int64Value) }
        throw SyncError(code: "data", message: "无效标识字段")
    }

    private func extractDateField(_ obj: [String: Any], keys: [String]) -> Date? {
        for k in keys {
            if let raw = obj[k] as? String {
                let prefix = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
                if let parsed = try? ScheduleParser.parseDateOnly(prefix) {
                    return parsed
                }
            }
        }
        return nil
    }

    private func parseJSONDict(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func parseJSONArray(_ text: String) -> [Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [Any]
    }

    private func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private func boolValue(_ any: Any?) -> Bool {
        if let b = any as? Bool { return b }
        if let n = any as? NSNumber { return n.boolValue }
        if let s = any as? String { return s.lowercased() == "true" || s == "1" }
        return false
    }

    private func firstNonEmpty(_ items: [String?]) -> String {
        for item in items {
            if let s = item?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return s
            }
        }
        return ""
    }

    private func prefixStage(_ stage: String, _ message: String) -> String {
        stage.isEmpty ? message : "[\(stage)] \(message)"
    }

    private func extractServerMessage(_ rawBody: String, fallback: String = "") -> String {
        let trimmed = rawBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }
        if let json = parseJSONDict(trimmed) {
            let dataObj = json["data"] as? [String: Any]
            let candidates: [String?] = [
                dataObj?["message"] as? String,
                dataObj?["msg"] as? String,
                json["message"] as? String,
                json["msg"] as? String,
                json["err_msg"] as? String,
                json["error_description"] as? String,
                json["error"] as? String
            ]
            let msg = firstNonEmpty(candidates)
            if !msg.isEmpty { return msg }
            return String(trimmed.prefix(160))
        }
        let plain = trimmed
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? fallback : String(plain.prefix(160))
    }

    private func mapSystemError(_ error: Error, stage: String) -> SyncResult {
        let nsErr = error as NSError
        if nsErr.domain == NSURLErrorDomain {
            switch nsErr.code {
            case NSURLErrorTimedOut:
                return .failure(code: "timeout", message: "[\(stage)] 请求超时，请稍后重试。")
            case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
                return .failure(code: "dns", message: "[\(stage)] 无法解析学校域名，请检查网络。")
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return .failure(code: "offline", message: "[\(stage)] 网络连接中断，请检查网络设置。")
            default:
                return .failure(code: "offline", message: "[\(stage)] 网络请求失败：\(error.localizedDescription)")
            }
        }
        return .failure(code: "data", message: "[\(stage)] 处理异常：\(error.localizedDescription)")
    }

    // MARK: - Static Signing & Encoding Utilities

    public static func md5Upper(_ text: String) -> String {
        let data = Data(text.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes { rawBuffer in
            if let base = rawBuffer.baseAddress {
                CC_MD5(base, CC_LONG(data.count), &digest)
            }
        }
        return digest.map { String(format: "%02X", $0) }.joined()
    }

    public static func signParams(
        _ params: [String: String],
        key: String,
        timestamp: String = String(Int64(Date().timeIntervalSince1970 * 1000)),
        random: String = String(Int.random(in: 0..<100_000))
    ) -> [String: String] {
        let sortedValues = params.keys.sorted().compactMap { params[$0] }
        let raw = ([key] + sortedValues + [timestamp, random]).joined(separator: "|")
        var result = params
        result["sign"] = md5Upper(raw)
        result["timestamp"] = timestamp
        result["random"] = random
        return result
    }

    public static func encodeForm(_ params: [String: String]) -> String {
        encodeFormOrdered(params.keys.sorted().compactMap { k in params[k].map { (k, $0) } })
    }

    public static func encodeFormOrdered(_ params: [(String, String)]) -> String {
        params.map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }.joined(separator: "&")
    }

    public static func percentEncode(_ string: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }

    public static func decodeBase64Utf8(_ value: String) throws -> String {
        var cleaned = value
            .replacingOccurrences(of: #"\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        guard !cleaned.isEmpty else {
            throw SyncError(code: "base64", message: "空的 Base64 响应。")
        }
        let remainder = cleaned.count % 4
        if remainder == 2 { cleaned += "==" }
        else if remainder == 3 { cleaned += "=" }
        else if remainder != 0 {
            throw SyncError(code: "base64", message: "Base64 长度无效。")
        }
        guard let data = Data(base64Encoded: cleaned),
              let text = String(data: data, encoding: .utf8) else {
            throw SyncError(code: "base64", message: "Base64 字节解码失败。")
        }
        return text
    }

    public static func isJwtValid(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let parts = trimmed.split(separator: ".")
        guard parts.count >= 3,
              let payloadText = try? decodeBase64Utf8(String(parts[1])),
              let payloadData = payloadText.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any],
              let exp = (obj["exp"] as? NSNumber)?.doubleValue else {
            return false
        }
        return exp > Date().timeIntervalSince1970 + 60.0
    }
}
