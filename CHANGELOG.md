# [1.0.0](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v1.0.0) · 2026-12-28

- AgentSweep 1.0.0 作为整体按 GNU AGPL 第 3 版授权（AGPL-3.0-only）。v0.5.0 和此前按 MIT 发布的版本保留原授权。原代码及上游组件的许可与署名随包提供。
- macOS 应用菜单、菜单栏图标右键菜单，以及 Windows 缓存工具栏和托盘菜单新增「关于与许可」。可离线查看许可证，或打开该版本的源码。
- macOS 和 Windows 使用构建号 13。Windows 仍为只读预览，安装器会检查许可文件。保留原程序标识和已有设置路径。

The 1.0.0 release is licensed as a whole under AGPL-3.0-only. Earlier MIT releases retain their original terms. Both clients include license texts, credits and a source link. Windows remains a read-only preview. Both platforms use build 13.

# [0.5.0](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.5.0)

相比 v0.4.1，缓存监控按应用标出 3 GB 和 5 GB 两档占用，并提示近 24 小时内增长达到 500 MB 的应用。Mac 统计硬链接时只计一次。超过阈值不会触发深度清理。

- 新增「缓存监控 → 深度清理」。已知网页缓存不限时间，工具输出、旧日志、崩溃记录、旧扩展安装包及历史快照按 45 天筛选。长期未用筛选默认值由 30 天调至 45 天，保留已有设置。
- Mac 默认不勾选，移入废纸篓前重新检查文件变化和占用。离线资源和旧工具输出各自单独确认，历史快照只读。批次内的 `restore.json` 记录原路径。
- Windows 预览版支持只读复核与双击定位。修正了离线资源和编辑器备份的清理风险提示。

Since v0.4.1, Storage flags apps at 3 GB and 5 GB and highlights growth of 500 MB within 24 hours. macOS counts hard-linked files once. These thresholds never trigger deep cleanup.

- Deep review separates age-independent web caches from process files inactive for 45 days. Existing inactivity preferences are preserved.
- Mac requires explicit selection, rechecks changes and file use, and records original paths in Trash. Offline resources and tool output require separate consent. Recovery snapshots are read-only.
- Windows offers read-only review and double-click reveal. Offline resources and editor backups now carry clearer warnings.

# [0.4.1](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.4.1)

补齐 WorkBuddy 国内版、国际版和 Codex 内置浏览器的缓存统计。新增目录仅监控，不参与清理。修复了批量复核长文本时可能卡住的问题，并在重新打包时更新 macOS 校验值。

Storage monitoring now counts embedded browser caches in both WorkBuddy editions and Codex. Newly tracked folders are read-only. This patch also fixes stalled batch reviews with long inputs or replies and refreshes the macOS checksum on rebuild.

# [0.4.0](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.4.0) · Open-Source Local Edition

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

# [0.1.0-rc1](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.1.0-rc1) · Pre-release

First public candidate, versioned separately from the local prototype.

- Mac menu bar monitoring, growth alerts, history and Finder access.
- Slide grouping, saved-copy checks and Trash-only cleanup.
- English and Chinese UI, read-only community rules.
- Experimental Windows folder viewer.

首个开源候选版本。与本地原型分开编号，使用独立配置。
