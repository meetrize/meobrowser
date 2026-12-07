# 快速代理设置 · 升级方案

> 目标：为 MeoBrowser 提供 **多代理档案管理 + 一键切换 + 写入本机 macOS 系统代理**，覆盖技术/专业用户日常「换节点、抓包、企业网、直连调试」场景。  
> 承接路线图 [professional-features-roadmap.md](professional-features-roadmap.md) §3.6 / M3「系统代理尊重 + 显式开关」与现有 `BrowserSystemURLSession` / `BrowserReachabilityProbe` 基线。  
> 对标能力集合：SwitchyOmega（档案/切换）+ 轻量系统代理控制器（如 ClashX「设置为系统代理」），**不做**完整隧道内核。

---

## 1. 背景与定位

### 1.1 现状

| 层 | 现状 |
|----|------|
| 网页流量 | `WKWebView` 走 WebKit/CFNetwork，**自动继承** macOS「系统设置 → 网络 → 代理」 |
| App 内 HTTP | `BrowserSystemURLSession` 刻意不设 `connectionProxyDictionary`（`nil` = 继承系统代理） |
| 可达性探测 | `BrowserReachabilityProbe` 用 `CFNetworkCopyProxiesForURL`；若系统代理介入则 **跳过** 直连探测 |
| 设置 UI | 隐私页仅有只读提示：「遵循系统网络代理…」；可深链打开系统设置 |
| 缺口 | **无**代理档案列表、无一键开启/切换、无写入系统代理、无延迟探测、无旁路列表编辑 |

### 1.2 产品定义（MeoBrowser 语境）

本模块的 **代理** ≠ Clash / V2Ray 客户端，而是：

> **一份可保存、可切换的「系统代理配置档案」**：用户维护多组 IP/端口（及协议、鉴权、旁路），点「开启」即把该档案 **应用到当前 macOS 网络服务的系统代理**，使本机浏览器（含 WK）与其它 App 一并走该代理；点「关闭 / 直连」则恢复开启前备份，或切到直连模式。

MVP **要做**：档案 CRUD、HTTP/HTTPS/SOCKS5、一键应用到系统、状态指示、连通性测试、旁路列表、管理员授权与安全回退。  
MVP **不做**：自研加密隧道协议、订阅自动更新内核、按标签独立代理、浏览器内 MITM 证书注入。

### 1.3 为何选「写系统代理」而不是「仅 App 内代理」

```
用户点「开启档案 A」
        │
        ▼
写入 macOS System Proxy（HTTP/HTTPS/SOCKS/PAC）
        │
        ├─► WKWebView 页面加载  ──┐
        ├─► NSURLSession（图标/翻译/同步…）──┤ 全部走同一代理
        └─► 本机其它 App（可选，产品明确告知）┘
```

| 方案 | 优点 | 缺点 | 结论 |
|------|------|------|------|
| **A. 写系统代理**（本方案主路径） | WK 无需私有 API；与现有「尊重系统代理」一致；Charles/mitmproxy 场景天然可用 | 需管理员授权；影响本机其它 App | **采用** |
| B. 仅改 `NSURLSession.connectionProxyDictionary` | 无管理员弹窗 | **网页流量不走**；半吊子体验 | 仅作「App 侧直连旁路」辅助 |
| C. 自带本地 SOCKS/HTTP 转发内核 | 可规则分流 | 体积大、合规与维护成本高，偏离轻量定位 | **明确不做** |

原则对齐路线图：**复用系统代理，不自造轮子**；Meo 做的是 **档案管理 + 快速切换 + 安全应用/恢复**。

---

## 2. 竞品能力对照（浏览器代理插件应有清单）

对照 SwitchyOmega / Proxy SwitchySharp / ClashX「系统代理」体验，整理 Meo 应覆盖的能力：

| 能力 | 说明 | Meo 优先级 |
|------|------|------------|
| 多档案管理 | 命名、增删改、复制、排序 | **P0** |
| 协议类型 | HTTP、HTTPS（安全网页代理）、SOCKS5 | **P0** |
| 主机 + 端口 | 校验格式与端口范围 | **P0** |
| 一键开启 / 关闭 | 开启=设为系统代理；关闭=恢复备份或直连 | **P0** |
| 快速切换 | 工具栏 / Popover 在档案间切换，无需进设置 | **P0** |
| 鉴权 | 用户名密码；密码进钥匙串 | **P0** |
| 系统代理备份与恢复 | 开启前快照；异常退出尽量恢复 | **P0** |
| 旁路列表（Bypass） | `localhost`、`*.local`、内网 CIDR、自定义主机 | **P0** |
| 当前状态展示 | 图标/文案：直连 / 档案名 / 系统原生未托管 | **P0** |
| 连通性 / 延迟测试 | 对档案 host:port 探测；可选经代理访问探测 URL | **P1** |
| PAC | URL 或本地脚本；设为系统「自动代理配置」 | **P1** |
| 分协议开关 | Web 代理 / 安全网页代理 / SOCKS 可分别填或「同源同步」 | **P1** |
| 网络服务选择 | Wi‑Fi / 以太网 / 当前主服务 | **P1** |
| 退出时行为 | 保持代理 / 退出恢复系统原状（默认恢复更安全） | **P1** |
| 导入 / 导出 | JSON 档案包（无明文密码或导出时剥离） | **P1** |
| 剪贴板智能识别 | `host:port`、`user:pass@host:port`、常见 URI | **P2** |
| 订阅链接 | 仅导入「节点列表元数据」到档案，不跑内核 | **P2（可选）** |
| 规则分流（按域名） | 浏览器级难做；可退化为 PAC 生成 | **P2** |
| 按站点 / 按标签代理 | WK 无公开 per-view proxy API | **不做（注明）** |
| 证书 / MITM 安装向导 | 引导打开钥匙串或系统信任；不代装 | **P2 轻引导** |
| 菜单栏常驻 | 独立 menubar 像 ClashX | **不做**（用 Chrome 按钮 + Popover） |

---

## 3. 用户体验

### 3.1 入口（双层）

| 入口 | 用途 |
|------|------|
| **Chrome ⋯ / 可钉选 Action「代理」** | 日常：看状态、一键开/关、切档案、测延迟 |
| **设置 → 新建「网络」页**（或隐私页升级为「隐私与网络」） | 完整档案编辑、旁路、PAC、退出行为、高级选项 |
| **菜单（可选）** | `MeoBrowser → 代理…` / `查看 → 代理面板`，快捷键后期再定 |

折叠逻辑：点 Chrome「代理」→ **Popover**（对齐技能/历史轻量面板），「管理全部…」打开设置网络页。

### 3.2 快速面板（Popover）信息架构

```
┌──────────────────────────────────────────┐
│ 代理                          [管理全部…] │
├──────────────────────────────────────────┤
│ 状态：已开启 · 公司 SOCKS · Wi‑Fi        │
│ [关闭代理 / 恢复系统]    [测延迟]         │
├──────────────────────────────────────────┤
│ ○ 直连（不写系统代理 / 或清空系统代理）    │
│ ● 公司 SOCKS     127.0.0.1:7890   28ms  │
│ ○ 家宽 HTTP      192.168.1.8:8080  —    │
│ ○ Charles        127.0.0.1:8888   4ms   │
│ ○ PAC · 公司网    auto.pac               │
├──────────────────────────────────────────┤
│ 旁路：localhost, *.local, 10.0.0.0/8 …   │
│ （摘要；点进设置编辑）                     │
└──────────────────────────────────────────┘
```

交互约定：

1. **点档案行** = 选中并 **立即应用** 为系统代理（需授权时弹一次）。  
2. **再次点当前已开启档案** 或点「关闭」= 按偏好恢复备份 / 直连。  
3. 应用成功后：Popover 状态条 + Chrome 图标变色/角标；失败 toast 说明原因（权限拒绝、服务名无效等）。  
4. 切换档案前若当前由 Meo 托管：先恢复或直接覆盖，**统一走「备份 → 写入」**，避免残留半开状态。

### 3.3 档案编辑（设置 · 网络）

单档案字段（表单）：

| 字段 | 说明 |
|------|------|
| 名称 | 显示名，唯一性软约束 |
| 模式 | `手动代理` / `PAC URL` / `PAC 脚本` |
| 协议预设 | 「HTTP+HTTPS 同主机」/「仅 SOCKS5」/「自定义分项」 |
| HTTP 代理 | host、port、可选鉴权 |
| HTTPS 代理 | 默认同步 HTTP；可拆开 |
| SOCKS 代理 | host、port、可选鉴权；可与 HTTP 并存（系统允许） |
| 旁路 | 多行文本或 tag 编辑；内置「常用内网」一键填充 |
| 备注 | 可选 |

工具条：新建 / 复制 / 删除 / 导出 / 从剪贴板导入。

### 3.4 状态语义（避免误导）

| 状态 | 含义 | UI |
|------|------|-----|
| **直连（Meo）** | Meo 已清空或关闭系统代理（按用户选项） | 灰图标 |
| **已托管 · 档案 X** | 当前系统代理与档案 X 一致，且由本会话/本 App 写入 | 亮色图标 + 档案名 |
| **系统原生** | 系统代理有值，但非 Meo 当前档案（用户在系统设置改过，或其它客户端写入） | 警告色「外部代理」+「接管 / 打开系统设置」 |
| **未知 / 无权限读取** | 少见 | 提示重试 |

检测：定期或面板打开时用 `CFNetworkCopySystemProxySettings` + 与档案指纹比对。

### 3.5 典型场景剧本

1. **开发调试 Charles**：档案 `127.0.0.1:8888` → 开启 → 浏览器与系统流量进 Charles → 关 Meo 代理恢复。  
2. **公司 SOCKS**：多档案切换家/公司；旁路保留内网段。  
3. **临时直连测站**：Popover 切「直连」→ 刷新 → 再切回档案。  
4. **PAC 企业网**：档案模式 PAC URL → 开启写入「自动代理配置」。

---

## 4. 架构设计

### 4.1 模块划分

| 模块 | 职责 |
|------|------|
| `BrowserProxyProfile` | 单档案模型（协议、主机、端口、PAC、旁路、鉴权引用） |
| `BrowserProxyStore` | 本地持久化档案列表、排序、当前启用 ID |
| `BrowserProxyKeychain` | 代理密码存取（钥匙串，不进明文 JSON） |
| `BrowserSystemProxySnapshot` | 开启前系统代理快照；恢复用 |
| `BrowserSystemProxyApplier` | 真正写入/清除 macOS 系统代理（Authorization + `networksetup` 或 SystemConfiguration） |
| `BrowserProxyController` | 编排：选档案 → 备份 → 应用 → 通知 UI / URLSession / Probe |
| `BrowserProxyLatencyProbe` | 对 host:port 做连通/延迟（直连 TCP；可选 HTTP 探测 URL） |
| `BrowserProxyPreferences` | 退出行为、默认网络服务、是否同步写 SOCKS 等 |
| `BrowserProxyPopoverController` | 快速面板 UI |
| Settings「网络」页 | 完整编辑；复用 `SBTextField` / `SBSecureTextField` |

代码目录建议：`SimpleBrowser/Proxy/`。

```
~/Library/Application Support/MeoBrowser/Proxy/
  profiles.json          # 档案（无密码明文）
  last-snapshot.json     # 最近一次开启前的系统快照（可短 TTL）
```

钥匙串服务名建议：`com.meobrowser.proxy` / account = `profileId`。

### 4.2 应用系统代理（实现策略）

**推荐实现顺序：**

1. **P0**：封装 `networksetup`（当前网络服务名可用 `networksetup -listnetworkserviceorder` / 侦测主服务）：
   - `-setwebproxy` / `-setsecurewebproxy` / `-setsocksfirewallproxy`
   - `-setwebproxystate` 等 on/off
   - `-setproxybypassdomains`
   - `-setautoproxyurl` / `-setautoproxystate`（PAC）
2. 调用前走 **Authorization Services**（或 `osascript` administrator privileges）一次授权；会话内可缓存权限。  
3. **P1**：评估直接 `SCPreferences` / `SystemConfiguration.framework` 减少 shell；行为与 `networksetup` 对齐即可。

**写入前必做：**

1. 读取并序列化当前系统代理 → `BrowserSystemProxySnapshot`。  
2. 写入目标档案。  
3. 回读校验；失败则尝试回滚快照并报错。

**退出 / 崩溃：**

| 偏好 | 行为 |
|------|------|
| **退出时恢复**（默认推荐） | `applicationWillTerminate` 若当前为 Meo 托管则恢复快照 |
| **退出后保持** | 不恢复；下次启动状态显示「已托管」或「外部代理」并允许一键恢复快照（若快照仍在） |

异常退出：启动时若发现「托管标记」残留但进程非正常退出，提示「代理可能仍为上次配置」→「恢复快照」/「保持」。

### 4.3 与现有网络栈协作

| 组件 | 变更 |
|------|------|
| `BrowserSystemURLSession` | 保持默认继承系统；**仅当**用户选「App 强制直连（高级）」时对 session 设空 `connectionProxyDictionary`（与系统托管解耦，默认隐藏） |
| `BrowserReachabilityProbe` | 继续：有系统代理则跳过直连探测；面板「测延迟」走独立 `BrowserProxyLatencyProbe`，不与页面可达性混用 |
| 设置隐私文案 | 改为指向「网络」页；说明「开启档案将修改本机系统代理」 |
| 错误页文案 | 可增加「打开代理面板」快捷入口（P2） |

### 4.4 数据模型（示意）

```json
{
  "version": 1,
  "activeProfileId": null,
  "managedByMeo": false,
  "profiles": [
    {
      "id": "uuid",
      "name": "公司 SOCKS",
      "mode": "manual",
      "http":  { "enabled": false, "host": "", "port": 0, "auth": false },
      "https": { "enabled": false, "host": "", "port": 0, "auth": false },
      "socks": { "enabled": true,  "host": "127.0.0.1", "port": 7890, "auth": false },
      "pacURL": null,
      "pacScript": null,
      "bypass": ["localhost", "127.0.0.1", "*.local", "10.0.0.0/8", "192.168.0.0/16"],
      "createdAt": 0,
      "updatedAt": 0
    }
  ]
}
```

`auth: true` 时密码只在钥匙串；导出档案默认不含密钥。

### 4.5 UI 接线

| 点 | 行为 |
|----|------|
| Chrome Action `proxy` | 开 Popover；图标反映托管状态 |
| 设置 Tab `network` | 档案表 + 详情编辑 + 高级偏好 |
| `BrowserMenus` | 可选「代理…」 |
| 通知 | `MeoBrowserProxyDidChangeNotification`（UI、状态栏、调试日志） |

文本输入一律 `SBTextField` / `SBSecureTextField`（见全局规范）。

---

## 5. 安全、权限与风险

| 项 | 要求 |
|----|------|
| 管理员密码 | 写入系统代理需要；用系统授权框，**不**在 App 内自存管理员密码 |
| 代理密码 | 钥匙串；设置页用 `SBSecureTextField` |
| 影响范围 | UI 明确文案：「将修改本 Mac 的系统代理，可能影响其它应用」 |
| 快照回滚 | 失败路径与「一键恢复」必须可用 |
| 沙箱 | 当前 App 未启 App Sandbox；若日后启用，需评估 `networksetup` / 授权助手方案 |
| 审计 | 开发者模式可看最近一次 apply 日志（服务名、档案 id、成功/失败），默认关闭 |
| 同步 | **禁止**把代理密码进 Cloud Sync；档案是否同步默认关（P2 再议） |

---

## 6. 分阶段计划

### PX-0 — 地基：读写系统代理 + 单档案打通（约 2～3 日）

- [x] `BrowserProxyProfile` + `BrowserProxyStore`（单档案也可先硬编码结构）  
- [x] `BrowserSystemProxySnapshot` 读/写序列化  
- [x] `BrowserSystemProxyApplier`：对当前主网络服务设置 HTTP/HTTPS 或 SOCKS；旁路默认列表  
- [x] `BrowserProxyController`：开启 / 关闭 / 恢复  
- [x] 设置「网络」页最小 UI：编辑一组 host/port + 开启开关  
- [x] 隐私页文案改指向网络页  

**验收**：填 `127.0.0.1:7890`（或本机已有代理）→ 开启 → 系统设置可见代理 → Safari/Meo 网页走代理 → 关闭后恢复。

### PX-1 — 多档案 + 快速切换（约 2 日）

- [x] 多档案 CRUD、复制、排序  
- [x] Chrome Action + Popover：列表切换、状态条  
- [x] 托管 / 外部代理 / 直连 状态机  
- [x] 退出时恢复偏好（默认开）  
- [x] 启动残留托管提示  

**验收**：≥3 个档案可一键切换；退出 App 后系统代理按偏好恢复。

### PX-2 — 鉴权、PAC、探测、旁路完善（约 2～3 日）

- [x] 钥匙串鉴权  
- [x] PAC URL /（可选）本地 PAC 文件路径  
- [x] 旁路编辑器 +「填充常用内网」  
- [x] 网络服务选择（Wi‑Fi / 以太网）  
- [x] `BrowserProxyLatencyProbe` + Popover 展示 ms  
- [x] 分协议「同源同步」开关  

**验收**：SOCKS 带密码档案可应用；PAC 档案可开；延迟数字可信。

### PX-3 — 导入导出与体验打磨（约 1～2 日）

- [x] JSON 导入/导出（剥离密码）  
- [x] 剪贴板识别 `host:port` / 基础 URI  
- [x] 「打开系统网络设置」深链  
- [x] Charles/mitmproxy 轻引导（文案 + 本机回环预设模板）  
- [ ] 错误页「代理」快捷入口（可选）  

**验收**：导出再导入结构一致；从剪贴板可建档案草稿。

### PX-4 — 深化（后续，按需）

- [ ] 由旁路 + 简易域名规则 **生成 PAC**（弱规则分流）  
- [ ] 订阅 URL → 仅解析出主机端口列表供选用（不跑内核）  
- [ ] App 级「强制直连」高级开关（改 `BrowserSystemURLSession`）  
- [ ] 与命令面板 / 快捷键「切换上一个代理」  
- [ ] SCPreferences 原生写入替代 shell  

---

## 7. 非目标（本升级明确不做）

- 内置 Clash / Sing-box / V2Ray 等代理内核或 TUN 模式  
- 按标签、按窗口、按网站独立代理（WK 无稳定公开 API）  
- 菜单栏独立代理 App、流量统计图表、广告过滤  
- 自动安装 MITM 根证书或修改钥匙串信任  
- 把「代理」做成 Chrome 扩展兼容层  

---

## 8. 文档与代码落点

| 项 | 位置 |
|----|------|
| 本方案 | `docs/minimal-browser/proxy-management-upgrade-plan.md` |
| 路线图 | [professional-features-roadmap.md](professional-features-roadmap.md) §3.6 / M3 |
| 关联 | [navigation-hang-remediation-design.md](navigation-hang-remediation-design.md)（探测与系统代理） |
| 实现 | `SimpleBrowser/Proxy/*` |
| 接线 | `BrowserSettingsWindowController`、`ChromeActions`、`BrowserSystemURLSession`、`BrowserReachabilityProbe`、`Makefile` |

后续若实现拆分，可再补 `proxy-management-design.md`（交互细稿）与 `proxy-management-development-plan.md`（勾选任务板）；本文件作为 **产品 + 架构 + 分期** 单一入口。

---

## 9. 产品推荐（默认砍法）

> 约束：Meo 是轻量 WebKit 浏览器；代理模块应是 **「系统代理遥控器」**，不是第二套 Clash。

### 9.1 能力边界（推荐）

| 做 | 不做（至少前三期） |
|----|-------------------|
| 多档案 + 一键写系统代理 + 恢复快照 | 隧道内核、TUN、订阅跑节点 |
| Popover 快切 + 设置页深编 | 菜单栏常驻、流量监控 |
| HTTP/HTTPS/SOCKS5 + 旁路 + 鉴权钥匙串 | 按站/按标代理 |
| 延迟探测、PAC URL | 完整规则引擎（可后期用生成 PAC 弱化） |

### 9.2 关键决策推荐

| # | 决策 | **推荐** | 理由 |
|---|------|----------|------|
| 1 | 流量路径 | **写 macOS 系统代理** | WK 只能稳妥继承系统代理；与路线图「复用系统」一致 |
| 2 | 影响其它 App | **允许，并强提示**；默认退出恢复 | 开发者用 Charles 本就期望系统级；恢复降低误伤 |
| 3 | MVP 协议 | **SOCKS5 + HTTP/HTTPS 手动**；PAC 放 PX-2 | 覆盖 90% 本地客户端与公司代理 |
| 4 | 快速入口 | **Chrome 可钉选 Action + Popover** | 对齐现有 AFK/透明模式等快切；不进侧栏挤助手 |
| 5 | 设置位置 | **独立「网络」Tab** | 隐私页已满；网络与 Cookie/代理同域可后续再合并 |
| 6 | 管理员授权 | **系统授权框，按次/按会话** | 不存 admin 密码；失败给「打开系统设置手动改」降级 |
| 7 | 默认旁路 | **localhost / *.local / 常见 RFC1918** | 避免代理环回把自己锁死 |

### 9.3 实施顺序（推荐）

```
PX-0  单档案写系统代理打通（价值验证）
  ↓
PX-1  多档案 + Popover 快切 + 退出恢复
  ↓
PX-2  鉴权 / PAC / 延迟 / 旁路 / 网卡选择
  ↓
PX-3  导入导出与模板打磨
  ↓
PX-4  按需：生成 PAC、订阅元数据、App 强制直连
```

### 9.4 内置预设模板（建议随包）

| 模板名 | 预填 | 用途 |
|--------|------|------|
| 本机 HTTP 7890 | `127.0.0.1:7890` HTTP+HTTPS | Clash 系默认端口之一 |
| 本机 SOCKS 7890 | `127.0.0.1:7890` SOCKS5 | 同上 |
| Charles 8888 | `127.0.0.1:8888` HTTP+HTTPS | 抓包 |
| 直连 | 特殊模式，不写代理 | 快切 |

用户可删改；仅作新建引导。

---

## 10. 验收总表（MVP = PX-0 + PX-1）

| # | 场景 | 期望 |
|---|------|------|
| 1 | 新建档案并开启 | 系统网络代理与档案一致；Meo 可打开需代理站点 |
| 2 | 切换另一档案 | 系统代理更新为新档案；状态显示新名称 |
| 3 | 关闭 / 直连 | 恢复开启前快照（或清空，按实现约定） |
| 4 | 退出 App（默认偏好） | 系统代理恢复快照 |
| 5 | 外部已设代理时打开面板 | 显示「外部代理」，可「接管为档案」或保持 |
| 6 | 授权拒绝 | 不进入错误托管态；提示手动设置路径 |
| 7 | 旁路含 localhost | 访问本地开发服务器不经错误代理环 |

---

确认无异议则按 **PX-0 → PX-1** 开工；若希望「第一期就含 PAC / 延迟」，可将 PX-2 部分项并入 PX-1，但单档案系统写入仍应先打通。
