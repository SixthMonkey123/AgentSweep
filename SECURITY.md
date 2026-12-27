# Safety policy / 安全边界

## Standard cleanup eligibility

| Location | Protection | Auto Trash |
| --- | --- | --- |
| Compiled-in HTTP, bytecode, extension and graphics cache roots | Whole tree idle for at least 24 hours | Per-app opt-in |
| Top-level .log and .log.N files in built-in log roots | Age at least 7 days | Per-app opt-in |
| WorkBuddy numbered slide sessions | Hash-shaped folders and expected data.tmp/images layout, two newest per session and media-name set retained, 30-minute minimum age | Never |
| WorkBuddy PPTX snapshots | Two newest retained globally. One older snapshot at a time, SHA-256 must match its filename and a separately chosen saved file outside the temporary root | Never |
| Other monitored paths, custom rules and custom apps | Read-only | Never |

Automatic cleanup always uses macOS Trash. Manual review defaults to Trash. Selecting permanent deletion and confirming bypasses Trash and recovery. Windows has no cleanup action. Disk Management on Mac is separate from cache cleanup. It permits only user-confirmed, byte-verified copies to move to Trash and offers no permanent deletion. Built-in roots are recomputed from compiled defaults at cleanup. The app rechecks metadata, activity and open paths and skips changed candidates. The file inspection is a best-effort snapshot. It cannot provide an atomic lock against another process, detect every background task or prove that a document has been saved. Do not use cleanup on untrusted or concurrently modified directories. Media filenames are a grouping hint, not a document ID. The duplicate estimate is not a deletion criterion.

## Deep review / 深度清理

This separate macOS flow starts with an empty selection. Only listed browser caches and eligible process files can move to Trash. Web caches have no age threshold. Old tool results, logs, dumps and discarded extension packages require 45 days of inactivity. Review offline resources and tool results separately. Moving them may interrupt offline access or break links in older conversations. Snapshots in this view are protected. Windows is read-only.

深度清理不会自动执行或永久删除。45 天只用于筛选过程文件，网页缓存不限时间。移走离线资源可能影响离线使用，移走工具输出可能导致旧会话无法查看详情。时间戳不能证明文件无用。

## Recovery / 恢复

For Deep review, quit the affected app, find the corresponding AgentSweep-Review folder in Trash and use `restore.json` to map each relative path back to its original location. Keep both copies if the app has recreated a file.

深度清理的恢复方法是先退出对应应用，再在废纸篓中找到 AgentSweep-Review 批次，按 `restore.json` 中的 relative 和 original 逐项移回。原位置已有新文件时，请保留两份。

### Standard cleanup / 常规清理

Stop editing. Open Settings & history → Recovery to locate recently moved items. Use Finder’s Put Back where available. If Finder cannot put it back automatically, restore manually to the original path. Preserve both versions on conflicts. Items already removed from Trash cannot be recovered by this app. Back up important documents separately.

永久删除无法恢复。误移入废纸篓时，暂停编辑，在「设置与记录 → 恢复文件」定位废纸篓项目。优先选择「放回」，不可用时手动移回原路径。遇到重名请保留两份。助手无法恢复已清空的废纸篓。进程退出不代表文稿一定已保存，素材分组也无法确保不同文稿完全隔离。

## Reporting

For suspected data loss, stop automatic cleanup and keep Trash intact. Use the repository’s private vulnerability reporting feature if enabled. Otherwise open a public issue requesting private contact without posting details, personal paths, document names or logs. Include the OS, release, action and a reproduction using disposable files in the private report. The current release candidate is the supported branch.

## Direct review

Use only trusted native Codex installations. The Mac client runs a fixed executable with a temporary workspace, a separate process sandbox and a strict output schema. Normal user config, hooks and plugins are disabled. The CLI can read its existing default login and manage its installation ID. It cannot update login credentials here. If authentication needs renewal, use the official client separately. The reviewer does not fall back to an unrestricted process. A recommendation is never interpreted as a command or a selection.
