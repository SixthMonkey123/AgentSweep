# Read-only rules / 只读规则

Copy [cursor.json](cursor.json) to another filename in this folder. Rebuild the app. A matching installed app appears as a suggestion when discovery is enabled. Existing entries keep their saved settings. Remove and re-add an entry to refresh its custom paths. Reset ignored apps first if necessary.

复制示例，替换应用标识、名称、目录和阈值，重新构建。仅对已安装且标识一致的应用提出建议，用户确认后开始监控。已添加的应用保留旧设置，需移出后重新添加以采用新路径。

| Field | Requirement |
| --- | --- |
| id | Actual bundle identifier with dot-separated components. Built-in identifiers are reserved. |
| name | Display name, 1–60 characters. |
| app | One .app basename in /Applications or ~/Applications. |
| folders | 1–16 relative paths under Library/Caches/ or Library/Logs/. No dot-prefixed segments, globs, traversal, variables or executable commands. |
| limitGB | Integer 1–100. Decimal GB. Alert only. |

Use UTF-8 JSON below 16 KiB. Rules can add monitored paths only. Do not add session history, credentials, projects or home-directory trees. App discovery also checks standard cache and log locations.

新增 JSON 文件不能赋予清理权限。禁止写入账号目录、文稿、密钥、会话和项目文件。
