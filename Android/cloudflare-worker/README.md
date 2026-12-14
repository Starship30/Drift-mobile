# DriftSchedule 双人课表分享与长期同步服务（Cloudflare Workers + KV）

用于双人/情侣课表分享与长期自动同步的极简无服务器后端，共用一个 Cloudflare KV 命名空间 `SCHEDULE_KV`。

## 接口说明

### 1. 一次性 6 位邀请码（24 小时自动销毁）
- `POST /share`：接收课表 JSON（≤ 200KB），返回 `{ "code": "A7K9P2", "expiresIn": 86400 }`。
- `GET /share/:code`：读取原始课表 JSON；不存在或已过期返回 `404`。

### 2. 长期 8 位自动同步订阅（180 天滚动续期）
- `PUT /sync/:syncId`：请求头需带 `X-Write-Token`（首次写入绑定该密钥，后续更新必须一致才允许覆盖），保存课表 JSON（≤ 200KB）与 `updatedAt`，每次更新自动续期 180 天。
- `GET /sync/:syncId?since=<timestamp>`：只读拉取最新课表 JSON（响应头附带 `X-Updated-At`）；若云端未更新直接返回 `304 Not Modified`，已停止共享返回 `404`。
- `DELETE /sync/:syncId`：校验 `X-Write-Token` 后立即销毁云端数据，使该同步码失效。

## 3 步极简部署

1. **创建 KV 命名空间**
   - 登录 [Cloudflare Dashboard](https://dash.cloudflare.com/) → **Workers & Pages** → **KV** → **Create a namespace**，名称填 `DriftScheduleShare`。
2. **创建 Worker 并粘贴代码**
   - 回到 **Workers & Pages** → **Create** → **Create Worker**（如 `drift-schedule-share`）→ **Deploy** → **Edit code**，将 `worker.js` 覆盖粘贴并部署。
3. **绑定 KV 变量 `SCHEDULE_KV`**
   - 进入 Worker 的 **Settings** → **Bindings** → **Add** → **KV Namespace**，**Variable name** 严格填 `SCHEDULE_KV`，选择第 1 步的命名空间并保存。

## 在 DriftSchedule App 中启用

部署完成后复制 Worker 的 HTTPS 域名（如 `https://drift-schedule-share.<你的子域>.workers.dev`，国内访问建议绑定自定义域名），在 App 的 **设置 → 外观与组件 → TA 的课表与小组件绑定 → 高级：中转服务器** 中填入并保存，即可同时使用 **6 位一次性短码** 与 **8 位长期自动同步码**。
