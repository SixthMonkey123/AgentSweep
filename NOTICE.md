# AgentSweep 1.0.0

Copyright (c) 2026 AgentSweep contributors
Maintained and published by [SixthMonkey123](https://github.com/SixthMonkey123).

Modified 2026-12-28. Added license viewers and source links to both clients, updated the Windows installer and changed the license of the combined release. AgentSweep 1.0.0 as a whole is free software under the GNU Affero General Public License, version 3 only (SPDX: AGPL-3.0-only). You may modify and redistribute it under those terms. It comes without warranty. See the accompanying LICENSE for the full terms.

[Corresponding source](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-source.tar.gz) · [Versioned tree](https://github.com/SixthMonkey123/AgentSweep/tree/v1.0.0)

The MIT grant on code published under MIT through v0.5.0 remains in force. Its original notice and the notices for the two directly adapted components are preserved in LICENSES.txt (Resources/LICENSES.txt in the repository). Dependency terms remain unchanged. RustNotices.txt lists Rust dependency licenses. Windows builds also include LLVM-LICENSE.txt.

本版整体按 GNU AGPL 第 3 版发布，可依据许可修改及再分发，不提供担保。历史版本中按 MIT 发布的代码保留原授权。原有署名、许可及第三方声明随包提供。源码包和安装包位于同一版本的下载页。

# Acknowledgments

Both upstream MIT notices are included in [Resources/LICENSES.txt](Resources/LICENSES.txt) and the Mac app.

- [CacheSweep by Görkem YILDIZ](https://github.com/Grkmyldz148/cachesweep/tree/95cbd57efb817e0728dd26045951459005e927e2) — Sources/FileActivityMonitor.swift adapts its FSEvents wrapper for main-queue callbacks.
- [agent-cleaner by funny-dog](https://github.com/funny-dog/agent-cleaner/tree/34b0ee55524190ba27dfd7684f4c06eb8f9ca63f) — Sources/CacheRules.swift and Targets.swift adapt the desktop cache table, nested-path deduplication and target locations.

Product names indicate compatibility. Neither upstream installer is executed.

## Shared helper

The helper uses walkdir and same-file for filesystem inspection, sha2 for duplicate candidates, image and image_hasher for perceptual comparison, zip and quick-xml for Office text and ruzstd for session decoding. Dependency notices are in Resources/RustNotices.txt. Separate FFmpeg installation required for video.

Protocols and design references include [Agent Companion](https://github.com/changexbc/agent-companion), [Work Pilot](https://github.com/bwtymdb/work-pilot) and [Czkawka](https://github.com/qarmin/czkawka). The helper implements its own adapters and grouping. No upstream app or hosted service is needed.
