# 任务和文件 · Tasks and files

## 使用

1. Mac 解压后双击 AgentSweep，选「安装并打开」。Windows 解压后双击 Install.cmd。后续升级重复相同步骤。顶部切换缓存、任务和文件。新功能默认不会接入任何 Agent。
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
| 完全重复 | 按大小、SHA-256 和逐字节核对，排除硬链接。仅定位或复制路径 |
| 相似图片 | JPEG、PNG、BMP、WebP。Δ 是指纹和平均颜色距离，越小越像 |
| 文档版本 | PPTX、DOCX 按文件名主干或文字相似度分组，text 为近似文字重合度。Δ 列出与基准不同的位置总数和前 10 个位置。PPT 按内部 slide 编号排序，Word 按非空段落。调整顺序可能造成后续位置都变化。未核对图片、样式、宏或嵌入内容 |
| 相似视频 | MP4、MOV、MKV、WebM、AVI、M4V。FFmpeg 采样前 60 秒，每秒一帧，采样数相差最多一帧且对应画面至少 80% 相近。音频、尾部不参与。相似组可能有误差 |
| 同期文件 | 从任务进入，仅按修改时间和目录匹配 |

图片、视频和文档的相似度仅用于人工复核。大目录建议先缩小范围。跳过项可能来自权限、格式、损坏或资源限制。所有搜索模式只读，无删除动作。

视频模式需要单独安装可信的 FFmpeg。Mac 支持 /opt/homebrew/bin、/usr/local/bin 或 ~/Library/Application Support/AgentSweep/Tools，Windows 可放在助手同目录或 Program Files/ffmpeg/bin。两端也会检查 PATH 的绝对目录。压缩包不包含 FFmpeg。

## English

Extract and open AgentSweep on Mac or Install.cmd on Windows. Repeat for in-place upgrades. Select **Tasks**, connect each source separately, review its command in the client and start a new session. Codex CLI supports /hooks. Click an enabled source again before moving or uninstalling the app. This removes the helper entries and that source's task records. Keep a backup of custom JSON settings. Hook integration stores an absolute executable path and reformats JSON. The table above lists configuration paths. DeepSeek reads recent local logs only with opt-in. Doubao supports storage monitoring only.

The board shows the latest turn per session. Ended means the turn stopped. Some prompts and failures have no distinct event. Running or waiting sessions go to Unconfirmed after 30 minutes of silence. Permission checks alone do not trigger an alert. The Mac Dock badge counts explicit requests. Enabled Codex monitoring also checks lifecycle metadata in recent local rollouts, sampling at most the first 1 MiB and last 2 MiB. Incomplete or long records can be missed. Return to the client to confirm. Writes lists explicit paths from supported file tools. Related files uses a time window and can include unrelated changes.

Choose **Files**, add folders, pick a mode and press Search. The first 1,000 matches are shown. Scans are local and read-only. Refine large searches. Image groups use perceptual similarity. Document groups use names or text overlap. Δ lists changed positions in slide XML order or nonempty paragraphs, excluding graphics and layout. Optional FFmpeg samples the first minute of video at one frame per second without audio. Install FFmpeg separately on PATH or beside the Windows helper. Compare candidates manually before making decisions.
