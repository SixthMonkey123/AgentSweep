# AgentSweep

**找出哪个 AI 应用正在占满硬盘，点进目录看清内容，再决定保留什么。**

[English](README.md) · [清理与恢复](SECURITY.md) · [贡献指南](CONTRIBUTING.md) · [变更记录](CHANGELOG.md)

在一次实际使用中，编辑一份约 383 MB 的 PPT 产生了 80 个临时素材目录和 70 份快照，合计约 54 GiB。AgentSweep 把这两类文件单独列出来，让你在空间用完之前发现异常。这是一次个案，每台电脑的占用和可释放空间都会不同。

## 1.0.0 · 关于与许可

由 [SixthMonkey123](https://github.com/SixthMonkey123) 维护发布。本版整体按 [GNU AGPL 第 3 版](LICENSE)（AGPL-3.0-only）授权，允许商用。分发本版二进制时，请按许可第 6 条提供对应源码。修改后若支持用户通过网络远程交互，须按第 13 条向这些用户显著提供免费取得该修改版对应源码的方式。

v0.5.0 及此前按 MIT 发布的代码继续适用原授权。[原始许可声明](Resources/LICENSES.txt)与[第三方说明](NOTICE.md)随包保留。macOS 在应用菜单或菜单栏图标右键菜单中打开「关于与许可」，Windows 在缓存监控工具栏或托盘菜单中打开。

**[最新开源版本 v1.0.0](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v1.0.0)** · [macOS arm64](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-macOS-arm64.zip) · [Windows x64 预览版](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-Windows-x64.zip) · [校验值](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/SHA256SUMS.txt) · [对应源码](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-source.tar.gz)

## 0.5.0 · 深度清理

进入「缓存监控 → 深度清理」，按需复核普通缓存、离线资源和超过 45 天的过程文件。Mac 需手动勾选确认，离线资源和工具输出各自单独确认，快照只读。Windows 只读复核。详见[恢复方法](docs/WORKSPACE.md)。

相比 v0.4.1，缓存监控按应用标出 3 GB 和 5 GB 两档占用，并提示近 24 小时内增长达到 500 MB 的应用。Mac 统计硬链接时只计一次。超过阈值不会触发深度清理。

## 0.4.0 开源本地版更新亮点

Mac 版常驻 Dock 和菜单栏，点击图标在当前桌面唤回。看板可按待处理、执行中、待核实和已结束筛选，并标明信息来源。启用 Codex 后也会只读核对近期本地会话状态。

- **过程缓存检测与三级删留建议**：覆盖各 Agent 过程目录、看板工作区过程缓存及任意目录扫描（`mode 6`），标注「建议可清 / 按需清理 / 建议保留」；内置 WorkBuddy / 浏览器精准瘦身规则与 **14 类核心父目录/记忆/数据库防误删护栏**。
- **默认全盘搜索与范围菜单**：默认扫描用户目录 `~`（自动跳过云盘、系统目录与开发依赖），可按需切换 `/Volumes/*` 外接卷宗或自定义目录。
- **长期未用文件提醒（`mode 8`）**：按自定义天数与体积阈值提醒长期未打开文件，同时叠加 macOS Spotlight 与 Agent 内置工具打开痕迹保护，降低误删风险。
- **完整多选与组合筛选**：支持批量复核、移入废纸篓（重复组内置至少留一份保护）、复制路径与访达多选定位；支持按「仅看已选 / 建议分级 / 文件类别 / 文件后缀」组合筛选。
- **通用 Agent 反向深度判断（BYOK 自带模型）**：支持通过 `~/.agentsweep/handoff/latest-review.json` 调用你自己的 Codex / Claude / Gemini CLI、本机 Ollama、桌面 Agent 交接回传或自定义 CLI 对文件做深度删留判断，并与本地规则初筛明确区分。
- **多维度对比**：完全重复、相似命名/版本号与改名同内容（`mode 7`）、ZIP/Office 文本摘要预览、相似图片与可选 FFmpeg 视频比对。参见[后续计划](docs/ROADMAP.md)与[接入与功能边界](docs/WORKSPACE.md)。

### 手动升级

- **Mac** 解压后双击 AgentSweep，选择「安装并打开」。先结束正在进行的操作。程序默认更新到 `~/Applications/AgentSweep.app`，已有系统级安装时沿用 `/Applications/AgentSweep.app`。请勿在访达里选「保留两者」。完成后可移除下载目录里的安装副本。
- **旧版合并** 首次迁移在 `~/Library/Application Support/AgentSweep/Backups/` 留存原设置。合并监控项和历史，已有自定义阈值优先，旧版自动清理需重新开启。安装验证通过后，原「Agent 缓存助手」移至废纸篓。请在设置中核对登录启动。
- **Windows** 从托盘退出，解压新版并双击 `Install.cmd`。之后使用桌面的 AgentSweep。原便携版若接入任务回调，请先断开并在安装后重新接入。不会自动删除便携目录。

## 如何使用

| 目标 | Mac 上的操作 |
| --- | --- |
| 查找异常增长 | 左侧选择应用，查看近 1 小时、24 小时变化和最多 7 天的趋势。从首次扫描开始积累。 |
| 找到缓存文件夹 | 单击目录所在行进入访达，右键可复制完整路径。 |
| 加入新的 Agent | 在发现菜单确认加入，或点左上角 ＋ 添加应用、目录。自选项目仅统计。 |
| 检查候选文件 | 保存并退出对应应用，点「审查清理项」逐项核对，勾选后确认。 |
| 恢复误移文件 | 从「设置与记录 → 恢复文件」打开废纸篓，能放回时使用访达的「放回」。 |

内置 WorkBuddy 国内版和国际版、豆包、Codex / ChatGPT、Antigravity 与 DeepSeek Harness。两个 WorkBuddy 共用的 PPT 路径仅统计一次。自动发现依赖应用名、标识和安装位置，无法覆盖全部工具。

## 安装

**Mac** 需要 macOS 15 或以上，安装含 macOS SDK 和 Swift 6 的 Xcode。解压源码，在项目根目录运行以下命令。另需稳定版 Rust，首次构建下载锁定的依赖，输出与当前 Mac 的 CPU 架构一致。

```sh
/bin/zsh build.zsh
open dist/AgentSweep.app
```

双击生成的 App，按上面的步骤安装。候选包为本地临时签名，尚未经 Apple 公证。界面跟随系统首选语言切换中文或英文。关窗后仍在菜单栏运行，右键可退出。登录自启可选。

**Windows** 提供[只读预览版](Windows/README.md)。双击 Install.cmd 安装，或在便携版目录用 AgentSweep.cmd 启动。可以扫描、手动添加目录、打开文件夹。尚未在 Windows 真机验证。

## 保护措施

默认每 10 分钟检查，目录活动会提前触发扫描。合计超过 10 GB、单应用一小时增长达到 5 GB 或剩余空间低于 50 GB 时提醒。提醒不会拦截写入。退出提醒依据应用进程状态，无法识别每次对话结束。

- “监控目录占用”仅合计匹配的目录。WorkBuddy 和 Codex 的内置浏览器分区也会计入，常规自动清理不处理新增的浏览器分区。Mac 可在深度清理中复核指定预览分区的离线资源。“符合清理规则”另行计算。
- 默认关闭自动清理。可对内置应用单独开启，仅处理符合条件的普通桌面缓存和旧日志。
- PPT 素材按编辑会话和素材文件名清单分组，每组保护最近两份。不同文稿仍可能共享素材，确认正式文件已保存后再选择。
- 快照另行保护最近两份。处理较早快照时，须另选内容完全相同的正式稿。不同版本会跳过。PPT 不自动清理。
- 默认移到系统废纸篓。手动审查勾选「永久删除」并确认后无法恢复。自动清理只移到废纸篓。**监控占用、候选大小与实际释放量是三个不同的数值。** 清空废纸篓前请确认不再需要恢复。

[安全边界](SECURITY.md) · [隐私](PRIVACY.md) · [规则格式](Rules/README.md) · [AGPL-3.0-only](LICENSE) · [上游致谢](NOTICE.md)

清理测试使用了隔离数据和模拟废纸篓，真实文件恢复及 Windows 真机体验仍需验证。项目独立维护，与所列应用厂商无隶属关系。
