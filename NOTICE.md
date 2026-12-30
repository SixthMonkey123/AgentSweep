# PineJetty 1.3.0

Free personal noncommercial use includes 10 monitors in total. Each app uses one slot including its built-in paths. Each custom folder uses another. A valid paid PJ-1.2 license enables unlimited Pro monitoring. Excess entries pause without losing settings or files. Only licensing and monitor registration and scheduling ship as proprietary binaries. The remaining client source is available under PJ-1.2. See LicenseNotices.txt for the runtime dependencies.

青松坞 PineJetty by TidyDock Lab. Licensed by TidyDock Lab (SixthMonkey123) for the new material under PJ-1.2 (source-available, NOT OSI open source). Formerly AgentSweep.
Copyright (c) 2026 AgentSweep contributors. Changes in 1.2.0 tighten licensing to personal noncommercial free only; all commercial, enterprise, distribution, resale, embedding, and hosting uses require a separate paid 1-year PJ-1.2 license code with offline RSA verification and expiry checking. Prior rights remain intact: PineJetty v1.1.0 retains PJ-1.1-r2, AgentSweep v1.0.0 retains AGPL-3.0-only at https://github.com/SixthMonkey123/PineJetty/tree/e52d7f02c196db02ff3160c32370594c63534fb9, and MIT releases through v0.5.0 retain their terms. Upstream notices remain in LICENSES.txt and RustNotices.txt. Windows bundles also include LLVM-LICENSE.txt.

# Acknowledgments

Both upstream MIT notices are included in [Resources/LICENSES.txt](Resources/LICENSES.txt) and the Mac app.

- [CacheSweep by Görkem YILDIZ](https://github.com/Grkmyldz148/cachesweep/tree/95cbd57efb817e0728dd26045951459005e927e2) — Sources/FileActivityMonitor.swift adapts its FSEvents wrapper for main-queue callbacks.
- [agent-cleaner by funny-dog](https://github.com/funny-dog/agent-cleaner/tree/34b0ee55524190ba27dfd7684f4c06eb8f9ca63f) — Sources/CacheRules.swift and Targets.swift adapt the desktop cache table, nested-path deduplication and target locations.

Product names indicate compatibility. Neither upstream installer is executed.

## Shared helper

The helper uses walkdir and same-file for filesystem inspection, sha2 for duplicate candidates, image and image_hasher for perceptual comparison, zip and quick-xml for Office text and ruzstd for session decoding. Dependency notices are in Resources/RustNotices.txt. Separate FFmpeg installation required for video.

Protocols and design references include [Agent Companion](https://github.com/changexbc/agent-companion), [Work Pilot](https://github.com/bwtymdb/work-pilot) and [Czkawka](https://github.com/qarmin/czkawka). The helper implements its own adapters and grouping. No upstream app or hosted service is needed.
