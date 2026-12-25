# AgentSweep

**See which AI app is filling your disk, open the folder, then decide what to keep.**

[简体中文](README.zh-CN.md) · [Safety](SECURITY.md) · [Contribute a rule](CONTRIBUTING.md) · [Release notes](CHANGELOG.md)

AgentSweep is a local macOS menu bar utility. It monitors folders used by WorkBuddy CN and Global, Doubao, Codex / ChatGPT, Antigravity and DeepSeek Harness. Add apps or folders without granting cleanup access. The Windows preview includes the task board, local search and a read-only cache viewer.

**[Previous public build 0.1](https://github.com/SixthMonkey123/AgentSweep/releases/tag/v0.1.0-rc1)** · [macOS (Apple silicon)](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/AgentSweep-0.1.0-rc1-macOS-arm64.zip) · [Windows read-only preview](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/AgentSweep-0.1.0-rc1-Windows-preview.zip) · [Checksums](https://github.com/SixthMonkey123/AgentSweep/releases/download/v0.1.0-rc1/SHA256SUMS.txt)

## 0.4.0-rc6 · local build

The Mac app stays in the Dock and menu bar. Click to reopen on the active desktop. Filter tasks by status and check each signal source. Connected Codex monitoring also reads recent local session metadata.

Open Tasks for opt-in Codex, WorkBuddy, Antigravity and DeepSeek Harness monitoring. Open Disk Management for multi-folder search, exact copies, similar images, Office text versions and optional FFmpeg video comparison. Review the largest groups locally, choose Ollama or hand off a preview manually. Mac also supports a per-request Codex CLI call to OpenAI. [Roadmap](docs/ROADMAP.md). On Mac, review and confirm verified copies to move them to Trash. [Setup and limits](docs/WORKSPACE.md). The links above still point to 0.1. Local packages are in dist.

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

**macOS 15+**, Xcode with the macOS SDK and Swift 6 toolchain. Build on your target CPU. The release candidate was built on Apple silicon. Install current stable Rust. The first build fetches locked dependencies.

```sh
/bin/zsh build.zsh
open dist/AgentSweep.app
```

Finish active tasks. Open the extracted app and choose **Install & open** for both installation and upgrades. The app updates ~/Applications/AgentSweep.app or reuses an existing /Applications/AgentSweep.app. Avoid Finder’s Keep Both. Remove the downloaded copy after installation.

On first migration, settings are backed up in ~/Library/Application Support/AgentSweep/Backups. Monitors and history are merged. Check login launch and re-enable any legacy automatic cleanup that you still want. The legacy assistant moves to Trash after verification. The local build is ad hoc signed and has no Apple notarization. The menu bar icon remains after closing the window. Right-click to quit. Language follows the first preferred system language (Chinese or English). Login launch is optional.

**Windows preview** — Exit from the tray and double-click [Install.cmd](Windows/Install.cmd) in the extracted directory for installation and updates on Windows with Windows PowerShell 5.1 and script execution permitted. See [Windows guide](Windows/README.md). Tray mode supported. Windows cache folders remain read-only.

## What a number means

The total includes monitored data that cannot be cleaned. Default alerts are 10 GB combined, 5 GB growth per agent in an hour, and less than 50 GB free (decimal GB). They do not impose a write quota. Checks run every ten minutes by default, with earlier rescans after activity. Unfamiliar apps may require manual addition. Exit detection is based on the app process, not a task completion event.

Manual review defaults to Trash. Permanent deletion requires explicit selection and confirmation and cannot be undone. Automatic cleanup is off by default. If enabled separately on a built-in app, it only moves eligible idle desktop caches and old logs to Trash. WorkBuddy PPT is always manual. **Moving to Trash does not immediately free disk space.** See [eligibility, recovery and limitations](SECURITY.md) before relying on cleanup.

## Project

- [Source map and release process](docs/RELEASING.md)
- [Rule format](Rules/README.md) · [Privacy](PRIVACY.md)
- [MIT](LICENSE) · [Upstream credits and notices](NOTICE.md)

Independent project, unaffiliated with the monitored vendors. This is a release candidate. The destructive-path review and Windows device validation remain open.
