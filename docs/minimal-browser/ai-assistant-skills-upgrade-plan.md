# AI 助手 · 技能（Skills）模块升级方案

> 目标：把左侧竖栏「技能」从占位升级为可用模块——**常用技能面板 + 市场下载安装**。  
> 对齐开放标准 [Agent Skills](https://agentskills.io/)（`SKILL.md`）；市场优先国产/开源。  
> 承接现有 [Prompt Recipe](ai-page-context-design.md#5-prompt-recipe提示词配方--skill-的前身)（Skill 前身）与竖栏 `skillsButton`。

---

## 1. 背景与定位

### 1.1 现状

| 层 | 现状 |
|----|------|
| UI | 左侧竖栏 `wand.and.stars` →「技能（即将推出）」，仅 toast |
| 能力前身 | **Prompt Recipe**：本地 JSON 配方，侧栏快捷按钮 / 右键「问问 AI」 |
| 运行时 | 组装 prompt → AI Bridge → 网页 Provider；**无**独立 Skill 运行时 |
| 设计债 | [ai-page-context-design.md](ai-page-context-design.md) 已写明：Recipe → Skill（PC-3） |

### 1.2 产品定义（MeoBrowser 语境）

本浏览器里的 **Skill** ≠ IDE Agent 全量工具链，而是：

> **一份可安装、可版本化的能力包**：以 `SKILL.md` 为主（可附参考文档），在助手里被用户点选或按描述匹配后，把指令注入当前会话（可叠加本页上下文），经 Bridge 发送。

MVP **不做**：任意脚本执行、系统 shell、自动装 MCP。  
MVP **要做**：浏览 + 安装 + 常用列表 + 一键运行（等价「增强版 Recipe」）。

### 1.3 与 Recipe 关系

```
内置/用户 Recipe（现有） ──演进──► 本地 Skill（SKILL.md）
                                      ▲
                                      │ 安装 / 更新
                              技能市场（可插拔源）
```

- Recipe 继续服务「本页快捷动作」（总结 / 问答 / 提纲）。
- Skill 面向「可复用专业能力」（写作、研报、代码审查话术、站点工作流等），可来自市场。
- 兼容策略：Skill 可声明 `meo.autoAttach` 等扩展元数据，运行时复用 Page Context 采集链路。

---

## 2. 开源 / 国产技能市场调研

### 2.1 推荐接入优先级（国产优先）

| 优先级 | 名称 | 类型 | 许可 / 形态 | 适配价值 | 风险 |
|--------|------|------|-------------|----------|------|
| **P0** | [ginuim/skill-base](https://github.com/ginuim/skill-base) | 开源自托管分发 | MIT · Web + `skb` CLI | 团队/私有源清晰；SQLite+ZIP；适合做「自家市场」或内网源 | 需自部署或对接其 HTTP API |
| **P0** | [BiglionX/SkillHub](https://github.com/BigLionX/SkillHub) | 开源市场平台 | Apache-2.0 · 可 Docker | 宣称兼容 Agent Skills；MCP/CLI/搜索；可自建「Meo 技能中心」 | 仓库较新，API 需实测稳定 |
| **P1** | [skillhub.cn](https://www.skillhub.cn/) | 国产社区（腾讯系生态色彩浓） | 闭源 SaaS | 中文 Skill 量大、审核与安全宣传强；DeepSeek 等国内场景近 | **非开源**；需官方开放 API/条款；合规与依赖第三方 |
| **P1** | [kevinaimonster/skill-hub](https://github.com/kevinaimonster/skill-hub)（技能宝） | 开源精选库 | MIT · `npx skills add` | 中文场景 Skill 多；可当「精选种子源」直接索引 Git 仓 | 偏 CLI/Agent 安装，需包装成 Meo 下载器 |
| **P2** | [langgptai/claude_marketplace](https://github.com/langgptai/claude_marketplace) | 国产精选 marketplace | Apache-2.0 | 质量高、体量小，适合内置「推荐」货架 | 面向 Claude Code plugin 协议 |
| **P2** | [kaelinda/agent-marketplace](https://github.com/kaelinda/agent-marketplace)（蛮吉） | 开源插件市场 | MIT | Anthropic marketplace 结构清晰 | 偏编码 Agent，浏览场景需筛选 |
| 参考 | [FAOS](https://github.com/frank-luongt/faos-skills-marketplace) / [Tons of Skills](https://github.com/jeremylongshore/tons-of-skills-marketplace) | 海外大库 | Apache/MIT | 数量大，可作英文源 | 中文体验弱；体积大 |

### 2.2 标准层（必须对齐）

- **[Agent Skills](https://agentskills.io/specification)**：目录 + `SKILL.md`（YAML：`name` / `description` + Markdown 正文）。
- Meo 本地存储与市场导入 **一律先归一到该格式**，再谈各市场专有 manifest。

### 2.3 接入策略结论

1. **本地格式**：只认 Agent Skills（`SKILL.md`）。  
2. **市场插件化**：`MeoSkillMarketProvider` 协议，先实现：
   - `GitHubRepoProvider`（技能宝 / LangGPT / 任意公开仓）
   - `SkillBaseHTTPProvider`（对接 skill-base / 自建 SkillHub）
   - （可选）`SkillHubCNProvider`——**仅当有稳定公开 API + 用户协议允许时**再做  
3. **默认货架**：内置 1～2 个「精选源」配置（优先开源仓 URL），用户可改源、可关联网。  
4. **不绑死单一闭源平台**：skillhub.cn 可作「发现入口」（打开网页）或后期官方 API，不作为唯一安装通道。

---

## 3. 用户体验

### 3.1 入口

左侧竖栏 **技能** 图标 → 打开 **技能面板**（Popover 或嵌入主栏叠层，建议与「会话历史」同级：Popover / 半屏面板）。

折叠为竖条时：点技能 → **自动展开侧栏** 再打开面板（与新建/历史一致）。

### 3.2 面板信息架构

```
┌─────────────────────────────────────────┐
│ 技能                          [市场…] [管理] │
├─────────────────────────────────────────┤
│ 常用                                      │
│  ★ 总结本页   ★ 投研速览   ★ 小红书文案   │
│  （星标 / 最近使用排序）                    │
├─────────────────────────────────────────┤
│ 已安装                                    │
│  [搜索…]  [标签筛选]                       │
│  · skill-a   已安装 v1.2   [运行] [⋯]     │
│  · skill-b   有更新         [更新] [运行]  │
├─────────────────────────────────────────┤
│ 市场（当前源：技能宝精选 / 自建…）          │
│  [搜索技能…]                               │
│  · xxx  ★★★  中文  [安装]                 │
│  · yyy       MIT   [安装]                 │
└─────────────────────────────────────────┘
```

### 3.3 运行交互

1. 用户点 **运行**（或快捷按钮同步到侧栏 Recipe 行）。  
2. 可选：自动挂本页上下文（Skill 元数据 `meo.autoAttach` / 面板勾选「附带本页」）。  
3. 将 `SKILL.md` 正文（或节选）作为 `systemHint` / 结构化前缀，用户句可编辑后发送。  
4. 写入会话：展示「已应用技能：xxx」，避免静默注入。

### 3.4 下载安装

- 市场项 → 校验 → 下载 ZIP/目录 → 解压到 Application Support → 写入索引。  
- 进度与失败原因（网络、校验失败、不兼容）明示。  
- 支持「仅元数据预览」（先读 `description`，确认再下全文）——对应 Agent Skills 的渐进披露思路。

---

## 4. 架构设计

### 4.1 模块划分

| 模块 | 职责 |
|------|------|
| `MeoSkill` / `MeoSkillStore` | 本地已安装技能索引、星标、最近使用、启用/禁用 |
| `MeoSkillPackage` | 解析/校验 `SKILL.md` + 附属文件；版本号 |
| `MeoSkillRunner` | 把 Skill 编成 Bridge 可发送的 prompt；接 Page Context / Citations |
| `MeoSkillMarketProvider` | 搜索 / 详情 / 下载；多源 |
| `MeoSkillMarketCatalog` | 缓存市场列表、源配置 |
| `BrowserAIAssistantSkillsPanel` | UI：常用 / 已安装 / 市场 |
| Prefs | 默认源、是否允许联网市场、自动检查更新 |

路径建议：

```
~/Library/Application Support/MeoBrowser/AIAssistant/Skills/
  index.json                 # 已安装列表、星标、lastUsedAt
  packages/<skill-id>/
    SKILL.md
    references/…
  market-cache/              # 可选列表缓存
```

代码目录建议：`SimpleBrowser/AIAssistant/Skills/`。

### 4.2 `SKILL.md` 扩展（Meo 可选 frontmatter）

在标准字段外，允许 `metadata`：

```yaml
---
name: wechat-mp-draft
description: 写微信公众号稿；用户提到公众号/推文时使用。
license: MIT
metadata:
  meo.version: "1.0.0"
  meo.locale: "zh-Hans"
  meo.autoAttach: "article,meta"    # 可选
  meo.autoSend: "false"
  meo.showInSidebar: "true"
  meo.source: "github:kevinaimonster/skill-hub@wechat-mp"
---
# 正文指令…
```

未知字段忽略；缺 `name`/`description` 则拒绝安装。

### 4.3 市场 Provider 接口（示意）

```objc
@protocol MeoSkillMarketProvider <NSObject>
@property (nonatomic, readonly) NSString *providerId;   // e.g. skill-base / github-curated
@property (nonatomic, readonly) NSString *displayName;
- (void)search:(NSString *)query
         limit:(NSUInteger)limit
    completion:(void (^)(NSArray<MeoSkillMarketItem *> *, NSError *))completion;
- (void)fetchDetail:(NSString *)skillId
         completion:(void (^)(MeoSkillMarketItem *, NSError *))completion;
- (void)downloadSkill:(NSString *)skillId
           toDirectory:(NSURL *)dir
            completion:(void (^)(NSURL *packageRoot, NSError *))completion;
@end
```

**GitHub 精选源**：用 Contents API / raw + 本地镜像索引 JSON（可随 App 带一份 curated 清单，减少 API 限额问题）。  
**Skill Base**：对接其 HTTP 搜索与下载 ZIP（部署文档见上游）。

### 4.4 安全（安装必过）

| 检查 | MVP |
|------|-----|
| 仅允许文本类：`SKILL.md` / md / txt / json 参考 | 是 |
| 拒绝：`scripts/` 可执行、`curl\|bash`、明显外泄密钥模式 | 是（静态扫描） |
| 包体大小上限（如 2MB） | 是 |
| 路径穿越 / 符号链接逃逸 | 是 |
| 运行时执行脚本 | **否**（后续单独门禁） |
| 来源展示（源名 + 许可证） | 是 |

闭源市场（skillhub.cn）若接入：必须 HTTPS、证书校验、用户显式启用该源。

### 4.5 与现有 UI 接线

| 点 | 行为 |
|----|------|
| `skillsButton` | 打开 Skills 面板 |
| Recipe 快捷行 | 可选：「常用 Skill」同步 3～5 个星标 |
| 「更多 ▾」 | 「管理技能…」→ 同面板管理页 |
| 右键「问问 AI」 | 后期：按选区/页面匹配推荐 Skill（非 MVP） |

---

## 5. 分阶段计划

### SK-0 — 地基（约 2～3 日）

- [x] `MeoSkill` 模型 + `SKILL.md` 解析/校验  
- [x] `MeoSkillStore` 本地安装目录与 `index.json`  
- [x] 内置 2～3 个「浏览向」Skill（可由现有 Recipe 导出：总结本页、本页问答、投研速览）  
- [x] 竖栏技能按钮打开 **面板骨架**（常用 + 已安装列表 + 运行）  
- [x] 运行路径：有 `meo.recipeId` 走 `presentPageRecipe`；否则注入 `SKILL.md` 正文

**验收**：点技能 → 见常用列表 → 运行「总结本页」行为与现 Recipe 等价或更好。

### SK-1 — 常用体验（约 2 日）

- [x] 星标 / 取消星标（SK-0 已含基础星标）  
- [x] 面板搜索过滤（`SBTextField`，标题/描述/id）  
- [x] 星标 Skill 同步出现在侧栏快捷按钮行（与 Recipe `showInSidebar` 去重）  
- [x] 禁用/卸载（内置仅禁用；第三方删包；`⋯` 菜单）  
- [x] 最近使用分区展示（常用 / 最近 / 已安装）  

**验收**：星标后重启仍在；卸载后快捷入口消失。

### SK-2 — 市场下载（约 3～5 日）

- [x] `MeoSkillMarketProvider` + `MeoSkillMarketCatalog`（默认精选源）  
- [x] **实现 GitHub 精选源**（内置 `meo-skills-curated.json`，可选 `remoteIndexURL` 刷新）  
- [x] 搜索 / 安装进度 / 更新检测（按 `meo.version`）；面板「市场」分段  
- [x] 安全静态扫描门禁（类型 / 大小 / 可疑内容 / 符号链接）  
- [x] 无网：内嵌 `skillMarkdown` 可装；关联网偏好 `skillsMarketNetworkEnabled`  

**验收**：从精选源搜索 → 安装 → 出现在已安装 → 可运行；断网仍可用已安装。

### SK-3 — 国产开源自建源（约 3～5 日，可并行）

- [x] `MeoSkillBaseHTTPProvider`（对接 skill-base `/api/v1/skills` + ZIP 下载解压）  
- [x] 设置页「AI 助手」：联网开关、源切换（精选 / Skill Base）、URL、Token、测试连接  
- [x] 「打开 skillhub.cn 发现页」外链（设置 + 市场面板「发现…」），不强制 API  

**验收**：配置自建源后可浏览安装；默认不出网到闭源平台。

### SK-4 — 深化（后续）

- [x] Skill ↔ Recipe 双向导入导出（`MeoSkillRecipeBridge`；面板「从配方…」/「导出为配方」）  
- [x] 按页面 URL / 选区轻量推荐 Skill（`MeoSkillRecommender`，无网络语义模型）  
- [x] Skill 附带只读 `references/` 懒加载进 systemHint（上限约 8KB）  
- [x] 本地 ZIP / 文件夹 / SKILL.md 导入（安全扫描后安装）  
- [ ] 若产品需要：受控脚本 / MCP（独立安全评审）  
- [ ] skillhub.cn 官方 API（有协议后再做）

---

## 6. 默认市场策略（产品建议）

| 模式 | 说明 |
|------|------|
| **开箱** | 仅本地内置 Skill +「精选开源索引」（随包或首次拉取 GitHub raw JSON） |
| **增强** | 用户一键添加「技能宝」等开源仓源 |
| **团队** | 设置里填 Skill Base / 自建 SkillHub URL |
| **发现** | 可选按钮打开 [skillhub.cn](https://www.skillhub.cn/) 网页浏览（外链），安装仍走 Meo 校验管道或用户手动导入 ZIP |

原则：**安装通道可控、格式统一、国产开源优先、闭源平台可选且显式。**

---

## 7. 非目标（本升级明确不做）

- 替代 AI Bridge / 多会话架构  
- 在 Skill 内自动执行任意代码或安装系统软件  
- 强制账号登录单一商业市场才能用技能  
- 与 Cursor/Claude Code 全局 skills 目录双向实时同步（可后做「导入文件夹」）

---

## 8. 文档与代码落点

| 项 | 位置 |
|----|------|
| 本方案 | `docs/minimal-browser/ai-assistant-skills-upgrade-plan.md` |
| 关联 | [ai-page-context-design.md](ai-page-context-design.md) §5、[ai-assistant-design.md](ai-assistant-design.md)、竖栏 `skillsButton` |
| 实现 | `SimpleBrowser/AIAssistant/Skills/*` + `BrowserAIAssistantSkillsPanel` |
| Prefs | `BrowserAIAssistantPreferences` 扩展市场源字段 |

---

## 9. 产品推荐（轻量 · 嵌入式浏览器助手）

> 约束：Meo 助手是 **浏览场景侧栏**，经 Bridge 调网页 AI；不是 IDE Agent。技能应 **轻、可点选、可装包**，不要做成第二套 Cursor。

### 9.1 能力边界（推荐）

| 做 | 不做（至少前两期） |
|----|-------------------|
| `SKILL.md` 提示词/工作流包 | 脚本执行、装 MCP、改系统 |
| 常用 / 星标 / 一键跑（可挂本页上下文） | 自动按任务调度多 Agent |
| 小而美市场：**内置 + 精选索引 + ZIP/目录导入** | 绑死 skillhub.cn 或自建重平台 |
| 与现有 Recipe 共存，Skill = 增强版可安装配方 | 重写整套助手架构 |

**Skill 内容取向**：网页总结/问答、划词改写、公众号/笔记草稿、投研速览、页面→爬虫字段建议等 **阅读与表达** 类；少引「写整仓代码 / DevOps」类 IDE Skill。

### 9.2 对四个决策的推荐答案

| # | 决策 | **推荐** | 理由 |
|---|------|----------|------|
| 1 | MVP 市场源 | **先只内置（SK-0/1）**；SK-2 再加 **自维护 curated JSON**（10～30 个浏览向 Skill，可镜像开源仓条目） | 嵌入式助手要先稳；全量技能宝/海外大库噪音大、体积与审核成本高 |
| 2 | 面板形态 | **Popover（对齐会话历史）** | 轻量、不打断对话主栏；侧栏已窄，叠层全宽易挤 |
| 3 | 自建 Skill Base / SkillHub | **第一期不做**；有团队分发需求再上 SK-3 | 自托管是运维负担，个人浏览助手用不上 |
| 4 | skillhub.cn | **仅「在浏览器打开」外链发现**；不接官方 API | 闭源、协议不明；轻量产品勿强依赖 |

### 9.3 市场形态推荐（按阶段）

```
SK-0/1  内置 3～8 个浏览向 Skill（从现有 Recipe 升级/导出）
   ↓
SK-2    App 内「精选」页：读一份 curated 索引 → 按需下载单个包
        （索引可引用技能宝/LangGPT 等开源条目，但由我们筛选）
   ↓
可选     「导入 ZIP / 文件夹」给高级用户
   ↓
SK-3    仅当需要团队私有分发时再接 Skill Base
```

**不推荐作为默认**：FAOS / Tons of Skills 等千级海外库（重、偏编码）；一开箱就连 skillhub.cn。

### 9.4 实施顺序（推荐砍法）

1. **SK-0**：解析 + 本地库 + Popover + 运行（打通竖栏）  
2. **SK-1**：星标常用 + 可选进侧栏快捷行  
3. **SK-2**：精选索引下载（可后置 1～2 周）  
4. SK-3/4 按真实需求再开  

确认无异议则按此默认开工；若要坚持「一开箱就有在线商店」，再把 SK-2 提前并排进 MVP。
