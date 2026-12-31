# 任务和文件 · Tasks and files

常用应用占用统计覆盖微信、QQ、飞书、Chrome、Edge、WPS、网盘和影音工具等。总占用已包含识别出的缓存。新增目录仅统计文件元数据，不会把聊天记录、浏览器资料或工作文件加入清理列表。 macOS 在「发现新应用」或「+」中选择应用。Windows 自动查找常用数据目录，数据迁到其他盘时可在「应用路径」选择实际数据目录。无权限或使用非标准目录时，统计可能不完整。

Storage monitoring covers WeChat, QQ, Lark, Chrome, Edge, WPS and other common apps. Totals include recognized caches. New locations are measured using file metadata only. Chats, browser profiles and work files are excluded from cleanup. On macOS, select an app in Discovered or use +. Windows checks standard locations automatically. Use App paths to select a relocated data directory. Access restrictions or nonstandard locations can limit the reported total.

剪映专业版和 CapCut 可自动识别剪辑缓存、网页缓存、素材资源和日志，默认不统计草稿。新增目录仅监控，不参与常规清理。

Windows 在「缓存监控 → 应用路径」选择或输入应用名，浏览并保存实际缓存目录，即可替换该应用的默认监控范围。支持其他本地盘。剪映可选含 User Data 的目录、User Data 本身或单独的 Cache。点「恢复默认」回到自动查找。设置按用户保存在本机，停止监控后仍保留。

Jianying Pro and CapCut monitors detect editing caches, web caches, resource libraries and logs. Drafts are excluded by default. New locations are watch-only.

On Windows, use Storage → App paths. Select or type the app name, browse to a cache folder on a local drive and save to override its detected locations. For Jianying, choose the folder containing User Data, User Data itself or a specific Cache folder. Restore defaults resumes automatic discovery. Overrides persist locally even when monitoring is stopped.

## 占用增长日志 / Storage activity

- **占用提醒静默记录**。打开右上角的「占用增长日志」，按时间查看应用占用和增长提醒。收到新消息时，入口会显示一个小圆点。
- **最近 100 条记录保存在本机**。短时间内的同类提醒只记录一次，重新打开应用后仍能查看。
- **Mac 快速定位**。点击与应用关联的消息，直接查看对应的监控卡片。

- **Quiet storage alerts.** Open Storage activity in the upper right to see usage and growth alerts by time. A dot indicates unread messages.
- **Local history.** PineJetty keeps the latest 100 messages across restarts and suppresses repeated alerts during a cooldown.
- **Quick navigation on Mac.** Select an app message to open the corresponding monitor.

缓存监控页会显示正在监控的项目数，并标记暂停项。

The cache monitor shows the active count and marks paused items.

macOS 右键点击暂停项可选「优先监控」，重启后保留你的选择。

Mac 缓存监控中，点击「−」进入编辑模式，连续点击多张卡片的「×」即可逐个移出监控。每次点击立即生效，最后点一次「完成」。可通过「＋ → 恢复监控」重新加入。不会删除文件或断开任务回调。

Mac · Click − to edit the list, then click × on as many cards as needed. Each removal takes effect immediately. Click Done once at the end. Use + → Restore monitoring to bring monitors back. Files and task hooks stay intact.

Windows 点击「− 编辑」，连续点击各行的「×」，最后点一次「完成」。通过「恢复监控」重新加入应用，自选目录用「添加目录」重新加入。

On Windows, click − Edit, then × on multiple rows. Click Done once at the end. Use Restore monitoring for apps and Add folder for custom folders.

## 1.3.2 · 关于与许可 / About & licenses

个人非商用免费版最多同时监控 10 项。每个应用计 1 项，内置缓存路径不另计。每个自选目录另计 1 项。有效 PJ-1.2 付费授权可解锁 Pro 无限监控。超出名额的旧配置会暂停，移出监控不会删除文件。仅授权与监控注册调度模块以闭源二进制形式提供，其余客户端代码按 PJ-1.2 公开可查。

Free personal noncommercial use includes 10 monitors in total. Each app uses one slot including its built-in paths. Each custom folder uses another. A valid paid PJ-1.2 license enables unlimited Pro monitoring. Excess entries pause without losing settings or files. Only licensing and monitor registration and scheduling ship as proprietary binaries. The remaining client source is available under PJ-1.2.

macOS 应用菜单及菜单栏右键菜单、Windows 工具栏及托盘菜单都提供许可说明和源码入口。查看许可不需要联网。仅个人非商用可直接选用。任何商用、企业内部使用、分发与转售须先在官网提交申请，付款签约后粘贴 1 年期 `PJ-1.2` 商用授权码离线验证（含到期日校验）。

View license texts offline or open the versioned source from the macOS application or status menu, or the Windows toolbar or tray menu. Only personal noncommercial use is free; commercial, enterprise, distribution, and resale uses require a paid 1-year `PJ-1.2` license code verified offline.

## 深度清理

「缓存监控 → 深度清理」跨应用列出已知目录。3 GB 橙色、5 GB 红色，近 24 小时有可比记录且增长达到 500 MB 时也提示。大小只触发提醒。Mac 在常规刷新时更新候选列表，两次自动复核至少间隔 10 分钟，可随时手动重扫。

- 工具输出仅匹配 WorkBuddy 项目 tool-results 里的文本。旧日志、已弃用的扩展包、崩溃记录和历史快照也按 45 天筛选。综合创建、修改、访问时间与近期路径记录。系统时间戳未必完整。快照仅查看，移走工具输出可能影响旧会话详情。
- 浏览器缓存不限时间。离线资源限 WorkBuddy 预览分区及 Antigravity 的 hub-browser 分区内的 Service Worker/CacheStorage，可能影响离线访问并在联网后重新下载。模型、登录目录、数据库和工作区不作为深度清理目标。
- macOS 与 Windows 均默认无选中项。勾选后确认移入废纸篓/回收站。离线资源和工具输出各自单独确认，恢复快照锁定只读。执行前复查名单、文件状态和占用，并在批次内写入 `restore.json`（记录 `original` 和 `relative`）。恢复时退出应用，打开废纸篓/回收站中对应批次文件夹逐项移回；彻底清空前仍占空间。
- **Deep review** in Storage surfaces age-independent web caches and 45-day-old tool output, logs, dumps, obsolete extension packages and protected recovery files. Both macOS and Windows require explicit selection and confirmation, with separate consent for offline data and tool output, and write `restore.json` before moving items to Trash / Recycle Bin.

## 使用

1. Mac 解压后双击 PineJetty，选「安装并打开」。Windows 解压后双击 Install.cmd。后续升级重复相同步骤。顶部切换缓存监控、任务看板和磁盘管理。新功能默认不会接入任何 Agent。
2. 在任务看板点选要连接的来源，确认后再开一个会话。Codex 桌面端在设置中审核 Hooks，CLI 用 /hooks 检查并信任自己核对过的命令。其他应用可能需要重启或允许回调。按钮表示配置状态，第一条任务出现后才能确认实际收到事件。
3. 任务列表每约 4 秒更新，按来源和会话显示最近一轮，最多 256 条。明确要求你处理、本轮结束、失败和中断可触发提醒。权限检查超过 8 秒且未收到后续信号时标为授权结果未知，不催办。原应用仍负责审批。Mac 点击浮窗、Windows 点击托盘通知可回到看板。首次同步不补发，短暂的中间状态可能被合并。应用退出期间不弹窗。
4. “写入记录”来自部分成功回调里明确给出的本地文件路径，最多 24 个。命令行工具或未提供路径的客户端可能没有记录。“同期文件”按工作目录和本轮时间检索，可能包含其他任务的修改。请先核对范围。暂停 运行、检查权限或等待确认超过 30 分钟无信号会转到「待核实」。按需点击顶部分类过滤。Mac 的 Dock 角标仅统计明确待处理项，关闭窗口后仍可从 Dock 或菜单栏唤回。没有结束事件时，无法保证状态准确。Mac 遇到活跃、待确认、未知或读取异常时暂停新一轮自动清理。先核实，再移出未知项。
5. 再点已接入的应用，可以撤销本工具的回调并清除该来源的看板记录。**移动安装目录或卸载前先撤销接入，同路径升级可保留接入**，回调依赖安装路径。配置为用户级 JSON，保留其他用户项，重新排版。修改前请自行保存特殊设置。若文件是链接、JSON 无效或格式不兼容，先处理提示，不要覆盖已有配置。

| 来源 | 接入位置 | 覆盖范围 |
| --- | --- | --- |
| [Codex](https://developers.openai.com/codex/hooks/) | CODEX_HOME 或 ~/.codex 下的 hooks.json | CLI 和桌面各自信任设置生效后，接收提交、工具、权限、停止、中断和结束事件。启用 Codex 后还会只读核对 sessions 下近一天更新的主会话，文件头最多 1 MiB，末尾最多 2 MiB。仅提取元数据和轮次起止，超长或未写完的记录可能漏报。关闭 Codex 接入会一并停止核对。 |
| [WorkBuddy / WorkBuddy AI](https://github.com/changexbc/agent-companion) | ~/.workbuddy/settings.json 和 ~/.workbuddy-ai/settings.json | 两个开关独立。部分沙箱审批无回调，个别版本可能忽略 Hooks |
| [Antigravity](https://antigravity.google/docs/hooks/) | ~/.gemini/config/hooks.json | PreInvocation、Stop，区分主会话。单次模型响应不能代表任务结束 |
| [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness/blob/master/docs/architecture.zh.md) | DSH_HOME 或 ~/.dsh 下的 sessions | 按需只读解析近 24 小时有更新的本地 JSONL 或 Zstandard 日志。超过 16 MiB 或解压超过 64 MiB 跳过 |
| 豆包 | 仅保留缓存监控 | 尚无可靠的通用任务信号 |

## 检索边界

添加一个或多个目录，关键词可留空，按需扫描，空格分开多个条件。名称和路径支持子串和至少三个字符的顺序模糊匹配。按修改时间排序，分组时取最新成员作基准。结果上限 1,000 行，超过时缩小范围。单次匹配接近 20 万项会要求缩小范围。无常驻全文索引。显式选择的目录包含隐藏文件，跳过链接、已识别的云占位文件和本工具状态目录。请避免选择云盘根目录，第三方同步软件的占位标记不一定可识别。

| 模式 | 结果说明 |
| --- | --- |
| 完全重复 | 按大小、SHA-256 和逐字节核对，排除硬链接。可逐组复核、定位或复制路径 |
| 相似图片 | JPEG、PNG、BMP、WebP。Δ 是指纹和平均颜色距离，越小越像 |
| 文档版本 | PPTX、DOCX 按文件名主干或文字相似度分组，text 为近似文字重合度。Δ 列出与基准不同的位置总数和前 10 个位置。PPT 按内部 slide 编号排序，Word 按非空段落。调整顺序可能造成后续位置都变化。未核对图片、样式、宏或嵌入内容 |
| 相似视频 | MP4、MOV、MKV、WebM、AVI、M4V。FFmpeg 采样前 60 秒，每秒一帧，采样数相差最多一帧且对应画面至少 80% 相近。音频、尾部不参与。相似组可能有误差 |
| 同期文件 | 从任务进入，仅按修改时间和目录匹配 |

图片、视频和文档的相似度仅用于人工复核。大目录建议先缩小范围。跳过项可能来自权限、格式、损坏或资源限制。扫描本身不移动文件。

视频模式需要单独安装可信的 FFmpeg。Mac 支持 /opt/homebrew/bin、/usr/local/bin 或 ~/Library/Application Support/AgentSweep/Tools，Windows 可放在助手同目录或 Program Files/ffmpeg/bin。两端也会检查 PATH 的绝对目录。压缩包不包含 FFmpeg。

## English

Extract and open PineJetty on Mac or Install.cmd on Windows. Repeat for in-place upgrades. Select **Tasks**, connect each source separately, review its command in the client and start a new session. Codex CLI supports /hooks. Click an enabled source again before moving or uninstalling the app. This removes the helper entries and that source's task records. Keep a backup of custom JSON settings. Hook integration stores an absolute executable path and reformats JSON. The table above lists configuration paths. DeepSeek reads recent local logs only with opt-in. Doubao supports storage monitoring only.

The board shows the latest turn per session. Ended means the turn stopped. Some prompts and failures have no distinct event. Running or waiting sessions go to Unconfirmed after 30 minutes of silence. Permission checks alone do not trigger an alert. The Mac Dock badge counts explicit requests. Enabled Codex monitoring also checks lifecycle metadata in recent local rollouts, sampling at most the first 1 MiB and last 2 MiB. Incomplete or long records can be missed. Return to the client to confirm. Writes lists explicit paths from supported file tools. Related files uses a time window and can include unrelated changes.

Choose **Disk Management**, add folders, pick a mode and press Search. The first 1,000 matches are shown. Scans are local and read-only. Refine large searches. Image groups use perceptual similarity. Document groups use names or text overlap. Δ lists changed positions in slide XML order or nonempty paragraphs, excluding graphics and layout. Optional FFmpeg samples the first minute of video at one frame per second without audio. Install FFmpeg separately on PATH or beside the Windows helper. Compare candidates manually before making decisions.

## 重复文件复核 · Duplicate review

1. 选择「磁盘管理 → 完全重复」，添加需要检查的目录，点「开始查找」。Mac 可按看板中已记录的 Agent 写入路径过滤整组。记录可能不完整，路径命中不证明原件归属。
2. 点「智能查找」先看本地排序的前三组，再按需让模型推荐一组，也可直接点组内的「复核」。Windows 先选一行，再点「复核选中组」。Mac 选择「Codex · 直接调用」，核对 OpenAI 接收方、CLI 路径和提示后，点「同意本次发送给 OpenAI 并分析」。查找和组内复核分别授权。需要原生 Codex CLI 及其默认目录的既有文件登录，不导入密钥。超过 64 KiB 请缩小扫描范围，90 秒超时后可手动复核。两端也可点击「检测本机 Ollama」后选择已有模型，阅读接收方和完整提示，再决定是否运行。仅连接本机 127.0.0.1:11434，不下载模型。也可以选已接入的看板来源，确认复制后手动粘贴到对应客户端，将返回的 JSON 粘回。任务回调仅接收事件，没有对话调用权限。详见 PRIVACY.md。
3. 建议和理由仅供参考，模型不会替你勾选。Mac 核对每份的路径、时间和写入记录，勾选要移走的副本，核对清单，再确认移入废纸篓。每组至少保留一份。移动前再查文件身份、修改时间和字节。文件已变、无法确认保留副本或不支持废纸篓时跳过。不要同时修改文件。可在访达废纸篓中放回。相似图片、文档和视频只供比对。Windows 预览版只读，双击定位。
4. 只比较文件数据，不保证标签、扩展属性、文件引用或项目依赖相同。先确认文件没有被项目引用。移至废纸篓后不一定立即释放空间。

In Disk Management choose Exact and scan selected folders. Find with AI lists the three largest groups by extra bytes. On Mac choose Codex direct and approve the preview for each call to OpenAI. Requires the native CLI with an existing default file login. Prompts are limited to 64 KiB with a 90-second timeout. Review suggests a keeper. Choose an installed local Ollama model after discovery, inspect the prompt and approve each call. Alternatively copy the prompt manually to an enabled agent and paste its JSON reply. No automatic selections. On Mac verify paths, check individual copies, review the list and confirm the move to Trash. The app checks identity and bytes again and retains at least one copy. Use Finder to restore. Identical data does not establish identical metadata or project dependencies. Avoid concurrent edits. Windows review remains read-only.
