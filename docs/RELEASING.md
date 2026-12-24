# Maintainer notes / 发布准备

## Source map

- Sources/Targets.swift and Policy.swift define built-in paths, community discovery and presentation safeguards.
- Sources/Scanner.swift calculates allocated sizes and rechecks moves. Model.swift owns local history, app lifecycle and scheduling.
- Sources/Dashboard.swift, Panels.swift, FinderActions.swift and main.swift implement the bilingual macOS app.
- Resources includes both MIT notices. Rules contains the community catalog. Engine is the Rust helper shared by both frontends. Windows cache inspection stays read-only.

## Candidate packaging

Install Rust stable. Run python3 scripts/notices.py after dependency changes. Run /bin/zsh build.zsh from a clean checkout on an Apple silicon Mac. Use git archive for source distribution so local state and dist are excluded. Build the Windows x64 helper per Windows/README.md. Package all Windows scripts, both launchers, AgentSweep.ico, build.txt, the executable, guides and license notices. Increment build.txt and CFBundleVersion together. Resources/Icon.swift generates the ICNS inputs and matching ICO. Publish a SHA-256 manifest alongside downloads. The GitHub workflow builds only. It has no release or deployment privileges.

## Before public release

- Confirm repository owner, visibility, license, public author identity and upstream notices. Remove private details from issue screenshots.
- Maintain separate statuses for source build, app launch, login item approval, Trash recovery and Windows device use. Do not promise recovery after emptying Trash.
- Review multi-document protection and recovery on disposable data before promoting cleanup as stable. A successful build does not cover these behaviors.
- Label ad hoc binaries as unnotarized. Broad Mac distribution should use a maintainer-controlled Developer ID and Apple notarization. Keep signing materials outside the repository.
- Enable private vulnerability reports if available, publish release notes that describe unresolved limitations, and attach only the intended archives.

## 候选版状态

仓库准备阶段仅在本地构建。正式对外发布前确认 GitHub 归属、可见性和署名，使用可丢弃数据完成多文稿保护与恢复验证，并单独确认 Windows 兼容性。Mac 包当前使用临时签名，尚未公证。
