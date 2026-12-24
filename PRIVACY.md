# Privacy / 隐私

No analytics, cloud sync, automatic model calls or automatic update service in AgentSweep. Mac cache history, settings and recent Trash paths stay under ~/Library/Application Support/AgentSweep. Migration backups stay under the Backups subfolder until removed manually. Windows folder selections stay in memory. Searches process files locally. Video mode runs a separately installed FFmpeg. No persistent search index. The system may cache thumbnails.

Only connecting an agent enables task collection. User-level JSON hook settings receive a command pointing at the installed helper. DeepSeek and enabled Codex monitoring read recent local session logs for lifecycle metadata. Disconnect to stop this check. Input may contain chat text, but the board stores only hashed identifiers, source, status, timestamps, working directory and explicitly reported file paths under ~/.agentsweep. Hook records may continue to update while the window or app is closed. Disconnect before uninstalling. Never attach state, private logs or configuration files to issues.

仅在本机工作。无遥测、云同步、自动模型调用和自动升级。Mac 缓存历史和设置保存在 ~/Library/Application Support/AgentSweep。Windows 的目录选择仅在内存。文件搜索按需执行，不保留搜索索引。系统可能缓存缩略图。视频模式调用单独安装的 FFmpeg。

仅在逐项确认接入后才收集任务。回调写入用户级 JSON 设置，已启用的 Codex 和 DeepSeek 会只读检查近期本地会话日志中的状态信息。关闭接入即停止检查。输入可能含有正文，但 ~/.agentsweep 中仅保留来源、会话和轮次摘要 ID、时间、状态、工作目录及受支持工具报告的文件路径。窗口或应用关闭后，已安装的回调仍可更新记录。卸载前关闭接入，避免公开上传状态文件、日志或配置。

磁盘管理默认不开启模型。点击检测只查询本机 127.0.0.1:11434 的模型列表。每次同意后，向所选本机 Ollama 模型传递预览中的提示、分组或文件编号、副本名特征、写入记录有无、是否最新或冗余字节数。无路径、名称、哈希、正文或会话。只使用可信的本机服务，服务自身的日志和转发设置由用户管理。选择已连接的 Agent 时，仅在确认后复制提示至系统剪贴板，剪贴板可能跨设备同步。自行粘贴后由该 Agent 的服务方处理。

Disk Management uses no model by default. Discovery lists models on 127.0.0.1:11434. Per-request confirmation sends the preview to a selected Ollama model. It includes IDs, redundant bytes and/or copy, recency and write flags. No paths, names, hashes, file content or conversations. Trust the local server and its logging and forwarding settings before use. Manual agent handoff only copies the preview to the system clipboard after consent. Clipboard sync may apply. Pasting into another agent subjects the text to that service’s policies.
