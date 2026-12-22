# Privacy / 隐私

No telemetry, cloud sync, AI calls or update service. The Mac app uses FSEvents, reads local metadata, checks the current user's open paths with lsof before cleanup and locally hashes selected presentations for comparison.

Settings, custom paths, size history, notices and recent Trash paths live at ~/Library/Application Support/AgentSweep/state.json. Do not attach it to issues. Disable login launch and quit before removing this file to reset the app. Windows keeps paths in memory for the current session only.

应用无遥测、云同步或模型调用。文件检查在本机完成。配置文件可能包含路径，请勿上传。关闭自启并退出后可删除上述状态文件重置。Windows 预览仅在当前进程保存列表。
