import Foundation

public struct DormCascadeItem: Identifiable, Hashable {
    public let id: String
    public let name: String
}

private final class UtilityNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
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

/// Ports Android's `UtilitySyncClient.kt` using pure GCD + URLSession (zero Swift Concurrency):
/// - Smart Energy (`zhny.hstc.edu.cn`) + WebVPN fallback for dorm water & electricity balances
/// - Cascading Area -> Building -> Floor -> Room selection & binding
/// - Campus Network (`drcom.hstc.edu.cn`) self-service panel scraping
public final class UtilitySyncClient {
    public static let shared = UtilitySyncClient()

    private let credentialStore: CredentialStore
    private let dataStore: SharedDataStore
    private let schoolSyncClient: SchoolSyncClient
    private let sessionDelegate = UtilityNoRedirectDelegate()
    private let session: URLSession
    private let utilityQueue = DispatchQueue(label: "com.drift.schedule.utility", qos: .userInitiated)
    private let sessionLock = NSLock()
    private var cachedScaToken: String = ""
    private var cachedUseWebVpn: Bool = false

    private static let casHost = "https://hscas.hstc.edu.cn"
    private static let zhnyHost = "https://zhny.hstc.edu.cn"
    private static let drcomHost = "https://drcom.hstc.edu.cn"
    private static let webVpnHost = "https://webvpn.hstc.edu.cn"
    private static let webVpnZhnyPrefix =
        "\(webVpnHost)/https/77726476706e69737468656265737421eaff4f8569387b447d468ca88d1b203b"
    private static let zhnySsoService =
        "https://zhny.hstc.edu.cn/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA=="
    private static let webVpnZhnySsoService =
        "\(webVpnZhnyPrefix)/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA=="
    private static let userAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"

    public init(
        credentialStore: CredentialStore = .shared,
        dataStore: SharedDataStore = .shared,
        schoolSyncClient: SchoolSyncClient = .shared
    ) {
        self.credentialStore = credentialStore
        self.dataStore = dataStore
        self.schoolSyncClient = schoolSyncClient
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        self.session = URLSession(configuration: config, delegate: sessionDelegate, delegateQueue: nil)
    }

    public func clearInMemorySession() {
        sessionLock.lock()
        cachedScaToken = ""
        cachedUseWebVpn = false
        sessionLock.unlock()
    }

    // MARK: - Public GCD Entry Points

    public func fetchAndCache(completion: @escaping (Result<UtilitySnapshot, Error>) -> Void) {
        utilityQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.fetchAndCacheImpl()
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func fetchPayAreas(completion: @escaping (Result<[DormCascadeItem], Error>) -> Void) {
        utilityQueue.async { [weak self] in
            guard let self = self else { return }
            let result = self.fetchCascadeList(
                path: "/se/baseInfo/getAllPayAreaInfo",
                body: "{}",
                idKey: "area_id",
                nameKey: "area_name",
                fallbackError: "获取区域失败"
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func fetchPayBuildings(areaId: String, completion: @escaping (Result<[DormCascadeItem], Error>) -> Void) {
        utilityQueue.async { [weak self] in
            guard let self = self else { return }
            let body = self.encodeJSON(["area_id": areaId])
            let result = self.fetchCascadeList(
                path: "/se/baseInfo/getAllPayBuildingInfoByAreaId",
                body: body,
                idKey: "building_id",
                nameKey: "building_name",
                fallbackError: "获取楼栋失败"
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func fetchPayFloors(buildingId: String, completion: @escaping (Result<[DormCascadeItem], Error>) -> Void) {
        utilityQueue.async { [weak self] in
            guard let self = self else { return }
            let body = self.encodeJSON(["b_area": "", "building_id": buildingId])
            let result = self.fetchCascadeList(
                path: "/se/baseInfo/getAllFloorInfoByBuildingIdAndBArea",
                body: body,
                idKey: "floor",
                nameKey: "floor_name",
                fallbackError: "获取楼层失败",
                floorSuffixFallback: true
            )
            DispatchQueue.main.async { completion(result) }
        }
    }

    public func fetchPayRooms(buildingId: String, floor: String, completion: @escaping (Result<[DormCascadeItem], Error>) -> Void) {
        utilityQueue.async { [weak self] in
            guard let self = self else { return }
            let body = self.encodeJSON([
                "b_area": "",
                "building_id": buildingId,
                "floor": floor,
                "isHaveAir": true
            ])
            let endpoints = [
                "/se/baseInfo/getAllPayRoomInfoByBuildingIdAndBAreaAndFloor",
                "/cpp/roomTransferApply/getAllRoomInfoByBuildingIdAndBAreaAndFloor"
            ]
            var merged: [String: String] = [:]
            var orderedIds: [String] = []
            var lastError: Error?

            for ep in endpoints {
                do {
                    let raw = try self.postZhnyJsonWithRetry(path: ep, jsonBody: body)
                    guard let json = self.parseJSONDict(raw) else { continue }
                    if self.intValue(json["errcode"]) == 1 {
                        let arr = (json["value"] as? [[String: Any]]) ?? (json["data"] as? [[String: Any]]) ?? []
                        for o in arr {
                            let id = self.firstNonEmpty([self.cleanString(o["room_id"]), self.cleanString(o["roomId"])])
                            let name = self.firstNonEmpty([self.cleanString(o["room_name"]), self.cleanString(o["roomName"])])
                            if !id.isEmpty && !name.isEmpty {
                                if merged[id] == nil { orderedIds.append(id) }
                                merged[id] = name
                            }
                        }
                    } else {
                        let msg = self.cleanString(json["errmsg"])
                        lastError = SyncError(code: "data", message: msg.isEmpty ? "获取宿舍失败" : msg)
                    }
                } catch {
                    lastError = error
                }
            }

            let result: Result<[DormCascadeItem], Error>
            if orderedIds.isEmpty {
                result = .failure(lastError ?? SyncError(code: "data", message: "获取宿舍失败"))
            } else {
                result = .success(orderedIds.compactMap { id in
                    merged[id].map { DormCascadeItem(id: id, name: $0) }
                })
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    // MARK: - Core Implementations (Executed on `utilityQueue`)

    private struct ZhnyFetchResult {
        let roomLabel: String
        let meters: [UtilityMeter]
        let availableRooms: [DormRoomOption]
    }

    private func fetchAndCacheImpl() -> Result<UtilitySnapshot, Error> {
        do {
            let idToken = credentialStore.idToken
            guard SchoolSyncClient.isJwtValid(idToken) else {
                throw SyncError(code: "auth", message: "请先登录校园账号。")
            }
            let userNumber = resolveStudentNumber(idToken: idToken)
            let existing = dataStore.loadUtility()

            var zhnyResult: ZhnyFetchResult? = nil
            var zhnyError: Error? = nil
            do {
                if userNumber.isEmpty && dataStore.selectedDormRoomId.isEmpty {
                    throw SyncError(code: "data", message: "无法解析学号，请先手动绑定宿舍。")
                }
                zhnyResult = try fetchZhnyUtility(idToken: idToken, userNumber: userNumber)
            } catch {
                zhnyError = error
            }

            var netFeeResult: NetFeeInfo? = nil
            var drcomError: Error? = nil
            do {
                netFeeResult = try fetchDrcomNetFee(idToken: idToken)
            } catch {
                drcomError = error
            }

            if zhnyResult == nil && netFeeResult == nil {
                let msg = zhnyError?.localizedDescription ?? drcomError?.localizedDescription ?? "获取水电与网费失败。"
                throw SyncError(code: "utility", message: msg)
            }

            let resolvedRoomLabel: String
            if let r = zhnyResult?.roomLabel, !r.isEmpty {
                resolvedRoomLabel = r
            } else if !dataStore.customDormLabel.isEmpty {
                resolvedRoomLabel = dataStore.customDormLabel
            } else {
                resolvedRoomLabel = existing.roomLabel
            }

            let snapshot = UtilitySnapshot(
                roomLabel: resolvedRoomLabel,
                meters: zhnyResult?.meters ?? existing.meters,
                netFee: netFeeResult ?? existing.netFee,
                availableRooms: (zhnyResult?.availableRooms.isEmpty == false) ? (zhnyResult?.availableRooms ?? []) : existing.availableRooms,
                updatedAtMillis: Int64(Date().timeIntervalSince1970 * 1000)
            )
            dataStore.saveUtility(snapshot)
            return .success(snapshot)
        } catch {
            return .failure(error)
        }
    }

    private func ensureZhnySession(forceRefresh: Bool = false) throws -> (String, Bool) {
        if forceRefresh {
            clearInMemorySession()
        } else {
            sessionLock.lock()
            let existingToken = cachedScaToken
            let existingVpn = cachedUseWebVpn
            sessionLock.unlock()
            if !existingToken.isEmpty {
                return (existingToken, existingVpn)
            }
        }
        let idToken = credentialStore.idToken
        guard SchoolSyncClient.isJwtValid(idToken) else {
            throw SyncError(code: "auth", message: "请先登录校园账号。")
        }
        let pair = try exchangeScaToken(idToken: idToken, forceWebVpnRefresh: forceRefresh)
        sessionLock.lock()
        cachedScaToken = pair.0
        cachedUseWebVpn = pair.1
        sessionLock.unlock()
        return pair
    }

    private func isSessionRetryableError(_ error: Error) -> Bool {
        if let syncErr = error as? SyncError {
            if syncErr.code == "network" || syncErr.code == "timeout" || syncErr.code == "non_json" {
                return true
            }
            if syncErr.code == "http" {
                let msg = syncErr.message
                return msg.contains("HTTP 302") || msg.contains("HTTP 401") || msg.contains("HTTP 403")
            }
            return false
        }
        let nsErr = error as NSError
        return nsErr.domain == NSURLErrorDomain
    }

    private func postZhnyJsonWithRetry(path: String, jsonBody: String) throws -> String {
        let (scaToken, useWebVpn) = try ensureZhnySession(forceRefresh: false)
        do {
            let raw = try postZhnyJson(path: path, jsonBody: jsonBody, scaToken: scaToken, useWebVpn: useWebVpn)
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.hasPrefix("{") {
                throw SyncError(code: "non_json", message: "智慧能源接口返回非 JSON 响应（可能会话已过期）")
            }
            return raw
        } catch {
            guard isSessionRetryableError(error) else { throw error }
            print("[ZHNY] retry once path=\(path) reason=\(error.localizedDescription)")
            let (freshToken, freshVpn) = try ensureZhnySession(forceRefresh: true)
            return try postZhnyJson(path: path, jsonBody: jsonBody, scaToken: freshToken, useWebVpn: freshVpn)
        }
    }

    private func fetchCascadeList(
        path: String,
        body: String,
        idKey: String,
        nameKey: String,
        fallbackError: String,
        floorSuffixFallback: Bool = false
    ) -> Result<[DormCascadeItem], Error> {
        do {
            let raw = try postZhnyJsonWithRetry(path: path, jsonBody: body)
            guard let json = parseJSONDict(raw) else {
                throw SyncError(code: "json", message: fallbackError)
            }
            guard intValue(json["errcode"]) == 1 else {
                throw SyncError(code: "data", message: cleanString(json["errmsg"]).isEmpty ? fallbackError : cleanString(json["errmsg"]))
            }
            let arr = (json["value"] as? [[String: Any]]) ?? []
            var items: [DormCascadeItem] = []
            for o in arr {
                let id = cleanString(o[idKey])
                var name = cleanString(o[nameKey])
                if name.isEmpty && floorSuffixFallback && !id.isEmpty {
                    name = "\(id)层"
                }
                if !id.isEmpty && !name.isEmpty {
                    items.append(DormCascadeItem(id: id, name: name))
                }
            }
            return .success(items)
        } catch {
            return .failure(error)
        }
    }

    private func fetchZhnyUtility(idToken: String, userNumber: String) throws -> ZhnyFetchResult {
        let (scaToken, useWebVpn) = try exchangeScaToken(idToken: idToken)
        sessionLock.lock()
        cachedScaToken = scaToken
        cachedUseWebVpn = useWebVpn
        sessionLock.unlock()

        var discoveredRooms: [String: String] = [:]
        var discoveredRoomNames: [String: String] = [:]
        var roomOrder: [String] = []
        var primaryRoomName = ""

        if !userNumber.isEmpty {
            let roomsBody = encodeJSON(["user_number": userNumber, "isHaveAir": true])
            if let roomsRaw = try? postZhnyJson(
                path: "/cpp/payRecordStudentMobile/getRoomAndStudentDatas",
                jsonBody: roomsBody,
                scaToken: scaToken,
                useWebVpn: useWebVpn
            ),
               let roomsJson = parseJSONDict(roomsRaw),
               intValue(roomsJson["errcode"]) == 1,
               let roomsArr = roomsJson["data"] as? [[String: Any]] {
                for item in roomsArr {
                    let rid = firstNonEmpty([cleanString(item["room_id"]), cleanString(item["roomId"])])
                    let area = firstNonEmpty([cleanString(item["area_name"]), cleanString(item["areaName"]), cleanString(item["building_name"])])
                    let rname = firstNonEmpty([cleanString(item["room_name"]), cleanString(item["roomName"]), cleanString(item["dorm_name"])])
                    let fullLabel = [area, rname].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !rid.isEmpty {
                        if discoveredRooms[rid] == nil { roomOrder.append(rid) }
                        discoveredRooms[rid] = fullLabel.isEmpty ? "宿舍 \(rid)" : fullLabel
                        discoveredRoomNames[rid] = rname
                    }
                    if primaryRoomName.isEmpty && !rname.isEmpty { primaryRoomName = rname }
                }
            }
        }

        let savedRoomIds = dataStore.selectedDormRoomId
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let queryRoomIds: [String]
        if !savedRoomIds.isEmpty {
            // Auto-pair AC room ID if user previously bound only a single room ID from the old picker
            var combined = savedRoomIds
            if combined.count == 1, let singleId = combined.first, let singleName = discoveredRoomNames[singleId], !singleName.isEmpty {
                let baseName = singleName.hasSuffix("空调")
                    ? String(singleName.dropLast(2)).trimmingCharacters(in: .whitespacesAndNewlines)
                    : singleName.trimmingCharacters(in: .whitespacesAndNewlines)
                if let partnerId = roomOrder.first(where: { rid in
                    rid != singleId && (discoveredRoomNames[rid] == "\(baseName)空调" || discoveredRoomNames[rid] == baseName)
                }) {
                    combined.append(partnerId)
                    dataStore.selectedDormRoomId = combined.joined(separator: ",")
                }
            }
            queryRoomIds = combined
        } else if !roomOrder.isEmpty {
            queryRoomIds = roomOrder
        } else {
            throw SyncError(code: "data", message: "当前账号未绑定宿舍水电表，请点击左上角「绑定宿舍」。")
        }

        func fetchMetersForRoomIds(_ ids: [String]) throws -> ([UtilityMeter], String) {
            let balBody = encodeJSON(["roomId": ids.joined(separator: ","), "state": 1])
            let balRaw = try postZhnyJson(
                path: "/cpp/payRecordMobile/getWaterUserInfoByOpenIdDatas",
                jsonBody: balBody,
                scaToken: scaToken,
                useWebVpn: useWebVpn
            )
            guard let balJson = parseJSONDict(balRaw), intValue(balJson["errcode"]) == 1 else {
                let msg = parseJSONDict(balRaw).flatMap { cleanString($0["errmsg"]) } ?? ""
                throw SyncError(code: "data", message: msg.isEmpty ? "获取水电余额失败" : msg)
            }

            let dataArr = (balJson["data"] as? [[String: Any]]) ?? []
            var parsed: [UtilityMeter] = []
            var areaPref = ""

            for item in dataArr {
                let area = cleanString(item["area_name"])
                if areaPref.isEmpty && !area.isEmpty { areaPref = area }

                let category = cleanString(item["category_name"])
                let eqptName = cleanString(item["eqpt_name"])
                let catId = cleanString(item["category_id"])
                let isWater = category.contains("水") || catId.hasPrefix("002") || eqptName.contains("水表")
                let unit = isWater ? "吨" : "度"
                let shortLabel: String
                if isWater {
                    shortLabel = "生活用水"
                } else if category.contains("空调") || eqptName.contains("空调") || eqptName.contains("末端") || catId == "00100BB02" || category.contains("冷") {
                    shortLabel = "空调电费"
                } else if category.contains("照明") || category.contains("插座") {
                    shortLabel = "照明插座"
                } else if !category.isEmpty {
                    shortLabel = String(category.prefix(4))
                } else {
                    shortLabel = "宿舍用电"
                }

                let surplusVal = Double(cleanString(item["surplus_data"])) ?? 0.0
                parsed.append(
                    UtilityMeter(
                        areaName: area,
                        roomId: cleanString(item["room_id"]),
                        eqptId: cleanString(item["eqpt_id"]),
                        categoryName: category,
                        shortLabel: shortLabel,
                        eqptName: eqptName,
                        surplus: surplusVal,
                        surplusText: String(format: "%.2f", surplusVal),
                        unit: unit,
                        isWater: isWater
                    )
                )
            }
            return (parsed, areaPref)
        }

        var (meters, areaPrefix) = try fetchMetersForRoomIds(queryRoomIds)

        // Auto-resolve separate AC room_id (e.g. "206" -> "206空调") when switching to another dorm
        let hasAcMeter = meters.contains { !$0.isWater && ($0.shortLabel.contains("空调") || $0.eqptName.contains("空调") || $0.eqptName.contains("末端")) }
        if !hasAcMeter, queryRoomIds.count == 1, let singleId = queryRoomIds.first {
            if let resolvedAcId = resolveAcPartnerRoomId(baseRoomId: singleId, scaToken: scaToken, useWebVpn: useWebVpn),
               resolvedAcId != singleId {
                let combinedIds = [singleId, resolvedAcId]
                if let (refetched, refetchedArea) = try? fetchMetersForRoomIds(combinedIds), refetched.count > meters.count {
                    meters = refetched
                    if !refetchedArea.isEmpty { areaPrefix = refetchedArea }
                    if !dataStore.selectedDormRoomId.isEmpty {
                        dataStore.selectedDormRoomId = combinedIds.joined(separator: ",")
                    }
                }
            }
        }

        let sortedMeters = meters.sorted { lhs, rhs in
            let rank: (UtilityMeter) -> Int = { m in
                if !m.isWater && !m.shortLabel.contains("空调") { return 0 }
                if !m.isWater { return 1 }
                return 2
            }
            return rank(lhs) < rank(rhs)
        }

        let labelParts = [areaPrefix, primaryRoomName].filter { !$0.isEmpty }
        let roomLabel = labelParts.isEmpty ? (dataStore.customDormLabel.isEmpty ? "宿舍水电" : dataStore.customDormLabel) : labelParts.joined(separator: " · ")
        let options = roomOrder.map { DormRoomOption(roomId: $0, label: discoveredRooms[$0] ?? "宿舍 \($0)") }
        return ZhnyFetchResult(roomLabel: roomLabel, meters: sortedMeters, availableRooms: options)
    }

    private func fetchDrcomNetFee(idToken: String) throws -> NetFeeInfo {
        var jsessionId = ""
        if let initUrl = URL(string: "\(Self.drcomHost)/Self/sso_login") {
            var initReq = URLRequest(url: initUrl)
            initReq.httpMethod = "GET"
            initReq.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let (_, resp) = try? performRequestSync(initReq) {
                let found = extractCookieValue(extractSetCookieHeaders(from: resp), name: "JSESSIONID")
                if !found.isEmpty { jsessionId = found }
            }
        }

        let serviceEncoded = SchoolSyncClient.percentEncode("\(Self.drcomHost)/Self/sso_login")
        let casEntryUrl = "\(Self.casHost)/cas/login?idToken=\(SchoolSyncClient.percentEncode(idToken))&service=\(serviceEncoded)"
        var currentUrl = casEntryUrl
        var dashboardHtml = ""
        var retriedWebVpn = false

        for _ in 0..<10 {
            if currentUrl.hasPrefix(Self.webVpnHost) && !credentialStore.hasWebVpnSession() {
                try schoolSyncClient.ensureWebVpnCookie(idToken: idToken, forceRefresh: false)
            }
            guard let urlObj = URL(string: currentUrl) else { break }
            var req = URLRequest(url: urlObj)
            req.httpMethod = "GET"
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

            var cookieParts: [String] = []
            if currentUrl.hasPrefix(Self.webVpnHost) {
                let vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if !vpnCookie.isEmpty { cookieParts.append(vpnCookie) }
            }
            if (currentUrl.hasPrefix(Self.drcomHost) || currentUrl.hasPrefix(Self.webVpnHost)) && !jsessionId.isEmpty {
                cookieParts.append("JSESSIONID=\(jsessionId)")
            }
            if !cookieParts.isEmpty {
                req.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")
            }

            let (data, resp) = try performRequestSync(req)
            let newJsid = extractCookieValue(extractSetCookieHeaders(from: resp), name: "JSESSIONID")
            if !newJsid.isEmpty { jsessionId = newJsid }
            let location = resp.value(forHTTPHeaderField: "Location")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if (300...399).contains(resp.statusCode), !location.isEmpty {
                var nextUrl = URL(string: location, relativeTo: urlObj)?.absoluteURL.absoluteString ?? location
                if nextUrl.hasPrefix("http://drcom.hstc.edu.cn") {
                    nextUrl = "https://" + nextUrl.dropFirst("http://".count)
                }
                if nextUrl.hasPrefix("\(Self.webVpnHost)/login") && !retriedWebVpn {
                    retriedWebVpn = true
                    try schoolSyncClient.ensureWebVpnCookie(idToken: idToken, forceRefresh: true)
                    currentUrl = casEntryUrl
                } else {
                    currentUrl = nextUrl
                }
            } else if resp.statusCode == 200 && currentUrl.contains("/Self/dashboard") {
                dashboardHtml = String(data: data, encoding: .utf8) ?? ""
                break
            } else {
                break
            }
        }

        guard !dashboardHtml.isEmpty else {
            throw SyncError(code: "drcom", message: "未能读取校园网自助面板，请确认当前网络可访问 drcom.hstc.edu.cn。")
        }

        let leftMoney = Double(firstRegexGroup(dashboardHtml, pattern: #""leftMoney"\s*:\s*([0-9]+(?:\.[0-9]+)?)"#)) ?? 0.0
        let useFlowMb = Double(firstRegexGroup(dashboardHtml, pattern: #""useFlow"\s*:\s*([0-9]+(?:\.[0-9]+)?)"#)) ?? 0.0
        let planName = firstRegexGroup(dashboardHtml, pattern: #""defaultName"\s*:\s*"([^"]+)""#)
        let ipCount = Int(firstRegexGroup(dashboardHtml, pattern: #""ipCount"\s*:\s*(\d+)"#)) ?? 0
        let ipMaxCount = Int(firstRegexGroup(dashboardHtml, pattern: #""ipMaxCount"\s*:\s*(\d+)"#)) ?? 0
        var expireDate = secondRegexGroup(dashboardHtml, pattern: #"(\d{4}-\d{2}-\d{2})\s*</span>\s*至\s*<span[^>]*>\s*(\d{4}-\d{2}-\d{2})"#)
        if expireDate.isEmpty,
           let stopMs = Int64(firstRegexGroup(dashboardHtml, pattern: #""stopDate"\s*:\s*(\d{13})"#)),
           stopMs > 0 {
            let stopDate = Date(timeIntervalSince1970: Double(stopMs) / 1000.0)
            if let plusMonth = Calendar.current.date(byAdding: .month, value: 1, to: stopDate) {
                expireDate = ScheduleParser.formatDateOnly(plusMonth)
            }
        }

        let isUnpaidDefault = planName.lowercased() == "students" || (planName.isEmpty && leftMoney <= 0.0)
        let effectivePlan = isUnpaidDefault ? "未开通套餐" : (planName.isEmpty ? "校园宽带" : planName)
        let effectiveExpire = isUnpaidDefault ? "" : expireDate
        let usedFlowText = useFlowMb >= 1024.0
            ? String(format: "%.1f GB", useFlowMb / 1024.0)
            : String(format: "%.0f MB", useFlowMb)

        return NetFeeInfo(
            leftMoney: leftMoney,
            leftMoneyText: String(format: "%.2f", leftMoney),
            planName: effectivePlan,
            expireDate: effectiveExpire,
            usedFlowGbText: usedFlowText,
            onlineCount: ipCount,
            maxOnlineCount: ipMaxCount
        )
    }

    private func exchangeScaToken(idToken: String, forceWebVpnRefresh: Bool = false) throws -> (String, Bool) {
        let serviceEncoded = SchoolSyncClient.percentEncode(Self.zhnySsoService)
        let casEntryUrl = "\(Self.casHost)/cas/login?idToken=\(SchoolSyncClient.percentEncode(idToken))&service=\(serviceEncoded)"
        let vpnServiceEncoded = SchoolSyncClient.percentEncode(Self.webVpnZhnySsoService)
        let vpnCasEntryUrl = "\(Self.casHost)/cas/login?idToken=\(SchoolSyncClient.percentEncode(idToken))&service=\(vpnServiceEncoded)"
        var currentUrl = casEntryUrl
        var scaToken = ""
        var jsessionId = ""
        var useWebVpn = false
        var retriedWebVpn = false
        var pendingForceVpnRefresh = forceWebVpnRefresh

        for hop in 0..<10 {
            if currentUrl.hasPrefix(Self.webVpnHost) {
                useWebVpn = true
                if pendingForceVpnRefresh || !credentialStore.hasWebVpnSession() {
                    try schoolSyncClient.ensureWebVpnCookie(idToken: idToken, forceRefresh: pendingForceVpnRefresh)
                    pendingForceVpnRefresh = false
                }
            }
            guard let urlObj = URL(string: currentUrl) else { break }
            var req = URLRequest(url: urlObj)
            req.httpMethod = "GET"
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

            var cookieParts: [String] = []
            if currentUrl.hasPrefix(Self.webVpnHost) {
                let vpnCookie = credentialStore.buildWebVpnCookieHeader()
                if !vpnCookie.isEmpty { cookieParts.append(vpnCookie) }
            }
            if (currentUrl.hasPrefix(Self.zhnyHost) || currentUrl.hasPrefix(Self.webVpnHost)) && !jsessionId.isEmpty {
                cookieParts.append("JSESSIONID=\(jsessionId)")
            }
            if !cookieParts.isEmpty {
                req.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")
            }

            let data: Data
            let resp: HTTPURLResponse
            do {
                (data, resp) = try performRequestSync(req)
            } catch {
                if !retriedWebVpn {
                    retriedWebVpn = true
                    useWebVpn = true
                    pendingForceVpnRefresh = false
                    print("[ZHNY] hop=\(hop) direct failed (\(error.localizedDescription)), fallback WebVPN once")
                    try schoolSyncClient.ensureWebVpnCookie(idToken: idToken, forceRefresh: true)
                    currentUrl = vpnCasEntryUrl
                    continue
                }
                throw error
            }

            let setCookies = extractSetCookieHeaders(from: resp)
            let foundSca = extractCookieValue(setCookies, name: "sca.token")
            if !foundSca.isEmpty { scaToken = foundSca }
            let foundJsid = extractCookieValue(setCookies, name: "JSESSIONID")
            if !foundJsid.isEmpty { jsessionId = foundJsid }

            let location = resp.value(forHTTPHeaderField: "Location")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let body = (!(300...399).contains(resp.statusCode) && scaToken.isEmpty) ? (String(data: data, encoding: .utf8) ?? "") : ""
            if scaToken.isEmpty && !body.isEmpty {
                scaToken = extractScaTokenFromBody(body)
            }
            let jsRedirect = (scaToken.isEmpty && resp.statusCode == 200 && !body.isEmpty) ? extractHtmlOrJsRedirect(body) : ""

            if !scaToken.isEmpty {
                break
            } else if (300...399).contains(resp.statusCode), !location.isEmpty {
                let nextUrl = URL(string: location, relativeTo: urlObj)?.absoluteURL.absoluteString ?? location
                if nextUrl.hasPrefix("\(Self.webVpnHost)/login") && !retriedWebVpn {
                    retriedWebVpn = true
                    useWebVpn = true
                    pendingForceVpnRefresh = false
                    try schoolSyncClient.ensureWebVpnCookie(idToken: idToken, forceRefresh: true)
                    currentUrl = vpnCasEntryUrl
                } else {
                    currentUrl = nextUrl
                }
            } else if !jsRedirect.isEmpty {
                let nextUrl = URL(string: jsRedirect, relativeTo: urlObj)?.absoluteURL.absoluteString ?? jsRedirect
                if nextUrl != currentUrl {
                    currentUrl = nextUrl
                } else {
                    break
                }
            } else {
                break
            }
        }

        guard !scaToken.isEmpty else {
            throw SyncError(code: "zhny", message: "智慧能源单点换票失败，请确认校园账号登录态有效。")
        }
        return (scaToken, useWebVpn)
    }

    private func resolveAcPartnerRoomId(baseRoomId: String, scaToken: String, useWebVpn: Bool) -> String? {
        func normBase(_ raw: String) -> String {
            raw.replacingOccurrences(of: "空调末端", with: "")
                .replacingOccurrences(of: "空调", with: "")
                .replacingOccurrences(of: "（", with: "")
                .replacingOccurrences(of: "）", with: "")
                .replacingOccurrences(of: "(", with: "")
                .replacingOccurrences(of: ")", with: "")
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: " ", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func digitsOnly(_ raw: String) -> String {
            raw.filter { $0.isNumber }
        }
        func extractNumericId(_ raw: String) -> String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return "" }
            let afterHash = trimmed.components(separatedBy: "#").last ?? trimmed
            let afterUnder = afterHash.components(separatedBy: "_").last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (!afterUnder.isEmpty && afterUnder.allSatisfy({ $0.isNumber })) ? afterUnder : ""
        }
        func matchesRoomToken(_ text: String, targetBase: String, targetDigits: String) -> Bool {
            guard !text.isEmpty else { return false }
            let candBase = normBase(text)
            if !targetBase.isEmpty && candBase.caseInsensitiveCompare(targetBase) == .orderedSame { return true }
            if !targetDigits.isEmpty {
                let pattern = "(?<!\\d)\(NSRegularExpression.escapedPattern(for: targetDigits))(?!\\d)"
                if text.range(of: pattern, options: .regularExpression) != nil { return true }
            }
            return false
        }
        func matchesAcRoom(candidateId: String, candidateName: String, targetBase: String, targetDigits: String, extraHint: String = "") -> Bool {
            guard !candidateId.isEmpty, candidateId != baseRoomId else { return false }
            let combined = "\(candidateName) \(extraHint)"
            guard combined.contains("空调") || combined.contains("末端") || combined.contains("冷") || combined.contains("00100BB02") else {
                return false
            }
            return matchesRoomToken(candidateName, targetBase: targetBase, targetDigits: targetDigits) ||
                matchesRoomToken(extraHint, targetBase: targetBase, targetDigits: targetDigits)
        }

        // Step 1: Fetch area_id, building_id, room_name for baseRoomId
        var areaId = ""
        var buildingId = ""
        var roomName = ""
        if let raw = try? postZhnyJson(
            path: "/cpp/roomTransferApply/getRoomDatasById",
            jsonBody: encodeJSON(["roomId": baseRoomId]),
            scaToken: scaToken,
            useWebVpn: useWebVpn
        ),
           let json = parseJSONDict(raw),
           intValue(json["errcode"]) == 1,
           let arr = json["data"] as? [[String: Any]],
           let first = arr.first {
            areaId = cleanString(first["area_id"])
            buildingId = cleanString(first["building_id"])
            roomName = firstNonEmpty([cleanString(first["room_name"]), cleanString(first["roomName"])])
        }
        if roomName.isEmpty {
            roomName = dataStore.customDormLabel.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        let targetBase = normBase(roomName)
        let targetDigits = digitsOnly(targetBase)
        let compositeBldg = (!areaId.isEmpty && !buildingId.isEmpty) ? "\(areaId)#\(buildingId)" : buildingId
        guard !targetBase.isEmpty || !targetDigits.isEmpty else { return nil }

        // Step 2: Single fast call to /se/commonTree/getAreaBuildingRoomEqptTree (treeType=6, categoryIds=001)
        // Verified on real campus ZHNY: treeType=6 returns full Area -> Building -> Floor -> Room -> Eqpt hierarchy.
        struct TreeItem {
            let rawId: String
            let pId: String
            let name: String
            let numId: String
        }
        let qArea = areaId.isEmpty ? "01" : areaId
        let treeForm = "isLinkUser=0&categoryIds=001&areaId=\(SchoolSyncClient.percentEncode(qArea))&treeType=6&orgIds=&isSystemSign=true"
        if let raw = try? postZhnyForm(
            path: "/se/commonTree/getAreaBuildingRoomEqptTree",
            formBody: treeForm,
            scaToken: scaToken,
            useWebVpn: useWebVpn
        ),
           let json = parseJSONDict(raw),
           let arr = (json["value"] as? [[String: Any]]) ?? (json["data"] as? [[String: Any]]) {
            var allNodes: [TreeItem] = []
            allNodes.reserveCapacity(arr.count)
            func collectNodes(_ nodes: [[String: Any]], inheritedPid: String) {
                for o in nodes {
                    let rawId = firstNonEmpty([cleanString(o["room_id"]), cleanString(o["roomId"]), cleanString(o["id"])])
                    let rawPid = cleanString(o["pId"])
                    let pId = rawPid.isEmpty ? inheritedPid : rawPid
                    let name = cleanString(o["name"])
                    allNodes.append(TreeItem(rawId: rawId, pId: pId, name: name, numId: extractNumericId(rawId)))
                    if let children = o["children"] as? [[String: Any]], !children.isEmpty {
                        collectNodes(children, inheritedPid: rawId)
                    }
                }
            }
            collectNodes(arr, inheritedPid: "")

            var parentById: [String: String] = [:]
            var nodeById: [String: TreeItem] = [:]
            for item in allNodes where !item.rawId.isEmpty {
                nodeById[item.rawId] = item
                if !item.pId.isEmpty { parentById[item.rawId] = item.pId }
            }

            let selfNode = allNodes.first { $0.numId == baseRoomId && !$0.rawId.lowercased().hasPrefix("eqpt") }
            var effectiveBldg = compositeBldg
            if let sn = selfNode {
                var cur = sn.pId
                var depth = 0
                while !cur.isEmpty && depth < 5 {
                    if cur.filter({ $0 == "#" }).count == 1 {
                        effectiveBldg = cur
                        break
                    }
                    cur = parentById[cur] ?? ""
                    depth += 1
                }
            }

            func isUnderTargetBuilding(_ item: TreeItem) -> Bool {
                if effectiveBldg.isEmpty && buildingId.isEmpty { return true }
                var cur = item.pId
                var depth = 0
                while !cur.isEmpty && depth < 6 {
                    if cur == effectiveBldg || cur == compositeBldg || cur == buildingId ||
                        (!buildingId.isEmpty && cur.hasSuffix("#\(buildingId)")) {
                        return true
                    }
                    cur = parentById[cur] ?? ""
                    depth += 1
                }
                return false
            }

            var bestDirectRoom: String? = nil
            var bestParentOfAcEqpt: String? = nil
            var sameAreaFallback: String? = nil

            for item in allNodes {
                let inBldg = isUnderTargetBuilding(item)
                let isEqpt = item.rawId.lowercased().hasPrefix("eqpt") || item.name.contains("电表") || item.name.contains("水表")
                if !isEqpt && !item.numId.isEmpty && item.numId != baseRoomId {
                    if matchesAcRoom(candidateId: item.numId, candidateName: item.name, targetBase: targetBase, targetDigits: targetDigits) {
                        if inBldg && bestDirectRoom == nil { bestDirectRoom = item.numId }
                        else if sameAreaFallback == nil { sameAreaFallback = item.numId }
                    }
                } else if isEqpt && (item.name.contains("空调") || item.name.contains("末端")) {
                    let parentRoom = nodeById[item.pId]
                    let parentRoomId = (parentRoom?.numId.isEmpty == false) ? parentRoom!.numId : extractNumericId(item.pId)
                    if !parentRoomId.isEmpty && parentRoomId != baseRoomId {
                        let matchName = matchesRoomToken(item.name, targetBase: targetBase, targetDigits: targetDigits) ||
                            (parentRoom != nil && matchesRoomToken(parentRoom!.name, targetBase: targetBase, targetDigits: targetDigits))
                        if matchName {
                            if inBldg && bestParentOfAcEqpt == nil { bestParentOfAcEqpt = parentRoomId }
                            else if sameAreaFallback == nil { sameAreaFallback = parentRoomId }
                        }
                    }
                }
            }
            if let hit = bestDirectRoom ?? bestParentOfAcEqpt ?? sameAreaFallback {
                return hit
            }
        }

        // Step 3: /se/synthesizeStatement/getsynthesizeStatementDatas fallback
        let year = Calendar.current.component(.year, from: Date())
        var statQueries: [String] = ["\(targetBase)空调"]
        if !targetDigits.isEmpty && targetDigits != targetBase { statQueries.append("\(targetDigits)空调") }
        for qVal in statQueries {
            let searchJson = "{'areaType':'01','queryType':4,'queryValue':'\(qVal)','categoryIds':'001','dateType':'year','startDate':'\(year)','endDate':'','quarter':'0','fuzzySearch':'1'}"
            let queryDataInfo = encodeJSON(["pageNo": 1, "pageSize": 500, "sort": "", "direction": "desc", "searchJson": searchJson])
            let form = "queryDataInfo=\(SchoolSyncClient.percentEncode(queryDataInfo))"
            if let raw = try? postZhnyForm(
                path: "/se/synthesizeStatement/getsynthesizeStatementDatas",
                formBody: form,
                scaToken: scaToken,
                useWebVpn: useWebVpn
            ),
               let json = parseJSONDict(raw),
               let rows = json["rows"] as? [[String: Any]] {
                var sameAreaFallback: String? = nil
                for row in rows {
                    let rid = extractNumericId(cleanString(row["room_id"]))
                    if rid.isEmpty || rid == baseRoomId { continue }
                    let rowBldg = cleanString(row["building_id"])
                    let rowArea = cleanString(row["area_id"])
                    let rname = cleanString(row["room_name"])
                    let eqptName = cleanString(row["eqpt_name"])
                    let catHint = "\(cleanString(row["category_name"])) \(cleanString(row["category_id"])) \(eqptName)"
                    if !matchesAcRoom(candidateId: rid, candidateName: rname.isEmpty ? eqptName : rname, targetBase: targetBase, targetDigits: targetDigits, extraHint: catHint) { continue }
                    if buildingId.isEmpty || rowBldg == buildingId || rowBldg == compositeBldg { return rid }
                    if sameAreaFallback == nil && (areaId.isEmpty || rowArea == areaId) { sameAreaFallback = rid }
                }
                if let fb = sameAreaFallback { return fb }
            }
        }

        print("[ZHNY-AC] no AC room found for baseId=\(baseRoomId) area=\(areaId) bldg=\(buildingId) room=\(roomName) vpn=\(useWebVpn)")
        return nil
    }

    private func postZhnyForm(path: String, formBody: String, scaToken: String, useWebVpn: Bool) throws -> String {
        let urlStr = useWebVpn ? "\(Self.webVpnZhnyPrefix)\(path)" : "\(Self.zhnyHost)\(path)"
        guard let url = URL(string: urlStr) else {
            throw SyncError(code: "data", message: "无效智慧能源接口地址")
        }
        let origin = useWebVpn ? Self.webVpnHost : Self.zhnyHost
        let referer = useWebVpn
            ? "\(Self.webVpnZhnyPrefix)/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
            : "\(Self.zhnyHost)/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
        var cookieParts: [String] = []
        if useWebVpn {
            let vpnCookie = credentialStore.buildWebVpnCookieHeader()
            if !vpnCookie.isEmpty { cookieParts.append(vpnCookie) }
        }
        cookieParts.append("sca.token=\(scaToken)")
        cookieParts.append("systemSign=")

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = Data(formBody.utf8)
        req.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        req.setValue(scaToken, forHTTPHeaderField: "token")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        req.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, resp) = try performRequestSync(req)
        guard (200...299).contains(resp.statusCode) else {
            throw SyncError(code: "http", message: "智慧能源接口返回 HTTP \(resp.statusCode)")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func postZhnyJson(path: String, jsonBody: String, scaToken: String, useWebVpn: Bool) throws -> String {
        let urlStr = useWebVpn ? "\(Self.webVpnZhnyPrefix)\(path)" : "\(Self.zhnyHost)\(path)"
        guard let url = URL(string: urlStr) else {
            throw SyncError(code: "data", message: "无效智慧能源接口地址")
        }
        let origin = useWebVpn ? Self.webVpnHost : Self.zhnyHost
        let referer = useWebVpn
            ? "\(Self.webVpnZhnyPrefix)/cpp/payRecordStudentMobile/payRecordStudentMobile.html"
            : "\(Self.zhnyHost)/cpp/payRecordStudentMobile/payRecordStudentMobile.html"

        var cookieParts: [String] = []
        if useWebVpn {
            let vpnCookie = credentialStore.buildWebVpnCookieHeader()
            if !vpnCookie.isEmpty { cookieParts.append(vpnCookie) }
        }
        cookieParts.append("sca.token=\(scaToken)")
        cookieParts.append("systemSign=")

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.setValue("application/json;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        req.setValue(scaToken, forHTTPHeaderField: "token")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        req.setValue(referer, forHTTPHeaderField: "Referer")
        req.setValue(cookieParts.joined(separator: "; "), forHTTPHeaderField: "Cookie")
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        req.httpBody = Data(jsonBody.utf8)

        let (data, resp) = try performRequestSync(req)
        guard (200...299).contains(resp.statusCode) else {
            throw SyncError(code: "http", message: "智慧能源接口返回 HTTP \(resp.statusCode)")
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    // MARK: - Helpers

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

        if semaphore.wait(timeout: .now() + 20) == .timedOut {
            stateLock.lock()
            completed = true
            stateLock.unlock()
            task.cancel()
            throw SyncError(code: "timeout", message: "校园生活服务连接超时，请稍后重试。")
        }
        if let error = capturedError { throw error }
        guard let http = capturedResponse as? HTTPURLResponse else {
            throw SyncError(code: "offline", message: "未收到有效 HTTP 响应。")
        }
        return (capturedData ?? Data(), http)
    }

    private func resolveStudentNumber(idToken: String) -> String {
        let saved = credentialStore.username.trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty { return saved }
        let parts = idToken.split(separator: ".")
        guard parts.count >= 2,
              let payloadStr = try? SchoolSyncClient.decodeBase64Utf8(String(parts[1])),
              let obj = parseJSONDict(payloadStr) else {
            return ""
        }
        return firstNonEmpty([cleanString(obj["ATTR_userNo"]), cleanString(obj["sub"]), cleanString(obj["ATTR_uid"])])
    }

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

    private func extractCookieValue(_ setCookies: [String], name: String) -> String {
        let prefix = "\(name.lowercased())="
        for sc in setCookies {
            let pair = sc.split(separator: ";", maxSplits: 1).first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if pair.lowercased().hasPrefix(prefix) {
                let v = String(pair.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !v.isEmpty { return v }
            }
        }
        return ""
    }

    private func extractScaTokenFromBody(_ body: String) -> String {
        let normalized = body
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#34;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"), let json = parseJSONDict(trimmed) {
            let dataObj = json["data"] as? [String: Any]
            let direct = firstNonEmpty([
                cleanString(json["token"]),
                cleanString(json["sca.token"]),
                cleanString(dataObj?["token"]),
                cleanString(dataObj?["sca.token"])
            ])
            if direct.count >= 12 { return direct }
        }
        let m1 = firstRegexGroup(normalized, pattern: #"sca\.token['"\s:=]+([A-Za-z0-9._\-]{12,})"#)
        if !m1.isEmpty { return m1 }
        return firstRegexGroup(normalized, pattern: #"["']token["']\s*[:=]\s*["']([A-Za-z0-9._\-]{16,})["']"#)
    }

    private func extractHtmlOrJsRedirect(_ body: String) -> String {
        let m1 = firstRegexGroup(body, pattern: #"<meta[^>]*http-equiv=["']?refresh["']?[^>]*content=["'][^"']*url=([^"'\s>]+)"#, caseInsensitive: true)
        if !m1.isEmpty { return m1 }
        let m2 = firstRegexGroup(body, pattern: #"(?:window\.|top\.|self\.)?location(?:\.href)?\s*=\s*["']([^"']+)["']"#, caseInsensitive: true)
        if !m2.isEmpty { return m2 }
        return firstRegexGroup(body, pattern: #"location\.replace\(\s*["']([^"']+)["']\s*\)"#, caseInsensitive: true)
    }

    private func firstRegexGroup(_ text: String, pattern: String, caseInsensitive: Bool = false) -> String {
        let options: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return "" }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)),
              match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound else {
            return ""
        }
        return nsText.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func secondRegexGroup(_ text: String, pattern: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return "" }
        let nsText = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: nsText.length)),
              match.numberOfRanges > 2, match.range(at: 2).location != NSNotFound else {
            return ""
        }
        return nsText.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func encodeJSON(_ dict: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: []),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private func parseJSONDict(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private func cleanString(_ value: Any?) -> String {
        guard let v = value, !(v is NSNull) else { return "" }
        let s = "\(v)".trimmingCharacters(in: .whitespacesAndNewlines)
        return s.lowercased() == "null" ? "" : s
    }

    private func firstNonEmpty(_ items: [String?]) -> String {
        for item in items {
            if let s = item?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                return s
            }
        }
        return ""
    }
}
