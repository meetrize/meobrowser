# 网络监视器（Network Monitor）— 设计方案

> 目标：为 MeoBrowser 提供**原生、友好、按需开启**的网络资源监视工具：可嵌入右侧栏，也可弹出独立窗口；按类型与关键字过滤页面加载过程中的全部资源；点选后查看请求信息、响应正文，并对 HTML / JSON / JS / 图片等做预览与格式化检索。  
> 状态：**设计已定稿**（2026-12-11，§12 全部按推荐确认）  
> 开发计划：[network-monitor-development-plan.md](network-monitor-development-plan.md)  
> 关联：[web-inspector-design.md](web-inspector-design.md) · [ai-page-context-design.md](ai-page-context-design.md) · [anti-bot-session-design.md](anti-bot-session-design.md) · [page-scraper-design.md](page-scraper-design.md) · [professional-features-roadmap.md](professional-features-roadmap.md) §3.2 · [tab-strip-chrome-actions-design.md](tab-strip-chrome-actions-design.md) · [find-in-page-design.md](find-in-page-design.md)

---

## 0. 一句话结论

| 能力 | 结论 |
|------|------|
| 监视文档 / CSS / 图片 / 字体 / JS / XHR·Fetch / 其他 | **可行**。元数据用「资源加载回调 + Performance」双通道；响应体**按需懒取**，不常驻截获全流量 |
| 右侧侧栏展示 | **可行**。新增 `BrowserTrailingSidebarKindNetwork`，与现有 trailing 槽互斥 |
| 弹出独立窗口 | **可行**。同一套内容控制器，支持侧栏 ↔ `NSPanel` 装卸（Dock / Undock） |
| 分类 + 路径模糊过滤 | **可行**。客户端对 `NetworkEntry` 列表过滤，零页面开销 |
| 点选看正文 / HTML 预览 / JSON·JS 格式化 / 图片预览 | **可行**。统一 `NetworkContentPresenter`；文本检索与高亮复用查找条思路 |
| 请求头与友好摘要 | **可行**。优先展示摘要卡片 + 可展开原始 Headers；避免 Chrome Network 的信息过载 |
| 与系统 Web Inspector 关系 | **互补不做替代**。系统 Inspector 仍管 Elements / Console / 完整 Network；本工具面向「日常查接口 / 看资源」的轻工作流 |

**产品名**：对外「网络监视器」；代码目录 `SimpleBrowser/NetworkMonitor/`，类型前缀 `BrowserNetwork*`。  
**产品路径**：**NM-0 壳与模型 → NM-1 资源列表 → NM-2 详情与正文 → NM-3 检索/格式化打磨 → NM-4 增强（HAR / curl / 瀑布图 / AI 协作）**。

---

## 1. 需求理解（原始设想）

| # | 你的需求 | 理解 |
|---|---------|------|
| 1 | 类似 DevTools Network | 资源时间线列表 + 分类 + 详情；但交互更友好、更像调试面板而非完整 DevTools |
| 2 | 可侧栏，也可独立窗口 | 一套 UI，两种宿主；可随时弹出 / 收回 |
| 3 | 监控加载网页时所有资源 | Document / Stylesheet / Image / Font / Script / XHR·Fetch / Other（含 Media、WebSocket 等进阶项见分期） |
| 4 | 列表 + 分类查看 + 路径关键字模糊过滤 | Chip 分类 + `SBTextField` 过滤；模糊匹配 path / host / query |
| 5 | 点资源看内容 | 文本原文；HTML 可预览；JSON/JS 可格式化；图片可预览 |
| 6 | 文本内关键字搜索与高亮 | 详情区内查找条（字面 + 忽略大小写；可选通配符） |
| 7 | 请求头 / 路径及相关信息 | Headers 面板 + 顶部「友好摘要」卡（方法、状态、类型、耗时、大小、缓存） |
| 8 | 比 DevTools 更友好 | 中文优先、摘要优先、少列默认、大屏可弹窗、与爬虫/AI 工作流衔接 |

以上理解正确。下文在此基础上做**体验与架构定稿建议**，并标出可增强点与明确边界。

---

## 2. 方案定位

### 2.1 产品一句话

**给「这个页面到底请求了什么、某个接口返回了什么」一个口袋级工具**：打开侧栏或弹出窗口就开始记；分类一扫、关键字一筛、点一下就能看正文、预览图、格式化 JSON——不必为看一个接口去打开整套系统 Inspector。

### 2.2 与既有能力的分工

| 能力 | 定位 | 与本方案关系 |
|------|------|--------------|
| 系统 Web Inspector（⌘⌥I） | 完整 Elements / Console / Network / Storage | **保留**为深度调试；本工具不复制 Console/断点 |
| 「查看网页源代码」 | 单次 DOM 快照 | 本工具 Document 条目可一键「打开源码标签」复用 |
| AI 页面上下文资源盘 | 为 Prompt 勾选静态资源 | 可互推：监视器「送入 AI 上下文」；采集器 L3 拉取逻辑可复用 |
| 页面爬虫 API 模式 | 用当前页 `fetch` 拉 JSON | 监视器可「复制为爬虫 API 配方起点」 |
| 系统代理面板 | 改 macOS 代理出口 | **不**把 MITM 代理当作默认抓包方案（见 §5） |
| DOM 探针 | 看元素属性 | 正交；后续可「从此元素关联发起请求」（V2+） |

一句话：系统 Inspector 是「实验室」；网络监视器是「工作台上的示波器」。

### 2.3 做什么 / 不做什么

| 做（建议纳入路线） | 不做（明确边界） |
|--------------------|------------------|
| 按需开启的资源列表、分类、过滤 | 常驻全局 hook 所有页面的 `fetch`/`XHR`（反风控红线） |
| 侧栏 + 独立窗口同一套 UI | 内嵌完整 Chromium DevTools 前端 |
| 友好 Headers / Timing / 摘要 | 改请求、断点改响应、本地 Override（系统 Inspector 职责） |
| 懒加载响应体 + 多类型预览 | 默认 MITM 解密全部 HTTPS（证书安装、隐私、与系统代理冲突） |
| 文本搜索高亮、JSON/JS 美化 | 完整 Source Map 编辑器、发起任意重放编辑器（可做轻量「重新请求」） |
| 可选导出 HAR / Copy as cURL（增强） | Service Worker 内部缓存调试 UI（可列条目，深度留给 Inspector） |
| 与标签绑定；切标签切换会话 | 跨标签混合成一张总表（可另做「全部标签」过滤，默认关） |

### 2.4 设计原则

1. **按需付费**：关闭监视器时零注入、零 ResourceLoad 委托、与今日浏览一致。  
2. **元数据实时、正文懒取**：列表要即时；body 只在用户点开且需要时获取，控内存。  
3. **公开优先、私有可选**：优先 Performance / 页面安全 API；`_WKResourceLoadDelegate` 等同现有 `_WKInspector` 路径——有则增强，无则降级。  
4. **反风控优先**：风险域（Cloudflare / Google sorry 等）禁止页面世界 hook；见 [anti-bot-session-design.md](anti-bot-session-design.md)。  
5. **一套 UI、两种壳**：侧栏窄布局自适应；弹窗宽布局展开列与分栏。  
6. **友好默认**：默认列少而清晰；高级列（瀑布、Priority、Initiator）折叠或弹窗才显示。  
7. **可观测但不喧哗**：记录进行中用轻量角标/计数；不弹系统通知刷屏。

---

## 3. 相对原始设想的优化建议

| # | 原始点 | 风险 / 不足 | 更优做法 |
|---|--------|-------------|----------|
| U1 | 「监控所有资源」隐含实时截获 body | 内存爆、卡顿、HTTPS 难 | **列表实时 + 正文按需**；超大 body 截断并提示「另存」 |
| U2 | 只做侧栏或只做弹窗 | 窄侧栏看 JSON 痛苦；弹窗打断浏览 | **默认同侧栏；一键弹出**；状态/选中行双向同步 |
| U3 | 对标 DevTools 列很多 | 信息过载，非开发者也怕 | **默认 5 列**：Name / Status / Type / Size / Time；其余进详情 |
| U4 | 仅路径过滤 | 常要筛域名、状态码、慢请求 | 过滤条支持：`path` 模糊 + 快捷筛选「失败」「≥100ms」「第三方」 |
| U5 | 仅看内容 | API 调试还要复制请求 | 详情动作条：**复制 URL / 复制响应 / Copy as cURL / 另存** |
| U6 | 分类固定 | Media / WS / Manifest 会落「其他」难找 | V1 七类；V2 增加 Media / WebSocket / Manifest chip |
| U7 | 与 Inspector 功能重叠 | 用户困惑为何两个 Network | 入口文案与空状态说明分工；提供「打开系统检查器」次要按钮 |
| U8 | 只服务「看」 | 错失与本产品差异化 | 增强：**送入 AI 上下文**、**作为爬虫 API 种子**、**导出 HAR** |

---

## 4. 用户体验

### 4.1 入口

| 入口 | 行为 |
|------|------|
| Chrome 动作「网络监视器」（建议 SF Symbol `point.3.connected.trianglepath.dotted` 或 `network`） | Toggle 侧栏；监视会话随打开开始 |
| 查看菜单 →「网络监视器」 | 同上；建议快捷键 **⌘⌥N**（若冲突再议） |
| 更多菜单 / 命令面板（若有） | 「打开网络监视器」 |
| 系统 Inspector 旁说明（可选） | 「需要友好预览/导出时用网络监视器」 |

**开启策略（定稿建议）**

- 打开 UI → 对**当前标签**开始记录（`recording = YES`）。  
- 已打开时导航 / 硬刷新 → 默认**清空并重新记录**（可设置「保留历史」）。  
- 关闭 UI → 停止记录并释放 body 缓存；元数据可短暂保留到再次打开前（可选）。  
- **默认不清空**：仅在「清除」按钮或新导航（可配置）时清空。

### 4.2 侧栏布局（窄 ≈ 320～420pt，可拖拽调宽）

```
┌─ 网络监视器 ──────── ⏏弹出  ⏸暂停  🗑清除  ✕ ─┐
│ [全部] Doc CSS Img Font JS XHR 其他   12 项     │  ← 分类 Chip + 计数
│ 🔍 过滤路径、主机…                              │  ← SBTextField
│ 失败 · 第三方 · 慢请求                     ▾更多 │  ← 快捷筛选
├────────────────────────────────────────────────┤
│ ● GET  /api/v1/items.json           200  42ms  │
│   api.example.com · XHR · 18.2 KB              │
│ ○ GET  /assets/app.js               200  91ms  │
│ ○ GET  /hero.webp                   200  38ms  │
│ …                                              │
├──────── 选中：items.json ──────────────────────┤
│ [摘要] [标头] [预览]                             │  ← 分段（时序并入摘要；正文统一在预览）
│  200 OK · GET · 18.2 KB · 42ms · from disk?    │
│  ───────────────────────────────────────────   │
│  { "items": [ … ] }          格式化  🔍 复制   │
└────────────────────────────────────────────────┘
```

窄侧栏采用**上下分割**：上列表、下详情（可拖拽分割条）。详情默认「摘要 + 预览/响应」合一，避免五六个 Tab 挤死。

### 4.3 独立窗口布局（建议默认 960×640，可记住 frame）

```
┌─ 网络监视器 — 当前标签标题 ────────────── ⚓贴回侧栏 ─┐
│ Chip 过滤条 + 搜索 + 录制状态 + 导出 ▾                 │
├───────────────────────┬───────────────────────────────┤
│ 表格（可排序列）        │ 摘要卡片（方法/状态/URL/耗时） │
│ Name Status Type …    │ [摘要] [标头] [预览]           │
│ …                     │ 正文区 + 查找条 + 格式化开关    │
└───────────────────────┴───────────────────────────────┘
│ 底栏：已记录 128 · 传输 2.4 MB · 筛选后 12 · 录制中 ●  │
└───────────────────────────────────────────────────────┘
```

- **⏏ / ⚓**：侧栏与窗口切换时**保留**录制会话、过滤条件、选中条目、详情 Tab。  
- 窗口为 `NSPanel`（`utility` + 可缩放 + 非强制 floating）；跟随主窗口关闭策略：主窗口关则面板关；切标签时面板标题与数据跟当前标签。  
- 多窗口浏览器：每个 `BrowserWindowController` 一套监视器状态；不跨窗串数据。  
- **打开监视器后**继续捕获当前页上的点击跳转 / 刷新 / 地址栏导航；`didStartProvisionalNavigation` 换世代，`didCommit` 重装探针。  
- **SPA 软路由**（`history.pushState` / URL KVO）：无整页导航时也能换路由并续录；「仅当前页」下软路由也会清空后补拉 Performance 条目。  
- **保留历史**（默认关）：关 = 每次整页/软路由清空只看当前页；开 = 累积全部请求直到手动清除。

### 4.4 列表行信息架构（友好优先）

**主行**

- 左侧类型色点 / 小图标（Doc 蓝、CSS 紫、JS 橙、Img 绿、XHR 青、Font 灰、Other 灰）  
- 方法 + **短名**（URL 最后 path 段；query 过长折叠为 `?…`）  
- 右侧：状态码（4xx/5xx 红色）、耗时  

**副行**

- host · 类型标签 · 传输大小（优先 encoded body；未知显示 `—`）

**状态视觉**

| 状态 | 表现 |
|------|------|
| pending | 行左侧旋转或脉冲点 |
| success 2xx/3xx | 常态 |
| 4xx/5xx | 状态码红 + 行浅红底 |
| cancelled / error | 「失败」徽章 + 错误短文案 |
| cached | 「缓存」小徽章（若能从 Timing / 响应头推断） |

### 4.5 详情分区

| 分区 | 内容 |
|------|------|
| **摘要** | 方法、完整 URL、状态、类型、大小、正文来源；并含时序（总耗时等） |
| **标头** | 请求行 + Request Headers 表；响应状态行 + Response Headers 表；分组清晰、键值可复制；敏感头（Cookie / Authorization）默认掩码，点击「显示」 |
| **预览** | 按类型渲染：HTML→沙箱 WKWebView；图片→NSImageView；JSON 树或美化文本；字体→字形样张（增强）；PDF 图标+「用系统打开」 |
| **预览** | 按类型展示正文（JSON/文本/图片/HTML）；查找与格式化；原「响应」能力合并于此 |
| **时序** | （已并入摘要）总耗时等；瀑布图留待 NM-4 |

### 4.6 正文查看规则

| 类型判定优先序 | 预览行为 | 响应行为 |
|----------------|----------|----------|
| `image/*` 或扩展名 png/jpg/webp/gif/svg/ico | 图片预览；SVG 可用 WebView | 可显示为文本（SVG）或「二进制」 |
| MIME / path 像 JSON，或 XHR 且 parse 成功 | 格式化 JSON；可选树视图 | 原文 + Pretty |
| `javascript` / `.js` / `.mjs` | 语法高亮（轻量）+ 格式化（可选） | 原文 |
| `text/css` | 格式化可选 | 原文 |
| `text/html` / Document | **预览**：隔离 `WKWebView`（不执行或限制脚本，见 §7.5） | 原文；可「在新标签打开源码」 |
| `font/*` | 样张预览（增强） | 二进制提示 |
| 其他二进制 | 占位 + MIME + 大小 + 另存 | Hex 前 N KB |

**大小上限（建议默认）**

- 自动载入正文：≤ 2 MB  
- 文本显示截断提示：> 512 KB 先显示头部，提供「加载全部 / 另存为」  
- 图片预览：解码前若 > 15 MB 仅显示元信息 + 另存  

### 4.7 文本内搜索与高亮

- 详情「响应 / 预览（文本）」工具条：`SBTextField` + 上/下一个 + 计数 `3 / 12`。  
- 默认字面、忽略大小写；可对齐 Find in Page 增加通配符（NM-3）。  
- 高亮全部匹配；当前匹配更强对比色；⌘G / ⇧⌘G。  
- 与页面 ⌘F **分流**：焦点在监视器详情时 ⌘F 搜正文；否则仍为页内查找。

### 4.8 空状态 / 错误态文案（示例）

- 未开始：「打开本面板即开始记录当前标签的网络请求。」  
- 无匹配：「没有符合过滤条件的资源。试试「全部」或清空关键字。」  
- 正文不可用：「未能取得响应体。可尝试「重新获取」（将使用当前登录态再次请求）。」  
- 风险域限制：「当前站点处于安全限制，已禁用页面内请求挂钩；列表仍来自系统资源回调。」  
- 与 Inspector：「需要改 DOM / 打断点请用「打开 Web Inspector」。」

---

## 5. 技术架构

### 5.1 模块划分

```
SimpleBrowser/NetworkMonitor/
├── BrowserNetworkMonitorController     // 侧栏 + 弹窗宿主、入口、与 WindowController 粘合
├── BrowserNetworkSession               // 每标签录制会话：entries、过滤、选中、录制状态
├── BrowserNetworkEntry                 // 单资源模型
├── BrowserNetworkCaptureService        // 多通道采集门面
│   ├── BrowserNetworkResourceLoadProbe // 可选 _WKResourceLoadDelegate 封装
│   ├── BrowserNetworkTimingProbe       // PerformanceObserver / getEntries 注入（仅录制时）
│   └── BrowserNetworkXHRProbe          // 可选 fetch/XHR 钩子（默认关；仅非风险域）
├── BrowserNetworkBodyLoader            // 懒取 body：页内 fetch / outerHTML / 原生请求
├── BrowserNetworkContentPresenter      // MIME 路由：预览 / 格式化 / 图片
├── BrowserNetworkFindController        // 正文搜索高亮
├── BrowserNetworkHeadersView           // 友好 Headers UI
├── BrowserNetworkListView              // 列表 / 表格
└── BrowserNetworkPreferences           // 保留历史、掩码 Cookie、正文上限等
```

### 5.2 与窗口 / 侧栏集成

| 集成点 | 做法 |
|--------|------|
| `BrowserTrailingSidebarSlot` | 新增 `BrowserTrailingSidebarKindNetwork`；互斥 show/hide |
| `BrowserChromeActionItem` | 新增 `BrowserChromeActionNetworkMonitorID` |
| `BrowserMenus`「查看」 | 菜单项 + ⌘⌥N |
| `BrowserWindowController` | 持有 Controller；标签切换时 `attachSessionForTab:`；销毁标签时释放 session |
| 独立窗口 | Controller 内 `NSPanel`；内容 view 在侧栏容器与 panel.contentView 间迁移 |

### 5.3 采集策略（核心定稿）

WKWebView **没有**公开的「完整 Network + 响应体」API。必须分层，不能假装能无代价拿到 Chrome 级 HAR。

```
                    ┌─────────────────────────────┐
  用户打开监视器 ──▶│ BrowserNetworkCaptureService │
                    └─────────────┬───────────────┘
           ┌──────────────────────┼──────────────────────┐
           ▼                      ▼                      ▼
   A. ResourceLoad          B. Resource Timing      C. 可选 XHR Hook
   (_WK… 私有，可选)         (Performance API)        (非风险域，默认关)
   请求/响应头、状态、         name/initiatorType/      method、URL、
   类型、完成/失败             duration、size 近似       status、request/response
                                                      文本（可截断）
           └──────────────────────┬──────────────────────┘
                                  ▼
                         BrowserNetworkSession
                           (合并去重 Entry)
                                  │
                    用户点选且需要正文 ──▶ BrowserNetworkBodyLoader
                                  │
                    ┌─────────────┼─────────────┐
                    ▼             ▼             ▼
              Document      同源/可凭据再取    已有 hook 缓存
              outerHTML     page fetch /      的 responseText
                            URLSession+Cookie
```

#### 通道 A — `_WKResourceLoadDelegate`（增强主通道）

- 能力：`didSendRequest` / redirect / challenge / `didReceiveResponse` / complete+error。  
- **无响应体字节流**（与 WebKit 实现一致）。  
- 封装方式对齐 `BrowserWebInspector`：运行时探测 `respondsToSelector` / 编译宏 `MEO_ENABLE_PRIVATE_RESOURCE_LOAD`；MAS 或探测失败则跳过。  
- 价值：真实状态码、响应头、主文档与子资源覆盖面显著优于纯 Timing。

#### 通道 B — Performance Resource Timing（降级 / 补全）

- 录制开启时注入**短命** `WKUserScript` 或 `evaluateJavaScript` 安装 `PerformanceObserver`，经 `scriptMessageHandler` 上报。  
- 关闭录制：`disconnect` + 移除 handler，页面不留钩子。  
- 价值：公开 API、有耗时与 initiatorType；短板是头不全、body 无、部分跨域 size 为 0。

#### 通道 C — fetch / XHR 钩子（可选增强，默认关闭）

- 仅当用户在监视器设置中开启「捕获 XHR/Fetch 正文」且 `BrowserRiskHostPolicy` 允许时安装。  
- 截获 method、url、status、request body（截断）、response text（截断）。  
- **禁止**在 CF / Google sorry 等风险域安装（硬规则）。  
- 与媒体捕获脚本的纪律一致：能关尽关，用完即拆。

#### 正文获取 — `BrowserNetworkBodyLoader` + 请求当下钩子

**原则：XHR/Fetch 正文必须在页面实际发请求时截获；禁止把「点选资源」当成再次请求。** 事后重放会丢 method / body / 鉴权头，常见 `HTTP 400`。

优先级：

1. 若 Entry 已有 **XHR/Fetch 钩子**在请求当下缓存的正文 → 直接用（标注「XHR 钩子」）。默认开启「捕获 XHR/Fetch 正文」，并以 `document-start` 用户脚本尽早安装。  
2. Document → `document.documentElement.outerHTML`（可能与原始响应因 DOM 改写不一致；UI 标注「DOM 快照」）。  
3. **静态资源**（脚本/样式/图片/字体等）→ 页内 `fetch` / 原生带 Cookie 再取（可缓存命中）。  
4. **XHR 类型**：点选**不**自动重放；无钩子正文时提示刷新页面。仅用户点「重新获取」时才尝试页内 fetch（仍可能失败）。  
5. 图片：arrayBuffer → `NSImage`；失败显示 URL 占位。  

可复用 `AIPageContextCapturer` 的 L3 拉取思想，但模型独立，避免 AI 模块反向依赖。

### 5.4 条目合并与 ID

| 字段 | 说明 |
|------|------|
| `entryID` | UUID；ResourceLoad 有稳定 load id 时建立映射表 |
| `url` / `method` | 规范化；redirect 链保留 `redirectChain[]` |
| `resourceType` | Document / Stylesheet / Image / Font / Script / XHR / Media / Other |
| `status` / `mimeType` / `headers` | 能取则取 |
| `timing` | start、duration、ttfb… |
| `sizes` | transferSize / encodedBodySize / decodedBodySize |
| `bodyState` | none / loading / ready / truncated / failed |
| `bodyData` / `bodyText` | 懒填充；受上限约束 |
| `tabID` / `pageLoadID` | 绑定标签与一次导航世代（刷新递增） |

合并规则：
- **禁止**「同 URL 只留一行」。相同 URL 的每一次请求各自占一行（含轮询、重复 XHR）。
- 仅**同一次加载实例**可 merge 补全：`resourceLoadKey` 相同，或 Timing 的 `name+startTime` 稳定 id，或当前世代内 URL+method+startTime 近邻（约 2s）的双源补全。
- 「保留历史」开启时：导航/软路由不清空、不 trim；历史行永不因后续同 URL 请求被覆盖或挤出列表。
- **请求快照**：条目在完成/正文就绪后 `snapshotLocked` + `bodySealed`。之后自动采集、Timing 回填、点选再取、DOM 快照都不得改写该行；只有用户点「重新获取」可解封正文。真实的再次请求必须生成**新历史行**。
- **大正文预览**：DOM/网络层先截断再回传（存贮 ≤256KB）；UI 默认只渲染前 ~48KB，避免 `NSTextView`/`loadHTMLString` 卡死主线程；用户可点「显示全部」展开已缓存正文。
- **列表密度**：精简（单行文件名）/ 详细（第二行完整 path）；默认精简；模式与左侧分栏宽/高写入 `BrowserNetworkPreferences` 并跨启动恢复。

### 5.5 分类映射

| Chip | 判定 |
|------|------|
| 文档 | main frame document / `resourceType=Document` / MIME html |
| CSS | stylesheet / `text/css` / `.css` |
| 图片 | image MIME / initiator image / 常见扩展名 |
| 字体 | font MIME / `.woff2` 等 |
| JS | script / `javascript` / `.js` `.mjs` |
| XHR | `xmlhttprequest` / `fetch` / 明确 XHR 钩子 |
| 其他 | ping、CSP、manifest、wasm、未知等 |
| （V2）媒体 | video/audio |
| （V2）WS | WebSocket 帧会话（独立列表模型） |

### 5.6 过滤

- 关键字：对 `url`、`path`、`host`、`query` 做 case-insensitive 子串；可选简单 `*` 通配。  
- Chip：多选或单选（建议**单选 Chip + 全部**，降低认知）。  
- 快捷筛选可叠加：失败（status≥400 或 error）、第三方（host ≠ 文档 host）、慢请求（duration ≥ 阈值，默认 200ms）。

---

## 6. 数据与生命周期

### 6.1 每标签 Session

```
BrowserTab
  └── BrowserNetworkSession (lazy)
        ├── recording: Bool
        ├── pageLoadID
        ├── entries: [BrowserNetworkEntry]
        ├── filter / selection 状态
        └── bodyCache 预算（例如总文本 ≤ 32 MB，FIFO 驱逐）
```

- 标签休眠销毁 WebView：暂停采集；恢复后若面板仍开则重新 attach probe。  
- 关闭标签：释放 session。  
- 导航到新文档：默认新 `pageLoadID` 并清空（偏好可改为保留）。

### 6.2 持久化

| V1 | 不做落盘（隐私：可能含 Cookie / token / PII） |
|----|-----------------------------------------------|
| 增强 | 用户显式「导出 HAR」或「另存响应」才写用户选定路径 |
| 偏好 | 仅存：是否掩码敏感头、正文上限、默认弹出、导航是否清空 |

### 6.3 性能预算

| 项 | 预算 |
|----|------|
| 列表最大条目 | 默认 2000；超出丢最旧或停止追加并提示 |
| UI 刷新 | 合并 100ms 内批量插入，避免每条都 reload 表 |
| 注入脚本 | 仅 recording；风险域跳过 C 通道 |
| 主线程 | body 解码 / JSON pretty 放到后台队列，回主线程展示 |

---

## 7. 安全、隐私与反风控

1. **默认不 hook** 页面网络 API；C 通道显式开关 + 风险域黑名单。  
2. **敏感头掩码**：`Authorization`、`Cookie`、`Set-Cookie`、自定义 token 头；复制时可选「复制掩码版 / 完整版」二次确认。  
3. **HTML 预览沙箱**：独立 `WKWebView`，`preferences.javaScriptEnabled = NO`（或严格 CSP）；不共享浏览 data store 写权限；仅 loadHTMLString 或 data URL。  
4. **不**把响应体默认同步到 AI / 云；「送入 AI」必须用户点击。  
5. **私有 API**：与 Inspector 相同策略——Direct 构建可开宏；失败降级；不作为唯一路径。  
6. **诚实文案**：跨域、CORS、from-disk-cache、Service Worker 等场景标明「正文可能与网络原始字节不一致」。

---

## 8. 增强能力建议（让工具更强、更好用）

下列按价值排序，建议进入 NM-4 或穿插到更早阶段的「小增强」：

| 优先级 | 增强 | 说明 |
|--------|------|------|
| P0 | **Copy as cURL** | API 调试刚需；注意敏感头掩码选项 |
| P0 | **复制响应 / 另存为** | 文本另存 `.json/.js/.html`；图片另存文件 |
| P0 | **重新获取正文** | 一键 no-store 再拉 |
| P1 | **导出 HAR 1.2** | 便于进 Charles / DevTools / 工单附件 |
| P1 | **第三方 / 失败 / 慢请求** 快捷筛选 | 比纯分类更贴近排障 |
| P1 | **摘要卡 + 状态色** | 比原始 Headers 墙更友好的第一眼 |
| P1 | **送入 AI 上下文** | 把当前 Entry 变成 Citation（复用页面上下文模型） |
| P2 | **瀑布图（Waterfall）** | 弹窗模式底部或独立 Tab；侧栏可只显示单条 Timing |
| P2 | **WebSocket 会话视图** | 帧列表（文本帧预览）；依赖更强钩子或私有能力，分期 |
| P2 | **对比两次响应** | 刷新前后同 URL diff（文本） |
| P2 | **作为爬虫 API 种子** | 一键把 XHR 填进 Scraper API Runner 草稿 |
| P2 | **JSON 路径提取** | 对 JSON 预览提供 `$.data.items[0].id` 复制（服务爬虫/AI） |
| P3 | **请求重放（只读编辑）** | 改 query 后用临时 WebView/URLSession 发；慎做，标实验性 |
| P3 | **全窗口「所有标签」聚合** | 默认关；避免噪声 |

**差异化主张**：MeoBrowser 的网络工具不只是「小号 DevTools」，而是**连着 AI 助手与页面爬虫的资源观察台**。

---

## 9. 与「不自建 DevTools」路线图的关系

[web-inspector-design.md](web-inspector-design.md) 曾明确 **不做自研 Network 面板**，理由是完整 DevTools 成本高、常驻注入有副作用。

本方案**不推翻**该原则，而是新增一条**窄而深**的产品线：

| 维度 | 系统 Web Inspector | 本网络监视器 |
|------|--------------------|--------------|
| 目标 | 完整调试 | 友好查看 / 导出 / 工作流 |
| 开启成本 | inspectable + 独立 Inspector 窗 | 侧栏/面板，按需采集 |
| 响应体 | Inspector 内完整 | 懒取 + 预览友好 |
| 本地化与摘要 | 系统英文面板为主 | 中文工作流、摘要卡 |
| 维护面 | Apple 维护 | 自研但范围可控（无 Elements/Console） |

路线图 §3.2 可增补一行：**网络监视器（自研轻量）**，并链接本文档；系统 Inspector 条目保留。

---

## 10. 分阶段交付建议（供确认；详细任务表留待开发计划）

| 阶段 | 名称 | 产出 | 粗估 |
|------|------|------|------|
| **NM-0** | 壳 | Sidebar kind、Chrome 动作、菜单、空状态、Session 模型、弹出/贴回 | 1～1.5 日 |
| **NM-1** | 列表 | Timing 探针 +（可选）ResourceLoad；分类 Chip；过滤；录制/清除/暂停 | 2～3 日 |
| **NM-2** | 详情 | 摘要卡、Headers（含掩码）、BodyLoader、图片/HTML/JSON/JS 呈现 | 2.5～3.5 日 |
| **NM-3** | 打磨 | 正文搜索高亮、格式化开关、快捷筛选、大小上限与错误态、偏好 | 1.5～2 日 |
| **NM-4** | 增强 | cURL / 另存 / HAR、瀑布图、AI/爬虫衔接、WS（可选） | 按需 |

**首版交付：NM-0～NM-3**。NM-4 第一迭代优先 **Copy as cURL + 另存 + HAR**（瀑布 / AI / 爬虫其后）。

---

## 11. 验收要点（设计级）

- [ ] 打开监视器后加载普通文档站，能看到文档 / CSS / JS / 图片等分类条目  
- [ ] 关键字过滤与 Chip 切换正确；清除与暂停符合预期  
- [ ] 点选 XHR JSON：摘要 + 标头 + 格式化响应；可搜索高亮  
- [ ] 点选图片：预览成功；点选 HTML 文档：预览不执行任意脚本（`javaScriptEnabled=NO`）  
- [ ] 侧栏 ⏏ 弹出后状态保持；⚓ 贴回不丢选中  
- [ ] 关闭监视器后页面无残留 hook（风险域从不安装 C 通道）  
- [ ] 标签休眠 / 多窗口 / 分屏下不串会话、不崩溃  
- [ ] 未开私有 API 宏时，仍有 Timing 降级列表可用  
- [ ] `make browser` 通过  

---

## 12. 决策定稿（2026-12-11）

全部按推荐确认：

| ID | 问题 | 定稿 |
|----|------|------|
| **D1** | 是否启用可选 `_WKResourceLoadDelegate`？ | **是**（宏 `MEO_ENABLE_PRIVATE_RESOURCE_LOAD` + 运行时降级） |
| **D2** | XHR/Fetch 正文钩子默认？ | **默认关**；设置可开；风险域永远关 |
| **D3** | 导航时记录？ | **默认清空**；偏好「保留历史」可改 |
| **D4** | Document 正文来源？ | **优先再取**；失败回退 DOM 快照并角标说明来源 |
| **D5** | HTML 预览是否跑 JS？ | **否**（`javaScriptEnabled=NO`） |
| **D6** | 独立窗口是否置顶？ | **默认不强制置顶**；可选「窗口前置」 |
| **D7** | NM-4 第一迭代？ | **Copy as cURL + 另存 + HAR**；瀑布 / AI / 爬虫其次 |
| **D8** | 产品名 | **网络监视器**（UI）；代码目录 `NetworkMonitor` |

开发计划见 [network-monitor-development-plan.md](network-monitor-development-plan.md)。

---

## 13. 小结

本方案在 MeoBrowser 现有 **trailing 侧栏、Chrome 动作、按需注入纪律、系统 Inspector、AI 资源懒取** 之上，增加一条可控的网络观察工作流：  
**混合采集保证列表完整度，懒取正文控制成本，侧栏+弹窗覆盖窄宽场景，摘要与预览把 DevTools 的「难用信息」变成「友好调试台」**，并预留与 AI / 爬虫的差异化衔接。
