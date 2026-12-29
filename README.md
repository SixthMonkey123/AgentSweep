# AgentSweep

**See which AI app is filling your disk, open the folder, then decide what to keep.**

[简体中文](README.zh-CN.md) · [Safety](SECURITY.md) · [Contribute a rule](CONTRIBUTING.md) · [Release notes](CHANGELOG.md)

AgentSweep is a local macOS menu bar utility. It monitors folders used by WorkBuddy CN and Global, Doubao, Codex / ChatGPT, Antigravity and DeepSeek Harness. Add apps or folders without granting cleanup access. The Windows preview includes the task board, local search and a read-only cache viewer.

## 1.0.0 · About & licenses

Maintained by [SixthMonkey123](https://github.com/SixthMonkey123). This release as a whole uses the [GNU Affero General Public License version 3 only](LICENSE) (AGPL-3.0-only). Commercial use is allowed. If you distribute binaries, provide Corresponding Source under section 6. If you modify this program and your version supports remote network interaction, prominently offer those remote users access to its Corresponding Source at no charge under section 13.

The original MIT grant on earlier MIT code through v0.5.0 remains in force. See the [preserved notices](Resources/LICENSES.txt) and [credits](NOTICE.md). Open About & licenses in the macOS app or status menu, or the Windows storage toolbar or tray menu.

**[Latest release v1.0.0](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v1.0.0)** · [macOS arm64](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-macOS-arm64.zip) · [Windows x64 preview](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-Windows-x64.zip) · [Checksums](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/SHA256SUMS.txt) · [Corresponding source](https://github.com/SixthMonkey123/AgentSweep/releases/download/v1.0.0/AgentSweep-1.0.0-source.tar.gz)

## 0.5.0 · Deep review

Storage → Deep review separates rebuildable caches, offline data and 45-day-old process files. macOS requires selection and confirmation. Offline data and tool output have separate warnings. Recovery snapshots and Windows results are read-only. See [restoration](docs/WORKSPACE.md).

Since v0.4.1, Storage flags apps at 3 GB and 5 GB and highlights growth of 500 MB within 24 hours. macOS counts hard-linked files once. These thresholds never trigger deep cleanup.

## What's new in 0.4.0 (Open-Source Local Edition)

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

**macOS 15+**, Xcode with the macOS SDK and Swift 6 toolchain. Build on your target CPU. The macOS release targets Apple silicon. Install current stable Rust. A Git checkout fetches locked dependencies on first build. The release source tarball includes them.

```sh
/bin/zsh build.zsh
open dist/AgentSweep.app
```

Finish active tasks. Open the extracted app and choose **Install & open** for both installation and upgrades. The app updates ~/Applications/AgentSweep.app or reuses an existing /Applications/AgentSweep.app. Avoid Finder’s Keep Both. Remove the downloaded copy after installation.

On first migration, settings are backed up in ~/Library/Application Support/AgentSweep/Backups. Monitors and history are merged. Check login launch and re-enable any legacy automatic cleanup that you still want. The legacy assistant moves to Trash after verification. The local build is ad hoc signed and has no Apple notarization. The menu bar icon remains after closing the window. Right-click to quit. Language follows the first preferred system language (Chinese or English). Login launch is optional.

**Windows preview** — Exit from the tray and double-click [Install.cmd](Windows/Install.cmd) in the extracted directory for installation and updates on Windows with Windows PowerShell 5.1 and script execution permitted. See [Windows guide](Windows/README.md). Tray mode supported. Windows cache folders remain read-only.

## What a number means

The total includes monitored data that cannot be cleaned. Default alerts are 10 GB combined, 5 GB growth per agent in an hour, and less than 50 GB free (decimal GB). They do not impose a write quota. Checks run every ten minutes by default, with earlier rescans after activity. Unfamiliar apps may require manual addition. Exit detection is based on the app process, not a task completion event.

Monitored storage sums matched folders only. Embedded browser caches are counted separately from ordinary cleanup. Selected preview caches can be reviewed manually on macOS. Reviewable storage is calculated separately.

Manual review defaults to Trash. Permanent deletion requires explicit selection and confirmation and cannot be undone. Automatic cleanup is off by default. If enabled separately on a built-in app, it only moves eligible idle desktop caches and old logs to Trash. WorkBuddy PPT is always manual. **Moving to Trash does not immediately free disk space.** See [eligibility, recovery and limitations](SECURITY.md) before relying on cleanup.

## Project

- [Source map and release process](docs/RELEASING.md)
- [Rule format](Rules/README.md) · [Privacy](PRIVACY.md)
- [AGPL-3.0-only](LICENSE) · [Upstream credits and notices](NOTICE.md)

Independent project, unaffiliated with the monitored vendors. Cleanup tests use disposable data and simulated Trash. Real-file recovery and Windows device validation remain open.
