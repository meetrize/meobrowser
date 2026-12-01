# AI 助手 · 计划任务（Tasks）模块设计方案

> 入口：左侧竖栏 `checklist`「任务」（现占位）。  
> 目标：在 MeoBrowser **本机**定时/循环执行可配置任务（提醒、爬虫、AI Skill/Recipe、打开页等），并统一管理**提醒渠道**。  
> 约束：嵌入式浏览器助手，不是云端工作流平台；优先可靠、可审计、可关停。

---

## 1. 产品定位

### 1.1 一句话

**「可调度的本地自动化：到点做一件事，做完按渠道通知你。」**

### 1.2 与现有模块关系

| 现有能力 | 关系 |
|----------|------|
| AI 助手会话 / Skill / Recipe | 任务可「跑一次 Skill/Recipe」；不替代对话 |
| 爬虫 Scraper + Feed | 任务可触发「按配方跑一轮」；Scraper 侧栏自己的 interval **逐步迁入或双向同步**到 Tasks，避免两套时钟 |
| Companion / 手机通知收件箱 | 作为**投递渠道**之一，不新建第二套手机推送协议 |
| macOS 用户通知 | 默认本机提醒渠道 |
| AI Bridge | 仅当任务类型需要网页 AI 时才占用 Bridge；失败可重试/告警 |

### 1.3 明确不做（MVP / 首期）

- 云端调度、跨设备同步任务定义（可后接 Server Sync）
- 任意 Shell / 任意脚本执行
- 复杂 DAG / 多任务编排（依赖图）
- 邮件/短信/微信公众号等未授权第三方通道的默认接入
- App 被强制退出后仍保证秒级准时（见 §6 唤醒策略）

---

## 2. 用户体验与信息架构

### 2.1 入口

- 竖栏 **任务** → Popover / 半屏面板（对齐「会话历史」「技能」）。
- 折叠竖条时：点任务 → **自动展开侧栏** 再打开面板。
- 设置 → **AI 助手** Tab 增加「计划任务 / 提醒渠道」区块（或独立「任务」小节）。

### 2.2 面板结构（推荐）

```
┌─────────────────────────────────────────────┐
│ 计划任务              [+ 新建]  [渠道…]     │
├─────────────────────────────────────────────┤
│ [全部|待办|进行中|已完成|已暂停]  [搜索…]    │
├─────────────────────────────────────────────┤
│ 今天 / 即将执行                             │
│  · 09:00  提醒：开会          单次  🔔      │
│  · 每小时  爬虫：某列表        循环  ▶/暂停 │
├─────────────────────────────────────────────┤
│ 全部任务                                    │
│  · …                                        │
├─────────────────────────────────────────────┤
│ 最近运行（审计）                            │
│  · 08:00 爬虫·成功  12 行 · 通知已发       │
│  · 昨天  Skill·失败  Bridge 未就绪 · 重试   │
└─────────────────────────────────────────────┘
```

**新建向导（3 步）**

1. **做什么**（任务类型 + 载荷）  
2. **何时做**（单次 / 循环 + 时区）  
3. **做完怎么通知**（渠道勾选 + 文案模板）

### 2.3 任务详情

- 开关启用、立即运行一次、跳过下次、复制为新任务  
- 最近 N 次运行日志、失败原因、打开结果（爬虫结果 / 会话）  
- 关联对象深链：打开 Scraper 配方、打开 Skill、打开某会话  

---

## 3. 任务类型（Type）体系

推荐 **插件化 Handler**：`MeoTaskHandler` 协议，按 `type` 注册。首期内置：

| type | 名称 | 载荷要点 | 成功结果 |
|------|------|----------|----------|
| `reminder` | 提醒 | 标题、正文、可选打开 URL | 仅通知 |
| `scraper.run` | 爬虫一轮 | `recipeId`、目标 Tab 策略（新建/复用）、最大页数覆盖 | 行数 / Feed 更新 |
| `skill.run` | 跑 Skill | `skillId`、是否附带本页、固定 URL 先导航 | 会话消息 / tip |
| `recipe.run` | 跑 Page Recipe | `recipeId`、目标 URL | 同 Skill/助手路径 |
| `tab.open` | 打开页面 | URL、前台/后台 | Tab |
| `bridge.prompt` | 固定提示发 Bridge | provider、prompt 模板、引用策略 | 回复摘要 |

**扩展预留（二期）**：`pagepack.run`、`webhook.out`（仅用户显式配置的 HTTPS）、`composite`（有序步骤，仍非完整 DAG）。

每种类型必须声明：

- `requiresAppActive` / `requiresNetwork` / `requiresBridge` / `requiresBrowseTab`  
- 预估时长、可否并发、失败是否可自动重试  

---

## 4. 调度模型（Schedule）

### 4.1 形态

| kind | 说明 | 示例 |
|------|------|------|
| `once` | 单次绝对时间 | 2026-12-01 09:00 |
| `interval` | 固定间隔 | 每 30 分钟（可设起止窗口） |
| `daily` | 每天若干时刻 | 09:00、18:30 |
| `weekly` | 每周若干星期几 + 时刻 | 周一至五 08:30 |
| `cron` | 可选高级（二期 UI 隐藏，内部可用） | `0 9 * * 1-5` |

另加：

- **时区**：默认系统时区，可钉死 `Asia/Shanghai`  
- **生效窗口**：仅 08:00–22:00 执行（避免半夜刷爬虫）  
- **跳过策略**：若上次仍在跑 → 跳过 / 排队 / 取消上次  
- **错过补偿（catch-up）**：App 醒来发现过期 → 执行最近一次 / 全部补跑 / 只通知「已错过」——**MVP 推荐：只补最近一次 + 记日志**

### 4.2 数据字段（示意）

```json
{
  "id": "task_…",
  "title": "盘前爬虫",
  "enabled": true,
  "type": "scraper.run",
  "payload": { "recipeId": "…" },
  "schedule": {
    "kind": "weekly",
    "weekdays": [1,2,3,4,5],
    "times": ["08:30"],
    "timeZone": "Asia/Shanghai",
    "activeHours": { "start": "08:00", "end": "22:00" },
    "misfire": "runLatest"
  },
  "notify": {
    "onSuccess": true,
    "onFailure": true,
    "channelIds": ["macos", "companion"],
    "titleTemplate": "{{title}}",
    "bodyTemplate": "{{result.summary}}"
  },
  "limits": {
    "maxConcurrency": 1,
    "timeoutSec": 600,
    "retry": { "max": 2, "backoffSec": 60 }
  },
  "createdAt": "…",
  "updatedAt": "…",
  "nextRunAt": "…",
  "lastRunAt": "…",
  "lastStatus": "success"
}
```

持久化：`~/Library/Application Support/MeoBrowser/AIAssistant/Tasks/`

- `tasks.json`（或分文件 `tasks/<id>.json`）  
- `runs/<taskId>/<runId>.json` 运行审计  
- `channels.json` 渠道配置  

---

## 5. 提醒渠道管理（Channels）

### 5.1 渠道抽象

```objc
@protocol MeoTaskNotifyChannel
@property (readonly) NSString *channelId;      // macos / companion / inapp / sound
@property (readonly) NSString *displayName;
@property (readonly) BOOL available;           // 权限/连接是否就绪
- (void)deliver:(MeoTaskNotification *)n completion:(void(^)(NSError * _Nullable))completion;
@end
```

### 5.2 首期渠道

| channelId | 能力 | 依赖 |
|-----------|------|------|
| `macos` | `UserNotifications` 横幅/列表，可点开深链 | 系统通知权限 |
| `inapp` | 应用内 Toast / 任务面板红点 | 始终可用 |
| `companion` | 推到已配对手机（复用 CompanionChannel） | 配对且在线；离线则降级记失败或排队 |
| `sound` | 本机提示音（可关） | 附属于 macos/inapp，不作唯一渠道 |

**渠道管理 UI**

- 列表：启用开关、可用性状态、「去授权 / 去配对」  
- 默认渠道组：`默认成功` / `默认失败`（新建任务预填）  
- 免打扰：跟随系统；可选任务级「紧急可突破」（谨慎，默认关）  
- **绝不默认**把任务内容发到 skillhub 或未配置的第三方  

### 5.3 通知内容

- 模板变量：`{{title}}` `{{type}}` `{{status}}` `{{result.summary}}` `{{error}}` `{{url}}`  
- 点击行为：`meobrowser://tasks?taskId=&runId=` → 打开任务详情 / 结果 Tab  
- 合并策略：短时间多条同任务 → 折叠为一条「N 次运行」

---

## 6. 执行引擎与 macOS 唤醒

### 6.1 组件

| 组件 | 职责 |
|------|------|
| `MeoTaskStore` | CRUD、启用态、nextRunAt 计算 |
| `MeoTaskScheduler` | 维护下一个到期点；App 内 `NSTimer` + 醒来重算 |
| `MeoTaskRunner` | 串行/有限并发队列；调 Handler；写 Run 日志 |
| `MeoTaskNotifier` | 按 channelIds 扇出 |
| `MeoTaskHandlers/*` | 各类型执行 |

### 6.2 唤醒现实（必须写进产品文案）

macOS App **无强制后台保活**。推荐策略：

1. **前台 / 常驻运行时**：`NSTimer` + `NSBackgroundActivityScheduler`（utility）对齐下一任务。  
2. **用户开启「登录时打开 MeoBrowser」**（可选引导）。  
3. **本地通知作闹钟**：对纯 `reminder`，可同时调度 `UNCalendarNotificationTrigger` / `UNTimeIntervalNotificationTrigger`，即使进程未跑也能响；用户点通知再拉起 App 做后续动作。  
4. **爬虫 / Bridge / Skill**：必须进程在；错过则按 `misfire` 策略，并在通知里写明「应用未运行，已错过，已于启动后补跑/未补跑」。

**产品文案**：计划任务以「本机助手在运行」为可靠前提；提醒类尽量双写系统通知以提高送达率。

### 6.3 并发与资源

- 全局默认 `maxConcurrentTasks = 1`（爬虫/Bridge 重）；提醒可并行。  
- Handler 声明互斥键（如同一 `recipeId` 爬虫互斥）。  
- App 退出：正在跑的任务标记 `cancelled`；下次启动按 misfire 处理。

### 6.4 与 Scraper 自带「定时」的关系

**推荐**：Tasks 成为**唯一用户可见的调度中心**；Scraper 侧栏 interval 改为「创建/同步到计划任务」快捷入口，避免双时钟打架。迁移期允许只读显示「本配方已有任务」。

---

## 7. 安全 · 隐私 · 权限

| 项 | 要求 |
|----|------|
| 权限 | 通知权限显式请求；说明用途 |
| 爬虫 | 尊重用户已有 Scraper 配方与目标站；不自动开隐蔽后台抓取 |
| Bridge | 未连接则失败并通知，不偷偷弹网页登录除非用户允许「自动拉起」 |
| 数据 | 任务与 Run 日志仅本地；敏感 URL/正文可在日志中截断 |
| 导出 | 可选导出 tasks.json（脱敏 Token） |
| 渠道 | Companion 发送失败不可死循环重试轰炸手机 |

---

## 8. UI 与设置落点

| 位置 | 内容 |
|------|------|
| 竖栏任务按钮 | 打开任务面板；有到期失败时 badge |
| 任务面板 | 列表 / 新建 / 详情 / 最近运行 |
| 面板「渠道…」或设置 AI 助手 | 渠道启用、默认组、测试发送 |
| Scraper | 「加入计划任务…」 |
| Skill 面板 ⋯ | 「定时运行…」预填 `skill.run` |

控件：时间用系统 DatePicker；间隔用 `SBTextField`；列表交互对齐 Skills 面板风格。

---

## 9. 分阶段实施（建议）

### TK-0 — 地基（约 2～3 日）

- [x] 模型 `MeoTask` / `MeoTaskRun` + Store  
- [x] Scheduler（App 内到期）+ Runner 框架  
- [x] 面板骨架：列表 / 启用 / 立即运行 / 最近运行 / 新建提醒  
- [x] Handler：`reminder` + 渠道：`inapp` + `macos`  
- [x] 竖栏接通（去掉占位）

**验收**：创建单次提醒 → 到点系统通知 + 面板日志。

### TK-1 — 循环与爬虫（约 3～5 日）

- [x] `interval` / `daily` / `weekly` + 生效窗口 + misfire  
- [x] Handler：`scraper.run`（经 `BrowserScraperFeedService runScrapeRecipeID:`）  
- [x] Scraper「加入计划任务」  
- [x] 失败重试（`retryMax` / `retryBackoffSec`）+ 成功/失败分渠道（macos / inapp；Companion 仍 TK-2）  

**验收**：工作日定时爬一轮；失败本机通知可收到（Companion 待 TK-2）。

### TK-2 — AI 与渠道完善（约 2～4 日）

- [x] `skill.run` / `recipe.run` / `tab.open`（经 `MeoTaskUIBridge`）  
- [x] Companion 渠道（`mac_notification`）+ 面板/设置渠道管理 + 测试发送  
- [x] 提醒类双写 `UNCalendarNotificationTrigger`  
- [x] 深链 `meobrowser://tasks?id=…`

### TK-3 — 打磨（后续）

- [x] 与 Scraper 旧 interval 迁移/合并（Tasks 权威；保存时 `syncIntervalToPlanTasks`；默认卸载 LaunchAgent；侧栏显示「本配方已有任务」；可更新已有）  
- [x] 面板轻量统计（近 N 次成功/失败）  
- [ ] 运行日历视图（延后）  
- [ ] Server Sync 可选同步任务定义（延后）  
- [ ] 高级 cron、composite 步骤（延后）  
- [ ] （若需要）受控 webhook（延后）  

---

## 10. 架构草图

```
竖栏 Tasks 面板 / 设置
        │
        ▼
  MeoTaskStore  ←→  disk (tasks / runs / channels)
        │
        ▼
  MeoTaskScheduler ──NSTimer / BackgroundActivity / UNNotification(reminder)
        │
        ▼
  MeoTaskRunner ──► MeoTaskHandler(type)
        │                ├ reminder
        │                ├ scraper.run
        │                ├ skill.run / recipe.run
        │                └ tab.open / bridge.prompt
        ▼
  MeoTaskNotifier ──► Channel: macos | inapp | companion | sound
```

代码目录建议：`SimpleBrowser/AIAssistant/Tasks/`（与 `Skills/` 并列）。

---

## 11. 推荐结论（给确认用）

| 决策 | 推荐 |
|------|------|
| 形态 | 本地调度中心 + Handler 插件，不是云工作流 |
| 首期类型 | 提醒 + 爬虫；紧接着 Skill/Recipe |
| 调度 | once / interval / daily / weekly；cron 二期 |
| 渠道 | macos + inapp 必做；companion 同期或紧随；第三方默认不做 |
| 与 Scraper 定时 | Tasks 为权威；Scraper 入口「创建任务」 |
| 可靠性话术 | 提醒可靠系统通知；自动化依赖 App 在跑 + 启动补跑 |
| UI | Popover 面板对齐 Skills；渠道进设置/面板二级页 |

---

## 12. 确认与落地

已确认按推荐推进：**TK-0 → TK-1 → TK-2**；Companion 放 TK-2；Scraper interval 后续迁入；面板 Popover。

- TK-0：**已完成**（竖栏「计划任务」可用：新建提醒、启用/运行/删除、macos + inapp 通知、最近运行审计）
- TK-1：**已完成**（循环调度 + `scraper.run` + Scraper「加入计划任务」+ 失败重试）
- TK-2：**已完成**（skill/recipe/tab.open、Companion `mac_notification`、提醒双写闹钟、`meobrowser://tasks`）
- TK-3：**MVP 已完成**（Scraper→Tasks 同步权威时钟 + 已有任务提示 + 运行摘要；日历/Sync/cron 延后）
