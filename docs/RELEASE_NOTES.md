# 青松坞 PineJetty 1.5.5 by TidyDock Lab

常用应用占用统计覆盖微信、QQ、飞书、Chrome、Edge、WPS、网盘和影音工具等。总占用已包含识别出的缓存。新增目录仅统计文件元数据，不会把聊天记录、浏览器资料或工作文件加入清理列表。 macOS 在「发现新应用」或「+」中选择应用。Windows 自动查找常用数据目录，数据迁到其他盘时可在「应用路径」选择实际数据目录。无权限或使用非标准目录时，统计可能不完整。

Storage monitoring covers WeChat, QQ, Lark, Chrome, Edge, WPS and other common apps. Totals include recognized caches. New locations are measured using file metadata only. Chats, browser profiles and work files are excluded from cleanup. On macOS, select an app in Discovered or use +. Windows checks standard locations automatically. Use App paths to select a relocated data directory. Access restrictions or nonstandard locations can limit the reported total.

- 剪映专业版和 CapCut 可自动识别剪辑缓存、网页缓存、素材资源和日志，默认不统计草稿。新增目录仅监控，不参与常规清理。
- Windows 在「缓存监控 → 应用路径」选择或输入应用名，浏览并保存实际缓存目录，即可替换该应用的默认监控范围。支持其他本地盘。剪映可选含 User Data 的目录、User Data 本身或单独的 Cache。点「恢复默认」回到自动查找。设置按用户保存在本机，停止监控后仍保留。
- macOS 界面升级为统一松绿视觉体系（侧栏环形容量仪表盘、安全分级占比彩条、可折叠 Agent 接入条、紧凑模式胶囊与单层滚动目录明细），保留原有三页结构与全部本地功能。
- Jianying Pro and CapCut monitors detect editing caches, web caches, resource libraries and logs. Drafts are excluded by default. New locations are watch-only.
- On Windows, use Storage → App paths. Select or type the app name, browse to a cache folder on a local drive and save to override its detected locations. For Jianying, choose the folder containing User Data, User Data itself or a specific Cache folder. Restore defaults resumes automatic discovery. Overrides persist locally even when monitoring is stopped.
- macOS adopts the unified pine-green visual theme (sidebar storage ring gauge, proportional tier bars, collapsible agent bar, compact mode pills and single-scroll folder details), keeping the three-tab layout and existing local features.

- **Windows 深度清理优化**。移动文件前先保存恢复清单。若回收失败且原位置已有同名文件，保留两份文件并提示暂存目录。

- **Windows recovery improvements.** Deep review saves the restore manifest before moving files. If recycling fails and the original name is taken, both copies are kept and the staging folder is shown.

## 安装与许可 / Installation and license

本版本沿用**源码可见许可 `PJ-1.2`（非 OSI 标准开源许可）**。**仅个人非商用免费**；任何企业内部办公、团队部署、个人接单、客户交付等商用用途，以及一切分发、转售、嵌入与托管服务，未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后签发 **1 年期** 离线授权码，双端离线验签并校验有效期。旧版 `PJ-1.1-r2` 免费回执不适用于 1.5.5。详见[使用许可](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.3/LICENSE)。

Source-available license **`PJ-1.2`** (NOT an OSI-approved open-source license). **Personal noncommercial use is free only.** All commercial, enterprise, freelance, distribution, resale, embedding, and hosting uses require prior approval, payment, and an official **1-year** `PJ-1.2` license code ([request license](https://www.tidydocklab.com/register/)). Both platforms verify RSA signatures and expiry dates offline. Legacy `PJ-1.1-r2` codes are not accepted on 1.5.5. See [terms](https://github.com/SixthMonkey123/PineJetty/blob/v1.3.3/LICENSE).

此前已授予的许可继续有效。从 AgentSweep 升级前先停用旧版回调并退出旧程序，安装 PineJetty 后重新接入。保留旧设置路径。macOS 15+ arm64 为临时签名，未经公证。Windows 10/11 x64 已通过自动化测试，尚未在 Windows 真机验证安装和界面。

Prior licenses remain unchanged. Disconnect callbacks and quit AgentSweep before installing PineJetty. Reconnect afterwards. The macOS arm64 build is ad hoc signed and not notarized. Windows x64 passed automated tests. The installer and UI have not been tested on Windows hardware.

[官网 / Website](https://www.tidydocklab.com/) · [许可与致谢 / Notices](../NOTICE.md)
