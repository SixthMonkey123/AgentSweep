# 青松坞 PineJetty

Storage monitoring covers WeChat, QQ, Lark, Chrome, Edge, WPS and other common apps. Totals include recognized caches. New locations are measured using file metadata only. Chats, browser profiles and work files are excluded from cleanup. On macOS, select an app in Discovered or use +. Windows checks standard locations automatically. Use App paths to select a relocated data directory. Access restrictions or nonstandard locations can limit the reported total.

Jianying Pro and CapCut monitors detect editing caches, web caches, resource libraries and logs. Drafts are excluded by default. New locations are watch-only.

On Windows, use Storage → App paths. Select or type the app name, browse to a cache folder on a local drive and save to override its detected locations. For Jianying, choose the folder containing User Data, User Data itself or a specific Cache folder. Restore defaults resumes automatic discovery. Overrides persist locally even when monitoring is stopped.

**See which AI app is filling your disk, open the folder, then decide what to keep.**

[简体中文](README.zh-CN.md) · [Safety](SECURITY.md) · [Contribute a rule](CONTRIBUTING.md) · [Release notes](CHANGELOG.md)

PineJetty is a local macOS and Windows desktop utility. It monitors folders used by WorkBuddy CN and Global, Doubao, Codex / ChatGPT, Antigravity and DeepSeek Harness. Add apps or folders without granting cleanup access. Both macOS and Windows include the task board, 9-mode disk manager, 4-way filters, safe Recycle Bin/Trash cleanup, 7-day storage history, and universal BYOK Agent review.

## PineJetty 1.5.5

- **Windows recovery improvements.** Deep review saves the restore manifest before moving files. If recycling fails and the original name is taken, both copies are kept and the staging folder is shown.
- **Quiet storage alerts.** Open Storage activity in the upper right to see usage and growth alerts by time. A dot indicates unread messages.
- **Local history.** PineJetty keeps the latest 100 messages across restarts and suppresses repeated alerts during a cooldown.
- **Quick navigation on Mac.** Select an app message to open the corresponding monitor.

### Edit monitors

Mac · Click − to edit the list, then click × on as many cards as needed. Each removal takes effect immediately. Click Done once at the end. Use + → Restore monitoring to bring monitors back. Files and task hooks stay intact.

### Editions and licensing

Free personal noncommercial use includes 10 monitors in total. Each app uses one slot including its built-in paths. Each custom folder uses another. A valid paid PJ-1.2 license enables unlimited Pro monitoring. Excess entries pause without losing settings or files. Only licensing and monitor registration and scheduling ship as proprietary binaries. The remaining client source is available under PJ-1.2.

Source-available license (`PJ-1.2` — **NOT** an OSI-approved open-source license). **Personal noncommercial use is free.** ALL commercial use — including company-internal work, R&D, employment, freelance/paid projects, paid courses, and client deliverables — and ALL redistribution, resale, OEM/product embedding, and hosted/SaaS offerings are **strictly prohibited without prior approval, payment, and an official 1-year `PJ-1.2` license code** from TidyDock Lab. [Request a commercial license](https://www.tidydocklab.com/register/), then paste the issued code on macOS or Windows to verify offline. See [terms](LICENSE).

[TidyDock Lab](https://www.tidydocklab.com/) · [Downloads / 下载](https://github.com/SixthMonkey123/PineJetty/releases/tag/v1.5.5) · [Notices](NOTICE.md)

Disconnect hooks and quit AgentSweep before upgrading. Reconnect them in PineJetty. The existing settings directory is preserved. Run one copy at a time.

## Cache alerts and deep review

Storage → Deep review separates rebuildable caches, offline data and 45-day-old process files. Both macOS and Windows require explicit selection and confirmation, show separate warnings for offline data and tool output, lock recovery snapshots read-only, re-verify fingerprints, and record `restore.json` before moving items to Trash / Recycle Bin. See [restoration](docs/WORKSPACE.md).

Storage flags apps at 3 GB and 5 GB and highlights growth of 500 MB within 24 hours. macOS counts hard-linked files once. These thresholds never trigger deep cleanup.

## Task board and disk management

The Mac app stays in the Dock and menu bar. Click to reopen on the active desktop. Filter tasks by status and check each signal source. Connected Codex monitoring also reads recent local session metadata.

- **Process cache detection & 3-tier guidance**: Detects per-Agent process caches, workspace caches, and arbitrary directories (`mode 6`), tagging entries as **Safe**, **Caution**, or **Keep** alongside surgical WorkBuddy/browser cache rules and **14 protected parent-folder/memory/database guardrails**.
- **Default full-disk search with volume picker**: Scans `~` by default with smart exclusions (cloud drives, system paths, build dependencies) or switches to any mounted volume/folder.
- **Stale unopened file alerts (`mode 8`)**: Tracks files untouched past a configurable threshold (default 45 days) while protecting files recently opened by macOS Spotlight or built-in Agent tools.
- **Multi-select parity & composable filtering**: Bulk review, Trash move (keeping at least one copy per duplicate group), path copy, and reveal in Finder, combined with filters for selected items, tier, file category, and extension.
- **Universal Agent reverse-call deep judgment (BYOK)**: Export structured review bundles (`~/.agentsweep/handoff/latest-review.json`) to Codex / Claude / Gemini CLI, local Ollama, desktop Agents (manual handoff with auto-watch return), or a custom CLI — clearly distinguishing AI verdicts from local rules.
- **Disk Management comparisons**: Exact copies, similar names/versions (`mode 7`), ZIP/Office text previews, similar images, and optional FFmpeg video comparison. [Roadmap](docs/ROADMAP.md) · [Setup and limits](docs/WORKSPACE.md).

## Why this exists

One 383 MB presentation generated 80 temporary editing directories and 70 PPTX snapshots on a single Mac. Together they occupied about 54 GiB. This observation motivated separate reporting for slide assets and recovery files. It is not an estimate of how much space you will recover.

| You want to… | In the Mac app |
| --- | --- |
| Find a sudden increase | Pick an agent and compare the 1-hour and 24-hour changes. History starts at the first scan. |
| Check the actual files | Click a folder row to open it in Finder, or right-click to copy its path. |
| Monitor a new tool | Accept a discovered app or click **+**. Custom paths are read-only. |
| Review before moving anything | Quit the relevant app, choose **Review items**, select entries and confirm. |
| Recover a moved item | Open **Settings & history → Recovery**, then use Finder’s Put Back if available. |

## Build locally

**macOS 15+**, Xcode with the macOS SDK and Swift 6 toolchain. Use an Apple silicon Mac for the bundled monitoring runtime. Install current stable Rust. A Git checkout fetches locked dependencies on first build. The release source tarball includes them.

```sh
/bin/zsh build.zsh
open dist/PineJetty.app
```

Finish active tasks. Open the extracted app and choose **Install & open** for both installation and upgrades. The app updates ~/Applications/PineJetty.app or reuses an existing /Applications/PineJetty.app. Avoid Finder’s Keep Both. Remove the downloaded copy after installation.

On first migration, settings are backed up in ~/Library/Application Support/AgentSweep/Backups. Monitors and history are merged. Check login launch and re-enable any legacy automatic cleanup that you still want. The legacy assistant moves to Trash after verification. The local build is ad hoc signed and has no Apple notarization. The menu bar icon remains after closing the window. Right-click to quit. Language follows the first preferred system language (Chinese or English). Login launch is optional.

**Windows** — Exit from the tray and double-click [Install.cmd](Windows/Install.cmd) in the extracted directory for installation and updates on Windows 10/11 x64 with Windows PowerShell 5.1 and script execution permitted. See [Windows guide](Windows/README.md). Tray mode, 9-mode disk manager, 7-day storage history, Recycle Bin cleanup, and universal Agent review are included.

## What a number means

The total includes monitored data that cannot be cleaned. Default alerts are 10 GB combined, 5 GB growth per agent in an hour, and less than 50 GB free (decimal GB). They do not impose a write quota. Checks run every ten minutes by default, with earlier rescans after activity. Unfamiliar apps may require manual addition. Exit detection is based on the app process, not a task completion event.

Monitored storage sums matched folders only. Embedded browser caches are counted separately from ordinary cleanup. Selected preview caches can be reviewed manually on macOS. Reviewable storage is calculated separately.

Manual review defaults to Trash. Permanent deletion requires explicit selection and confirmation and cannot be undone. Automatic cleanup is off by default. If enabled separately on a built-in app, it only moves eligible idle desktop caches and old logs to Trash. WorkBuddy PPT is always manual. **Moving to Trash does not immediately free disk space.** See [eligibility, recovery and limitations](SECURITY.md) before relying on cleanup.

## Project

- [Source map and release process](docs/RELEASING.md)
- [Rule format](Rules/README.md) · [Privacy](PRIVACY.md)
- [Software license (PJ-1.2)](LICENSE) · [Upstream credits and notices](NOTICE.md)

Independent project, unaffiliated with the monitored vendors. Cleanup tests use disposable data and simulated Trash. Real-file recovery and Windows device validation remain open.
