# Contributing / 如何贡献

For new apps, follow [the rule format](Rules/README.md). Include the product version, bundle identifier, OS, home-relative folder and its purpose. Never include cache files or credentials.

Keep cleanup privileges separate from discovery. Describe how changes handle active apps, symlinks, recent edits and recovery. Update both languages and document platform differences. Build via /bin/zsh build.zsh. Contributions are licensed under MIT.

新增适配请提交独立的只读 JSON 文件，注明系统、应用版本、相对路径和用途。清理权限变更须单独审查。请同步中英文说明，标明平台差异并移除个人信息。
