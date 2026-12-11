# 网络监视器（Network Monitor）— 分阶段开发计划

> 基于 [network-monitor-design.md](network-monitor-design.md)（**已确认定稿**，§12 全部按推荐）。  
> 前置：`BrowserTrailingSidebarSlot`、Chrome Actions、`BrowserMenus`、SBKit 文本控件、`BrowserRiskHostPolicy`、`BrowserWebInspector` 私有 API 封装风格、`AIPageContextCapturer` L3 懒取思路可参考。  
> 状态：**NM-0～NM-3 初版已实现**（2026-12-11）；NM-4 未开始  
> 关联：[web-inspector-design.md](web-inspector-design.md) · [anti-bot-session-design.md](anti-bot-session-design.md) · [find-in-page-design.md](find-in-page-design.md) · [professional-features-roadmap.md](professional-features-roadmap.md) §3.2

---

## 行为定稿（摘要）

| 项 | 定稿 |
|----|------|
| 产品名 | 网络监视器；目录 `SimpleBrowser/NetworkMonitor/`；前缀 `BrowserNetwork*` |
| 入口 | Chrome `networkMonitor` + 查看菜单「网络监视器」⌘⌥N + trailing 侧栏 |
| 侧栏槽 | `BrowserTrailingSidebarKindNetwork`；与现有 trailing kinds **互斥** |
| 独立窗口 | 同一内容 view 可 ⏏ / ⚓；默认**不**强制置顶；可选「窗口前置」 |
| 采集 | A：可选 `_WKResourceLoadDelegate`（宏 + 降级）；B：Performance Timing（录制时）；C：XHR/Fetch 钩子**默认关**，风险域永不装 |
| 正文 | **懒取**；Document 优先再取，失败 DOM 快照并标注；HTML 预览 `javaScriptEnabled=NO` |
| 导航 | 默认**清空**记录；偏好「保留历史」可改 |
| 敏感头 | Cookie / Authorization 等默认掩码 |
| 输入控件 | 过滤 / 查找一律 `SBTextField` |
| 首版范围 | **NM-0～NM-3**；NM-4 第一迭代：cURL + 另存 + HAR |

---

## 总览

| 阶段 | 名称 | 预估 | 产出 |
|------|------|------|------|
| **NM-0** | 壳与模型 | 1～1.5 日 | 侧栏/弹窗壳、Session 模型、入口接线、空状态 |
| **NM-1** | 资源列表 | 2～3 日 | Timing + ResourceLoad 合并列表、分类/过滤、录制控制 |
| **NM-2** | 详情与正文 | 2.5～3.5 日 | 摘要/标头/预览/响应、BodyLoader、多类型呈现 |
| **NM-3** | 打磨 | 1.5～2 日 | 正文搜索高亮、格式化、快捷筛选、偏好、错误态 |
| **NM-4** | 增强（首版后） | 按需 | **4A** cURL/另存/HAR → **4B** 瀑布/AI/爬虫 → **4C** WS 等 |

**首版交付目标：NM-0 + NM-1 + NM-2 + NM-3（约 7～10 人日）。**

建议节奏：NM-0 半天～1 天 → NM-1 两天 → NM-2 两三天 → NM-3 一天半打磨与手测。

---

## Phase NM-0：壳与模型

**目标**：可开关侧栏与独立窗口；无真实数据时有清晰空状态；标签级 Session 骨架就位。

### 任务清单

#### 0A — 模型与偏好

- [ ] **0.1** 新建 `SimpleBrowser/NetworkMonitor/BrowserNetworkEntry.h/.m`
  - 字段对齐设计 §5.4：`entryID`、`url`、`method`、`resourceType`、`status`、`mimeType`、headers、timing、sizes、`bodyState`、`tabID`、`pageLoadID` 等
  - 类型枚举：Document / Stylesheet / Image / Font / Script / XHR / Media / Other
- [ ] **0.2** 新建 `BrowserNetworkSession.h/.m`
  - 每标签一份：`recording`、`paused`、`pageLoadID`、`entries`、过滤/选中状态
  - `clear` / `beginPageLoad`（递增 `pageLoadID`，按偏好决定是否清空）
- [ ] **0.3** 新建 `BrowserNetworkPreferences.h/.m`
  - UserDefaults：`preserveHistoryOnNavigation`（默认 `NO`）、`captureXHRBodies`（默认 `NO`）、`maskSensitiveHeaders`（默认 `YES`）、`panelKeepFront`（默认 `NO`）、正文/列表上限、侧栏宽度、窗口 frame
  - 变更通知：`BrowserNetworkPreferencesDidChangeNotification`

#### 0B — 侧栏槽与控制器壳

- [ ] **0.4** `BrowserTrailingSidebarKind` 增加 `Network`；`BrowserTrailingSidebarSlot` 增加 property + `setNetworkVisible:animated:`；`hideAll` 覆盖新 kind
- [ ] **0.5** 新建 `BrowserNetworkMonitorController.h/.m`
  - 持有侧栏根 view、空状态、顶栏（弹出/暂停/清除/关闭占位）
  - `attachToTab:` / 当前 WebView 弱引用；与 WindowController 生命周期对齐
- [ ] **0.6** `BrowserWindowController`：创建并挂载 network 侧栏到 trailing 容器；标签切换时 `attachToTab:`；关窗释放

#### 0C — 入口

- [ ] **0.7** `BrowserChromeActionItem`：`BrowserChromeActionNetworkMonitorID = @"networkMonitor"`
  - SF Symbol 建议 `point.3.connected.trianglepath.dotted`（备选 `network`）
  - `toggles=YES`；tooltip「网络监视器」
  - 插入目录：建议在 `domInspector` 附近（开发者工具组）
- [ ] **0.8** WC：`wireChromeButton` / `performChromeActionForItemID:` / `chromeActionCheckedForItemID:` / `updateChromeActionStates` 接线 `toggleNetworkMonitor:`
- [ ] **0.9** `BrowserMenus`「查看」：增加「网络监视器」，快捷键 ⌘⌥N（`n` + Command+Option）；`validateMenuItem:` 对齐有文档/非纯 Launchpad
- [ ] **0.10** 打开 UI → `recording=YES`；关闭 UI → 停止采集占位 + 可选释放 body（NM-1 接真采集）

#### 0D — 弹出 / 贴回壳

- [ ] **0.11** Controller 内 `NSPanel`（titled / closable / resizable；**默认非** `floatingPanel`）
  - ⏏：内容 view 从侧栏迁到 panel；侧栏槽 hide（或显示「已弹出」占位条，二选一：**定稿为隐藏侧栏槽并保持 chrome 按钮 on**）
  - ⚓ / 关 panel：迁回侧栏并 `setNetworkVisible:YES`
  - 记住 window frame（Preferences）
- [ ] **0.12** 偏好「窗口前置」→ 切换 `floatingPanel` / level（NM-3 可做设置 UI，本阶段可先 API）

#### 0E — 构建

- [ ] **0.13** Makefile：纳入 `NetworkMonitor/*.m`，头文件搜索路径对齐现有 `-ISimpleBrowser` 风格
- [ ] **0.14** `make browser` 通过

### 验收 NM-0

- [ ] Chrome / 菜单可开关侧栏；与爬虫/助手等互斥
- [ ] 空状态文案可见；⌘⌥N 可用
- [ ] ⏏ 弹出、⚓ 贴回；chrome on 态正确
- [ ] 切标签不崩溃；关窗无泄漏告警（Instruments 可选）

---

## Phase NM-1：资源列表

**目标**：录制期间出现真实资源列表；分类 Chip + 路径过滤可用；暂停/清除/导航清空符合定稿。

### 任务清单

#### 1A — 采集门面

- [ ] **1.1** 新建 `BrowserNetworkCaptureService.h/.m`
  - `startForWebView:session:` / `stop` / `pause` / `resume`
  - 合并写入 `BrowserNetworkSession`（主线程 batch，≤100ms 合并刷新）
- [ ] **1.2** 条目上限：默认 2000；超出丢最旧并置底栏提示一次

#### 1B — 通道 B：Performance Timing（必做底座）

- [ ] **1.3** `BrowserNetworkTimingProbe`
  - 仅 `recording && !paused` 时安装；`scriptMessageHandler` 名建议 `meoNetworkTiming`
  - `PerformanceObserver`（resource + navigation）或轮询 `performance.getEntriesByType`
  - 映射 `initiatorType` → `resourceType`；上报 name / duration / transferSize 等
  - **stop 时 disconnect + removeScriptMessageHandler**，零残留
- [ ] **1.4** 导航 `didCommit` / 主文档新 `pageLoadID`：按偏好清空或保留；探针重装

#### 1C — 通道 A：ResourceLoad（可选增强）

- [ ] **1.5** `BrowserNetworkResourceLoadProbe`
  - 编译宏 `MEO_ENABLE_PRIVATE_RESOURCE_LOAD`（Direct 默认开，对齐 Inspector 宏风格）
  - 运行时：`_setResourceLoadDelegate:` / `_WKResourceLoadInfo` 等 `respondsToSelector` 探测；失败静默降级
  - 回调填充 method、URL、status、MIME、request/response headers、完成/失败
- [ ] **1.6** 与 Timing 条目 **merge**：以 load id 或 URL+method+时间窗去重补全

#### 1D — 列表 UI

- [ ] **1.7** `BrowserNetworkListView`：侧栏用自定义行（主行+副行）；弹窗可用 `NSTableView` 多列（Name/Status/Type/Size/Time）
- [ ] **1.8** 分类 Chip：全部 / 文档 / CSS / 图片 / 字体 / JS / XHR / 其他；显示各类计数
- [ ] **1.9** 过滤：`SBTextField` 对 path/host/query 模糊（case-insensitive）
- [ ] **1.10** 顶栏：暂停/继续、清除、录制态指示；底栏：已记录数 / 筛选后数
- [ ] **1.11** 选中行 → Session.selection；详情区仍可占位「选择资源查看详情」（NM-2 填充）

#### 1E — 通道 C 骨架（本阶段只接线，默认不启用）

- [ ] **1.12** `BrowserNetworkXHRProbe` 文件就位；`captureXHRBodies==NO` 时不安装
- [ ] **1.13** 安装前查询 `BrowserRiskHostPolicy`；风险域强制跳过（即使偏好开）

### 验收 NM-1

- [ ] 打开监视器后加载普通站，列表出现文档/CSS/JS/图片等
- [ ] Chip + 关键字过滤正确；暂停后不再追加；清除变空
- [ ] 再次导航：默认列表清空并开始新 `pageLoadID`
- [ ] 关闭监视器后页面无 `meoNetwork*` handler / Observer 残留
- [ ] 关闭私有宏或探测失败时，Timing 列表仍可用
- [ ] `make browser` 通过

---

## Phase NM-2：详情与正文

**目标**：点选资源可看友好摘要、标头、预览与响应正文。

### 任务清单

#### 2A — 详情壳

- [ ] **2.1** 侧栏上下 `NSSplitView`（列表 | 详情）；弹窗左右 Split
- [ ] **2.2** 详情分段：摘要 / 标头 / 预览 / 响应 / 时序（可用 `NSSegmentedControl` 或 Tab）
- [ ] **2.3** `BrowserNetworkHeadersView`：请求行 + 请求头表；响应行 + 响应头表；复制单行/全部
  - 敏感头掩码（偏好默认开）；「显示敏感信息」需显式点击

#### 2B — BodyLoader

- [ ] **2.4** `BrowserNetworkBodyLoader`
  - 优先级：已有 C 通道缓存 → Document 再取 → 页内 `fetch(credentials/cache)` → 失败提示
  - Document：优先网络再取；失败 `outerHTML` 并设 `bodySource = domSnapshot` 角标
  - 大小上限：自动载入 ≤2MB；展示截断策略按设计 §4.6
  - 提供「重新获取（绕过缓存）」
- [ ] **2.5** 选中变化防抖：取消进行中的加载；`bodyState` 驱动 UI spinner / 错误文案

#### 2C — ContentPresenter

- [ ] **2.6** `BrowserNetworkContentPresenter` 按 MIME/类型路由
  - 图片 → `NSImageView`
  - JSON → Pretty（系统 `NSJSONSerialization`）
  - JS/CSS → 原文（格式化开关可先接简易 indent，NM-3 完善）
  - HTML → 沙箱 `WKWebView`，`javaScriptEnabled=NO`；响应 Tab 显示原文
  - 二进制 → 占位 + 大小 +（NM-4）另存入口占位
- [ ] **2.7** 摘要卡：方法、状态色、URL、耗时、大小、类型、缓存推断、来源角标
- [ ] **2.8** 时序：单条简易 Waiting/Downloading 条（有 timing 字段才显示）

#### 2D — 动作条（基础）

- [ ] **2.9** 复制 URL、复制响应文本（有正文时）
- [ ] **2.10** 「打开系统 Web Inspector」次要按钮（复用现有 `openWebInspector:` 路径）

### 验收 NM-2

- [ ] 点选 JSON XHR：摘要 + 标头 + 格式化/原文切换可用
- [ ] 点选图片可预览；HTML 预览不执行脚本
- [ ] Document 失败再取时 DOM 快照有明确标注
- [ ] 敏感头默认掩码
- [ ] 大正文不卡死主线程（解码/pretty 在后台队列）
- [ ] `make browser` 通过

---

## Phase NM-3：打磨

**目标**：查找高亮、快捷筛选、设置项与多窗口/休眠边界打磨到可日常用。

### 任务清单

#### 3A — 正文查找

- [ ] **3.1** `BrowserNetworkFindController`：详情工具条 `SBTextField` + 上/下一个 + 计数
- [ ] **3.2** 字面、忽略大小写；高亮全部 + 当前加强；⌘G / ⇧⌘G（焦点在详情时）
- [ ] **3.3** 与页内 ⌘F 分流：第一响应者在监视器查找框/正文时不抢页内查找

#### 3B — 过滤与体验

- [ ] **3.4** 快捷筛选叠加：失败、第三方、慢请求（默认 ≥200ms，可偏好）
- [ ] **3.5** 格式化开关（JSON/JS）状态记住；CSS 可选
- [ ] **3.6** 空状态 / 无匹配 / 正文失败 / 风险域限制文案按设计 §4.8
- [ ] **3.7** 列表状态色：4xx/5xx、pending、cached 徽章

#### 3C — 偏好 UI 与生命周期

- [ ] **3.8** 设置「开发者」分区或监视器内「…」菜单：保留历史、捕获 XHR 正文、掩码敏感头、窗口前置、慢请求阈值
- [ ] **3.9** 开启「捕获 XHR 正文」→ 非风险域安装 C 通道；关闭或离域立即拆除
- [ ] **3.10** 标签休眠：stop probe；唤醒且面板仍开 → 重新 start（不回放历史网络，仅继续记）
- [ ] **3.11** 多窗口：每 WC 独立 Controller/Session；不串数据
- [ ] **3.12** 分屏：跟随「当前焦点标签」策略与地址栏一致

#### 3D — 验收与文档

- [ ] **3.13** 更新 [professional-features-roadmap.md](professional-features-roadmap.md) §3.2：增加「网络监视器」一行并链到设计/计划
- [ ] **3.14** 手测清单跑通（见下）；`make browser` 通过

### 验收 NM-3（首版总验收）

- [ ] 设计文档 §11 全部勾选项
- [ ] 风险域即使打开「捕获 XHR 正文」也不安装钩子
- [ ] 关闭监视器后零 hook 残留
- [ ] 侧栏 ↔ 弹窗往返不丢过滤/选中/详情 Tab
- [ ] SBKit 过滤框 ⌘C/⌘V 可用

---

## Phase NM-4：增强（首版后）

### 4A — 导出三件套（第一迭代，优先）

- [ ] **4.1** Copy as cURL（可选含掩码头 / 完整头，完整需确认）
- [ ] **4.2** 另存响应：文本按扩展名；图片/二进制 `NSSavePanel`
- [ ] **4.3** 导出 HAR 1.2（当前 session 或筛选后集合）；不落盘隐私默认路径，只经用户选路径

### 4B — 工作流衔接

- [ ] **4.4** 瀑布图（弹窗为主）
- [ ] **4.5** 「送入 AI 上下文」→ Citation（复用页面上下文模型）
- [ ] **4.6** 「作为爬虫 API 种子」→ 填入 Scraper API 草稿字段

### 4C — 进阶（更后）

- [ ] **4.7** WebSocket 会话/帧视图
- [ ] **4.8** 两次响应文本 diff
- [ ] **4.9** JSONPath 复制
- [ ] **4.10** 实验性请求重放

---

## 手测清单（首版）

| # | 场景 | 期望 |
|---|------|------|
| T1 | 打开监视器 → 打开 `example.com` | 见文档与静态资源；Chip 计数合理 |
| T2 | 过滤 `css` / 切到 CSS | 列表收缩正确 |
| T3 | 打开任意 JSON API 站或本地 mock XHR | 点选可看 JSON pretty；可搜索关键字 |
| T4 | 点选 PNG/WebP | 预览图显示 |
| T5 | 点选主文档 → 预览 | 可见布局近似；控制台/页面无脚本副作用 |
| T6 | ⏏ 再 ⚓ | 选中行与过滤保留 |
| T7 | 关监视器 → 页面 `webkit.messageHandlers` 无 meoNetwork* | 无残留 |
| T8 | 开「捕获 XHR 正文」后访问风险域（若可复现） | 不装钩子；列表仍可来自 A/B |
| T9 | 标签休眠再唤醒（面板开着） | 不崩溃；可继续记录新请求 |
| T10 | 第二浏览器窗口各开监视器 | 数据不串 |
| T11 | Makefile 关私有 ResourceLoad 宏构建 | Timing 降级仍可用 |
| T12 | ⌘⌥N / Chrome 按钮 / 与其它侧栏互斥 | 行为正确 |

---

## 风险与缓解

| 风险 | 缓解 |
|------|------|
| 私有 `_WKResourceLoadDelegate` 系统差异 | 宏 + 运行时探测；B 通道保底 |
| 页内 Timing 注入被 CSP/风控敏感 | 短命、可移除；风险域不装 C；A 通道不依赖 JS |
| 正文再取与原始网络不一致 | UI 标明来源（network / cache / domSnapshot / xhrHook） |
| 大页数千请求卡 UI | 批量刷新、条目上限、后台 pretty |
| 与系统 Inspector 用户心智重叠 | 空状态与次要按钮说明分工 |
| 敏感信息泄露 | 默认掩码；HAR/cURL 完整头需显式 |

---

## 实现顺序建议（文件级）

1. `BrowserNetworkEntry` / `Session` / `Preferences`  
2. `BrowserNetworkMonitorController` + trailing + chrome + menu + panel shell  
3. `CaptureService` + `TimingProbe` → 列表 UI  
4. `ResourceLoadProbe` merge  
5. `BodyLoader` + `ContentPresenter` + Headers/摘要  
6. Find / 快捷筛选 / 设置 / 生命周期打磨  
7. （后）cURL / 另存 / HAR  

---

## 完成定义（DoD）

- NM-0～NM-3 任务勾选完成，手测 T1～T12 通过  
- 设计 §12 定稿行为与实现一致  
- 文档：本计划状态改为「首版已实现」并注明日期；roadmap §3.2 已更新  
- 无新增常驻页面钩子；`make browser` 绿
