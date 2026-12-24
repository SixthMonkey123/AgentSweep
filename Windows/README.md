# AgentSweep for Windows x64 · 候选版

解压到固定目录，保持 AgentSweep.cmd、AgentSweep.ps1、Workspace.ps1 和 agentsweep-core.exe 在一起。双击 AgentSweep.cmd。需要 Windows 10/11 x64、Windows PowerShell 5.1 和允许本地脚本的策略。关闭窗口后常驻托盘，右键退出。任务看板按应用接入，移动或删除前先停用回调。文件搜索可添加多个目录，双击结果在资源管理器定位。视频模式需要另装 FFmpeg。缓存统计只读，没有 Mac 版自动清理和历史图表。详见 WORKSPACE.md。

Extract all files together. Double-click AgentSweep.cmd on Windows 10/11 x64 with Windows PowerShell 5.1 and local scripts permitted. Closing hides the window. Quit via the tray. Disconnect agents before moving or uninstalling. Double-click a search result to reveal it. Install FFmpeg separately for video. Storage monitoring is read-only. No Windows cleanup or historical charts. See WORKSPACE.md.

从源码构建 / Build from source with Rust stable

    cargo build --release --locked --manifest-path Engine/Cargo.toml
    Copy-Item Engine/target/release/agentsweep-core.exe Windows/
    Windows\AgentSweep.cmd

本候选版在 Mac 交叉编译，未在 Windows 真机运行。Cross-compiled on Mac, pending Windows device validation.
