# Privacy / 隐私

常用应用占用统计覆盖微信、QQ、飞书、Chrome、Edge、WPS、网盘和影音工具等。总占用已包含识别出的缓存。新增目录仅统计文件元数据，不会把聊天记录、浏览器资料或工作文件加入清理列表。

Storage monitoring covers WeChat, QQ, Lark, Chrome, Edge, WPS and other common apps. Totals include recognized caches. New locations are measured using file metadata only. Chats, browser profiles and work files are excluded from cleanup.

深度清理在本机复核已知路径和近期访问记录，默认不选中，不调用外部模型。macOS 和 Windows 移入废纸篓/回收站的批次包含原始绝对路径清单（`restore.json`），请勿对外分享。

Deep review checks known paths and recent activity locally. No external model is called. Trash / Recycle Bin batches on macOS and Windows contain a private original-path manifest (`restore.json`).

No analytics, cloud sync, automatic model calls or automatic update service in PineJetty. Mac cache history, settings and recent Trash paths stay under ~/Library/Application Support/AgentSweep. Migration backups stay under the Backups subfolder until removed manually. Windows cache history (7 days) stays in `%LOCALAPPDATA%\PineJetty\history.json`, and optional manual Agent review bundles stay in `%USERPROFILE%\.agentsweep\handoff\latest-review.json`. Searches process files locally. Video mode runs a separately installed FFmpeg. No persistent search index. The system may cache thumbnails.

Only connecting an agent enables task collection. User-level JSON hook settings receive a command pointing at the installed helper. DeepSeek and enabled Codex monitoring read recent local session logs for lifecycle metadata. Disconnect to stop this check. Input may contain chat text, but the board stores only hashed identifiers, source, status, timestamps, working directory and explicitly reported file paths under ~/.agentsweep. Hook records may continue to update while the window or app is closed. Disconnect before uninstalling. Never attach state, private logs or configuration files to issues.

默认在本机工作。无遥测、云同步、自动模型调用和自动升级。Mac 缓存历史和设置保存在 ~/Library/Application Support/AgentSweep。Windows 的 7 天缓存历史保存在 `%LOCALAPPDATA%\PineJetty\history.json`，手动交接的 Agent 复核包保存在 `%USERPROFILE%\.agentsweep\handoff\latest-review.json`。文件搜索按需执行，不保留搜索索引。系统可能缓存缩略图。视频模式调用单独安装的 FFmpeg。

仅在逐项确认接入后才收集任务。回调写入用户级 JSON 设置，已启用的 Codex 和 DeepSeek 会只读检查近期本地会话日志中的状态信息。关闭接入即停止检查。输入可能含有正文，但 ~/.agentsweep 中仅保留来源、会话和轮次摘要 ID、时间、状态、工作目录及受支持工具报告的文件路径。窗口或应用关闭后，已安装的回调仍可更新记录。卸载前关闭接入，避免公开上传状态文件、日志或配置。

磁盘管理默认不开启模型。点击检测只查询本机 127.0.0.1:11434 的模型列表。每次同意后，向所选本机 Ollama 模型传递预览中的提示、分组或文件编号、目录数、同目录标记、副本数、副本名特征、写入记录有无、是否最新或冗余字节数。无路径、名称、哈希、正文或会话。只使用可信的本机服务，服务自身的日志和转发设置由用户管理。选择已连接的 Agent 时，仅在确认后复制提示至系统剪贴板，剪贴板可能跨设备同步。自行粘贴后由该 Agent 的服务方处理。

Disk Management uses no model by default. Discovery lists models on 127.0.0.1:11434. Per-request confirmation sends the preview to a selected Ollama model. It includes IDs, copy and directory counts, same-folder flags, redundant bytes and/or copy, recency and write flags. No paths, names, hashes, file content or conversations. Trust the local server and its logging and forwarding settings before use. Manual agent handoff only copies the preview to the system clipboard after consent. Clipboard sync may apply. Pasting into another agent subjects the text to that service’s policies.

## Codex CLI · macOS

选择 Codex 不会发出分析请求。逐次确认后，AgentSweep 将预览的提示交给本机 CLI，通过既有登录向 OpenAI 请求建议，可能消耗套餐或 API 额度。CLI 另附认证、模型、系统指令与运行环境信息（如临时工作目录和平台）。预览只展示应用提供的提示。AgentSweep 不读取密钥值，不把候选文件名、路径、哈希或正文交给 CLI。CLI 使用临时工作目录和只读模式，额外限制用户目录访问。临时请求、回复和数据库在正常结束或超时后移除。服务端数据处理遵循所用账户的条款。

On Mac, each direct call requires approval. The native Codex CLI sends the preview to OpenAI using its existing login and may incur usage charges. The CLI adds authentication, model, instruction and runtime context such as the temporary working directory and platform. The app preview covers the supplied prompt only. AgentSweep does not read secret values or supply candidate names, paths, hashes or file bodies. A child-process profile restricts access to home directories. Temporary request, reply and database files are removed on normal exit or timeout. Provider retention depends on your account.


## 商用授权申请 / Commercial license application

使用选择和 1 年期离线授权码仅保存在本地，验证（含到期日校验）不联网。点击「申请商用/转售授权」会打开系统浏览器。仅在用户主动提交申请时，官网私有台账才会保存所填的使用主体、商务联系方式（微信号/邮箱/电话，用于核验与报价）、授权用途、规模/备注（选填）、提交时间、条款版本（PJ-1.2）及随机请求编号。服务不会自动签发商用授权码，也不读取本地项目文件或设备编号。在许可方审批前，可凭申请回执中的撤销凭据随时撤销申请并删除记录。

The app stores your selection and 1-year license code locally and verifies signatures and expiry dates offline. Choosing to request a license opens your default browser. Only when you submit an inquiry does the website store your entity name, business contact (WeChat/email/phone for quoting), requested scope, optional note, timestamp, terms version (PJ-1.2), and random request ID in a private ledger. The server never auto-issues commercial codes and never reads local project files or device IDs. Pending applications may be withdrawn and deleted using the request ID on the registration page.


Windows 的应用路径设置保存在本机用户目录的 %LOCALAPPDATA%\PineJetty\app-paths.json，仅用于本地监控。

Windows stores manual app paths locally in %LOCALAPPDATA%\PineJetty\app-paths.json for monitoring.
