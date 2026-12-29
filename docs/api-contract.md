# Drift 三端接口与数据契约 (`docs/api-contract.md`)

> 本文档为 Android (`Android/`)、iOS (`iOS/`)、HarmonyOS (`HarmonyOS/`) 及云端后端 (`Android/cloudflare-worker/`) 的**唯一事实来源（Contract-First）**。
> 任何网络接口、WebVPN 转换规则、请求头、错误码或核心数据模型变更，必须先更新本文档再同步修改三端代码。

---

## 1. 域名清单与 WebVPN 路径转换规则

### 1.1 校内源站与 Wengine WebVPN 加密前缀

韩山师范学院 WebVPN 网关为 `https://webvpn.hstc.edu.cn`，采用 Wengine AES-CFB 固定主机加密前缀（三端必须保持完全一致）：

| 业务域 | 校园网直连源站 | WebVPN 代理前缀 | 备注 |
| :--- | :--- | :--- | :--- |
| **统一身份认证 (CAS)** | `https://hscas.hstc.edu.cn` | 公网直连可达，无需走 WebVPN | 提供 `idToken` (JWT) 与各系统 SSO 换票 |
| **教务移动端 (JWXT)** | `https://jwmobile.hstc.edu.cn` | `https://webvpn.hstc.edu.cn/https/77726476706e69737468656265737421fae04c932539645530009ab89b1b26311d0d0c0e` | 部分接口路径需附带 `?vpn-12-o2-jwmobile.hstc.edu.cn` |
| **智慧能源水电 (ZHNY)** | `https://zhny.hstc.edu.cn` | `https://webvpn.hstc.edu.cn/https/77726476706e69737468656265737421eaff4f8569387b447d468ca88d1b203b` | 含水电查询、级联选宿舍、空调房反查 |
| **校园网自助 (Dr.COM)** | `https://drcom.hstc.edu.cn` | `https://webvpn.hstc.edu.cn/https/77726476706e69737468656265737421f4e54293327e6f5c6b1bc7a99c406d3607` | 存在 `http://drcom.hstc.edu.cn` 重定向，需自动升级 HTTPS |
| **双人课表云端中转** | `https://starbase401.top/api/drift` | 公网直连 | Cloudflare Worker + Supabase / KV |
| **应用内更新清单** | `https://starbase401.top/updates/android.json` | 公网直连 | Android 应用内自动更新 |

### 1.2 WebVPN 会话建链规则 (`ensureWebVpnCookie`)

1. **换票入口**：`GET {WEBVPN_JW_PREFIX}/app-ws/ws/app-service/super/app/index?redirectURI=/student/course-table&token={idToken}`。
2. **禁止自动跟随重定向**（Android OkHttp `followRedirects(false)` / iOS `NoRedirectSessionDelegate`；HarmonyOS `@kit.NetworkKit` 自动跟随时须从最终 `cookies` / `body` 捕获）：逐跳拦截 302 并采集 `Set-Cookie` 中的：
   - `wengine_vpn_ticketwebvpn_hstc_edu_cn`
   - `route`
   - `refresh`
3. **CAS 跳转自动注入 `idToken`**：若某跳重定向至包含 `/cas/login` 且不含 `idToken=` 的地址，自动追加 `&idToken={urlEncodedIdToken}`（或 `?idToken=...`）。
4. **200 登录页兜底**：若遇到 WebVPN `/login` 返回 200 页面，额外跳转 `https://webvpn.hstc.edu.cn/login?cas_login=true`。
5. **Cookie 透传**：所有发往 `https://webvpn.hstc.edu.cn/...` 的请求必须通过 `Cookie` 请求头显式携带 `wengine_vpn_ticketwebvpn_hstc_edu_cn=...; route=...; refresh=...`，并与业务 Cookie（如 `SVRNAME=...`、`sca.token=...`、`JSESSIONID=...`）合并。
6. **Origin / Referer 规范**：
   - 直连模式：`Origin` 与 `Referer` 指向源站（如 `https://jwmobile.hstc.edu.cn`、`https://zhny.hstc.edu.cn`）。
   - WebVPN 模式：`Origin` 必须为 `https://webvpn.hstc.edu.cn`，`Referer` 必须为对应 `{WEBVPN_*_PREFIX}/...` 路径。

---

## 2. 认证与教务接口 (CAS + JWXT)

### 2.1 CAS 认证 (`https://hscas.hstc.edu.cn`)

| 功能 | 方法与路径 | 关键参数 / 请求头 | 返回与异常处理 |
| :--- | :--- | :--- | :--- |
| 密码登录 | `POST /token/password/passwordLogin` | 表单 `username`、`password`、`appId` 等；头含 `Referer: servicewechat.com/...`、`xweb_xhr: 1` | 返回 `idToken` (JWT) 与 `refreshToken`；仅持久化 Token，不落盘明文密码 |
| 短信登录初始化 | `GET /token/sms/init`（或 CAS 短信前置页） | 保留 `hscas.hstc.edu.cn` 会话 Cookie | **严禁**在 `smsSend` 与 `smsLogin` 之间清理 `hscas.hstc.edu.cn` Cookie |
| 发送短信验证码 | `POST /token/sms/send` | `mobile` / 手机号 + 同会话 Cookie | 返回发送结果 |
| 短信验证码登录 | `POST /token/sms/login` | `mobile` + `code` + 同会话 Cookie | 返回 `idToken` |

- **405 / 500 & Whitelabel 自愈**：遇到 HTTP `405`/`500` 或响应体含 `Whitelabel Error Page` 时，自动清理 CAS/WebVPN/WebView 残留会话并重置登录，严禁向 UI 暴露原始 HTML。
- **认证缓存迁移 (`auth_cache_version = 2`)**：老版本升级覆盖安装时自动清理旧 CAS/WebVPN Cookie 与过期 Ticket，保留账号与已有配置。

### 2.2 教务接口 (`jwmobile.hstc.edu.cn` / `{WEBVPN_JW_PREFIX}`)

所有业务接口均挂载在 `/app-ws/ws/app-service` 下，采用 **EAMS MD5 签名**：
- 签名原文：`key + "|" + sortedParamValues.join("|") + "|" + timestamp + "|" + random` → 大写 MD5 作为 `sign` 字段。
- 初始 `bootstrapSecret` 默认 `supwisdom_eams_app_secret`（可通过前端资源正则动态提取），登录换票后使用服务端下发的 `secret`。
- **双通道自动回落**：直连超时 / DNS / 302 / 网关异常时，自动触发 `ensureWebVpnCookie` 切换至 WebVPN 通道并重试一次。

| 功能 | 路径（前缀 `/app-ws/ws/app-service`） | 关键字段 / 说明 |
| :--- | :--- | :--- |
| 教务换票 | `/super/app/login`（或 `exchangeLoginToken`） | 用 CAS `idToken` 换取教务 `token` 与签名密钥 |
| 学期列表 | 业务类型 / 学期接口 | 获取当前 `semesterId`、`semesterCode`、`startDate`、`endDate` |
| 课表拉取 | `POST /student/course/schedule/get-course-tables` | 按周拉取；常规刷新从当前周拉取至学期末（保留历史周缓存），全量同步拉取整学期 |
| 考试安排 | `POST /student/exam/schedule/lesson/get-exam-tasks` | 返回课程名、日期、时间段、考场地点（前端需对重复校区/楼栋前缀去重） |
| 成绩总览 | `POST /student/exam/grade/get-grades` | 返回按学期分组的课程成绩、学分、绩点、是否通过 |

---

## 3. 智慧能源水电、选宿舍与空调费接口 (`zhny.hstc.edu.cn`)

### 3.1 单点换票 (`exchangeScaToken`)

- 入口：`GET https://hscas.hstc.edu.cn/cas/login?idToken={idToken}&service={urlEncode(ZHNY_SSO_SERVICE)}`
- `ZHNY_SSO_SERVICE`：`https://zhny.hstc.edu.cn/hssfcas/sso/mlogin.jsp?targetUrl={base64}aHR0cHM6Ly96aG55LmhzdGMuZWR1LmNuL2hzc2ZjYXMvc3NvL2luZGV4LmpzcA==`
- 逐跳追踪 302 及 HTML/JS 跳转，提取 `Set-Cookie` 或页面脚本中的 `sca.token` 与 `JSESSIONID`。
- **公共请求头**（所有智慧能源 AJAX 接口必填）：
  - `X-Requested-With: XMLHttpRequest`
  - `token: {scaToken}`
  - `Cookie: [webvpnCookie; ]sca.token={scaToken}; systemSign=`
  - `Origin` / `Referer` 按直连或 WebVPN 规则切换（Referer 指向 `.../cpp/payRecordStudentMobile/payRecordStudentMobile.html`）。

### 3.2 级联选宿舍接口（区域 → 楼栋 → 楼层 → 房间）

| 步骤 | 方法与路径 | 请求体 (JSON) | 返回核心字段 (`errcode == 1`) |
| :--- | :--- | :--- | :--- |
| 1. 区域列表 | `POST /se/baseInfo/getAllPayAreaInfo` | `{}` | `value[].area_id`, `value[].area_name` |
| 2. 楼栋列表 | `POST /se/baseInfo/getAllPayBuildingInfoByAreaId` | `{"area_id": "..."}` | `value[].building_id`, `value[].building_name` |
| 3. 楼层列表 | `POST /se/baseInfo/getAllFloorInfoByBuildingIdAndBArea` | `{"b_area": "", "building_id": "..."}` | `value[].floor`, `value[].floor_name`（空则兜底 `${floor}层`） |
| 4. 房间列表 | `POST /se/baseInfo/getAllPayRoomInfoByBuildingIdAndBAreaAndFloor` + `POST /cpp/roomTransferApply/getAllRoomInfoByBuildingIdAndBAreaAndFloor` | `{"b_area": "", "building_id": "...", "floor": "...", "isHaveAir": true}` | `value[]` / `data[]` 中的 `room_id`/`roomId`、`room_name`/`roomName` |

> **WebVPN 强制要求（三端统一契约）**：
> 1. `exchangeScaToken` 在直连 `zhny.hstc.edu.cn` 发生网络不可达/超时或被拦截至 WebVPN `/login` 时，必须支持自动切换到 WebVPN 通道（调用 `ensureWebVpnCookie(idToken, forceRefresh = true)` + WebVPN 代理版 `ZHNY_SSO_SERVICE`），且**最多自动重试 1 次**（禁止死循环）。
> 2. 选宿舍与水电查询的 `postZhnyJson` / `postZhnyForm` 若因网络切换、Cookie/Token 过期返回网络异常、HTTP `302/401/403` 或非 JSON HTML 登录页，必须自动清理内存 `cachedScaToken`、触发 `ensureWebVpnCookie(idToken, forceRefresh = true)` 并重跑 `exchangeScaToken`，**严格限制最多自动重试 1 次**，禁止长期复用陈旧的 `cachedUseWebVpn` 状态。
> 3. **缺表 UI 兜底规范**：三端在未查到空调表具时，禁止静默隐藏卡片或以 `0.0 度` 触发低余额误报，必须显式展示「空调电费 `--`（未查到绑定表具）」状态，并在反查失败时保留可诊断日志（Android `SyncDiagnosticLog` / iOS 诊断输出 / HarmonyOS `hilog.warn`）。

### 3.3 水电余额查询与跨宿舍空调 `room_id` 自动反查协议

韩师智慧能源中，**每个宿舍拆分为两个独立 `room_id`**（如普通房 `1723` 含水表+照明插座，空调房 `5739` 为 `"206空调"`、`category_id = "00100BB02"`）。

| 接口 | 方法与路径 | 请求体 | 说明 |
| :--- | :--- | :--- | :--- |
| 学号默认绑定房 | `POST /cpp/payRecordStudentMobile/getRoomAndStudentDatas` | `{"user_number": "...", "isHaveAir": true}` | 返回学号已绑定的全部 `room_id`（通常已包含本人宿舍普通房+空调房） |
| 余额查询 | `POST /cpp/payRecordMobile/getWaterUserInfoByOpenIdDatas` | `{"roomId": "id1,id2", "state": 1}` | 支持逗号拼接多个 `roomId` 一次返回照明、空调、水表 `surplus_data` |
| 房间元数据 | `POST /cpp/roomTransferApply/getRoomDatasById` | `{"roomId": "<baseRoomId>"}` | 获取 `area_id`、`building_id`、`floor`、`room_name` |
| 全量设备树反查 | `POST /se/commonTree/getAreaBuildingRoomEqptTree` | 表单 `isLinkUser=0&categoryIds=001&areaId={areaId}&treeType=6&orgIds=&isSystemSign=true` | **`treeType=6`** 返回完整 `区域 → 区域#楼栋 → 区域#楼栋#楼层 → 房间 → 电表` 树（`treeType=4` 止于楼栋，`5` 止于楼层） |
| 统计表兜底反查 | `POST /se/synthesizeStatement/getsynthesizeStatementDatas` | 表单 `queryDataInfo={pageNo:1,pageSize:500,searchJson:"{'areaType':'01','queryType':4,'queryValue':'{room}空调','categoryIds':'001',...'fuzzySearch':'1'}"}` | `categoryIds` 必须为 3 位 `'001'`，不能传 `'00100BB02'` |

**跨宿舍空调 `room_id` 匹配算法（真机已验证）**：
1. 若用户手动选定单个 `baseRoomId`，首次查余额未包含空调表（`category_id == "00100BB02"` 或名称含 `空调`/`末端`/`冷`），触发 `resolveAcPartnerRoomId`。
2. 调 `getRoomDatasById` 拿到 `area_id`、`building_id`、`room_name`。
3. 调 `getAreaBuildingRoomEqptTree`（`treeType=6`, `categoryIds=001`），展平节点后先定位 `selfNode`（`baseRoomId`）以确定真实楼栋复合 ID（`areaId#buildingId`）。
4. 使用**数字边界匹配**（前后均非数字，防止 `"1栋302空调"` 纯数字拼成 `"1302"`，同时不误匹配 `"1302"`），匹配同楼栋空调房间节点，或从空调 `eqpt` 子节点反推其父级房间 `room_id`。
5. 若树未命中，回落至 `getsynthesizeStatementDatas`（`queryType=4`, `fuzzySearch=1`）。
6. 命中后持久化保存 `"baseRoomId,acRoomId"` 至 `selectedDormRoomId` 并立即重拉 `getWaterUserInfoByOpenIdDatas`。

---

## 4. 校园网自助面板 (`drcom.hstc.edu.cn`)

- 流程：先 `GET /Self/sso_login` 获取初始 `JSESSIONID` → 走 CAS `idToken` SSO 换票（重定向至 `http://drcom.hstc.edu.cn` 时需自动升级 `https://`，公网遇 WebVPN 跳转时透传 WebVPN Cookie）→ 到达 `/Self/dashboard` 解析 HTML：
  - `leftMoney`（余额）、`useFlow`（已用流量 MB）、`defaultName`（套餐名）、`ipCount` / `ipMaxCount`（在线终端）、计费周期到期日 / `stopDate`。
- **未开通套餐判定**：`defaultName` 忽略大小写等于 `"students"`，或 `defaultName` 为空且 `leftMoney <= 0`，前端统一展示为「未开通套餐」并隐藏在线终端/流量。

---

## 5. 双人/搭子课表云端中转 (`/api/drift`)

后端位于 `Android/cloudflare-worker/worker.js`（支持 Supabase Postgres `supabase_schema.sql` 与 Cloudflare KV 双驱动），每组 8 位 `sync_code` 独立维护 `initiator`（A）与 `joiner`（B）双槽位，按持久化 `device_id`（`X-Device-Id`）严格隔离：

| 方法与路径 | 请求头 / 请求体 | 响应 |
| :--- | :--- | :--- |
| `POST /share` | `{ "device_id": "...", "schedule": NormalizedScheduleJson }` | `{ "invite_code": "6位", "sync_code": "8位", "status": "pending" }` |
| `POST /share/:code` | `{ "device_id": "...", "schedule": NormalizedScheduleJson }` | `{ "sync_code": "8位", "status": "paired", "partner_schedule": ... }` |
| `PUT /sync/:syncId` | `X-Device-Id: ...` + `NormalizedScheduleJson` | 仅覆盖写入己方槽位，返回 `{ "updatedAt": ... }` |
| `GET /sync/:syncId?device_id=...` | `X-Device-Id: ...` | `{ "sync_code", "status": "pending"|"paired", "partner_updated_at", "partner_schedule" }`（始终返回**对方**槽位） |

- **隐私边界**：上传前自动剥离 `scheduleOverrides`、个人笔记与自定义日程（`type == "custom"`）。

---

## 6. 核心数据模型契约

### 6.1 官方作息时间表（1–12 节，三端默认一致）

| 节次 | 时间 | 节次 | 时间 | 节次 | 时间 |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | `07:50–08:35` | 5 | `11:40–12:25` | 9 | `16:55–17:40` |
| 2 | `08:45–09:30` | 6 | `14:00–14:45` | 10 | `19:15–20:00` |
| 3 | `09:50–10:35` | 7 | `14:55–15:40` | 11 | `20:10–20:55` |
| 4 | `10:45–11:30` | 8 | `16:00–16:45` | 12 | `21:05–21:50` |

- 自定义作息独立存储（`custom_periods.json`），与教务同步完全隔离。

### 6.2 本地课表覆写层 (`ScheduleOverride`)

与教务底表严格隔离，三端导出合并 JSON 互通字段：
- `id`: String
- `type`: `"modify"` | `"skip"` | `"custom"`
- `courseKey`: String?（格式：`课程名|原星期|原起始节`）
- `scope`: `"singleWeek"` | `"fromWeek"` | `"allWeeks"`
  - `singleWeek`：仅作用于 `targetWeek` 单周（临时停课/调课）
  - `fromWeek`：作用于 **`week >= targetWeek`** 的所有后续周次（适用于提前结课、下周起不再上的课程，同时保留此前已上课的历史周次；复用 `targetWeek` 字段，零新增字段）
  - `allWeeks`：作用于该课程全部周次（整门隐藏/全局修改）
- `targetWeek`: Int?
- 可选覆写字段：`name`、`location`、`teacher`、`dayOfWeek`、`startSection`、`endSection`、`weeks` (`Int[]`)、`colorIndex` (`Int?`)

### 6.3 宿舍绑定持久化字段

- `selectedDormRoomId`: String（支持单房 `"2795"` 或自动补全后的双房 `"2795,5812"`）
- `customDormLabel`: String（展示名，如 `"南二 · 720"`）
