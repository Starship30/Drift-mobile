# DriftSchedule

极简液态玻璃（Liquid Glass）风格的安卓校内课表与 4×2 桌面小组件项目（Kotlin + Jetpack Compose + Jetpack Glance）。

## 核心特性

- **离线优先**：桌面小组件完全离线读取本地 JSON 缓存，不频繁联网；通过 `WorkManager` 做每日兜底刷新与上下课节点重绘，角落支持一键手动刷新。
- **数据兼容**：完整兼容教务标准化 JSON（`semesterStartDate`、`courses`、`sectionTimes`、`overrides`、`periods`）及旧版课表格式，内置示例课表，支持剪贴板一键粘贴或文件导入。
- **校内同步**：内置 `OkHttp` + `Coroutines` 教务同步流程（`passwordLogin` → `login-token` → `get-biz-types` → `get-semester` → `get-course-tables`），凭证由 `EncryptedSharedPreferences` 加密保存。
- **液态玻璃视觉**：自动适配深色/浅色模式，小组件通过 `Canvas` 绘制半透明渐变底色、顶部反光层与 1dp 高光描边，支持系统圆角与 `SizeMode.Responsive`。
- **零本地环境云端打包**：推送至 GitHub 后自动通过 GitHub Actions 编译并产出 `app-debug.apk`。
