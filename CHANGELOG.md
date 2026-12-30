# PineJetty 1.3.0 (build 23) · 2026-12-30

- **监控状态一目了然**。缓存监控页显示正在监控的项目数，暂停的项目也有清晰标记。
- **自选监控顺序**。在 macOS 上，右键点击暂停的项目，选择「优先监控」。重新打开应用后仍保留你的选择。
- **恢复监控更省事**。Mac 会保留已暂停的应用和目录设置，恢复时无需重新添加。

- **See monitor status at a glance.** Check the active count and spot paused items directly in the cache monitor.
- **Choose what to monitor first on macOS.** Right-click a paused item and choose “Monitor first”. PineJetty remembers your choice after you restart.
- **Resume with your settings intact.** On Mac, paused apps and folders keep their settings, so you can resume monitoring without adding them again.

# PineJetty 1.2.6 (build 22) · 2026-12-30

修复缓存监控移除一项后其余 × 暂时变灰的问题。点击「−」进入编辑模式，连续点击多张卡片的「×」即可逐个移出监控。每次点击立即生效，最后点一次「完成」。可通过「＋ → 恢复监控」重新加入。不会删除文件或断开任务回调。

Click − to edit the list, then click × on as many cards as needed. Each removal takes effect immediately. Click Done once at the end. Use + → Restore monitoring to bring monitors back. Files and task hooks stay intact.

Windows 点击「− 编辑」，连续点击各行的「×」，最后点一次「完成」。通过「恢复监控」重新加入应用，自选目录用「添加目录」重新加入。

On Windows, click − Edit, then × on multiple rows. Click Done once at the end. Use Restore monitoring for apps and Add folder for custom folders.

# PineJetty 1.2.5 (build 21) · 2026-12-30

Mac 缓存监控中，点击「−」进入编辑模式，点任意卡片右上角的「×」并确认即可停止监控。可以连续移除多项，点「完成」退出。通过「＋ → 恢复监控」重新加入。不会删除文件或断开任务回调。

In Storage on Mac, click − to edit the list. Click × in the top-right corner of any card and confirm. Remove more monitors or click Done. Use + → Restore monitoring to add them back. Files and task hooks stay intact.

Windows 在缓存监控页点击「− 编辑」，再点对应行的「×」并确认。点「完成」退出。通过「恢复监控」重新加入应用，自选目录用「添加目录」重新加入。

On Windows, click − Edit in Storage and use × on a row to stop monitoring the app or custom folder. Click Done to exit. Use Restore monitoring for apps and Add folder for custom folders.

# PineJetty 1.2.4 (build 20) · 2026-12-30

Mac 缓存监控中，选中应用或目录后点击左上角的「−」，也可以右键选择「停止监控」。内置项也能移除，重启后仍生效。通过「＋ → 恢复监控」重新加入。停止监控不会删除文件或断开任务回调。

In Storage on Mac, select an app or folder and click −, or right-click and choose Stop monitoring. Built-in monitors can also be removed. Use + → Restore monitoring to add them back. Changes survive restarts and leave files and task hooks intact.

Windows 可选中一行，点击「停止监控」移出该应用的全部监控目录，再从「恢复监控」选回。自选目录单独移除，可通过「添加目录」重新加入。

On Windows, select a row and click Stop monitoring to remove the app’s folders. Use Restore monitoring to bring it back. Custom folders are removed individually and can be added again with Add folder.

# 青松坞 PineJetty 1.2.3 by TidyDock Lab · 2026-12-30

把实测有效的日常缓存、历史更新包、过程备份与长期未用本地大模型清理规则直接内置进「审查清理项」与「深度清理」，继续适用源码可见许可 **`PJ-1.2`**（**仅个人非商用免费**，一切商用、企业内部使用、分发、转售、嵌入与托管须先在[授权申请页](https://www.tidydocklab.com/register/)申请并获取 1 年期离线授权码）：

- **深度清理新增三类可选项（`Engine/src/files/review.rs` & `Sources/DeepReview.swift` & `Windows/Workspace.ps1`）**：
  - `models`（45 天未用）：`Ollama`（`~/.ollama/models/blobs`）、`HuggingFace / Whisper`（`~/.cache/huggingface/hub`、`~/.cache/whisper`）大体积权重文件，清理前单独弹窗确认并提醒先退出 Ollama；
  - `updates`（不限时间，目录折叠，退出对应应用后可清）：`Doubao/update`、`Doubao/hot_fix`、`Codex/component_crx_cache`、`@deepseek-aidsh-desktop-updater`、`update_download`；
  - `backups`（7 天+，目录折叠为单条工作树/备份目录）：`WorkBuddy` `editor-sdk-backup`、`ppt-video-backup`、`workspace/sessions/*/modify_backup_v2` 以及 `Codex/worktrees`（保留 `changes-detail`/`file-history`/`file-tree-manifests` 锁定只读为 `recovery`），清理前单独弹窗确认；目录型快照不跟随符号链接并支持 pnpm 硬链接，避免大工作树触发 5 万项扫描上限。
- **扩展缓存与日志范围**：`logs` 筛选周期由 45 天缩短为 **7 天**；纳入 `Doubao/Profile *` 浏览器缓存、`Doubao/gecko_cache`、`ClipboardTemp`、`WorkBuddy` `cache`/`tmp`/`editor-sdk-static-cache`/`knowledge-upload-tmp` 与 `Codex` `cache`/`tmp`。
- **监控分类优化（`Targets.swift` & `FinderActions.swift`）**：将上述纯缓存目录升级为 `.cache` 可审查，补齐 Ollama 专属路径与「深度清理」引导提示（不再把 `~/.ollama/models` 误标为永远不可清的「建议保留」）。所有新增清理均默认不勾选、二次验指纹、写 `restore.json` 安全移入废纸篓/回收站。

Embeds proven cleanup rules directly into regular review and Deep review under **`PJ-1.2`**: adds `models` (45d unused Ollama/HuggingFace/Whisper blobs with separate consent), `updates` (all-age bundled Doubao/Codex/DeepSeek updaters gated on app quit), `backups` (7d+ bundled WorkBuddy `modify_backup_v2`/`editor-sdk-backup`/`ppt-video-backup` & Codex `worktrees` with separate consent and symlink-safe snapshots that prevent hitting the 50,000-item cap), 7-day log retention, expanded pure-cache roots (`.cache`), and Ollama guidance hints. Everything stays manual opt-in (default unchecked) with `restore.json` recovery.

[官网 / Website](https://www.tidydocklab.com/) · [历史授权 / Notices](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.3/NOTICE.md)

# [1.2.2](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.2.2) · 2026-12-30

修复应用改名/移动或来源客户端关闭提醒后漏提示的问题，继续适用源码可见许可 **`PJ-1.2`**（**仅个人非商用免费**，一切商用、企业内部使用、分发、转售、嵌入与托管须先在[授权申请页](https://www.tidydocklab.com/register/)申请并获取 1 年期离线授权码）：

- **自动修复失效回调路径（`repair_stale_hooks`）**：当已启用来源（WorkBuddy / WorkBuddy AI / Codex / Antigravity）的回调命令指向已不存在的旧应用路径时，`board` 刷新自动将其原子更新到当前 `agentsweep-core` 路径；用户主动删除的回调不会被擅自重新添加。
- **新增 WorkBuddy / WorkBuddy AI 本地只读兜底（`Engine/src/workbuddy.rs`）**：只读读取 `~/.workbuddy/workbuddy.db` 与 `~/.workbuddy-ai/workbuddy.db` 的 `sessions` 元数据（不读聊天正文、忽略仅因同步导致的 `updated_at` 变更），在回调失效或客户端静音时仍能同步状态与任务标题，并绝不覆盖活跃的等待/确认回调。
- **macOS 浮窗与通知增强**：增加多屏屏幕回退（`NSScreen.main ?? NSScreen.screens.first`）、提示音（`Glass`）、关闭按钮与边框、停留时长延至 10s/12s，并将新鲜通知窗口从 `60s` 放宽至 `180s`、纳入 `verify` 待核实告警与任务标题显示。

Fixes missed notifications after app rename/move or when Agent clients mute their own alerts under **`PJ-1.2`**: adds automatic stale hook path repair, read-only `workbuddy.db` fallback monitoring for WorkBuddy / WorkBuddy AI (metadata only, ignores sync-only `updated_at`), and hardened macOS floating toast alerts (screen fallback, sound cue, close button, 10s/12s duration, 180s freshness window, `verify` alerts, and task titles).

[官网 / Website](https://www.tidydocklab.com/) · [历史授权 / Notices](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.2/NOTICE.md)

# [1.2.1](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.2.1) · 2026-12-29

Windows 客户端与 macOS 核心能力全面对等（取消“只读预览”限制），继续适用源码可见许可 **`PJ-1.2`**（**仅个人非商用免费**，一切商用、企业内部使用、分发、转售、嵌入与托管须先在[授权申请页](https://www.tidydocklab.com/register/)申请并获取 1 年期离线授权码）：

- 新增 `Windows/Safety.ps1`（并登记进 `Install.ps1`）：14 类核心父目录/记忆/数据库防误删护栏、重复组至少保留 1 份保护、4 维组合筛选、原生 Windows 回收站 helper、`restore.json` + 异常逆序回滚深度清理批处理、7 天历史持久化与通用 BYOK Agent 交接包（`latest-review.json` + JSON 校验）。
- 升级 `PineJetty.ps1`：扩展主流 Agent 缓存根路径、7 天趋势柱状图、1h/24h 增量提示与常规缓存清理弹窗（默认不勾选、运行中应用预警、安全移入回收站）。
- 升级 `Workspace.ps1`：补齐全部 9 种扫描模式（`0–8`）、默认 `%USERPROFILE%` + 盘符切换、长期未用天数/MB 阈值、复选框多选批量回收、`inspect` 包内摘要 + Ollama/CLI/手动交接通用复核、交互式安全深度复核（恢复快照锁定只读，离线资源/工具输出分别二次确认）及任务标题列兼容。
- `Tests/Review.ps1` 新增完整安全测试套件并经 GitHub Actions `windows-latest` PowerShell 5.1 实测通过；Windows 实体机桌面点击与回收站还原体验仍建议真机抽检。

Windows client now reaches core feature parity with macOS under **`PJ-1.2`** (**personal noncommercial use is free only**; commercial, enterprise, distribution, resale, embedding, and hosting uses require a paid 1-year license code from [TidyDock Lab](https://www.tidydocklab.com/register/)). Adds `Windows/Safety.ps1`, 9 scan modes (0–8), 4-way composable filters, multi-select Recycle Bin cleanup, 14 protected parent-folder guardrails, 7-day persistent storage history, interactive deep review with `restore.json`, and universal BYOK Agent review. PowerShell 5.1 syntax & unit tests pass on GitHub Actions `windows-latest`; physical Windows desktop click-through is recommended.

[官网 / Website](https://www.tidydocklab.com/) · [历史授权 / Notices](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.1/NOTICE.md)

# [1.2.0](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.2.0) · 2026-12-29

本版本升级为**源码可见许可 `PJ-1.2`（非 OSI 标准开源许可）**。**仅个人非商用免费**；任何企业内部使用、团队部署、个人接单、付费客户交付等商用用途，以及一切分发、转售、OEM 嵌入与托管服务，未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后签发 **1 年期** 离线授权码，macOS 与 Windows 双端支持离线验签与到期日校验。旧版 `PJ-1.1-r2` 免费回执不再适用于 1.2.0。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.0/LICENSE)。

Source-available license **`PJ-1.2`** (NOT an OSI-approved open-source license). **Personal noncommercial use is free only.** All commercial, enterprise, freelance, distribution, resale, embedding, and hosting uses require prior approval, payment, and an official **1-year** `PJ-1.2` license code from TidyDock Lab ([request license](https://www.tidydocklab.com/register/)). Both macOS and Windows verify signatures and expiry dates offline. Legacy `PJ-1.1-r2` codes are not accepted on 1.2.0. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.0/LICENSE).

历史版本授权保持不变（`v1.1.0`：`PJ-1.1-r2`；`v1.0.0`：`AGPL-3.0-only`；`v0.5.0` 及此前：`MIT`）。macOS 15+ arm64 为临时签名，未经公证。Windows 10/11 x64 为只读预览，安装和界面尚未在 Windows 真机验证。

[官网 / Website](https://www.tidydocklab.com/) · [历史授权 / Notices](https://github.com/SixthMonkey123/PineJetty/blob/v1.2.0/NOTICE.md)

# [1.1.0](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.1.0) · 2026-12-29

个人非商用免费。企业内部办公、个人接单等商用请先[免费登记](https://www.tidydocklab.com/register/)。按主体和用途登记一次，在两端粘贴回执码即可离线验证。分发、转售、嵌入与托管按相应用途登记后免费授权。修改版须向使用者免费提供对应源码。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.1.0/LICENSE)。

Personal noncommercial use is free. [Register free](https://www.tidydocklab.com/register/) before business use, including internal work. Paste the signed code on either platform to verify offline. Distribution, resale, embedding and hosting are free after registration for those purposes. Provide users of modified versions with free access to the corresponding source. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.1.0/LICENSE).

本版源代码可查阅。历史版本保留原许可。先停用旧版回调并退出 AgentSweep，再安装 PineJetty 并重新接入。保留旧设置路径。macOS 15+ arm64 为临时签名，未经公证。Windows 10/11 x64 为只读预览，完整解压后使用 Install.cmd 或 PineJetty.cmd，安装和界面尚未在 Windows 真机验证。

Prior licenses remain unchanged. Disconnect callbacks and quit AgentSweep before installing PineJetty. Reconnect afterwards. The macOS arm64 build is ad hoc signed and not notarized. Windows x64 is a read-only preview. The installer and UI have not been tested on Windows hardware.

[官网 / Website](https://www.tidydocklab.com/) · [历史授权 / Notices](https://github.com/SixthMonkey123/PineJetty/blob/v1.1.0/NOTICE.md)

# [1.0.0](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.0.0) · 2026-12-28

- AgentSweep 1.0.0 作为整体按 GNU AGPL 第 3 版授权（AGPL-3.0-only）。v0.5.0 和此前按 MIT 发布的版本保留原授权。原代码及上游组件的许可与署名随包提供。
- macOS 应用菜单、菜单栏图标右键菜单，以及 Windows 缓存工具栏和托盘菜单新增「关于与许可」。可离线查看许可证，或打开该版本的源码。
- macOS 和 Windows 使用构建号 13。Windows 仍为只读预览，安装器会检查许可文件。保留原程序标识和已有设置路径。

The 1.0.0 release is licensed as a whole under AGPL-3.0-only. Earlier MIT releases retain their original terms. Both clients include license texts, credits and a source link. Windows remains a read-only preview. Both platforms use build 13.

# [0.5.0](https://github.com/SixthMonkey123/PineJetty/releases/tag/v0.5.0)

相比 v0.4.1，缓存监控按应用标出 3 GB 和 5 GB 两档占用，并提示近 24 小时内增长达到 500 MB 的应用。Mac 统计硬链接时只计一次。超过阈值不会触发深度清理。

- 新增「缓存监控 → 深度清理」。已知网页缓存不限时间，工具输出、旧日志、崩溃记录、旧扩展安装包及历史快照按 45 天筛选。长期未用筛选默认值由 30 天调至 45 天，保留已有设置。
- Mac 默认不勾选，移入废纸篓前重新检查文件变化和占用。离线资源和旧工具输出各自单独确认，历史快照只读。批次内的 `restore.json` 记录原路径。
- Windows 预览版支持只读复核与双击定位。修正了离线资源和编辑器备份的清理风险提示。

Since v0.4.1, Storage flags apps at 3 GB and 5 GB and highlights growth of 500 MB within 24 hours. macOS counts hard-linked files once. These thresholds never trigger deep cleanup.

- Deep review separates age-independent web caches from process files inactive for 45 days. Existing inactivity preferences are preserved.
- Mac requires explicit selection, rechecks changes and file use, and records original paths in Trash. Offline resources and tool output require separate consent. Recovery snapshots are read-only.
- Windows offers read-only review and double-click reveal. Offline resources and editor backups now carry clearer warnings.

# [0.4.1](https://github.com/SixthMonkey123/PineJetty/releases/tag/v0.4.1)

补齐 WorkBuddy 国内版、国际版和 Codex 内置浏览器的缓存统计。新增目录仅监控，不参与清理。修复了批量复核长文本时可能卡住的问题，并在重新打包时更新 macOS 校验值。

Storage monitoring now counts embedded browser caches in both WorkBuddy editions and Codex. Newly tracked folders are read-only. This patch also fixes stalled batch reviews with long inputs or replies and refreshes the macOS checksum on rebuild.

# [0.4.0](https://github.com/SixthMonkey123/PineJetty/releases/tag/v0.4.0) · Open-Source Local Edition

First full local open-source release combining Storage monitoring, Task board, and Disk Management (without remote relay or cloud services).

- Process cache detection across built-in Agents, workspace caches, and arbitrary folders (`mode 6`) with 3-tier guidance (**Safe / Caution / Keep**).
- Default full-disk search (`~`) with smart exclusions, mounted-volume selector, and `mode 7` similar-name/version duplicate detection with ZIP/Office previews.
- Stale unopened file alerts and `mode 8` scan protected by both macOS Spotlight metadata and built-in Agent tool-open trace checks.
- Full multi-select parity (bulk review, Trash move keeping at least one copy per duplicate group, copy paths, Finder multi-reveal) and composable filters (selected / tier / category / extension).
- Universal Agent reverse-call deep judgment (BYOK: Codex / Claude / Gemini CLI, local Ollama, desktop Agent handoff with auto-watch return, or custom CLI).
- Surgical WorkBuddy/browser cache cleanup rules and 14 protected parent-folder/memory/database guardrails.
- Scrubbed legacy bundle identifier to `org.agentsweep.legacy.AgentCacheAssistant`.

首个完整单机开源正式版（汇总缓存监控、任务看板与磁盘管理全部本地能力）：过程缓存检测与三级删留建议、默认全盘搜索、长期未用提醒（含 Spotlight 与 Agent 工具打开痕迹保护）、完整多选与组合筛选、通用 Agent 反向深度判断（BYOK），以及 WorkBuddy/浏览器精准瘦身与 14 类核心目录防误删护栏。

# 0.4.0-rc6 · local candidate

- Mac 支持逐次授权 Codex CLI 直接查找和复核已验证的重复文件。两端增加副本大小排序、跨目录线索与建议格式检查。Windows 保留手动交接。
- Mac adds opt-in direct Codex review. Both clients show ranked groups, folder counts and stricter reply validation. Windows keeps manual handoff.

# 0.4.0-rc5 · local candidate

- 原生窗口按钮与导航栏对齐。两端入口统一为「磁盘管理」。完全重复可选模型查找、复核。Mac 可手动勾选并确认移入废纸篓，Windows 保持只读。
- Aligned native Mac title bar and navigation. Disk Management supports optional local model advice and manual agent handoff. Mac rechecks selected copies before moving them to Trash.

# 0.4.0-rc4 · local candidate

- macOS keeps the navigation bar fixed when switching among Storage, Tasks and Files. Empty states fill only the space below the page controls.
- Mac 版修复页面切换时导航栏偏移、顶部遮挡和搜索页大块空白。Windows 沿用原生标签页布局，本次只更新安装包版本。

# 0.4.0-rc3 · local candidate

- Flat icon, Mac Dock presence, current desktop reopening and attention badge.
- Task filters, signal provenance, approval expiry and stop reason handling on both platforms.
- Enabled Codex monitoring also checks local turn boundaries. No third-party login.
- 双端更新扁平图标和任务分类，Mac 支持 Dock 唤回，已接入的 Codex 会在本机核对轮次。

# 0.4.0-rc2 · local candidate

- New robot icon, single-instance launch and in-place updates on both platforms.
- Mac backs up and merges legacy monitors and history. Manual permanent deletion requires confirmation. Automatic cleanup stays Trash-only.
- 新图标、单实例启动和原位升级。Mac 合并旧版设置和历史，恢复手动永久删除选项，默认移至废纸篓。

# 0.4.0-rc1 · local candidate

- 0.2 · Opt-in task board, local notifications and lifecycle hooks / 任务看板与提醒
- 0.3 · Multi-folder search, duplicate files and image matching / 本地搜索、重复与相似图片
- 0.4 · Office text versions, sampled videos and task-related files / 文稿、视频和任务文件关联
- macOS 15+ arm64 and Windows x64 preview. FFmpeg optional. See [setup and limitations](docs/WORKSPACE.md).

# [0.1.0-rc1](https://github.com/SixthMonkey123/PineJetty/releases/tag/v0.1.0-rc1) · Pre-release

First public candidate, versioned separately from the local prototype.

- Mac menu bar monitoring, growth alerts, history and Finder access.
- Slide grouping, saved-copy checks and Trash-only cleanup.
- English and Chinese UI, read-only community rules.
- Experimental Windows folder viewer.

首个开源候选版本。与本地原型分开编号，使用独立配置。
