# Drift 跨端统一开发与同步指南（Android / iOS / HarmonyOS）

本文件用于统一管理 `D:\Desktop\Drift_mobile` 下 **Android (`Android`)**、**iOS (`iOS`)**、**HarmonyOS (`HarmonyOS`)** 及 **云端中转后端 (`Android/cloudflare-worker`)** 的协议规范、目录映射、版本号规则与同步清单。后续任何协议改动、Bug 修复或新功能落地，请先对照本表同步三端并更新底部的「三端同步状态表」。

---

## 1. 目录结构与仓库映射

| 平台 / 模块 | 本地路径 | 技术栈 | 远端仓库 / 备注 |
| :--- | :--- | :--- | :--- |
| **Android** | `D:\Desktop\Drift_mobile\Android` | Kotlin + Jetpack Compose + Glance | 原签名构建库：`CaoLiang114/DriftSchedule` (`origin`)<br>开源镜像库：`Starship30/DriftSchedule` (`opensource`) |
| **iOS** | `D:\Desktop\Drift_mobile\iOS` | Swift + SwiftUI + WidgetKit | `CaoLiang114/DriftSchedule-iOS` |
| **HarmonyOS** | `D:\Desktop\Drift_mobile\HarmonyOS` | ArkTS + ArkUI (API 12+ / HarmonyOS 5) | `HarmonyOS/entry/src/main/ets` |
| **双人同步后端** | `D:\Desktop\Drift_mobile\Android\cloudflare-worker` | Cloudflare Workers + Supabase / KV | 线上域名：`https://starbase401.top/api/drift` |

> **Android 签名提醒**：正式覆盖安装的 Release APK 必须推送至 `CaoLiang114/DriftSchedule`（缓存有原签名 `drift-fixed-debug-keystore-v1`）通过 GitHub Actions 编译，再镜像到 `Starship30/DriftSchedule`。

---

## 2. 版本号与发版规范

- **统一语义版本**：`major.minor.patch`（当前 `1.2.2`）。
- **Android `versionCode` 公式**：`major * 10000 + minor * 100 + patch`（例如 `1.2.0` → `10200`，`1.2.1` → `10201`），严禁回退到 CI Run Number 或默认值 `2`。
- **更新清单**：`https://starbase401.top/updates/android.json`（含 `versionName`、`versionCode`、`minSupportedVersionCode`、`changelog`、`apkUrl`、`sha256`）。

---

## 3. 核心共享协议与避坑规范（三端必须一致）

### 3.1 CAS 认证与会话自愈
- **仅保存加密凭证（Token）**：三端均使用系统安全存储（Android `EncryptedSharedPreferences` / iOS Keychain / HarmonyOS `CredentialStore`），不落盘明文密码。
- **认证缓存版本迁移 (`auth_cache_version = 2`)**：升级覆盖安装时若旧版本缓存低于 `2`，自动清理 CAS/WebVPN Cookie、过期 Ticket、旧回调 URL 与 WebView Cookie，保留学号与已有配置。
- **短信验证码登录避坑**：在 `smsInit` → `smsSend` 之前清理旧 CAS 会话；**严禁**在 `smsSend` 与 `smsLogin` 之间清空 `hscas.hstc.edu.cn` 的 Cookie（否则触发“验证码无效”）。
- **HTTP 405 / 500 & `Whitelabel Error Page` 自愈**：遇到 405/500 或响应体包含 `Whitelabel Error Page` 时自动清理 CAS/WebVPN/WebView 会话并重置登录流程，**禁止向 UI 暴露原始 HTML 报错文本**。

### 3.2 韩山师范学院官方作息时间（1–12 节）
由教务 `get-course-tables` 抓包核实，三端默认作息表及自定义作息时间需完全一致：

| 节次 | 上课–下课 | 节次 | 上课–下课 | 节次 | 上课–下课 |
| :---: | :---: | :---: | :---: | :---: | :---: |
| 第 1 节 | `07:50–08:35` | 第 5 节 | `11:40–12:25` | 第 9 节 | `16:55–17:40` |
| 第 2 节 | `08:45–09:30` | 第 6 节 | `14:00–14:45` | 第 10 节 | `19:15–20:00` |
| 第 3 节 | `09:50–10:35` | 第 7 节 | `14:55–15:40` | 第 11 节 | `20:10–20:55` |
| 第 4 节 | `10:45–11:30` | 第 8 节 | `16:00–16:45` | 第 12 节 | `21:05–21:50` |

- 自定义节次时间独立保存（Android/iOS `custom_periods.json`），与教务同步隔离，不被覆盖。

### 3.3 本地覆写层 (`overrides`) 数据协议
- 教务底表与 `overrides` 严格隔离，同步仅刷新底表。
- 统一字段：`id`、`type`（`modify`/`skip`/`custom`）、`courseKey`（`课程名|原星期|原起始节`）、`scope`（`singleWeek`/`allWeeks`）、`targetWeek`、`name`、`location`、`teacher`、`dayOfWeek`、`startSection`、`endSection`、`weeks`、`colorIndex`。

### 3.4 智慧能源水电 & 跨宿舍空调电费反查协议
- **双 `room_id` 架构**：韩师智慧能源（`zhny.hstc.edu.cn`）中每个宿舍拆分为两个独立 `room_id`（例如南二 C栋 206：普通房 `1723` 含水表+照明，空调房 `5739` 为 `"206空调"`、`category_id = "00100BB02"`）。
- **换宿舍自动补全空调 `room_id`**（三端统一流程，已在真机验证通过）：
  1. 所有智慧能源 AJAX 请求均携带 `X-Requested-With: XMLHttpRequest`。
  2. 若 `getWaterUserInfoByOpenIdDatas` 仅传入单个 `roomId` 且返回电表中无空调表：
  3. `POST /cpp/roomTransferApply/getRoomDatasById` 获取 `area_id`、`building_id`、`room_name`。
  4. 单次请求 `POST /se/commonTree/getAreaBuildingRoomEqptTree`（`areaId = <areaId>`、`categoryIds = 001`、`treeType = 6`，返回 `区域 → 区域#楼栋 → 区域#楼栋#楼层 → 房间 → 电表` 完整树）：
     - 先在树中定位当前 `baseRoomId` 节点，精确回溯其真实楼栋复合 ID（`区域#楼栋`）。
     - 按**数字边界匹配**（防止 `1栋302空调` 被纯数字拼成 `1302`，同时不误匹配 `1302`），直接匹配空调房间节点，或从空调电表子节点（`eqpt`）反推其父级房间 `room_id`。
  5. 若树未命中，再以 `POST /se/synthesizeStatement/getsynthesizeStatementDatas`（`queryType = 4`、`categoryIds = 001`、`fuzzySearch = 1`、`pageSize = 500`）兜底反查。
  6. 查到后合并保存为 `"普通ID,空调ID"` 并立即重拉 `getWaterUserInfoByOpenIdDatas`。
- **校园网未开通套餐**：Dr.COM 对未付费默认 `students` 账号也会返回 `1/3` 在线设备数，前端需对未开通套餐隐藏在线终端/流量卡片。

### 3.5 双人/搭子课表双向共享协议 (`/api/drift`)
- 每组 8 位 `sync_code` 独立维护 `initiator`（发起方 A）与 `joiner`（加入方 B）双槽位，通过持久化 `device_id`（`X-Device-Id`）严格隔离写入，禁止互相覆盖。
- `POST /share`：A 上传 `{ device_id, schedule }` → 返回 `invite_code`（6 位）+ 绑定的 `sync_code`（8 位，`status = "pending"`）。A 立即持久化 `sync_code` 并在分享页每 3 秒轮询一次。
- `POST /share/:code`：B 携带 `{ device_id, schedule }` 兑换 → 写入 `joiner` 槽位、`status = "paired"`，返回 `sync_code` 与 A 的 `partner_schedule`。
- `PUT /sync/:syncId`（带 `X-Device-Id`）：仅更新己方槽位；`GET /sync/:syncId?device_id=...`：返回 `{ sync_code, status, partner_updated_at, partner_schedule }`（始终返回**对方**槽位）。
- 隐私隔离：上传前自动剥离 `scheduleOverrides`、个人备注与自定义日程。

---

## 4. 三端核心文件对照表

| 模块 | Android (`Android`) | iOS (`iOS`) | HarmonyOS (`HarmonyOS`) |
| :--- | :--- | :--- | :--- |
| 教务同步 / CAS | `app/.../data/SchoolSyncClient.kt` | `DriftSchedule/Data/SchoolSyncClient.swift` | `entry/.../service/SchoolSyncClient.ets` |
| 水电 / 校园网 | `app/.../data/UtilitySyncClient.kt` | `DriftSchedule/Data/UtilitySyncClient.swift` | `entry/.../service/UtilitySyncClient.ets` |
| 双人同步客户端 | `app/.../data/ScheduleShareClient.kt` | `DriftSchedule/Data/ScheduleShareClient.swift` | `entry/.../service/DriftApiService.ets` |
| 凭证加密存储 | `app/.../data/CredentialStore.kt` | `DriftSchedule/Data/CredentialStore.swift` | `entry/.../store/CredentialStore.ets` |
| 课表模型与作息 | `app/.../data/ScheduleModels.kt` | `Shared/Models/ScheduleModels.swift` | `entry/.../model/ScheduleModels.ets` |
| 生活页 UI | `app/.../ui/LifeScreen.kt` | `DriftSchedule/Views/LifeTabView.swift` | `entry/.../views/LifeView.ets` |
| 设置页 UI | `app/.../ui/SettingsScreen.kt` | `DriftSchedule/Views/SettingsTabView.swift` | `entry/.../views/SettingsView.ets` |

---

## 5. 三端功能同步状态表

| 功能 / 修复项 | Android (`Android`) | iOS (`iOS`) | HarmonyOS (`HarmonyOS`) | 备注 |
| :--- | :---: | :---: | :---: | :--- |
| 跨宿舍空调 `room_id` 自动反查补全 | ✅ 已验证 | ✅ 已同步 | ✅ 已同步 | `treeType=6` + 数字边界匹配 + `eqpt` 父房间反推（2026-12-13） |
| 双人课表双槽位双向配对 (`/api/drift`) | ✅ 已同步 | ✅ 已同步 | ⏳ 待接入 | 后端 `worker.js` + `supabase_schema.sql` 已就绪 |
| 官方 1–12 节作息时间 + 自定义作息 | ✅ 已同步 | ✅ 已同步 | ⏳ 待核对 | `07:50–21:50` |
| CAS 缓存版本迁移 + 405/Whitelabel 自愈 | ✅ 已同步 | ⏳ 按需对齐 | ⏳ 按需对齐 | Android `auth_cache_version = 2` |
| 极简无阴影 iOS 18 视觉 + 顶栏大号加粗标题 | ✅ 已同步 | ✅ 已同步 | ⏳ 按需对齐 | — |
