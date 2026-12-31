# 青松坞 PineJetty 1.5.5 for Windows x64

常用应用占用统计覆盖微信、QQ、飞书、Chrome、Edge、WPS、网盘和影音工具等。总占用已包含识别出的缓存。新增目录仅统计文件元数据，不会把聊天记录、浏览器资料或工作文件加入清理列表。

Storage monitoring covers WeChat, QQ, Lark, Chrome, Edge, WPS and other common apps. Totals include recognized caches. New locations are measured using file metadata only. Chats, browser profiles and work files are excluded from cleanup.

剪映专业版和 CapCut 可自动识别剪辑缓存、网页缓存、素材资源和日志，默认不统计草稿。新增目录仅监控，不参与常规清理。

Windows 在「缓存监控 → 应用路径」选择或输入应用名，浏览并保存实际缓存目录，即可替换该应用的默认监控范围。支持其他本地盘。剪映可选含 User Data 的目录、User Data 本身或单独的 Cache。点「恢复默认」回到自动查找。设置按用户保存在本机，停止监控后仍保留。

Jianying Pro and CapCut monitors detect editing caches, web caches, resource libraries and logs. Drafts are excluded by default. New locations are watch-only.

On Windows, use Storage → App paths. Select or type the app name, browse to a cache folder on a local drive and save to override its detected locations. For Jianying, choose the folder containing User Data, User Data itself or a specific Cache folder. Restore defaults resumes automatic discovery. Overrides persist locally even when monitoring is stopped.

- **Windows 深度清理优化**。移动文件前先保存恢复清单。若回收失败且原位置已有同名文件，保留两份文件并提示暂存目录。

- **Windows recovery improvements.** Deep review saves the restore manifest before moving files. If recycling fails and the original name is taken, both copies are kept and the staging folder is shown.

点击右上角「占用增长日志」可展开或收起消息列表，查看时间、应用、占用和 24 小时变化。小圆点表示有未读消息，最近 100 条记录保存在本机。

Select Storage activity in the upper right to show or hide the latest 100 local messages. Each entry shows the time, app, usage and 24-hour change. A dot marks unread activity.

缓存监控页会显示正在监控的项目数，并标记暂停项。

The cache monitor shows the active count and marks paused items.

Windows 点击「− 编辑」，连续点击各行的「×」，最后点一次「完成」。通过「恢复监控」重新加入应用，自选目录用「添加目录」重新加入。

On Windows, click − Edit, then × on multiple rows. Click Done once at the end. Use Restore monitoring for apps and Add folder for custom folders.

## 版本与许可 / Editions and licensing

个人非商用免费版最多同时监控 10 项。每个应用计 1 项，内置缓存路径不另计。每个自选目录另计 1 项。有效 PJ-1.2 付费授权可解锁 Pro 无限监控。超出名额的旧配置会暂停，移出监控不会删除文件。仅授权与监控注册调度模块以闭源二进制形式提供，其余客户端代码按 PJ-1.2 公开可查。

Free personal noncommercial use includes 10 monitors in total. Each app uses one slot including its built-in paths. Each custom folder uses another. A valid paid PJ-1.2 license enables unlimited Pro monitoring. Excess entries pause without losing settings or files. Only licensing and monitor registration and scheduling ship as proprietary binaries. The remaining client source is available under PJ-1.2.

本版本采用源码可见许可（`PJ-1.2`，非 OSI 标准开源许可）。**仅个人非商用免费**；一切商用、企业内部使用、分发、转售、嵌入集成与托管服务未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后粘贴 1 年期离线授权码即可验证。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.5.5/LICENSE)。

Source-available license (`PJ-1.2`, not OSI open source). **Personal noncommercial use is free only.** All commercial, enterprise, distribution, resale, embedding, and hosting uses require prior approval, payment, and a signed 1-year license code from [TidyDock Lab](https://www.tidydocklab.com/register/). Verify offline on either platform. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.5.5/LICENSE).

在缓存监控中点击「许可与授权」切换用途或粘贴 1 年期商用授权码。打开「关于与许可」查看条款。
Use License under Storage to change usage or paste a 1-year commercial license code. See About and license for details.

## 使用 / Usage

Windows 客户端与 macOS 版保持核心功能对等：

- **缓存监控与 7 天历史**：监控 WorkBuddy / WorkBuddy AI / Codex / Antigravity / DeepSeek / Claude / Cursor / Windsurf / VS Code 等常见缓存目录及内置浏览器分区（含离线 `CacheStorage`）。占用达到 3 GB、5 GB 或 24 小时内增长达到 500 MB 时标记提醒，历史样本持久化保存在 `%LOCALAPPDATA%\PineJetty\history.json`（保留 7 天并绘制趋势图）。
- **常规清理与深度复核（安全回收站）**：「常规清理…」支持勾选默认不选中的缓存目录，提示正在运行的应用，经确认后移入 Windows 回收站。「深度复核…」按 45 天筛选工具输出、日志、扩展包与快照（浏览器缓存不限时间），默认不勾选；恢复快照锁定为只读；离线资源与工具输出分别弹出独立确认；执行前二次核对文件指纹并写入 `restore.json` 还原清单，随后移入回收站。
- **磁盘管理（9 模式 + 4 维筛选 + 多选批量回收）**：默认扫描用户目录 `%USERPROFILE%`，支持切换本地盘符与自定义目录。完整支持 `名称与路径`、`完全重复`、`相似重复`、`相似图片`、`文档版本`、`相似视频`（需 FFmpeg）、`过程缓存`、`长期未用`（默认 45 天 / 10 MB，叠加本地与 Agent 打开痕迹保护）、`同期文件`。支持复选框多选、「仅看已选 / 建议分级 / 文件类别 / 文件后缀」4 维组合筛选、批量定位/复制路径/移入回收站，内置 **14 类核心父目录与数据库防误删护栏** 及重复组 **至少保留 1 份** 保护。
- **通用 Agent 深度复核（BYOK）**：支持对勾选的多项文件调用可选的 `inspect` 包内摘要提取，导出 `%USERPROFILE%\.agentsweep\handoff\latest-review.json`，并通过本机 Ollama、本机 CLI（`codex` / `claude` / `gemini`）或手动交接任意桌面 Agent（WorkBuddy / Antigravity / Cursor / Claude 桌面版）获取 JSON 裁决并标记 `[AI]` 前缀。不会自动删除任何文件。

The Windows client now achieves core feature parity with macOS:

- **Storage monitoring & 7-day history**: Tracks Agent and embedded browser caches (including `CacheStorage`), flags 3 GB / 5 GB / +500 MB (24h), and persists 7-day samples in `%LOCALAPPDATA%\PineJetty\history.json` with a trend bar chart.
- **Regular cleanup & interactive deep review**: Checkbox dialogs (default unchecked) move verified caches to the Windows Recycle Bin. Deep review locks recovery snapshots read-only, prompts separately for offline data and tool outputs, re-verifies stamps, writes `restore.json`, and moves batches safely to the Recycle Bin.
- **9-mode Disk Management, 4-way filters & multi-select**: Defaults to `%USERPROFILE%` with drive/volume picker and custom folders. Includes modes 0–8, composable filters (checked / tier / category / extension), bulk reveal/copy/Recycle Bin, 14 protected parent-folder guardrails, and duplicate-group retain-one enforcement.
- **Universal Agent batch review (BYOK)**: Exports `%USERPROFILE%\.agentsweep\handoff\latest-review.json` (with optional `inspect` package summaries) for local Ollama, local CLIs, or manual desktop Agent handoff, applying validated `[AI]` verdicts without auto-deletion.

安装与升级均先从托盘退出，解压后双击 `Install.cmd`。安装路径固定为 `%LOCALAPPDATA%\Programs\AgentSweep`，原安装器创建的桌面快捷方式更新为 `PineJetty`。遇到未知文件或更高版本会停止。便携使用时保留全部文件，双击 `PineJetty.cmd`。需要 Windows 10/11 x64、Windows PowerShell 5.1 和允许本地脚本的策略。

Quit from the tray. Run `Install.cmd` to install/update per-user, or launch `PineJetty.cmd` directly in portable mode on Windows 10/11 x64 with Windows PowerShell 5.1.

## 从源码构建 / Build from source

在仓库根目录使用 PowerShell 和 Rust stable。

Run from the repository root with PowerShell and Rust stable.

```powershell
cargo build --release --locked --manifest-path Engine/Cargo.toml
if ($LASTEXITCODE -ne 0) { throw "Rust build failed" }
$dest = New-Item -ItemType Directory -Path "dist/PineJetty-Windows-$([Guid]::NewGuid())" -Force
Copy-Item Windows/*.cmd,Windows/*.ps1,Windows/PineJetty.ico,Windows/build.txt,Windows/README.md -Destination $dest.FullName
Copy-Item LICENSE,NOTICE.md,PRIVACY.md,SECURITY.md,docs/WORKSPACE.md,Resources/LICENSES.txt,Resources/RustNotices.txt -Destination $dest.FullName
Copy-Item Runtime/pinejetty_license.dll,Runtime/LicenseNotices.txt -Destination $dest.FullName
Copy-Item Engine/target/release/agentsweep-core.exe -Destination $dest.FullName
& (Join-Path $dest.FullName 'PineJetty.cmd')
```

Windows PowerShell 5.1 语法与核心安全/筛选/历史/交接逻辑已通过 GitHub Actions `windows-latest` 自动验证；Windows 实体机桌面 GUI 点击与回收站交互仍建议做一次真机抽检。
Windows PowerShell 5.1 syntax and safety/filter/history/handoff logic are verified on GitHub Actions `windows-latest`; final WinForms desktop GUI & Recycle Bin click-through on physical Windows hardware is recommended.
