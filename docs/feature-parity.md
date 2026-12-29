# Drift 三端功能对齐矩阵 (`docs/feature-parity.md`)

> 更新日期：2026-12-14
> 状态图例：✅ 已完成并对齐 ｜ ⚠️ 部分实现 / 存在差异 ｜ ❌ 暂未实现 ｜ ➖ 平台不适用

---

## 1. 认证、同步与 WebVPN 链路

| 功能模块 | Android (`Android/`) | iOS (`iOS/`) | HarmonyOS (`HarmonyOS/`) | 差异与备注 |
| :--- | :---: | :---: | :---: | :--- |
| CAS 密码登录 + Token 加密存储 | ✅ | ✅ | ✅ | 均不落盘明文密码 |
| CAS 短信验证码登录 | ✅ | ✅ | ✅ | Android 已修复 `smsSend→smsLogin` 误清 CAS Cookie 问题 |
| 认证缓存版本迁移 (`auth_cache_version=2`) | ✅ | ❌ | ❌ | 仅 Android 实现老版本覆盖升级自动清理 CAS/WebView Cookie |
| CAS HTTP 405/500 & Whitelabel 自动自愈 | ✅ | ❌ | ❌ | 仅 Android 拦截 405/500/Whitelabel HTML 并重置会话 |
| 教务课表同步（直连 + WebVPN 自动回落） | ✅ | ✅ | ✅ | 三端均已接入 `ensureWebVpnCookie` 与 EAMS 签名 |
| 常规刷新仅拉取当前周至学期末 | ✅ | ✅ | ⚠️ | 鸿蒙待核对增量周刷新策略 |
| 考试倒计时 + 成绩总览同步 | ✅ | ✅ | ✅ | 三端均接入 `get-exam-tasks` 与 `get-grades`；iOS 已对考场重复校区前缀（`xx区`）去重 |

---

## 2. 课表视图、覆写层与作息时间

| 功能模块 | Android (`Android/`) | iOS (`iOS/`) | HarmonyOS (`HarmonyOS/`) | 差异与备注 |
| :--- | :---: | :---: | :---: | :--- |
| 周网格一屏一体显示（无上下滚动） | ✅ | ⚠️ | ⚠️ | Android 已用 `BoxWithConstraints` 动态分配 12 节行高 |
| 官方 1–12 节作息时间 (`07:50–21:50`) | ✅ | ✅ | ⚠️ | 鸿蒙需核对 `DEFAULT_SECTION_TIMES` 与 Android/iOS 完全一致 |
| 节数自定义时间 (`custom_periods.json`) | ✅ | ✅ | ❌ | 鸿蒙尚未提供自定义节次时间编辑与隔离存储 |
| 本地覆写层 (`ScheduleOverride` / `overrides`) | ✅ | ✅ | ✅ | 三端均已统一支持 `singleWeek` / `fromWeek`（提前结课）/ `allWeeks` 停课删除，且课程详情页均直达三选一入口；鸿蒙支持停课与自定义日程覆写 |
| 周网格长按拖拽调课 + 空白格长按新建 | ✅ | ✅ | ❌ | Android/iOS 已支持；鸿蒙暂未实现 |
| 日视图长按快捷菜单 | ✅ | ✅ | ❌ | Android/iOS 已支持 |
| 双人/搭子课表双槽位双向共享 (`/api/drift`) | ✅ | ✅ | ⚠️ | Android/iOS 已对齐 `https://starbase401.top/api/drift` 双向配对、单向共享与 3 秒轮询，上传前剥离个人覆写；鸿蒙 UI 联调中 |
| 独立课程备注管理页 (`NotesScreen` / `NotesManagementView`) | ✅ | ✅ | ⚠️ | Android/iOS 均已支持单次与整门课备注总览、编辑与滑动删除 |
| 顶栏零新增按钮复用个人图标（轻点菜单 / 长按翻面） | ✅ | ⚠️ | ❌ | Android 已实现主次叠加与长按翻面 |

---

## 3. 校园生活（水电、空调费、选宿舍、校园网）

| 功能模块 | Android (`Android/`) | iOS (`iOS/`) | HarmonyOS (`HarmonyOS/`) | 差异与备注 |
| :--- | :---: | :---: | :---: | :--- |
| 生活页 2×2 卡片网格布局 | ✅ | ⚠️ | ✅ | Android & 鸿蒙已为 2×2 卡片网格；iOS `LifeTabView.swift` 仍为纵向单列 `ForEach(utility.meters)` 列表 |
| 级联选宿舍（区域→楼栋→楼层→房间） | ✅ | ✅ | ✅ | 三端均已接入 4 级级联选宿舍与弹窗 UI |
| 选宿舍 WebVPN 适配与过期自动重连 | ✅ | ✅ | ✅ | 三端均已实现直连失败自动回落 WebVPN（`forceRefresh=true`）及会话过期自动重试（严格最多 1 次） |
| 跨宿舍空调 `room_id` 自动反查 (`treeType=6`) | ✅ | ✅ | ✅ | 三端 `UtilitySyncClient` 均已同步 `treeType=6` + 数字边界匹配 + `eqpt` 父房反推（均保留可诊断日志） |
| 选宿舍时同步拉取空调房 (`fetchPayRooms`) | ✅ | ✅ | ✅ | 三端均已合并查询 `getAllPayRoomInfo...`（`isHaveAir:true`）与 `getAllRoomInfo...` |
| 空调表缺失时的 UI 显式提示 | ✅ | ✅ | ✅ | 三端均显式展示「空调电费 `--`（未查到绑定表具）」，iOS 保持原有列表结构，鸿蒙不再以 `0.0 度` 误报低余额 |
| 校园网 Dr.COM 面板 + 未开通套餐过滤 | ✅ | ✅ | ⚠️ | Android/iOS 已过滤 `students` 默认假 1/3 在线数；鸿蒙待核对未开通套餐过滤 |

---

## 4. 桌面小组件、通知、设置与发版能力

| 功能模块 | Android (`Android/`) | iOS (`iOS/`) | HarmonyOS (`HarmonyOS/`) | 差异与备注 |
| :--- | :---: | :---: | :---: | :--- |
| 桌面小组件（2×2 / 2×4 / 4×4 + 考试/水电） | ✅ (Glance) | ✅ (WidgetKit) | ❌ | iOS 已补齐 2×2 & 2×4 宿舍水电小组件 (`UtilityWidget`) 并接入共享 Keychain 兜底；鸿蒙尚未接入 FormExtensionAbility |
| 小组件自定义透明度 + 关闭透明开关 | ✅ | ✅ | ✅ | 三端「设置 → 外观与小组件」均已支持「小组件透明效果」开关与 `0%–100%` 背景不透明度滑块及实时预览 |
| iOS 26 液态玻璃折射透镜与交互式选框 | ✅ | ✅ (原生) | ⚠️ | Android 已升级 iOS 26 同款溢出式透明水滴透镜：静止灰药丸→按压/拖动/轻点飞越溢出膨胀 + 速度果冻形变与边界橡皮筋回弹 + AGSL 中心放大/边缘折射/RGB 色散（API 33+）与通透高光降级（API 26–32），覆盖底部胶囊栏、日期条与全部分段选框 |
| 小组件顶栏原地翻面（自己 ↔ 搭子，锁死日期偏移） | ✅ | ⚠️ | ❌ | Android 已实现 |
| 课前提醒 / 考试提醒 / 低水电预警通知 | ✅ | ✅ | ⚠️ | 鸿蒙仅存配置项，本地后台提醒调度待补齐 |
| 通知悬浮窗（上课提醒） | ✅ | ➖ | ➖ | Android 专属能力 |
| 设置页极简无阴影 iOS 18 分组风格 + 顶栏大号加粗 | ✅ | ✅ | ⚠️ | 鸿蒙顶栏为 `17fp` 且仍保留部分长介绍文案 |
| 反馈页（自动脱敏诊断日志 + 邮件兜底 + 一键复制） | ✅ | ⚠️ | ❌ | Android 已完整实现并修复小米邮箱 `mailto:` 截断 |
| 「请一杯咖啡」赞助弹窗 + 保存赞赏码 | ✅ | ❌ | ❌ | 仅 Android 实现 |
| 应用内自动更新 (`AppUpdater` + SHA-256 校验) | ✅ | ➖ | ❌ | Android 已接入 `starbase401.top/updates/android.json` |

---

## 5. 单端独有功能汇总

- **仅 Android 实现**：应用内自动更新 (`AppUpdater`)、通知悬浮窗、认证缓存迁移 (`auth_cache_version=2`) 与 CAS 405/Whitelabel 自动自愈、小组件顶栏原地翻面、反馈页诊断日志防截断与一键复制、「请一杯咖啡」赞助页、周课表一屏动态行高。
- **Android + iOS 已实现，HarmonyOS 缺失**：`ScheduleOverride` 本地覆写层、拖拽调课、自定义节次时间编辑、桌面小组件。
- **iOS 待与 Android 对齐**：生活页 2×2 卡片网格布局（本次按要求保持列表结构）、CAS 405 自愈与 `auth_cache_version` 迁移、赞助与反馈优化。
