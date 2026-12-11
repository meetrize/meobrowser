# objcdemo 文档

本目录存放项目设计与开发计划文档。

## 文档索引

| 文档 | 说明 |
|------|------|
| [minimal-browser/design.md](minimal-browser/design.md) | MeoBrowser 最精简浏览器 — 技术方案与架构设计 |
| [minimal-browser/development-plan.md](minimal-browser/development-plan.md) | MeoBrowser 分阶段开发计划与验收标准 |
| [minimal-browser/multi-tab-design.md](minimal-browser/multi-tab-design.md) | 多标签页（Chrome 式标题栏）设计方案 L2 |
| [minimal-browser/tab-strip-adaptive-width-design.md](minimal-browser/tab-strip-adaptive-width-design.md) | 标签栏自适应宽度 — 等宽伸缩与溢出菜单（基础版） |
| [minimal-browser/tab-strip-lru-favicon-design.md](minimal-browser/tab-strip-lru-favicon-design.md) | 标签栏 LRU 溢出 + Favicon + 渐进压缩（32pt favicon-only） |
| [minimal-browser/tab-strip-lru-favicon-development-plan.md](minimal-browser/tab-strip-lru-favicon-development-plan.md) | 标签栏 LRU + Favicon — 分阶段开发计划（TS-LRU-0～4） |
| [minimal-browser/tab-strip-chrome-actions-design.md](minimal-browser/tab-strip-chrome-actions-design.md) | 标签栏右侧 Chrome 动作区 — 精简模式 / 窗口置顶（可扩展） |
| [minimal-browser/tab-strip-chrome-actions-development-plan.md](minimal-browser/tab-strip-chrome-actions-development-plan.md) | 标签栏右侧 Chrome 动作区 — 分阶段开发计划（CA-0～CA-2） |
| [minimal-browser/transparent-mode-design.md](minimal-browser/transparent-mode-design.md) | 透明模式 — 窗口/页面透明与字色；**壳显隐以 chrome-revision 为准** |
| [minimal-browser/transparent-mode-development-plan.md](minimal-browser/transparent-mode-development-plan.md) | 透明模式 — 分阶段开发计划（TM-0～TM-2） |
| [minimal-browser/transparent-mode-chrome-revision-design.md](minimal-browser/transparent-mode-chrome-revision-design.md) | 透明模式 Chrome 修订 — 保留标签栏、地址栏随精简 |
| [minimal-browser/transparent-mode-chrome-revision-development-plan.md](minimal-browser/transparent-mode-chrome-revision-development-plan.md) | 透明模式 Chrome 修订 — 分阶段开发计划（TC-0～TC-2） |
| [minimal-browser/transparent-mode-chrome-autohide-design.md](minimal-browser/transparent-mode-chrome-autohide-design.md) | 透明模式 — 鼠标移出自动藏标签条/地址栏 |
| [minimal-browser/transparent-mode-chrome-autohide-development-plan.md](minimal-browser/transparent-mode-chrome-autohide-development-plan.md) | 透明模式自动藏壳 — 分阶段开发计划（TH-0～TH-2） |
| [minimal-browser/chrome-more-menu-design.md](minimal-browser/chrome-more-menu-design.md) | 标签栏更多菜单 — 自动滚动 / 大小窗预设 |
| [minimal-browser/chrome-more-menu-development-plan.md](minimal-browser/chrome-more-menu-development-plan.md) | 标签栏更多菜单 — 分阶段开发计划（MO-0～MO-3） |
| [minimal-browser/auto-scroll-speed-refinement-design.md](minimal-browser/auto-scroll-speed-refinement-design.md) | 自动滚动速度精细化 — 10～200 px/s 与慢速引擎 |
| [minimal-browser/auto-scroll-speed-refinement-development-plan.md](minimal-browser/auto-scroll-speed-refinement-development-plan.md) | 自动滚动速度精细化 — AS-0～AS-2 |
| [minimal-browser/transparent-mode-right-drag-move-design.md](minimal-browser/transparent-mode-right-drag-move-design.md) | 透明模式 — 右键拖拽移窗（保留普通右键菜单） |
| [minimal-browser/transparent-mode-right-drag-move-development-plan.md](minimal-browser/transparent-mode-right-drag-move-development-plan.md) | 透明模式右键拖窗 — 分阶段开发计划（RD-0～RD-2） |
| [minimal-browser/afk-mode-design.md](minimal-browser/afk-mode-design.md) | 摸鱼模式 — 鼠标移出视觉隐藏、移入按原形态还原（不做点击穿透） |
| [minimal-browser/afk-mode-development-plan.md](minimal-browser/afk-mode-development-plan.md) | 摸鱼模式 — 分阶段开发计划（AFK-0～AFK-2） |
| [minimal-browser/heavy-page-ui-responsiveness-design.md](minimal-browser/heavy-page-ui-responsiveness-design.md) | 重页 UI 响应性 — 直播等占资源页下保持标签栏可点、防误拖 |
| [minimal-browser/heavy-page-ui-responsiveness-development-plan.md](minimal-browser/heavy-page-ui-responsiveness-development-plan.md) | 重页 UI 响应性 — 分阶段开发计划（HP-0～HP-3） |
| [minimal-browser/tab-drag-ghost-design.md](minimal-browser/tab-drag-ghost-design.md) | 标签拖拽跟随阴影 — 条内排序 / 拖出新窗交互方案 |
| [minimal-browser/tab-drag-ghost-development-plan.md](minimal-browser/tab-drag-ghost-development-plan.md) | 标签拖拽跟随阴影 — 分阶段开发计划（DG-0～DG-2） |
| [minimal-browser/tab-cross-window-drop-design.md](minimal-browser/tab-cross-window-drop-design.md) | 跨窗口拖放标签 — 占位槽与真迁移方案 |
| [minimal-browser/tab-cross-window-drop-development-plan.md](minimal-browser/tab-cross-window-drop-development-plan.md) | 跨窗口拖放标签 — 分阶段开发计划（XD-0～XD-2） |
| [minimal-browser/new-tab-launchpad-design.md](minimal-browser/new-tab-launchpad-design.md) | 新标签页 — Launchpad 式快捷方式设计方案 |
| [minimal-browser/new-tab-launchpad-folder-design.md](minimal-browser/new-tab-launchpad-folder-design.md) | Launchpad 快捷方式文件夹 — 拖合/展开交互方案 |
| [minimal-browser/new-tab-launchpad-folder-development-plan.md](minimal-browser/new-tab-launchpad-folder-development-plan.md) | Launchpad 快捷方式文件夹 — 分阶段开发计划 |
| [minimal-browser/new-tab-launchpad-wallpaper-design.md](minimal-browser/new-tab-launchpad-wallpaper-design.md) | Launchpad 新标签页背景图 — 降采样与共享解码方案 |
| [minimal-browser/new-tab-launchpad-wallpaper-development-plan.md](minimal-browser/new-tab-launchpad-wallpaper-development-plan.md) | Launchpad 新标签页背景图 — 分阶段开发计划 |
| [minimal-browser/address-bar-shortcut-autocomplete-design.md](minimal-browser/address-bar-shortcut-autocomplete-design.md) | 地址栏快捷方式补全 — 交互与实现方案 |
| [minimal-browser/browsing-history-design.md](minimal-browser/browsing-history-design.md) | 浏览历史与地址栏历史补全（AC-3）— 设计方案 |
| [minimal-browser/address-bar-shortcut-autocomplete-development-plan.md](minimal-browser/address-bar-shortcut-autocomplete-development-plan.md) | 地址栏快捷方式补全 — 开发计划 |
| [minimal-browser/new-tab-launchpad-development-plan.md](minimal-browser/new-tab-launchpad-development-plan.md) | Launchpad 新标签页分阶段开发计划 |
| [minimal-browser/acceptance.md](minimal-browser/acceptance.md) | MeoBrowser L1 + Launchpad 新标签页验收记录 |
| [minimal-browser/professional-features-roadmap.md](minimal-browser/professional-features-roadmap.md) | 面向技术/专业用户的功能规划与路线图 |
| [minimal-browser/network-monitor-design.md](minimal-browser/network-monitor-design.md) | 网络监视器 — 侧栏/独立窗口资源监控与预览（已定稿） |
| [minimal-browser/network-monitor-development-plan.md](minimal-browser/network-monitor-development-plan.md) | 网络监视器 — 分阶段开发计划（NM-0～NM-4） |
| [minimal-browser/server-sync-design.md](minimal-browser/server-sync-design.md) | 云端同步 — PocketBase 自建（shortcut / form_memo；当前主方案） |
| [minimal-browser/cloud-sync-design.md](minimal-browser/cloud-sync-design.md) | （归档）CloudKit 零自建方案；客户端已移除，改走 ServerSync |
| [minimal-browser/cloud-sync-development-plan.md](minimal-browser/cloud-sync-development-plan.md) | 云端同步 — 分阶段开发计划（CS-0 / CS-1 / CS-3 MVP） |
| [minimal-browser/server-sync-design.md](minimal-browser/server-sync-design.md) | 自建多应用云同步 — PocketBase 完整方案（服务端部署 + MeoBrowser） |
| [minimal-browser/server-sync-development-plan.md](minimal-browser/server-sync-development-plan.md) | PocketBase 云同步 — 分阶段开发计划（SS-0～SS-3） |
| [minimal-browser/companion-sync-design.md](minimal-browser/companion-sync-design.md) | Companion 局域网同步（V3）— 快捷方式 / 历史 / 书签 |
| [minimal-browser/multi-window-design.md](minimal-browser/multi-window-design.md) | 多窗口 — 实现方案（⌘N、窗口级会话、性能约束） |
| [minimal-browser/multi-window-development-plan.md](minimal-browser/multi-window-development-plan.md) | 多窗口 — 分阶段开发计划（MW-0～MW-4） |
| [minimal-browser/download-design.md](minimal-browser/download-design.md) | 下载管理 — 交互与实现方案（V1.1：Safari 对齐 blob / `<a download>`） |
| [minimal-browser/download-streaming-blob-development-plan.md](minimal-browser/download-streaming-blob-development-plan.md) | 流式 / blob 附件下载 — 开发计划（DL-0～DL-2） |
| [minimal-browser/download-folder-settings-design.md](minimal-browser/download-folder-settings-design.md) | 下载目录与面板入口 — 打开文件夹 / 自定义目录（V1.2） |
| [minimal-browser/download-folder-settings-development-plan.md](minimal-browser/download-folder-settings-development-plan.md) | 下载目录与面板入口 — 开发计划（DF-0～DF-2） |
| [minimal-browser/find-in-page-design.md](minimal-browser/find-in-page-design.md) | 页面内查找 — 浮动条、高亮、字面/通配符双模式方案 |
| [minimal-browser/find-in-page-development-plan.md](minimal-browser/find-in-page-development-plan.md) | 页面内查找 — 分阶段开发计划（FI-0～FI-3） |
| [minimal-browser/page-translation-modes-design.md](minimal-browser/page-translation-modes-design.md) | 网页翻译多模式 — 替换 / 双语对照 / 即指即译（已实现） |
| [minimal-browser/page-translation-modes-development-plan.md](minimal-browser/page-translation-modes-development-plan.md) | 网页翻译多模式 — 分阶段开发计划（PT-0～PT-3，已实现） |
| [minimal-browser/auto-login-design.md](minimal-browser/auto-login-design.md) | 站点登录助手 — 一键/自动登录（账密、短信、二维码）设计方案 |
| [minimal-browser/auto-login-development-plan.md](minimal-browser/auto-login-development-plan.md) | 站点登录助手 — 分阶段开发计划（LA-0～LA-7） |
| [minimal-browser/captcha-assist-design.md](minimal-browser/captcha-assist-design.md) | 图形验证码智能助手 — AI 识别与交互（滑块、点选、OCR 等）设计方案 |
| [minimal-browser/captcha-assist-development-plan.md](minimal-browser/captcha-assist-development-plan.md) | 图形验证码智能助手 — 分阶段开发计划（CA-0～CA-6） |
| [minimal-browser/ai-bridge-design.md](minimal-browser/ai-bridge-design.md) | AI Bridge — 本机网页对话标签 → OpenAI 兼容 API 中转 |
| [minimal-browser/ai-bridge-api.md](minimal-browser/ai-bridge-api.md) | AI Bridge — 外部接入 API 手册（地址 / 协议 / curl·SDK·Cursor） |
| [minimal-browser/ai-bridge-development-plan.md](minimal-browser/ai-bridge-development-plan.md) | AI Bridge — 分阶段开发计划（BR-0～BR-3） |
| [minimal-browser/ai-assistant-skills-upgrade-plan.md](minimal-browser/ai-assistant-skills-upgrade-plan.md) | AI 助手 · 技能模块升级 — 常用面板 + 国产/开源市场接入（SK-0～SK-4） |
| [minimal-browser/anti-bot-session-design.md](minimal-browser/anti-bot-session-design.md) | 反风控与会话稳定 — UA 对齐、休眠保护、登录助手抑制、按站清除 |
| [minimal-browser/anti-bot-session-development-plan.md](minimal-browser/anti-bot-session-development-plan.md) | 反风控与会话稳定 — 分阶段开发计划（AB-0～AB-4） |
| [minimal-browser/companion-protocol.md](minimal-browser/companion-protocol.md) | 登录助手 Companion — Bonjour / OTP 消息协议 |
| [minimal-browser/login-form-inline-design.md](minimal-browser/login-form-inline-design.md) | 登录表单内联助手 — 检测、系统密码、Recipe 与保存提示（V1.5） |
| [minimal-browser/login-form-inline-development-plan.md](minimal-browser/login-form-inline-development-plan.md) | 登录表单内联助手 — 分阶段开发计划（IF-0～IF-3） |
| [minimal-browser/insecure-https-design.md](minimal-browser/insecure-https-design.md) | 不安全 HTTPS（证书无效）继续访问 — 警告页与地址栏风险提示方案 |
| [minimal-browser/page-pack-design.md](minimal-browser/page-pack-design.md) | 页面插件（Page Pack）— Stylish + User JS 合一方案 |
| [minimal-browser/page-pack-development-plan.md](minimal-browser/page-pack-development-plan.md) | 页面插件 — 分阶段开发计划（PP-0～PP-MVP） |
| [minimal-browser/maps-overlay-calibration-design.md](minimal-browser/maps-overlay-calibration-design.md) | 地图叠加校准 — Google Maps 路网/POI 相对卫星图手动对齐 |
| [minimal-browser/maps-overlay-calibration-development-plan.md](minimal-browser/maps-overlay-calibration-development-plan.md) | 地图叠加校准 — 分阶段开发计划（MOC-0～MOC-5） |
| [minimal-browser/maps-overlay-calibration-earth-design.md](minimal-browser/maps-overlay-calibration-earth-design.md) | 地图叠加校准 — Google Earth Web 扩展方案与 MOC-E 开发计划 |
| [sbkit/text-input.md](sbkit/text-input.md) | SBKit 文本输入与编辑快捷键架构 |

## 构建命令

| 命令 | 说明 |
|------|------|
| `make` | 构建 SimpleWindow（默认 target） |
| `make run` | 构建并启动 SimpleWindow |
| `make browser` | 构建 MeoBrowser |
| `make run-browser` | 构建并启动 MeoBrowser |
| `make verify` | 检查两个 app 二进制与 Info.plist |
| `make stats` | 采样 SimpleWindow 内存占用 |
| `make stats-browser` | 采样 MeoBrowser 内存占用 |
| `make stats-all` | 依次采样两个应用 |
| `make clean` | 清理 `build/` |

## 相关代码

- 演示应用：`SimpleWindow/`（AppKit + XIB + Makefile）
- 最简浏览器：`SimpleBrowser/` 源码目录（产品名 **MeoBrowser**，AppKit + WKWebView + 多标签 + Launchpad 新标签页）
- Launchpad 新标签页：`SimpleBrowser/NewTab/`（快捷方式网格、持久化、编辑）
- 共享 UI 基础库：`SBKit/`（标准菜单、文本输入控件）
