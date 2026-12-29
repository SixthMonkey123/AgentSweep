# 青松坞 PineJetty 1.2.0 for Windows x64

本版本采用源码可见许可（`PJ-1.2`，非 OSI 标准开源许可）。**仅个人非商用免费**；一切商用、企业内部使用、分发、转售、嵌入集成与托管服务未经许可方知情审批与付费授权一律禁止。请前往[商用与转售授权申请页](https://www.tidydocklab.com/register/)提交申请，付款签约后粘贴 1 年期离线授权码即可验证。详见[使用许可](LICENSE)。

Source-available license (`PJ-1.2`, not OSI open source). **Personal noncommercial use is free only.** All commercial, enterprise, distribution, resale, embedding, and hosting uses require prior approval, payment, and a signed 1-year license code from [TidyDock Lab](https://www.tidydocklab.com/register/). Verify offline on either platform. See [terms](LICENSE).

在缓存监控中点击「许可与授权」切换用途或粘贴 1 年期商用授权码。打开「关于与许可」查看条款。
Use License under Storage to change usage or paste a 1-year commercial license code. See About and license for details.

## 使用 / Usage

缓存监控 → 深度复核。45 天筛选工具输出、日志和历史快照，网页缓存不限时间。只读，双击打开所在位置。手动移走离线资源可能影响离线使用，移走工具输出可能让旧对话丢失详情。占用达到 3 GB、5 GB 或同次运行中 24 小时内增长 500 MB 时标记。关闭程序后不保留 Windows 增长记录。

Storage → Deep review is read-only. Double-click to reveal. Usage warnings start at 3 GB and 5 GB or 500 MB growth within 24 hours of in-session observations.

安装与升级均先从托盘退出，解压后双击 Install.cmd。安装路径固定为 `%LOCALAPPDATA%\Programs\AgentSweep`，原安装器创建的桌面快捷方式更新为 PineJetty。遇到未知文件或更高版本会停止。旧便携版先断开已接入的任务回调，再切换到安装版并重新接入。便携目录由你自行保留或移走。

便携使用时保留全部文件，双击 PineJetty.cmd。需要 Windows 10/11 x64、Windows PowerShell 5.1 和允许本地脚本的策略。关闭窗口后常驻托盘，右键退出。任务看板按应用接入，移动或删除前先停用回调。磁盘管理可添加多个目录，完全重复支持按副本大小查看前三组及选中组复核，Codex 暂用手动交接，按提示选择本机 Ollama 模型或手动交接给 Agent。操作只读，双击结果在资源管理器定位。视频模式需要另装 FFmpeg。缓存统计只读，没有 Mac 版自动清理和历史图表。详见 WORKSPACE.md。

Quit from the tray. Run Install.cmd from each new download to update the same per-user location and desktop shortcut. Disconnect callbacks before changing from portable to installed mode. The installer leaves portable folders alone. For portable use, extract all files together and double-click PineJetty.cmd on Windows 10/11 x64 with Windows PowerShell 5.1 and local scripts permitted. Closing hides the window. Quit via the tray. Disconnect agents before moving or uninstalling. Disk Management ranks the top three groups by extra bytes. Codex handoff is manual. Use Disk Management for optional duplicate review with Ollama or manual handoff to a connected agent. Double-click a search result to reveal it. Install FFmpeg separately for video. Storage monitoring is read-only. No Windows cleanup or historical charts. See WORKSPACE.md.

统计范围为匹配目录，包含 WorkBuddy 和 Codex 内置浏览器的常规缓存及网页离线缓存（CacheStorage）。不代表应用总大小或可释放空间。

The viewer counts matching folders, including regular and offline browser caches in WorkBuddy and Codex. These sizes do not represent total app storage or reclaimable space.

## 从源码构建 / Build from source

在仓库根目录使用 PowerShell 和 Rust stable。以下命令将启动文件、引擎和许可材料复制到新建目录，避免修改源文件。

Run from the repository root with PowerShell and Rust stable. Stage the program, helper and notices in a new directory.

```powershell
cargo build --release --locked --manifest-path Engine/Cargo.toml
if ($LASTEXITCODE -ne 0) { throw "Rust build failed" }
$dest = New-Item -ItemType Directory -Path "dist/PineJetty-Windows-$([Guid]::NewGuid())" -Force
Copy-Item Windows/*.cmd,Windows/*.ps1,Windows/PineJetty.ico,Windows/build.txt,Windows/README.md -Destination $dest.FullName
Copy-Item LICENSE,NOTICE.md,PRIVACY.md,SECURITY.md,docs/WORKSPACE.md,Resources/LICENSES.txt,Resources/RustNotices.txt -Destination $dest.FullName
Copy-Item Engine/target/release/agentsweep-core.exe -Destination $dest.FullName
& (Join-Path $dest.FullName 'PineJetty.cmd')
```

Windows 真机界面和安装流程待验证。Windows desktop and installer validation on a physical device is pending.
