// Local read-only discovery. This command never accepts paths and never mutates a file.
// The UI has to re-enumerate the allowlist and compare a complete snapshot before recycling.
use super::*;
use std::collections::BTreeMap;
const DAY: u64 = 86400;
const MAX_ITEMS: usize = 50000;

#[derive(Serialize, Debug)]
struct Entry {
    path: PathBuf,
    stamp: String,
    size: u64,
    count: usize,
    latest: u64,
}
#[derive(Serialize)]
struct Group {
    app: String,
    kind: String,
    root: PathBuf,
    entries: Vec<Entry>,
}
struct Review<'a> {
    cutoff: u64,
    recent: &'a HashSet<PathBuf>,
    groups: BTreeMap<(String, String, PathBuf), Group>,
    skipped: usize,
    limited: bool,
    n: usize,
}
fn safe_dir(p: &Path) -> bool {
    p.is_absolute()
        && p.ancestors()
            .all(|p| fs::symlink_metadata(p).is_ok_and(|m| m.is_dir() && allowed(&m)))
}
fn meta(p: &Path, m: &fs::Metadata) -> Option<(u64, u64, String)> {
    if !allowed(m) || !m.is_file() || p.to_str().is_none() {
        return None;
    }
    let ts = |t: io::Result<SystemTime>| t.ok()?.duration_since(UNIX_EPOCH).ok();
    let modified = ts(m.modified())?;
    let latest = modified
        .max(ts(m.accessed())?)
        .max(ts(m.created()).unwrap_or(modified))
        .as_secs();
    #[cfg(unix)]
    {
        use std::os::unix::fs::MetadataExt;
        if m.nlink() != 1 {
            return None;
        }
        let stamp = format!(
            "{}:{}:{}:{}:{}:{}",
            m.dev(),
            m.ino(),
            m.len(),
            modified.as_nanos(),
            m.ctime(),
            m.ctime_nsec()
        );
        Some((m.blocks() * 512, latest, stamp))
    }
    #[cfg(not(unix))]
    {
        Some((
            m.len(),
            latest,
            format!(
                "{}:{}:{}",
                m.len(),
                modified.as_nanos(),
                ts(m.created())?.as_nanos()
            ),
        ))
    }
}
fn cache_entry(p: &Path) -> Option<Entry> {
    if !safe_dir(p) {
        return None;
    }
    let mut digest = Sha256::new();
    let mut entry = Entry {
        path: p.to_owned(),
        stamp: String::new(),
        size: 0,
        count: 0,
        latest: 0,
    };
    for child in WalkDir::new(p)
        .follow_root_links(false)
        .sort_by_file_name()
        .same_file_system(true)
    {
        let child = child.ok()?;
        let m = child.metadata().ok()?;
        let name = child.file_name().to_str()?.to_lowercase();
        if !allowed(&m)
            || name.starts_with(".env.")
            || name.ends_with(".leveldb")
            || matches!(
                name.as_str(),
                "auth"
                    | ".env"
                    | "auth.json"
                    | "credentials.json"
                    | "session storage"
                    | "web data"
                    | "passwords"
                    | "history"
                    | "network"
                    | "local state"
                    | "preferences"
                    | "config.json"
                    | "config.toml"
                    | "credentials"
                    | "login data"
                    | "cookies"
                    | "indexeddb"
                    | "local storage"
                    | "sessions"
                    | "projects"
                    | "memory"
                    | "blobs"
                    | ".git"
                    | "file-history"
                    | "backups"
                    | "service worker"
            )
        {
            return None;
        }
        let path = child.path();
        let key = path.to_str()?;
        digest.update((key.len() as u64).to_le_bytes());
        digest.update(key.as_bytes());
        if m.is_dir() {
            digest.update(
                m.modified()
                    .ok()?
                    .duration_since(UNIX_EPOCH)
                    .ok()?
                    .as_nanos()
                    .to_le_bytes(),
            );
            continue;
        }
        if matches!(
            path.extension()
                .and_then(|s| s.to_str())
                .unwrap_or("")
                .to_lowercase()
                .as_str(),
            "pdf"
                | "doc"
                | "docx"
                | "xls"
                | "xlsx"
                | "ppt"
                | "pptx"
                | "md"
                | "sqlite"
                | "sqlite3"
                | "sqlite-wal"
                | "db-wal"
                | "p12"
                | "pfx"
                | "ai"
                | "psd"
                | "pages"
                | "numbers"
                | "csv"
                | "heic"
                | "jpeg"
                | "wav"
                | "mp3"
                | "gguf"
                | "safetensors"
                | "db"
                | "pem"
                | "key"
                | "jsonl"
                | "keychain"
                | "zip"
                | "png"
                | "jpg"
                | "mp4"
                | "mov"
        ) {
            return None;
        }
        let (size, latest, stamp) = meta(path, &m)?;
        digest.update(stamp.as_bytes());
        entry.size += size;
        entry.latest = entry.latest.max(latest);
        entry.count += 1;
    }
    entry.stamp = format!("{:x}", digest.finalize());
    (entry.size > 0).then_some(entry)
}
impl Review<'_> {
    fn add(&mut self, app: &str, kind: &str, root: &Path, item: Entry) {
        if self.n >= MAX_ITEMS {
            self.limited = true;
            return;
        }
        self.groups
            .entry((app.into(), kind.into(), root.into()))
            .or_insert_with(|| Group {
                app: app.into(),
                kind: kind.into(),
                root: root.into(),
                entries: vec![],
            })
            .entries
            .push(item);
        self.n += 1;
    }
    fn history(&mut self, app: &str, root: PathBuf, kind: &str) {
        if !safe_dir(&root) {
            return;
        }
        let mut it = WalkDir::new(&root)
            .same_file_system(true)
            .follow_root_links(false)
            .into_iter();
        while let Some(entry) = it.next() {
            let Ok(entry) = entry else {
                self.skipped += 1;
                continue;
            };
            let p = entry.path();
            let Ok(m) = entry.metadata() else {
                if entry.file_type().is_dir() {
                    it.skip_current_dir()
                }
                self.skipped += 1;
                continue;
            };
            if !allowed(&m) {
                if entry.file_type().is_dir() {
                    it.skip_current_dir()
                }
                self.skipped += 1;
                continue;
            }
            let name = entry.file_name().to_string_lossy().to_lowercase();
            if m.is_dir() && entry.depth() > 0 {
                if matches!(
                    name.as_str(),
                    "indexeddb"
                        | "leveldb"
                        | "file-history"
                        | "local storage"
                        | ".git"
                        | "auth"
                        | "sessions"
                        | "blobs"
                        | "memory"
                        | "audit-log"
                ) || name.ends_with(".leveldb")
                {
                    it.skip_current_dir()
                }
                continue;
            }
            let accepted = match kind {
                "tools" => {
                    p.parent().is_some_and(|x| x.ends_with("tool-results"))
                        && name.ends_with(".txt")
                }
                "logs" => {
                    (name.ends_with(".log")
                        && !name
                            .trim_end_matches(".log")
                            .chars()
                            .all(|x| x.is_ascii_digit()))
                        || name.ends_with(".log.gz")
                        || name.ends_with(".alaudalog")
                }
                "crash" => name.ends_with(".dmp"),
                "extension" => {
                    entry.depth() == 1 && !name.starts_with('.') && name.ends_with(".vsix")
                }
                // Recovery data may be the only copy. Always informational.
                "recovery" => true,
                _ => false,
            };
            if !accepted
                || (kind != "recovery"
                    && [
                        "credential",
                        "secret",
                        "token",
                        "login",
                        "password",
                        "auth.",
                        "cookie",
                        "keychain",
                        ".env",
                    ]
                    .iter()
                    .any(|k| name.contains(k)))
                // A recent listing of the projects root or a workspace isn't use of
                // every historical task. Protect task/subagent directories and files.
                || p.ancestors()
                    .take_while(|x| x.starts_with(&root))
                    .any(|x| {
                        let depth = x.strip_prefix(&root).unwrap().components().count();
                        let in_scope = x == p || (depth >= 2 && kind == "tools") ||
                            (depth >= 1 && kind != "tools");
                        in_scope && self.recent.contains(x)
                    })
            {
                continue;
            }
            let Some((size, latest, stamp)) = meta(p, &m) else {
                self.skipped += 1;
                continue;
            };
            if latest < self.cutoff && size > 0 {
                self.add(
                    app,
                    kind,
                    &root,
                    Entry {
                        path: p.into(),
                        size,
                        count: 1,
                        stamp,
                        latest,
                    },
                );
            }
        }
    }
    fn browser(&mut self, app: &str, base: PathBuf) {
        if !safe_dir(&base) {
            return;
        }
        let mut profiles = vec![base.clone()];
        let parts = base.join("Partitions");
        if safe_dir(&parts) {
            if let Ok(entries) = fs::read_dir(&parts) {
                profiles.extend(entries.flatten().map(|e| e.path()).filter(|p| safe_dir(p)));
            }
        }
        for profile in profiles {
            let partition = profile.file_name().unwrap_or_default().to_string_lossy();
            for leaf in [
                "Cache",
                "Code Cache",
                "GPUCache",
                "CachedData",
                "DawnGraphiteCache",
                "DawnWebGPUCache",
                "GrShaderCache",
                "ShaderCache",
                "Service Worker/CacheStorage",
            ] {
                let p = profile.join(leaf);
                if !safe_dir(&p) {
                    continue;
                }
                if leaf == "Cache" && !safe_dir(&p.join("Cache_Data")) {
                    continue;
                }
                if leaf == "Code Cache" && !safe_dir(&p.join("js")) && !safe_dir(&p.join("wasm")) {
                    continue;
                }
                let kind = if leaf.contains("CacheStorage") {
                    if profile == base
                        || !(app.starts_with("WorkBuddy")
                            && ((partition.starts_with("wb-webview-")
                                && partition.ends_with("-browser-preview"))
                                || partition == "agent-browser-preview-webview")
                            || app == "Antigravity" && partition.starts_with("hub-browser-"))
                    {
                        continue;
                    }
                    "offline"
                } else {
                    "cache"
                };
                if let Some(item) = cache_entry(&p) {
                    self.add(app, kind, &base, item)
                } else {
                    self.skipped += 1
                }
            }
        }
    }
}
fn list(h: &Path, cutoff: u64, recent: &HashSet<PathBuf>) -> V {
    let mut review = Review {
        cutoff,
        recent,
        groups: BTreeMap::new(),
        skipped: 0,
        limited: false,
        n: 0,
    };
    for (app, folder) in [
        ("WorkBuddy", ".workbuddy"),
        ("WorkBuddy AI", ".workbuddy-ai"),
    ] {
        let base = h.join(folder);
        review.browser(app, base.join("app/session"));
        review.history(app, base.join("projects"), "tools");
        review.history(app, base.join("logs"), "logs");
        review.history(app, base.join("app/Crashpad/completed"), "crash");
        for key in [
            "editor-sdk-backup",
            "changes-detail",
            "file-history",
            "file-tree-manifests",
        ] {
            review.history(app, base.join(key), "recovery");
        }
    }
    let bases = if cfg!(windows) {
        ["AppData/Roaming", "AppData/Local"]
    } else {
        ["Library/Application Support", "Library/Caches"]
    };
    for app in [
        "WorkBuddy",
        "WorkBuddy AI",
        "Antigravity",
        "Antigravity IDE",
        "Doubao",
        "Codex",
        "Trae",
        "Trae CN",
        "QwenWorkCN",
        "DeepSeek Harness",
        "@deepseek-ai/dsh-desktop",
        "Gemini",
        "ZCode",
        "Qoder",
        "Cursor",
        "Claude",
        "CodeBuddy",
        "Windsurf",
    ] {
        for base in bases {
            let root = h.join(base).join(app);
            review.browser(app, root.clone());
            review.browser(app, root.join("Default"));
            review.history(app, root.join("logs"), "logs");
            review.history(app, root.join("Crashpad/completed"), "crash");
            review.history(app, root.join("CachedExtensionVSIXs/.trash"), "extension");
            if app == "Doubao" {
                review.history(app, root.join("sdk_storage/log"), "logs");
            }
        }
        if !cfg!(windows) {
            review.history(app, h.join("Library/Logs").join(app), "logs");
        }
    }
    for (app, s) in [
        ("Ollama", ".ollama/logs"),
        ("Antigravity", ".gemini/antigravity/log"),
        ("SheetAgent", ".sheetagent/logs"),
        ("CodeBuddy", ".codebuddy/logs"),
        ("Codex", ".codex/log"),
        ("DeepSeek Harness", ".dsh/logs"),
        ("ZCode", ".zcode/logs"),
        ("Gemini", "Library/Caches/com.google.GeminiMacOS/Logs"),
        ("Codex", "Library/Logs/com.openai.codex"),
    ] {
        review.history(app, h.join(s), "logs");
    }
    json!({"groups":review.groups.into_values().collect::<Vec<_>>(),"skipped":review.skipped,"limited":review.limited})
}
pub(crate) fn deep_review(args: &[String]) -> R<V> {
    let days = args
        .get(2)
        .and_then(|s| s.parse::<u64>().ok())
        .unwrap_or(45)
        .clamp(45, 365);
    let cutoff = now().saturating_sub(days * DAY);
    let recent = collect_agent_recent_paths(cutoff).0;
    Ok(list(&home(), cutoff, &recent))
}

#[cfg(all(test, unix))]
mod tests {
    use super::*;
    #[test]
    fn isolated_review() {
        let h = std::env::temp_dir().canonicalize().unwrap().join(format!(
            "sweep-deep-{}-{}",
            std::process::id(),
            now()
        ));
        fs::create_dir(&h).unwrap();
        let put = |s: &str| {
            let p = h.join(".workbuddy").join(s);
            fs::create_dir_all(p.parent().unwrap()).unwrap();
            fs::write(&p, b"demo").unwrap();
            p
        };
        let tool = put("projects/id/task/tool-results/a.txt");
        put("projects/id/task/tool-results/token.txt");
        put("projects/id/report.txt");
        put("file-history/id/sample");
        put("logs/00001.log");
        let old = put("logs/run.log");
        fs::hard_link(&old, h.join("copy")).unwrap();
        std::os::unix::fs::symlink(&tool, h.join(".workbuddy/logs/other.log")).unwrap();
        let offline = put(
            "app/session/Partitions/wb-webview-test-browser-preview/Service Worker/CacheStorage/abc",
        );
        put("app/session/Service Worker/CacheStorage/abc");
        put("app/session/Partitions/wb-webview-test-browser-preview/Service Worker/Database/abc");
        put("app/session/Cache/Cache_Data/data_0");
        put("app/session/Cache/auth.json");
        put("app/session/GPUCache/.env.local");
        put("app/session/Code Cache/js/Session Storage/key");
        put(
            "app/session/Partitions/agent-browser-preview-webview/Service Worker/CacheStorage/asset.psd",
        );
        let fresh = list(&h, 0, &HashSet::new());
        let g = &fresh["groups"];
        assert_eq!(g.as_array().unwrap().len(), 1);
        assert_eq!(g[0]["kind"], "offline");
        fs::write(&offline, b"modified").unwrap();
        let recent = list(&h, now() + 100, &HashSet::from([tool.clone()]));
        assert_eq!(recent["groups"].as_array().unwrap().len(), 2);
        assert_ne!(
            g[0]["entries"][0]["stamp"],
            recent["groups"][0]["entries"][0]["stamp"]
        );
        let in_use = list(
            &h,
            now() + 100,
            &HashSet::from([h.join(".workbuddy/projects/id/task")]),
        );
        assert_eq!(in_use["groups"].as_array().unwrap().len(), 2);
        let a = list(
            &h,
            now() + 100,
            &HashSet::from([
                h.clone(),
                h.join(".workbuddy/projects"),
                h.join(".workbuddy/projects/id"),
            ]),
        );
        let all = a["groups"].as_array().unwrap();
        assert_eq!(all.len(), 3);
        assert_eq!(all[1]["kind"], "recovery");
        assert_eq!(all[2]["kind"], "tools");
        assert_eq!(all[2]["entries"].as_array().unwrap().len(), 1);
        assert_eq!(fs::read(tool).unwrap(), b"demo");
        fs::remove_dir_all(h).unwrap()
    }
}
