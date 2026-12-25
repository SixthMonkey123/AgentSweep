# AgentSweep · Agent 缓存助手

**找出哪个 AI 应用正在占满硬盘，点进目录看清内容，再决定保留什么。**

[English](README.md) · [清理与恢复](SECURITY.md) · [贡献指南](CONTRIBUTING.md) · [变更记录](CHANGELOG.md)

在一次实际使用中，编辑一份约 383 MB 的 PPT 产生了 80 个临时素材目录和 70 份快照，合计约 54 GiB。AgentSweep 把这两类文件单独列出来，让你在空间用完之前发现异常。这是一次个案，每台电脑的占用和可释放空间都会不同。

**[旧版 0.1 下载](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.1.0-rc1)** · [Mac（Apple 芯片）](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/AgentSweep-0.1.0-rc1-macOS-arm64.zip) · [Windows 只读预览](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/AgentSweep-0.1.0-rc1-Windows-preview.zip) · [校验值](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/SHA256SUMS.txt)

## 0.4.0-rc6 本地构建

Mac 版常驻 Dock 和菜单栏，点击图标在当前桌面唤回。看板可按待处理、执行中、待核实和已结束筛选，并标明信息来源。启用 Codex 后也会只读核对近期本地会话状态。

顶部新增「任务看板」和「磁盘管理」。可按应用接入任务提醒，按目录搜索、查重复、比对相似图片、Office 文本和视频。完全重复按副本大小列出前三组，可用本机模型或手动交接。Mac 可在逐次同意后直接调用 Codex 辅助查找和复核。参见[后续计划](docs/ROADMAP.md)。Mac 需勾选并确认才会把所选副本移入废纸篓。详见[接入与功能边界](docs/WORKSPACE.md)。上方链接为旧版，当前本地包放在 dist。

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

- 默认关闭自动清理。可对内置应用单独开启，仅处理符合条件的普通桌面缓存和旧日志。
- PPT 素材按编辑会话和素材文件名清单分组，每组保护最近两份。不同文稿仍可能共享素材，确认正式文件已保存后再选择。
- 快照另行保护最近两份。处理较早快照时，须另选内容完全相同的正式稿。不同版本会跳过。PPT 不自动清理。
- 默认移到系统废纸篓。手动审查勾选「永久删除」并确认后无法恢复。自动清理只移到废纸篓。**监控占用、候选大小与实际释放量是三个不同的数值。** 清空废纸篓前请确认不再需要恢复。

[安全边界](SECURITY.md) · [隐私](PRIVACY.md) · [规则格式](Rules/README.md) · [MIT 许可证](LICENSE) · [上游致谢](NOTICE.md)

首个开源候选版本，尚未完成真实文件清理与恢复验证。项目独立维护，与所列应用厂商无隶属关系。
