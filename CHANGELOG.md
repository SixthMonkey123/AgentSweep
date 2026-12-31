# PineJetty 1.5.5 (build 34) · 常用应用缓存与存储

- 常用应用占用统计覆盖微信、QQ、飞书、Chrome、Edge、WPS、网盘和影音工具等。总占用已包含识别出的缓存。新增目录仅统计文件元数据，不会把聊天记录、浏览器资料或工作文件加入清理列表。
- macOS 在「发现新应用」或「+」中选择应用。Windows 自动查找常用数据目录，数据迁到其他盘时可在「应用路径」选择实际数据目录。无权限或使用非标准目录时，统计可能不完整。

# PineJetty 1.3.3 (build 26) · 应用缓存识别

- 剪映专业版和 CapCut 可自动识别剪辑缓存、网页缓存、素材资源和日志，默认不统计草稿。新增目录仅监控，不参与常规清理。
- Windows 支持跨盘指定应用监控目录、重启保留设置和恢复默认探测。
- macOS 界面升级为统一松绿视觉体系（环形容量仪表盘、安全分级占比彩条、紧凑模式胶囊与单层滚动目录明细），保留原有三页结构与全部本地功能。

- Jianying Pro and CapCut monitors detect editing caches, web caches, resource libraries and logs. Drafts are excluded by default. New locations are watch-only.
- Windows supports overriding app monitor folders across local drives with persistent settings and restore-defaults.
- macOS adopts the unified pine-green visual theme (storage ring gauge, proportional tier bars, compact mode pills and single-scroll folder details), preserving all three tabs and local capabilities.

# PineJetty 1.3.2 (build 25) · 2026-12-30

- **Windows 深度清理优化**。移动文件前先保存恢复清单。若回收失败且原位置已有同名文件，保留两份文件并提示暂存目录。

- **Windows recovery improvements.** Deep review saves the restore manifest before moving files. If recycling fails and the original name is taken, both copies are kept and the staging folder is shown.
