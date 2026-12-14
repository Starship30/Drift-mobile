# Drift

**Drift** 是一款面向韩山师范学院（HSTC）的极简风格校园课程表、宿舍水电与学业查询三端原生应用（Android / iOS / HarmonyOS）。

- 开源仓库：<https://github.com/Starship30/Drift-mobile>

## 仓库目录结构

```text
Drift_mobile/
├── Android/                  # Android 端（Kotlin + Jetpack Compose + Glance）
│   └── cloudflare-worker/    # 双人课表云端中转后端（Cloudflare Workers + Supabase / KV）
├── iOS/                      # iOS 端（Swift + SwiftUI + WidgetKit）
├── HarmonyOS/                # HarmonyOS 端（ArkTS + ArkUI, API 12+）
├── docs/
│   ├── api-contract.md       # 三端接口、WebVPN 规则与数据模型唯一事实来源
│   └── feature-parity.md     # 三端功能对齐矩阵与差异清单
├── AGENTS.md                 # 三端同步开发与 Contract-First 规范
└── CROSS_PLATFORM_SYNC.md    # 跨端协议与发版规范备忘
```

## 各端打开与开发方式

### 1. Android (`Android/`)
- **IDE**：Android Studio（推荐 Ladybug 及以上，JDK 17）
- **打开方式**：在 Android Studio 中选择 `Open` → 选中 `Android/` 目录即可自动同步 Gradle。
- **构建命令**：在 `Android/` 目录下执行 `./gradlew assembleDebug` 或 `./gradlew assembleRelease`。

### 2. iOS (`iOS/`)
- **IDE**：Xcode 16+（支持 iOS 16.0+）
- **打开方式**：进入 `iOS/` 目录，使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 执行 `xcodegen generate` 生成 `.xcodeproj` 后，用 Xcode 打开 `DriftSchedule.xcodeproj`。

### 3. HarmonyOS (`HarmonyOS/`)
- **IDE**：DevEco Studio（HarmonyOS 5 / API 12+）
- **打开方式**：在 DevEco Studio 中选择 `Open` → 选中 `HarmonyOS/` 目录，等待 Hvigor / ohpm 依赖同步完成即可运行。

## 开发协作规范

- 任何涉及校内接口、WebVPN 转换规则、参数结构或核心数据模型的改动，请遵循 [AGENTS.md](AGENTS.md) 中的 **Contract-First** 原则：先更新 [docs/api-contract.md](docs/api-contract.md)，再同步更新三端代码与 [docs/feature-parity.md](docs/feature-parity.md)。
