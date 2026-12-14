# Drift 三端同步开发规范 (AGENTS.md)

本仓库包含 Drift 的多端原生实现（Android / iOS / HarmonyOS）及相关后端/配置。所有 AI 编程助手在本仓库工作时必须遵守以下规则。

## 0. Monorepo 目录映射

| 平台 / 模块 | 仓库相对路径 | 技术栈 | 核心网络 / 数据入口 |
| :--- | :--- | :--- | :--- |
| **Android** | `Android/` | Kotlin + Jetpack Compose + Glance | `Android/app/src/main/java/com/drift/schedule/data/` (`SchoolSyncClient.kt`, `UtilitySyncClient.kt`, `ScheduleShareClient.kt`) |
| **iOS** | `iOS/` | Swift + SwiftUI + WidgetKit | `iOS/DriftSchedule/Data/` (`SchoolSyncClient.swift`, `UtilitySyncClient.swift`, `ScheduleShareClient.swift`) + `iOS/Shared/` |
| **HarmonyOS** | `HarmonyOS/` | ArkTS + ArkUI (API 12+ / HarmonyOS 5) | `HarmonyOS/entry/src/main/ets/service/` (`SchoolSyncClient.ets`, `UtilitySyncClient.ets`, `DriftApiService.ets`) |
| **云端中转后端** | `Android/cloudflare-worker/` | Cloudflare Workers + Supabase / KV | `worker.js`, `supabase_schema.sql`（线上：`https://starbase401.top/api/drift`） |
| **契约与对齐文档** | `docs/` | Markdown | `docs/api-contract.md`, `docs/feature-parity.md`（历史总览：`CROSS_PLATFORM_SYNC.md`） |

> 注：Android 正式覆盖安装 Release APK 须在 `CaoLiang114/DriftSchedule` (`origin`) 构建（含原签名 `drift-fixed-debug-keystore-v1`），并镜像同步至开源库 `Starship30/DriftSchedule` (`opensource`)。

## 1. 唯一事实来源（Contract-First）
- `docs/api-contract.md` 是接口协议、WebVPN 路径转换规则、请求头、数据模型、错误码与业务逻辑的唯一事实来源。
- `docs/feature-parity.md` 记录三端功能对齐状态与已知差异。
- **先改契约，再改代码**：任何涉及网络请求、WebVPN 适配、参数结构、缓存结构或核心业务流转的修改，必须先更新 `docs/api-contract.md`，再同步修改各端代码。

## 2. 默认三端联动（Default 3-Platform Sync）
- 除非用户明确指令“只改某端”，否则任何功能新增、接口变更或 Bug 修复，必须**同步检查并更新 Android、iOS、HarmonyOS 三端**。
- 三端必须保持一致的：接口参数、WebVPN 切换逻辑、字段解析、状态流转、空值/异常兜底策略。
- 仅允许在 UI 交互范式和系统能力（如小组件、本地存储 API）上遵循各平台原生规范，不得擅自阉割或遗漏业务逻辑。

## 3. 校园网与 WebVPN 专项约束
- 所有新增或修改的校内接口，必须同时核对 **校园网直连** 与 **WebVPN 模式** 两种链路（包括 URL 重写/加密规则、Cookie/Session 透传、Referer/Origin、重定向处理）。
- 涉及宿舍/水电/空调费等可能存在“楼栋或房间差异”的接口，禁止硬编码单栋楼参数，解析失败时不得静默吞掉错误，需保留可诊断的日志或状态提示。

## 4. 交付标准（强制输出）
每次完成排查或代码修改后，必须在回复末尾附上：
1. **三端同步状态表**：

| 功能/改动点 | Android | iOS | HarmonyOS | 备注/待真机验证项 |
| :--- | :--- | :--- | :--- | :--- |
| 示例 | 已同步 (`路径`) | 已同步 (`路径`) | 不适用/待处理 | 说明原因 |

2. **契约更新记录**：说明 `docs/api-contract.md` 与 `docs/feature-parity.md` 是否已同步更新。