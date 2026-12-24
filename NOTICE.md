# Acknowledgments

Both upstream MIT notices are included in [Resources/LICENSES.txt](Resources/LICENSES.txt) and the Mac app.

- [CacheSweep by Görkem YILDIZ](https://github.com/Grkmyldz148/cachesweep/tree/95cbd57efb817e0728dd26045951459005e927e2) — Sources/FileActivityMonitor.swift adapts its FSEvents wrapper for main-queue callbacks.
- [agent-cleaner by funny-dog](https://github.com/funny-dog/agent-cleaner/tree/34b0ee55524190ba27dfd7684f4c06eb8f9ca63f) — Sources/CacheRules.swift and Targets.swift adapt the desktop cache table, nested-path deduplication and target locations.

Product names indicate compatibility. Neither upstream installer is executed.

## Shared helper

The helper uses walkdir and same-file for filesystem inspection, sha2 for duplicate candidates, image and image_hasher for perceptual comparison, zip and quick-xml for Office text and ruzstd for session decoding. Dependency notices are in Resources/RustNotices.txt. Separate FFmpeg installation required for video.

Protocols and design references include [Agent Companion](https://github.com/changexbc/agent-companion), [Work Pilot](https://github.com/bwtymdb/work-pilot) and [Czkawka](https://github.com/qarmin/czkawka). The helper implements its own adapters and grouping. No upstream app or hosted service is needed.
