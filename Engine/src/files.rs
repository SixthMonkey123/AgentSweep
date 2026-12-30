use super::*;
use image::{DynamicImage, GenericImageView, ImageReader};
use image_hasher::HasherConfig;
use std::{
    collections::{HashMap, HashSet},
    process::{Command, Stdio},
};
use walkdir::WalkDir;

#[derive(Serialize)]
struct Row {
    path: PathBuf,
    size: u64,
    group: usize,
    detail: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    tier: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    advice: Option<String>,
}
fn digest(path: &Path) -> R<[u8; 32]> {
    let mut h = Sha256::new();
    io::copy(&mut File::open(path)?, &mut h)?;
    Ok(h.finalize().into())
}
fn identical(a: &Path, b: &Path) -> R<bool> {
    let mut a = File::open(a)?;
    let mut b = File::open(b)?;
    let (mut x, mut y) = ([0; 65536], [0; 65536]);
    loop {
        let n = a.read(&mut x)?;
        if n == 0 {
            return Ok(b.read(&mut y)? == 0);
        }
        b.read_exact(&mut y[..n])?;
        if x[..n] != y[..n] {
            return Ok(false);
        }
    }
}
fn fuzzy(text: &str, q: &str) -> bool {
    let text = text.to_lowercase();
    q.split_whitespace().all(|part| {
        if text.contains(part) {
            return true;
        }
        let mut chars = text.chars();
        part.chars().count() >= 3 && part.chars().all(|c| chars.any(|x| x == c))
    })
}
#[derive(Clone)]
struct Print {
    hash: u64,
    rgb: [u8; 3],
}
fn print(img: &DynamicImage) -> Print {
    let hash = HasherConfig::new()
        .hash_size(8, 8)
        .to_hasher()
        .hash_image(img);
    Print {
        hash: u64::from_le_bytes(hash.as_bytes().try_into().unwrap()),
        rgb: img.thumbnail_exact(1, 1).to_rgb8().get_pixel(0, 0).0,
    }
}
fn distance(a: &Print, b: &Print) -> u32 {
    let color: u32 = a
        .rgb
        .iter()
        .zip(b.rgb)
        .map(|(x, y)| x.abs_diff(y) as u32)
        .sum();
    (a.hash ^ b.hash).count_ones() + color / 8
}
fn ffmpeg() -> R<PathBuf> {
    let mut dirs: Vec<PathBuf> = vec![];
    if cfg!(windows) {
        if let Some(p) = env::var_os("ProgramFiles") {
            dirs.push(PathBuf::from(p).join("ffmpeg/bin"))
        }
        dirs.push(env::current_exe()?.parent().unwrap().to_owned());
    } else {
        dirs.push(home().join("Library/Application Support/AgentSweep/Tools"));
        dirs.extend(["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"].map(PathBuf::from))
    }
    if let Some(p) = env::var_os("PATH") {
        dirs.extend(env::split_paths(&p).filter(|p| p.is_absolute()))
    }
    dirs.iter()
        .map(|p| p.join(format!("ffmpeg{}", env::consts::EXE_SUFFIX)))
        .find(|p| p.is_file())
        .ok_or_else(|| "Install FFmpeg to compare videos / 视频比对需要安装 FFmpeg".into())
}
fn frames(path: &Path, bin: &Path) -> R<Vec<Print>> {
    let mut cmd = Command::new(bin);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x08000000);
    }
    let out = cmd
        .args([
            "-nostdin",
            "-v",
            "error",
            "-threads",
            "2",
            "-protocol_whitelist",
            "file",
            "-format_whitelist",
            "mov,matroska,webm,avi",
            "-i",
        ])
        .arg(path)
        .args([
            "-an",
            "-sn",
            "-t",
            "60",
            "-vf",
            "fps=1:round=up,scale=32:32",
            "-frames:v",
            "60",
            "-pix_fmt",
            "rgb24",
            "-f",
            "rawvideo",
            "pipe:1",
        ])
        .stderr(Stdio::null())
        .output()?;
    if !out.status.success() || out.stdout.len() < 3072 {
        return Err("video decode".into());
    }
    Ok(out
        .stdout
        .chunks_exact(3072)
        .map(|bytes| {
            print(&DynamicImage::ImageRgb8(
                image::RgbImage::from_raw(32, 32, bytes.to_vec()).unwrap(),
            ))
        })
        .collect())
}
fn pages(path: &Path, ppt: bool) -> R<Vec<String>> {
    use quick_xml::{Reader, events::Event};
    let mut z = zip::ZipArchive::new(File::open(path)?)?;
    let mut parts = Vec::new();
    let mut remaining = 16 * 1024 * 1024u64;
    for i in 0..z.len() {
        let f = z.by_index(i)?;
        let name = f.name();
        let n = if ppt {
            let Some(page) = name
                .strip_prefix("ppt/slides/slide")
                .and_then(|p| p.strip_suffix(".xml"))
                .and_then(|p| p.parse::<u32>().ok())
            else {
                continue;
            };
            page
        } else if name == "word/document.xml" {
            0
        } else {
            continue;
        };
        let mut buf = Vec::new();
        f.take(remaining + 1).read_to_end(&mut buf)?;
        remaining = remaining
            .checked_sub(buf.len() as u64)
            .ok_or("Large document")?;
        let mut r = Reader::from_reader(buf.as_slice());
        let mut text = String::new();
        let mut inside = false;
        let mut lines = vec![];
        loop {
            match r.read_event()? {
                Event::Eof => break,
                Event::Start(e) if e.local_name().as_ref() == b"t" => inside = true,
                Event::End(e) if e.local_name().as_ref() == b"t" => inside = false,
                Event::Text(t) if inside => text.push_str(&t.decode()?),
                Event::GeneralRef(t) if inside => {
                    text.push('&');
                    text.push_str(&t.decode()?);
                    text.push(';')
                }
                Event::End(e) if !ppt && e.local_name().as_ref() == b"p" => {
                    if !text.trim().is_empty() {
                        lines.push(std::mem::take(&mut text))
                    }
                }
                _ => {}
            }
        }
        if ppt || !text.is_empty() {
            lines.push(text)
        }
        parts.push((n, lines));
    }
    parts.sort_by_key(|p| p.0);
    let units: Vec<_> = parts.into_iter().flat_map(|(_, v)| v).collect();
    if units.is_empty() || units.len() > 20000 {
        return Err("No comparable units".into());
    }
    Ok(units)
}
fn grams(parts: &[String]) -> HashSet<u64> {
    use std::hash::{DefaultHasher, Hash, Hasher};
    let mut out = HashSet::new();
    for part in parts {
        let chars: Vec<_> = part
            .chars()
            .filter(|c| !c.is_whitespace())
            .take(10000)
            .collect();
        for window in chars.windows(3.min(chars.len()).max(1)) {
            let mut h = DefaultHasher::new();
            window.hash(&mut h);
            out.insert(h.finish());
            if out.len() >= 30000 {
                return out;
            }
        }
    }
    out
}
enum Signature {
    Exact([u8; 32]),
    Pixels(Vec<Print>),
    Text(String, HashSet<u64>, Vec<String>),
}
impl Signature {
    fn matches(&self, other: &Self, a: &Path, b: &Path) -> R<Option<String>> {
        match (self, other) {
            (Self::Exact(x), Self::Exact(y)) if x == y => {
                if same_file::is_same_file(a, b)? || !identical(a, b)? {
                    return Ok(None);
                }
                return Ok(Some("= bytes".into()));
            }
            (Self::Pixels(x), Self::Pixels(y)) if x.len().abs_diff(y.len()) <= 1 => {
                let n = x.len().min(y.len());
                let similar = x
                    .iter()
                    .zip(y)
                    .filter(|(l, r)| distance(l, r) <= 10)
                    .count();
                if similar * 5 >= n * 4 {
                    return Ok(Some(if n == 1 {
                        format!("Δ {}", distance(&x[0], &y[0]))
                    } else {
                        format!("{similar}/{n} frames")
                    }));
                }
            }
            (Self::Text(ext, x, p), Self::Text(ext2, y, q)) if ext == ext2 => {
                let overlap = x.intersection(y).count();
                let score = 200 * overlap / (x.len() + y.len()).max(1);
                let same_name = |path: &Path| {
                    path.file_stem()
                        .unwrap_or_default()
                        .to_string_lossy()
                        .to_lowercase()
                        .split(['_', '-', ' ', '('])
                        .next()
                        .unwrap_or("")
                        .to_owned()
                };
                let stem = same_name(a);
                if score >= 55 || (!stem.is_empty() && stem == same_name(b)) {
                    let changed: Vec<_> = (0..p.len().max(q.len()))
                        .filter(|&i| p.get(i) != q.get(i))
                        .collect();
                    let ids = changed
                        .iter()
                        .take(10)
                        .map(|i| (i + 1).to_string())
                        .collect::<Vec<_>>()
                        .join(",");
                    return Ok(Some(format!(
                        "text {score}% · Δ {} [{}]",
                        changed.len(),
                        ids
                    )));
                }
            }
            _ => {}
        }
        Ok(None)
    }
}
fn allowed(meta: &fs::Metadata) -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        if meta.file_attributes() & (0x400 | 0x1000 | 0x40000 | 0x400000) != 0 {
            return false;
        }
    }
    #[cfg(target_os = "macos")]
    {
        use std::os::macos::fs::MetadataExt;
        if meta.st_flags() & 0x40000000 != 0 {
            return false;
        }
    }
    !meta.is_symlink()
}

// ---------------------------------------------------------------------------
// 过程缓存识别（mode = 6）
// ---------------------------------------------------------------------------

const PROCESS_CACHE_DIRS: &[&str] = &[
    ".build",
    "target",
    "__pycache__",
    ".pytest_cache",
    ".mypy_cache",
    ".ruff_cache",
    ".vite",
    ".nuxt",
    ".turbo",
    ".parcel-cache",
    ".cache",
    ".agentsweep",
    "scratch",
    "tmp",
    ".tmp",
    "DerivedData",
    "browser_evidence",
    "browser_sandbox",
    ".system_generated",
    "worktrees",
    "editor-sdk-backup",
    "knowledge-upload-tmp",
    "modify_backup_v2",
    "CacheStorage",
    "Code Cache",
    "GPUCache",
    "update_download",
];

fn is_process_cache_dir(path: &Path) -> bool {
    let name = path
        .file_name()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_default();
    if PROCESS_CACHE_DIRS.contains(&name.as_str()) {
        return true;
    }
    if name == "cache" || name == "Cache" {
        if let Some(parent) = path.parent().and_then(|p| p.file_name()) {
            let p_str = parent.to_string_lossy();
            if p_str == ".next"
                || p_str == "node_modules"
                || p_str == "Default"
                || p_str.starts_with("Profile ")
            {
                return true;
            }
        }
    }
    if name == ".cache" {
        return true;
    }
    false
}

fn is_loose_temp_file(path: &Path, size: u64) -> bool {
    if size == 0 {
        return false;
    }
    let name = path
        .file_name()
        .map(|s| s.to_string_lossy().to_lowercase())
        .unwrap_or_default();
    if name.ends_with(".tmp")
        || name.ends_with(".temp")
        || name.ends_with(".bak")
        || name.ends_with(".swp")
        || name.ends_with(".swo")
        || name.ends_with(".part")
        || name.ends_with(".crdownload")
        || name.ends_with(".log")
    {
        return true;
    }
    if let Some(pos) = name.rfind(".log.") {
        let suffix = &name[pos + 5..];
        if !suffix.is_empty() && suffix.chars().all(|c| c.is_ascii_digit()) {
            return true;
        }
    }
    false
}

fn classify_process_cache(path: &Path, is_dir: bool) -> (&'static str, &'static str) {
    if !is_dir {
        return (
            "safe",
            "临时文件或历史日志，移入废纸篓不影响项目代码与正式文档",
        );
    }
    let name = path
        .file_name()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_default();
    let parent_name = path
        .parent()
        .and_then(|p| p.file_name())
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_default();
    if matches!(name.as_str(), "modify_backup_v2" | "editor-sdk-backup" | "CacheStorage") {
        return ("caution", "可能丢失回退版本或网页离线资源，需人工复核");
    }
    if name == "Code Cache" || name == "GPUCache"
        || (name == "Cache" && (parent_name == "Default" || parent_name.starts_with("Profile ")))
    {
        return ("safe", "通常可重建的浏览器缓存，先退出对应应用");
    }
    if name == "update_download" {
        return ("safe", "应用历史更新包，可安全移入废纸篓");
    }
    if matches!(
        name.as_str(),
        ".vite"
            | ".nuxt"
            | ".turbo"
            | ".parcel-cache"
            | "__pycache__"
            | ".pytest_cache"
            | ".mypy_cache"
            | ".ruff_cache"
            | "DerivedData"
            | "browser_evidence"
            | "browser_sandbox"
            | ".system_generated"
            | ".cache"
    ) || (name == "cache" && (parent_name == ".next" || parent_name == "node_modules"))
    {
        return (
            "safe",
            "自动生成的编译/运行缓存，清理后可自动重建，不影响源码和正式文件",
        );
    }
    if matches!(
        name.as_str(),
        ".build" | "target" | "tmp" | ".tmp" | "scratch" | "worktrees" | "knowledge-upload-tmp"
    ) {
        return (
            "caution",
            "构建产物、工作树或过程草稿，确认当前任务已完成且无未保存文件后再清理（下次构建会重新耗时编译）",
        );
    }
    (
        "keep",
        "可能包含工具状态或历史记录，不确定用途时建议保留",
    )
}

fn should_skip_dir(path: &Path, root_path: &Path, is_home_root: bool, mode: u8) -> bool {
    let name = path
        .file_name()
        .map(|s| s.to_string_lossy().to_string())
        .unwrap_or_default();
    if matches!(
        name.as_str(),
        ".git"
            | ".Trash"
            | ".Trashes"
            | ".Spotlight-V100"
            | ".fseventsd"
            | ".DocumentRevisions-V100"
            | ".TemporaryItems"
    ) || name.ends_with(".app")
        || name.ends_with(".photoslibrary")
        || name.ends_with(".framework")
        || name.ends_with(".xcarchive")
    {
        return true;
    }
    if is_home_root {
        if let Ok(rel) = path.strip_prefix(root_path) {
            let rel_str = rel.to_string_lossy();
            const ALWAYS_SKIP_HOME: &[&str] = &[
                "Library/CloudStorage",
                "Library/Mobile Documents",
                "Library/Mail",
                "Library/Messages",
                "Library/Photos",
                "Library/Containers",
                "Library/Group Containers",
                "Library/Keychains",
                "Library/Preferences",
                "Library/Saved Application State",
                "Library/Fonts",
                "Library/Audio",
                "Library/Voices",
                "Library/Safari",
                "Library/Calendars",
                "Library/Contacts",
                "Library/Cookies",
                "Library/Accounts",
                "Library/Developer/CoreSimulator",
                "Library/Application Support/CloudDocs",
                "Library/Application Support/MobileSync",
                ".npm",
                ".cargo/registry",
                ".cargo/git",
                ".rustup",
                "go/pkg",
                ".pnpm-store",
                ".yarn",
                ".gradle",
                ".m2",
                ".pyenv",
                ".nvm",
                ".rbenv",
                ".conda",
                "miniconda3",
                "anaconda3",
                ".bun",
                ".local",
            ];
            if ALWAYS_SKIP_HOME.contains(&rel_str.as_ref()) {
                return true;
            }
            if mode == 8 && rel_str == "Library/Application Support/com.apple.wallpaper" {
                return true;
            }
            if mode != 6
                && mode != 8
                && (rel_str == "Library" || (rel.components().count() == 1 && name.starts_with('.')))
            {
                return true;
            }
        }
        if mode != 6 && mode != 8 {
            if name.starts_with(".venv")
                || matches!(
                    name.as_str(),
                    "node_modules"
                        | "venv"
                        | "target"
                        | ".build"
                        | "DerivedData"
                        | "__pycache__"
                        | ".next"
                        | ".nuxt"
                        | ".turbo"
                        | ".vite"
                        | ".parcel-cache"
                        | ".cache"
                        | ".agentsweep"
                )
            {
                return true;
            }
        } else if mode == 8 {
            if name == "node_modules" || name.starts_with(".venv") || name == "venv" {
                return true;
            }
        } else if name.starts_with(".venv") || name == "venv" {
            return true;
        }
    }
    false
}

fn dir_stats(root: &Path, max_entries: usize) -> (u64, usize, usize) {
    let mut total_bytes = 0u64;
    let mut count = 0usize;
    let mut skipped = 0usize;
    for entry in WalkDir::new(root).follow_root_links(false) {
        if count >= max_entries {
            break;
        }
        let Ok(e) = entry else {
            skipped += 1;
            continue;
        };
        let Ok(m) = e.metadata() else {
            skipped += 1;
            continue;
        };
        if !allowed(&m) {
            skipped += 1;
            continue;
        }
        if m.is_file() {
            total_bytes = total_bytes.saturating_add(m.len());
            count += 1;
        }
    }
    (total_bytes, count, skipped)
}

fn scan_process_caches(roots: &[String], query: &str) -> R<V> {
    const MAX_VISITED: usize = 350_000;
    let home_dir = home();
    let mut rows = Vec::new();
    let mut seen = HashSet::new();
    let mut skipped = 0usize;
    let mut visited = 0usize;
    let mut truncated = false;
    'outer: for root in roots {
        let root_path = Path::new(root);
        if !root_path.is_absolute() || !root_path.is_dir() {
            return Err("Invalid folder".into());
        }
        let is_home_root = root_path == home_dir
            || fs::canonicalize(root_path).ok() == fs::canonicalize(&home_dir).ok();
        let mut iter = WalkDir::new(root_path).follow_root_links(false).into_iter();
        while let Some(next) = iter.next() {
            visited += 1;
            if visited >= MAX_VISITED {
                truncated = true;
                break 'outer;
            }
            let Ok(e) = next else {
                skipped += 1;
                continue;
            };
            let Ok(m) = e.metadata() else {
                skipped += 1;
                continue;
            };
            if !allowed(&m) {
                if m.is_dir() {
                    iter.skip_current_dir();
                }
                skipped += 1;
                continue;
            }
            let path = e.path().to_path_buf();
            if m.is_dir() {
                if path == root_path {
                    continue;
                }
                if should_skip_dir(&path, root_path, is_home_root, 6) {
                    iter.skip_current_dir();
                    continue;
                }
                if e.file_name() == "node_modules" {
                    let nm_cache = path.join(".cache");
                    if nm_cache.is_dir()
                        && fuzzy(&nm_cache.to_string_lossy(), query)
                        && seen.insert(nm_cache.clone())
                    {
                        let (sz, cnt, sk) = dir_stats(&nm_cache, 50_000);
                        skipped += sk;
                        let (tier, advice) = classify_process_cache(&nm_cache, true);
                        rows.push(Row {
                            path: nm_cache,
                            size: sz,
                            group: 0,
                            detail: format!("过程缓存目录 · {cnt} 项"),
                            tier: Some(tier.into()),
                            advice: Some(advice.into()),
                        });
                    }
                    iter.skip_current_dir();
                    continue;
                }
                if is_process_cache_dir(&path) {
                    if fuzzy(&path.to_string_lossy(), query) && seen.insert(path.clone()) {
                        let (sz, cnt, sk) = dir_stats(&path, 50_000);
                        skipped += sk;
                        let (tier, advice) = classify_process_cache(&path, true);
                        rows.push(Row {
                            path,
                            size: sz,
                            group: 0,
                            detail: format!("过程缓存目录 · {cnt} 项"),
                            tier: Some(tier.into()),
                            advice: Some(advice.into()),
                        });
                    }
                    iter.skip_current_dir();
                    continue;
                }
            } else if m.is_file() && is_loose_temp_file(&path, m.len()) {
                if fuzzy(&path.to_string_lossy(), query) && seen.insert(path.clone()) {
                    let (tier, advice) = classify_process_cache(&path, false);
                    rows.push(Row {
                        path,
                        size: m.len(),
                        group: 0,
                        detail: "临时/日志文件".into(),
                        tier: Some(tier.into()),
                        advice: Some(advice.into()),
                    });
                }
            }
        }
    }
    rows.sort_by(|a, b| b.size.cmp(&a.size).then(a.path.cmp(&b.path)));
    let total = rows.len();
    rows.truncate(1000);
    Ok(json!({"rows": rows, "total": total, "skipped": skipped, "truncated": truncated}))
}

// ---------------------------------------------------------------------------
// 相似文件名 + 同内容改名归组（mode = 7）
// ---------------------------------------------------------------------------

fn strip_trailing_tag(mut s: String) -> String {
    let tags = [
        "最终版", "修改版", "确认版", "修订版", "打印版", "审阅版", "终稿", "定稿", "初稿",
        "草稿", "备份", "副本", "拷贝", "最新版", "新版", "旧版", "备份版", "copy", "backup",
        "final", "draft", "latest", "revised", "review", "edited", "fixed", "bak", "old", "new",
        "tmp", "temp", "dup", "duplicate",
    ];
    loop {
        let trimmed = s
            .trim_end_matches(|c: char| {
                matches!(c, ' ' | '_' | '-' | '.' | '（' | '）' | '(' | ')' | '[' | ']')
            })
            .to_string();
        let mut changed = trimmed != s;
        s = trimmed;
        // 去掉末尾括号编号 (1) / （2）
        if let Some(pos) = s.rfind('(').or_else(|| s.rfind('（')) {
            let tail = &s[pos..];
            let digits_only = tail
                .trim_matches(|c: char| matches!(c, '(' | ')' | '（' | '）' | ' '))
                .chars()
                .all(|c| c.is_ascii_digit());
            if digits_only && pos > 0 && tail.len() <= 8 {
                s.truncate(pos);
                changed = true;
            }
        }
        // 去掉末尾版本号 v1 / v2.3 / _01
        if let Some(pos) = s.rfind(|c: char| matches!(c, '_' | '-' | ' ' | '.')) {
            let tail = s[pos + 1..].to_lowercase();
            let is_ver = tail.starts_with('v')
                && tail.len() > 1
                && tail[1..].chars().all(|c| c.is_ascii_digit() || c == '.');
            let is_date = (tail.len() == 8 || tail.len() == 4)
                && tail.chars().all(|c| c.is_ascii_digit());
            if (is_ver || is_date) && pos > 0 {
                s.truncate(pos);
                changed = true;
            }
        }
        let lower = s.to_lowercase();
        for tag in tags {
            if lower.ends_with(tag) {
                let prefix_len = s.len().saturating_sub(tag.len());
                if prefix_len >= 2 {
                    let prev = s[..prefix_len].chars().last();
                    if tag.is_ascii() {
                        if matches!(
                            prev,
                            Some('_' | '-' | ' ' | '.' | '(' | '（' | '[' | ']' | '\0')
                        ) || (prev.is_some_and(|c| !c.is_ascii_alphanumeric()))
                        {
                            s.truncate(prefix_len);
                            changed = true;
                            break;
                        }
                    } else {
                        s.truncate(prefix_len);
                        changed = true;
                        break;
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    s
}

fn normalize_stem(path: &Path) -> String {
    let raw = path
        .file_stem()
        .unwrap_or_default()
        .to_string_lossy()
        .to_lowercase();
    let stripped = strip_trailing_tag(raw);
    stripped
        .chars()
        .filter(|c| !matches!(c, ' ' | '_' | '-' | '.' | '(' | ')' | '（' | '）' | '[' | ']'))
        .collect()
}

fn stem_bigrams(s: &str) -> HashSet<(char, char)> {
    let chars: Vec<char> = s.chars().collect();
    let mut set = HashSet::new();
    if chars.len() < 2 {
        return set;
    }
    for w in chars.windows(2) {
        set.insert((w[0], w[1]));
    }
    set
}

fn name_similarity(a: &str, b: &str) -> Option<(u32, String)> {
    if a.is_empty() || b.is_empty() {
        return None;
    }
    if a == b && a.chars().count() >= 2 {
        return Some((100, "相似命名 · 同词干".into()));
    }
    let la = a.chars().count();
    let lb = b.chars().count();
    let min_l = la.min(lb);
    let max_l = la.max(lb);
    if min_l >= 4 && (a.contains(b) || b.contains(a)) && min_l * 100 >= max_l * 55 {
        let pct = ((min_l * 100) / max_l) as u32;
        return Some((pct, format!("相似命名 {pct}%")));
    }
    if min_l >= 4 {
        let ga = stem_bigrams(a);
        let gb = stem_bigrams(b);
        let inter = ga.intersection(&gb).count();
        let denom = ga.len() + gb.len();
        if denom > 0 {
            let pct = ((200 * inter) / denom) as u32;
            if pct >= 62 {
                return Some((pct, format!("相似命名 {pct}%")));
            }
        }
    }
    None
}

fn format_diff_bytes(a: u64, b: u64) -> String {
    let diff = a.abs_diff(b);
    if diff == 0 {
        return "大小相同".into();
    }
    if diff >= 1_000_000_000 {
        format!("差 {:.2} GB", diff as f64 / 1e9)
    } else if diff >= 1_000_000 {
        format!("差 {:.1} MB", diff as f64 / 1e6)
    } else if diff >= 1_000 {
        format!("差 {:.0} KB", diff as f64 / 1e3)
    } else {
        format!("差 {diff} B")
    }
}

fn scan_similar(
    mut files: Vec<(PathBuf, u64, u64, String)>,
    skipped: usize,
    truncated: bool,
) -> R<V> {
    let mut size_counts: HashMap<u64, usize> = HashMap::new();
    for (_, sz, _, _) in &files {
        *size_counts.entry(*sz).or_insert(0) += 1;
    }

    // 预计算同大小 SHA-256，用于捕捉“完全改名的相同文件”。
    // 大范围全盘扫描时按体积降序限制哈希预算，避免卡在超大媒体库。
    let mut hashes: Vec<Option<[u8; 32]>> = vec![None; files.len()];
    let mut extra_skipped = skipped;
    if files.len() <= 5_000 {
        for (idx, (path, sz, _, _)) in files.iter().enumerate() {
            if *sz > 0 && *sz <= 256 * 1024 * 1024 && size_counts.get(sz).copied().unwrap_or(0) >= 2
            {
                match digest(path) {
                    Ok(h) => hashes[idx] = Some(h),
                    Err(_) => extra_skipped += 1,
                }
            }
        }
    } else {
        const MAX_HASH_FILES: usize = 4_000;
        const MAX_HASH_BYTES: u64 = 2 * 1024 * 1024 * 1024;
        let mut candidates: Vec<usize> = files
            .iter()
            .enumerate()
            .filter_map(|(idx, (_, sz, _, _))| {
                let cnt = size_counts.get(sz).copied().unwrap_or(0);
                if *sz >= 4096 && *sz <= 128 * 1024 * 1024 && (2..=200).contains(&cnt) {
                    Some(idx)
                } else {
                    None
                }
            })
            .collect();
        candidates.sort_by(|&a, &b| files[b].1.cmp(&files[a].1));
        let mut hashed_bytes = 0u64;
        for (n, idx) in candidates.into_iter().enumerate() {
            if n >= MAX_HASH_FILES || hashed_bytes >= MAX_HASH_BYTES {
                break;
            }
            let (path, sz, _, _) = &files[idx];
            hashed_bytes = hashed_bytes.saturating_add(*sz);
            match digest(path) {
                Ok(h) => hashes[idx] = Some(h),
                Err(_) => extra_skipped += 1,
            }
        }
    }

    // 保持按修改时间从新到旧排序；用同词干哈希表 + 2-gram 倒排索引避免 O(N^2)。
    let norm_stems: Vec<String> = files.iter().map(|(p, _, _, _)| normalize_stem(p)).collect();
    let stem_lens: Vec<usize> = norm_stems.iter().map(|s| s.chars().count()).collect();

    const MAX_POSTING: usize = 64;
    const MAX_CANDIDATES: usize = 24;
    let mut groups: Vec<(usize, Vec<(usize, String)>)> = Vec::new();
    let mut hash_group: HashMap<[u8; 32], usize> = HashMap::new();
    let mut exact_stem_group: HashMap<(String, String), usize> = HashMap::new();
    let mut bigram_index: HashMap<(String, (char, char)), Vec<usize>> = HashMap::new();

    for i in 0..files.len() {
        let mut target: Option<(usize, String)> = None;
        if let Some(h) = hashes[i] {
            if let Some(&gi) = hash_group.get(&h) {
                target = Some((gi, "内容完全一致 · 不同文件名".into()));
            }
        }
        let stem = &norm_stems[i];
        let ext = &files[i].3;
        if target.is_none() && stem_lens[i] >= 2 {
            if let Some(&gi) = exact_stem_group.get(&(ext.clone(), stem.clone())) {
                target = Some((gi, "相似命名 · 同词干".into()));
            }
        }
        let bgs = if target.is_none() && stem_lens[i] >= 4 {
            stem_bigrams(stem)
        } else {
            HashSet::new()
        };
        if target.is_none() && !bgs.is_empty() {
            let mut hit_counts: HashMap<usize, usize> = HashMap::new();
            for bg in &bgs {
                if let Some(list) = bigram_index.get(&(ext.clone(), *bg)) {
                    for &gi in list {
                        *hit_counts.entry(gi).or_insert(0) += 1;
                    }
                }
            }
            let mut cands: Vec<(usize, usize)> = hit_counts
                .into_iter()
                .filter(|&(_, cnt)| cnt >= 2)
                .collect();
            cands.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(&b.0)));
            for (gi, _) in cands.into_iter().take(MAX_CANDIDATES) {
                let anchor = groups[gi].0;
                if let Some((_score, label)) = name_similarity(&norm_stems[anchor], stem) {
                    target = Some((gi, label));
                    break;
                }
            }
        }
        if let Some((gi, label)) = target {
            groups[gi].1.push((i, label));
        } else {
            let gi = groups.len();
            if let Some(h) = hashes[i] {
                hash_group.entry(h).or_insert(gi);
            }
            if stem_lens[i] >= 2 {
                exact_stem_group
                    .entry((ext.clone(), stem.clone()))
                    .or_insert(gi);
            }
            if stem_lens[i] >= 4 {
                for bg in stem_bigrams(stem) {
                    let list = bigram_index.entry((ext.clone(), bg)).or_default();
                    if list.len() < MAX_POSTING {
                        list.push(gi);
                    }
                }
            }
            groups.push((i, vec![(i, "基准版本".into())]));
        }
    }

    let mut multi: Vec<(u64, Vec<Row>)> = Vec::new();
    for (anchor, members) in groups {
        if members.len() < 2 {
            continue;
        }
        let anchor_size = files[anchor].1;
        let group_bytes: u64 = members.iter().map(|(i, _)| files[*i].1).sum();
        let mut grp_rows = Vec::with_capacity(members.len());
        for (i, label) in members {
            let detail = if i == anchor {
                format!("基准 · {}", format_diff_bytes(files[i].1, anchor_size))
            } else {
                format!("{label} · {}", format_diff_bytes(files[i].1, anchor_size))
            };
            grp_rows.push(Row {
                path: files[i].0.clone(),
                size: files[i].1,
                group: 0,
                detail,
                tier: None,
                advice: None,
            });
        }
        multi.push((group_bytes, grp_rows));
    }

    multi.sort_by(|a, b| b.0.cmp(&a.0));
    let mut rows = Vec::new();
    for (idx, (_, grp)) in multi.into_iter().enumerate() {
        for mut r in grp {
            r.group = idx + 1;
            rows.push(r);
        }
    }
    let total = rows.len();
    rows.truncate(1000);
    // Avoid unused warning if files is consumed
    files.clear();
    Ok(json!({"rows": rows, "total": total, "skipped": extra_skipped, "truncated": truncated}))
}

// ---------------------------------------------------------------------------
// 本地文件包与内容摘要检查（子命令 inspect）
// ---------------------------------------------------------------------------

fn hex_digest(d: &[u8; 32]) -> String {
    d.iter().map(|b| format!("{b:02x}")).collect()
}

fn truncate_chars(s: &str, max_chars: usize) -> String {
    let mut out = String::new();
    for (i, c) in s.chars().enumerate() {
        if i >= max_chars {
            out.push('…');
            break;
        }
        out.push(c);
    }
    out
}

pub(crate) fn inspect(args: &[String]) -> R<V> {
    if args.len() < 3 {
        return Err("Provide at least one path to inspect".into());
    }
    let targets = &args[2..args.len().min(26)];
    let mut items = Vec::new();
    let mut entry_sets: Vec<(String, HashSet<String>)> = Vec::new();
    let mut text_sets: Vec<HashSet<u64>> = Vec::new();
    let mut shas: Vec<Option<String>> = Vec::new();

    for raw in targets {
        let p = Path::new(raw);
        if !p.is_absolute() {
            return Err("Paths must be absolute".into());
        }
        let meta = match fs::symlink_metadata(p) {
            Ok(m) => m,
            Err(_) => continue,
        };
        if !allowed(&meta) {
            continue;
        }
        let name = p
            .file_name()
            .unwrap_or_default()
            .to_string_lossy()
            .to_string();
        let modified = meta
            .modified()
            .ok()
            .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
            .map(|v| v.as_secs())
            .unwrap_or_default();
        let ext = p
            .extension()
            .unwrap_or_default()
            .to_string_lossy()
            .to_lowercase();

        let mut kind = "binary".to_string();
        let mut sha_opt: Option<String> = None;
        let mut entry_count: Option<usize> = None;
        let mut entries_preview: Vec<String> = Vec::new();
        let mut text_preview = String::new();
        let mut my_entry_set = HashSet::new();
        let mut my_text_grams = HashSet::new();

        if meta.is_dir() {
            kind = "dir".into();
            let mut list = Vec::new();
            if let Ok(rd) = fs::read_dir(p) {
                for ent in rd.flatten() {
                    let en = ent.file_name().to_string_lossy().to_string();
                    my_entry_set.insert(en.clone());
                    let sz = ent.metadata().map(|m| m.len()).unwrap_or(0);
                    list.push(format!("{en} ({sz}B)"));
                }
            }
            list.sort();
            entry_count = Some(list.len());
            entries_preview = list.into_iter().take(25).collect();
        } else if meta.is_file() {
            let sz = meta.len();
            if sz <= 128 * 1024 * 1024 {
                if let Ok(d) = digest(p) {
                    sha_opt = Some(hex_digest(&d));
                }
            }
            if matches!(
                ext.as_str(),
                "zip" | "pptx" | "docx" | "xlsx" | "epub" | "jar" | "apk" | "ipa"
            ) {
                let is_office_text = matches!(ext.as_str(), "pptx" | "docx");
                kind = if is_office_text { "office" } else { "zip" }.into();
                if let Ok(f) = File::open(p) {
                    if let Ok(mut z) = zip::ZipArchive::new(f) {
                        let total_z = z.len();
                        entry_count = Some(total_z);
                        let mut names_preview = Vec::new();
                        for i in 0..total_z.min(200) {
                            if let Ok(zf) = z.by_index(i) {
                                let zn = zf.name().to_string();
                                let zsz = zf.size();
                                my_entry_set.insert(zn.clone());
                                if names_preview.len() < 25 {
                                    names_preview.push(format!("{zn} ({zsz}B)"));
                                }
                            }
                        }
                        entries_preview = names_preview;
                    }
                }
                if is_office_text {
                    if let Ok(units) = pages(p, ext == "pptx") {
                        my_text_grams = grams(&units);
                        text_preview = truncate_chars(&units.join(" / "), 800);
                    }
                }
            } else if matches!(
                ext.as_str(),
                "md" | "txt"
                    | "json"
                    | "yaml"
                    | "yml"
                    | "toml"
                    | "csv"
                    | "xml"
                    | "html"
                    | "htm"
                    | "py"
                    | "swift"
                    | "rs"
                    | "ts"
                    | "tsx"
                    | "js"
                    | "jsx"
                    | "sh"
                    | "zsh"
                    | "log"
                    | "css"
            ) {
                kind = "text".into();
                if let Ok(f) = File::open(p) {
                    let mut buf = Vec::new();
                    let _ = f.take(1600).read_to_end(&mut buf);
                    let s = String::from_utf8_lossy(&buf).to_string();
                    my_text_grams = grams(&[s.clone()]);
                    text_preview = truncate_chars(&s, 800);
                }
            }
        }

        shas.push(sha_opt.clone());
        entry_sets.push((name.clone(), my_entry_set));
        text_sets.push(my_text_grams);
        items.push(json!({
            "path": p,
            "name": name,
            "size": meta.len(),
            "modified": modified,
            "kind": kind,
            "sha256": sha_opt,
            "entry_count": entry_count,
            "entries": entries_preview,
            "text_preview": text_preview,
        }));
    }

    let mut notes = Vec::new();
    if items.len() >= 2 {
        let non_empty_shas: Vec<&String> = shas.iter().filter_map(|x| x.as_ref()).collect();
        if non_empty_shas.len() == items.len()
            && non_empty_shas.iter().all(|s| *s == non_empty_shas[0])
        {
            notes.push("SHA-256 完全一致（内容逐字节相同）".to_string());
        } else {
            notes.push("内容并不完全相同，建议对比下方条目或正文差异".to_string());
        }
        let base_entries = &entry_sets[0].1;
        if !base_entries.is_empty() {
            for (other_name, other_entries) in entry_sets.iter().skip(1) {
                if other_entries.is_empty() {
                    continue;
                }
                let shared = base_entries.intersection(other_entries).count();
                let only_base: Vec<String> =
                    base_entries.difference(other_entries).take(5).cloned().collect();
                let only_other: Vec<String> =
                    other_entries.difference(base_entries).take(5).cloned().collect();
                let mut seg = format!("与 {other_name} 共有 {shared} 个包内条目");
                if !only_base.is_empty() {
                    seg.push_str(&format!("；仅基准有: {}", only_base.join(", ")));
                }
                if !only_other.is_empty() {
                    seg.push_str(&format!("；仅对方有: {}", only_other.join(", ")));
                }
                notes.push(seg);
            }
        }
        let base_grams = &text_sets[0];
        if !base_grams.is_empty() {
            for (idx, other_grams) in text_sets.iter().enumerate().skip(1) {
                if other_grams.is_empty() {
                    continue;
                }
                let inter = base_grams.intersection(other_grams).count();
                let pct = (200 * inter) / (base_grams.len() + other_grams.len()).max(1);
                notes.push(format!("与 {} 文本重合度约 {pct}%", entry_sets[idx].0));
            }
        }
    }

    Ok(json!({
        "items": items,
        "comparison": notes.join("；"),
    }))
}
// ---------------------------------------------------------------------------
// Agent 内置工具近期打开/访问路径提取（recent-opens + mode 8 保护）
// ---------------------------------------------------------------------------

fn decode_percent_spaces(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let bytes = s.as_bytes();
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(hex) = std::str::from_utf8(&bytes[i + 1..i + 3]) {
                if let Ok(val) = u8::from_str_radix(hex, 16) {
                    if val == b' ' {
                        out.push(' ');
                        i += 3;
                        continue;
                    }
                    if val < 128 && val.is_ascii_graphic() {
                        out.push(val as char);
                        i += 3;
                        continue;
                    }
                }
            }
        }
        // 安全按 UTF-8 字符步进
        let ch = s[i..].chars().next().unwrap();
        out.push(ch);
        i += ch.len_utf8();
    }
    out
}

fn is_path_delim(c: char, allow_space: bool) -> bool {
    if c.is_control() {
        return true;
    }
    if matches!(
        c,
        '"' | '\'' | '`' | '<' | '>' | '|' | '*' | '?' | '\\' | '\n' | '\r' | '\t' | '\0'
    ) {
        return true;
    }
    if !allow_space && c == ' ' {
        return true;
    }
    false
}

fn extract_home_paths_from_bytes(buf: &[u8], home_prefix: &str, out: &mut HashSet<PathBuf>) {
    let text = String::from_utf8_lossy(buf);
    let mut search_from = 0usize;
    while let Some(rel_idx) = text[search_from..].find(home_prefix) {
        let start = search_from + rel_idx;
        let prev_byte = if start > 0 {
            text.as_bytes()[start - 1]
        } else {
            0
        };
        let is_file_uri = start >= 7 && &text.as_bytes()[start - 7..start] == b"file://";
        let allow_space = is_file_uri || matches!(prev_byte, b'"' | b'\'' | b'`');
        let slice = &text[start..];
        let mut end = slice.len();
        for (off, ch) in slice.char_indices() {
            if off >= 1024 || is_path_delim(ch, allow_space) {
                end = off;
                break;
            }
        }
        let mut candidate = &slice[..end];
        if let Some(hash_pos) = candidate.find("#L") {
            candidate = &candidate[..hash_pos];
        } else if let Some(hash_pos) = candidate.find('#') {
            if is_file_uri {
                candidate = &candidate[..hash_pos];
            }
        }
        candidate = candidate.trim_end_matches(|c: char| {
            matches!(c, ',' | ';' | '.' | ')' | ']' | '}' | ':' | ' ')
        });
        if candidate.len() > home_prefix.len() && candidate.len() <= 1024 {
            let cleaned = if is_file_uri && candidate.contains('%') {
                decode_percent_spaces(candidate)
            } else {
                candidate.to_string()
            };
            if !cleaned.contains("..") {
                out.insert(PathBuf::from(cleaned));
            }
        }
        search_from = start + home_prefix.len();
        if search_from >= text.len() {
            break;
        }
    }
}

fn scan_trace_file(path: &Path, size: u64, home_prefix: &str, out: &mut HashSet<PathBuf>) {
    use std::io::{Seek, SeekFrom};
    let Ok(mut f) = File::open(path) else {
        return;
    };
    const FULL_LIMIT: u64 = 16 * 1024 * 1024;
    const HEAD_BYTES: usize = 2 * 1024 * 1024;
    const TAIL_BYTES: u64 = 14 * 1024 * 1024;
    if size <= FULL_LIMIT {
        let mut buf = Vec::with_capacity(size.min(FULL_LIMIT) as usize);
        if f.read_to_end(&mut buf).is_ok() {
            extract_home_paths_from_bytes(&buf, home_prefix, out);
        }
    } else {
        let mut head = vec![0u8; HEAD_BYTES];
        if let Ok(n) = f.read(&mut head) {
            extract_home_paths_from_bytes(&head[..n], home_prefix, out);
        }
        if f.seek(SeekFrom::End(-(TAIL_BYTES as i64))).is_ok() {
            let mut tail = Vec::with_capacity(TAIL_BYTES as usize);
            if f.read_to_end(&mut tail).is_ok() {
                extract_home_paths_from_bytes(&tail, home_prefix, out);
            }
        }
    }
}

fn collect_agent_recent_paths(cutoff: u64) -> (HashSet<PathBuf>, usize) {
    let home_dir = home();
    let home_prefix = format!("{}/", home_dir.to_string_lossy().trim_end_matches('/'));
    let mut out = HashSet::new();

    // 来源 1：AgentSweep 自身记录的任务输出与工作目录
    let tasks_path = store().join("tasks.json");
    if let Ok(raw) = fs::read(&tasks_path) {
        if let Ok(v) = serde_json::from_slice::<V>(&raw) {
            if let Some(arr) = v["tasks"].as_array() {
                for t in arr {
                    let t_time = t["time"].as_u64().unwrap_or(0);
                    if t_time >= cutoff {
                        if let Some(cwd) = t["cwd"].as_str() {
                            if !cwd.is_empty() {
                                out.insert(PathBuf::from(cwd));
                            }
                        }
                        if let Some(outs) = t["outputs"].as_array() {
                            for o in outs {
                                if let Some(s) = o.as_str() {
                                    if !s.is_empty() {
                                        out.insert(PathBuf::from(s));
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 来源 2：收集近期修改的 Agent 会话与访问痕迹文件
    let mut candidates: Vec<(u64, u64, PathBuf)> = Vec::new();
    let direct_files = [
        ".workbuddy/recent-visits.json",
        ".workbuddy-ai/recent-visits.json",
    ];
    for rel in direct_files {
        let p = home_dir.join(rel);
        if let Ok(m) = fs::metadata(&p) {
            if m.is_file() {
                let mt = m
                    .modified()
                    .ok()
                    .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
                    .map(|v| v.as_secs())
                    .unwrap_or(0);
                if mt >= cutoff {
                    candidates.push((mt, m.len(), p));
                }
            }
        }
    }

    let trace_dirs = [
        (".codex/sessions", false),
        (".workbuddy/projects", false),
        (".workbuddy/file-tree-manifests", false),
        (".workbuddy/artifact-index", false),
        (".workbuddy-ai/projects", false),
        (".dsh/sessions", false),
        (".claude/projects", false),
        (".gemini/antigravity/brain", true),
    ];
    for (rel, is_brain) in trace_dirs {
        let dir = home_dir.join(rel);
        if !dir.is_dir() {
            continue;
        }
        for e in WalkDir::new(&dir).follow_root_links(false).into_iter().flatten() {
            let Ok(m) = e.metadata() else { continue };
            if !m.is_file() || m.is_symlink() {
                continue;
            }
            let p = e.path();
            let name = e.file_name().to_string_lossy();
            let ext = p
                .extension()
                .map(|s| s.to_string_lossy().to_lowercase())
                .unwrap_or_default();
            if ext != "json" && ext != "jsonl" {
                continue;
            }
            if is_brain {
                if name == "transcript_full.jsonl"
                    && p.parent().is_some_and(|par| par.join("transcript.jsonl").is_file())
                {
                    continue;
                }
                if name != "transcript.jsonl" && ext == "jsonl" {
                    continue;
                }
            }
            let mt = m
                .modified()
                .ok()
                .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
                .map(|v| v.as_secs())
                .unwrap_or(0);
            if mt >= cutoff {
                candidates.push((mt, m.len(), p.to_path_buf()));
            }
        }
    }

    candidates.sort_by(|a, b| b.0.cmp(&a.0));
    const MAX_TOTAL_BYTES: u64 = 128 * 1024 * 1024;
    let mut total_bytes = 0u64;
    let mut scanned = 0usize;
    for (_, sz, p) in candidates {
        let charge = sz.min(16 * 1024 * 1024);
        if total_bytes.saturating_add(charge) > MAX_TOTAL_BYTES && scanned > 0 {
            break;
        }
        total_bytes = total_bytes.saturating_add(charge);
        scan_trace_file(&p, sz, &home_prefix, &mut out);
        scanned += 1;
    }
    (out, scanned)
}

pub(crate) fn recent_opens(args: &[String]) -> R<V> {
    let days = args
        .get(2)
        .and_then(|s| s.parse::<u64>().ok())
        .unwrap_or(30)
        .max(1);
    let cutoff = now().saturating_sub(days.saturating_mul(86_400));
    let (set, scanned_files) = collect_agent_recent_paths(cutoff);
    let mut paths: Vec<String> = set
        .iter()
        .map(|p| p.to_string_lossy().to_string())
        .collect();
    paths.sort();
    Ok(json!({
        "paths": paths,
        "count": paths.len(),
        "scanned_files": scanned_files,
    }))
}

// ---------------------------------------------------------------------------
// 历史长期未打开大文件扫描（mode = 8）
// ---------------------------------------------------------------------------

fn classify_stale_file(path: &Path, age_days: u64) -> (&'static str, String, &'static str) {
    let lower = path.to_string_lossy().to_lowercase().replace('\\', "/");
    let ext = path
        .extension()
        .map(|s| s.to_string_lossy().to_lowercase())
        .unwrap_or_default();
    let is_protected_core = [
        "/memory/",
        "/memory.md",
        "/identity.md",
        "/soul.md",
        "/user.md",
        "/auth/",
        "/security/",
        "/skills/",
        "/workbuddy.db",
        "/credentials.json",
        "/provider_config.json",
        "/.zcode/cli/exec/",
        "/cookies",
        "/local storage/",
        "/indexeddb/",
        "/opinion-monitor/data/",
        "/xhs-monitor/data/",
        "/containers/com.tencent.xinwechat/",
    ]
    .iter()
    .any(|pat| lower.contains(pat));
    if is_protected_core {
        return (
            "keep",
            format!("已 {age_days} 天未打开 · 核心记忆/登录态/数据库"),
            "核心记忆、账号登录态、业务数据或微信文件，切勿删除",
        );
    }
    if ["/modify_backup_v2/", "/cachestorage/", "/editor-sdk-backup/"]
        .iter().any(|pat| lower.contains(pat)) {
        return ("caution", format!("{age_days} 天无使用记录 · 备份或离线资源"),
                "可能丢失回退版本或网页离线资源，需人工复核");
    }
    if ["/code cache/", "/gpucache/", "/default/cache/"]
        .iter().any(|pat| lower.contains(pat)) {
        return ("safe", format!("{age_days} 天无使用记录 · 浏览器缓存"),
                "通常可重建的浏览器缓存，先退出对应应用");
    }
    let is_chat_transcript = [
        "/.workbuddy/projects/",
        "/.workbuddy-ai/projects/",
        "/.codex/sessions/",
        "/.dsh/sessions/",
    ]
    .iter()
    .any(|pat| lower.contains(pat));
    if is_chat_transcript {
        return (
            "caution",
            format!("已 {age_days} 天未打开 · 历史对话记录"),
            "历史对话逐字记录：删除仅移除该任务聊天过程，不影响长期记忆 MEMORY.md；请按需点进子目录清理",
        );
    }
    let is_safe_path = [
        "/library/caches/",
        "/.cache/",
        "/tmp/",
        "/.tmp/",
        "/.npm/",
        "/.bun/",
        "/.gradle/",
        "/update_download/",
        "/sparkle/",
        "/ddbuild/dl/",
        "/ddbuild/~/",
    ]
    .iter()
    .any(|pat| lower.contains(pat));
    if is_safe_path
        || matches!(
            ext.as_str(),
            "dmg" | "pkg" | "log" | "tmp" | "temp" | "bak" | "crdownload" | "part"
        )
    {
        return (
            "safe",
            format!("已 {age_days} 天未打开 · 缓存/日志/安装包"),
            "长期未使用的缓存、旧日志或安装包，移入废纸篓不影响正式文档与代码",
        );
    }
    let is_caution_path = [
        "/workbuddy/",
        "/workbuddy ai/",
        "/.workbuddy/",
        "/.workbuddy-ai/",
        "/.codex/",
        "/.gemini/",
        "/.dsh/",
        "/doubao/",
        "/larkshell/",
        "/antigravity/",
        "/ddbuild/",
        "/downloads/",
        "/.backup/",
    ]
    .iter()
    .any(|pat| lower.contains(pat));
    if is_caution_path
        || matches!(
            ext.as_str(),
            "zip" | "tar" | "gz" | "tgz" | "7z" | "rar" | "jsonl" | "mp4" | "mov" | "mkv"
        )
    {
        return (
            "caution",
            format!("已 {age_days} 天未打开 · Agent过程/下载/压缩包"),
            "长期未打开的 Agent 过程文件、下载包或大媒体，确认不再需要后可移入废纸篓",
        );
    }
    (
        "keep",
        format!("已 {age_days} 天未打开 · 个人/项目文件"),
        "长期未打开的个人文档、项目或游戏文件，删除前请先打开核对",
    )
}

fn scan_stale_files(
    roots: &[String],
    query: &str,
    min_age_days: u64,
    min_size_mb: u64,
) -> R<V> {
    const MAX_VISITED: usize = 400_000;
    let home_dir = home();
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs();
    let age_days_req = if min_age_days == 0 { 30 } else { min_age_days };
    let min_age_secs = age_days_req.saturating_mul(86_400);
    let cutoff = now.saturating_sub(min_age_secs);
    let (agent_recent, _) = collect_agent_recent_paths(cutoff);
    let min_bytes = (if min_size_mb == 0 { 10 } else { min_size_mb }).saturating_mul(1_000_000);
    let mut rows = Vec::new();
    let mut seen = HashSet::new();
    let mut skipped = 0usize;
    let mut agent_protected = 0usize;
    let mut visited = 0usize;
    let mut truncated = false;
    'outer: for root in roots {
        let root_path = Path::new(root);
        if !root_path.is_absolute() || !root_path.is_dir() {
            return Err("Invalid folder".into());
        }
        let is_home_root = root_path == home_dir
            || fs::canonicalize(root_path).ok() == fs::canonicalize(&home_dir).ok();
        let mut iter = WalkDir::new(root_path).follow_root_links(false).into_iter();
        while let Some(next) = iter.next() {
            visited += 1;
            if visited >= MAX_VISITED {
                truncated = true;
                break 'outer;
            }
            let Ok(e) = next else {
                skipped += 1;
                continue;
            };
            let Ok(m) = e.metadata() else {
                skipped += 1;
                continue;
            };
            if !allowed(&m) {
                if m.is_dir() {
                    iter.skip_current_dir();
                }
                skipped += 1;
                continue;
            }
            let path = e.path().to_path_buf();
            if m.is_dir() {
                if path != root_path && should_skip_dir(&path, root_path, is_home_root, 8) {
                    iter.skip_current_dir();
                }
                continue;
            }
            if !m.is_file() || m.len() < min_bytes {
                continue;
            }
            let mtime = m
                .modified()
                .ok()
                .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
                .map(|v| v.as_secs())
                .unwrap_or(0);
            let atime = m
                .accessed()
                .ok()
                .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
                .map(|v| v.as_secs())
                .unwrap_or(0);
            let last_touch = mtime.max(atime);
            if last_touch > 0 && now.saturating_sub(last_touch) >= min_age_secs {
                if agent_recent.contains(&path) {
                    agent_protected += 1;
                    continue;
                }
                if fuzzy(&path.to_string_lossy(), query) && seen.insert(path.clone()) {
                    let age_days = now.saturating_sub(last_touch) / 86_400;
                    let (tier, detail, advice) = classify_stale_file(&path, age_days);
                    rows.push(Row {
                        path,
                        size: m.len(),
                        group: 0,
                        detail,
                        tier: Some(tier.into()),
                        advice: Some(advice.into()),
                    });
                }
            }
        }
    }
    rows.sort_by(|a, b| b.size.cmp(&a.size).then(a.path.cmp(&b.path)));
    let total = rows.len();
    rows.truncate(1000);
    Ok(json!({
        "rows": rows,
        "total": total,
        "skipped": skipped,
        "truncated": truncated,
        "agent_protected": agent_protected,
    }))
}

mod review;
pub(crate) use review::deep_review;

pub(crate) fn scan(args: &[String]) -> R<V> {
    if args.len() < 7 {
        return Err("Select a folder".into());
    }
    let mode = args[2].parse::<u8>()?;
    let query = args[3].to_lowercase();
    let since = args[4].parse::<u64>()?;
    let until = args[5].parse::<u64>()?;
    if mode == 6 {
        return scan_process_caches(&args[6..], &query);
    }
    if mode == 8 {
        return scan_stale_files(&args[6..], &query, since, until);
    }
    let video = if mode == 4 { Some(ffmpeg()?) } else { None };
    const MAX_FILES: usize = 250_000;
    let home_dir = home();
    let mut skipped = 0usize;
    let mut truncated = false;
    let mut files = Vec::new();
    let mut seen = HashSet::new();
    let mut sizes = HashMap::new();
    #[cfg(unix)]
    let mut links = HashSet::new();
    'roots: for root in &args[6..] {
        let root_path = Path::new(root);
        if !root_path.is_absolute() || !root_path.is_dir() {
            return Err("Invalid folder".into());
        }
        let is_home_root = root_path == home_dir
            || fs::canonicalize(root_path).ok() == fs::canonicalize(&home_dir).ok();
        let mut iter = WalkDir::new(root_path).follow_root_links(false).into_iter();
        while let Some(e) = iter.next() {
            let Ok(e) = e else {
                skipped += 1;
                continue;
            };
            let Ok(m) = e.metadata() else {
                skipped += 1;
                continue;
            };
            if !allowed(&m) || e.file_name() == ".agentsweep" {
                if m.is_dir() {
                    iter.skip_current_dir()
                }
                skipped += 1;
                continue;
            }
            if m.is_dir() {
                if e.path() != root_path && should_skip_dir(e.path(), root_path, is_home_root, mode)
                {
                    iter.skip_current_dir();
                }
                continue;
            }
            if !m.is_file() {
                continue;
            }
            let path = e.into_path();
            let ext = path
                .extension()
                .unwrap_or_default()
                .to_string_lossy()
                .to_lowercase();
            let t = m
                .modified()
                .ok()
                .and_then(|x| x.duration_since(UNIX_EPOCH).ok())
                .map(|v| v.as_secs())
                .unwrap_or_default();
            if !match mode {
                0 | 1 | 7 => true,
                2 => matches!(ext.as_str(), "jpg" | "jpeg" | "png" | "bmp" | "webp"),
                3 => matches!(ext.as_str(), "pptx" | "docx"),
                4 => matches!(ext.as_str(), "mp4" | "mov" | "mkv" | "webm" | "avi" | "m4v"),
                5 => since > 0 && t >= since && t <= until,
                _ => false,
            } {
                continue;
            }
            if !fuzzy(&path.to_string_lossy(), &query) || !seen.insert(path.clone()) {
                continue;
            }
            #[cfg(unix)]
            if mode == 1 {
                use std::os::unix::fs::MetadataExt;
                if m.nlink() > 1 && !links.insert((m.dev(), m.ino())) {
                    continue;
                }
            }
            *sizes.entry(m.len()).or_insert(0usize) += 1;
            files.push((path, m.len(), t, ext));
            if files.len() >= MAX_FILES {
                truncated = true;
                break 'roots;
            }
        }
    }
    files.sort_by(|a, b| b.2.cmp(&a.2).then(a.0.cmp(&b.0)));
    let mut rows = vec![];
    if mode == 0 || mode == 5 {
        let total = files.len();
        for (path, size, t, _) in files.into_iter().take(1000) {
            rows.push(Row {
                path,
                size,
                detail: t.to_string(),
                group: 0,
                tier: None,
                advice: None,
            })
        }
        return Ok(json!({"rows":rows,"skipped":skipped,"total":total,"truncated":truncated}));
    }
    if mode == 7 {
        return scan_similar(files, skipped, truncated);
    }
    let large_exact = mode == 1 && files.len() > 5_000;
    if large_exact {
        files.retain(|(_, size, _, _)| {
            *size >= 4096
                && *size <= 512 * 1024 * 1024
                && (2..=200).contains(&sizes.get(size).copied().unwrap_or(0))
        });
        files.sort_by(|a, b| b.1.cmp(&a.1).then(b.2.cmp(&a.2)).then(a.0.cmp(&b.0)));
    }
    let mut hashed_files = 0usize;
    let mut hashed_bytes = 0u64;
    const MAX_HASH_FILES: usize = 5_000;
    const MAX_HASH_BYTES: u64 = 4 * 1024 * 1024 * 1024;
    let mut groups: Vec<(Signature, Vec<Row>)> = vec![];
    let mut by_hash = HashMap::new();
    let mut text_memory = 0usize;
    for (path, size, _, ext) in files {
        if mode == 1 && sizes[&size] < 2 {
            continue;
        }
        if large_exact {
            if hashed_files >= MAX_HASH_FILES || hashed_bytes >= MAX_HASH_BYTES {
                truncated = true;
                break;
            }
            hashed_files += 1;
            hashed_bytes = hashed_bytes.saturating_add(size);
        }
        let make = || -> R<(Signature, String)> {
            Ok(match mode {
                1 => (Signature::Exact(digest(&path)?), "SHA-256".into()),
                2 => {
                    let mut rd = ImageReader::open(&path)?;
                    let mut limits = image::Limits::default();
                    limits.max_alloc = Some(160 * 1024 * 1024);
                    limits.max_image_width = Some(16000);
                    limits.max_image_height = Some(16000);
                    rd.limits(limits);
                    let img = rd.decode()?;
                    let (w, h) = img.dimensions();
                    (Signature::Pixels(vec![print(&img)]), format!("{w}×{h}"))
                }
                3 => {
                    let p = pages(&path, ext == "pptx")?;
                    let n = p.len();
                    (
                        Signature::Text(ext.clone(), grams(&p), p),
                        format!("{n} units"),
                    )
                }
                4 => {
                    let v = frames(&path, video.as_ref().unwrap())?;
                    let n = v.len();
                    (Signature::Pixels(v), format!("{n} frames"))
                }
                _ => unreachable!(),
            })
        };
        let Ok((sig, mut detail)) = make() else {
            skipped += 1;
            continue;
        };
        if let Signature::Text(_, set, pages) = &sig {
            text_memory +=
                set.capacity() * 16 + pages.iter().map(|p| p.capacity() + 24).sum::<usize>();
            if text_memory > 128 * 1024 * 1024 {
                return Err("Document set too large / 请缩小文档比对范围".into());
            }
        }
        let mut index = None;
        let mut alias = false;
        let range = if let Signature::Exact(hash) = &sig {
            let i = *by_hash.entry(*hash).or_insert(groups.len());
            i..(i + 1).min(groups.len())
        } else {
            0..groups.len()
        };
        for i in range {
            let (s, g) = &groups[i];
            if cfg!(windows)
                && mode == 1
                && g.iter()
                    .any(|r| same_file::is_same_file(&r.path, &path).unwrap_or(true))
            {
                alias = true;
                break;
            }
            match s.matches(&sig, &g[0].path, &path) {
                Ok(Some(d)) => {
                    detail.push_str(" · ");
                    detail.push_str(&d);
                    index = Some(i);
                    break;
                }
                Err(_) => {
                    skipped += 1;
                    alias = true;
                    break;
                }
                _ => {}
            }
        }
        if alias {
            continue;
        }
        let i = index.unwrap_or_else(|| {
            groups.push((sig, vec![]));
            groups.len() - 1
        });
        groups[i].1.push(Row {
            path,
            size,
            group: 0,
            detail,
            tier: None,
            advice: None,
        });
    }
    let mut multi_groups: Vec<Vec<Row>> = groups
        .into_iter()
        .filter_map(|(_, g)| if g.len() > 1 { Some(g) } else { None })
        .collect();
    if mode == 1 {
        multi_groups.sort_by(|a, b| {
            let waste = |g: &Vec<Row>| g[0].size.saturating_mul((g.len() - 1) as u64);
            waste(b).cmp(&waste(a))
        });
    }
    for (i, g) in multi_groups.into_iter().enumerate() {
        for mut r in g {
            r.group = i + 1;
            rows.push(r)
        }
    }
    let total = rows.len();
    rows.truncate(1000);
    Ok(json!({"rows":rows,"total":total,"skipped":skipped,"truncated":truncated}))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn temp_dir(tag: &str) -> PathBuf {
        let p = env::temp_dir().join(format!(
            "agentsweep-unit-{}-{}-{}",
            tag,
            std::process::id(),
            SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir_all(&p).unwrap();
        p
    }

    #[test]
    fn process_cache_mode_detects_dirs_and_temp_files() {
        let root = temp_dir("proc");
        fs::create_dir_all(root.join(".build/cache")).unwrap();
        fs::write(root.join(".build/cache/blob.bin"), vec![1u8; 4096]).unwrap();
        fs::create_dir_all(root.join("node_modules/.cache/vite")).unwrap();
        fs::write(root.join("node_modules/.cache/vite/dep.js"), vec![2u8; 2048]).unwrap();
        fs::create_dir_all(root.join("src")).unwrap();
        fs::write(root.join("src/app.rs"), "fn main() {}").unwrap();
        fs::write(root.join("draft.tmp"), vec![3u8; 512]).unwrap();

        let args = vec![
            "core".into(),
            "scan".into(),
            "6".into(),
            "".into(),
            "0".into(),
            "0".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let rows = v["rows"].as_array().unwrap();
        let find_row = |suffix: &str| {
            rows.iter()
                .find(|r| Path::new(r["path"].as_str().unwrap()).ends_with(suffix))
        };
        assert_eq!(find_row(".build").unwrap()["tier"].as_str(), Some("caution"));
        assert_eq!(
            find_row("node_modules/.cache").unwrap()["tier"].as_str(),
            Some("safe")
        );
        assert_eq!(find_row("draft.tmp").unwrap()["tier"].as_str(), Some("safe"));
        assert!(find_row("draft.tmp").unwrap()["advice"].as_str().is_some());
        assert!(find_row("app.rs").is_none());
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn process_cache_skips_git_and_node_modules_interior() {
        let root = temp_dir("proc-skip");
        fs::create_dir_all(root.join(".git")).unwrap();
        fs::write(root.join(".git/debug.log"), b"git-log").unwrap();
        fs::create_dir_all(root.join("node_modules/pkg")).unwrap();
        fs::write(root.join("node_modules/pkg/debug.log"), b"pkg-log").unwrap();
        fs::create_dir_all(root.join("node_modules/.cache/vite")).unwrap();
        fs::write(root.join("node_modules/.cache/vite/dep.js"), b"dep").unwrap();

        let args = vec![
            "core".into(),
            "scan".into(),
            "6".into(),
            "".into(),
            "0".into(),
            "0".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let paths: Vec<String> = v["rows"]
            .as_array()
            .unwrap()
            .iter()
            .map(|r| r["path"].as_str().unwrap().replace('\\', "/"))
            .collect();
        assert!(paths.iter().any(|p| p.ends_with("node_modules/.cache")));
        assert!(!paths.iter().any(|p| p.contains(".git/")));
        assert!(!paths.iter().any(|p| p.contains("node_modules/pkg")));
        assert_eq!(v["truncated"].as_bool(), Some(false));
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn similar_mode_groups_versions_and_renamed_exact_copies() {
        let root = temp_dir("sim");
        fs::write(root.join("方案_v1.pdf"), b"pdf-version-1-data").unwrap();
        fs::write(root.join("方案_终稿(2).pdf"), b"pdf-version-2-data-longer").unwrap();
        fs::write(root.join("report_20261225.md"), b"# Report A").unwrap();
        fs::write(root.join("report_copy.md"), b"# Report B revised").unwrap();
        fs::write(root.join("alpha.txt"), b"identical-secret-content-12345").unwrap();
        fs::write(root.join("completely_different.txt"), b"identical-secret-content-12345").unwrap();
        fs::write(root.join("unrelated_photo.png"), b"png-bytes").unwrap();

        let args = vec![
            "core".into(),
            "scan".into(),
            "7".into(),
            "".into(),
            "0".into(),
            "0".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let rows = v["rows"].as_array().unwrap();
        let group_of = |suffix: &str| {
            rows.iter()
                .find(|r| Path::new(r["path"].as_str().unwrap()).ends_with(suffix))
                .map(|r| r["group"].as_u64().unwrap())
        };
        assert_eq!(group_of("方案_v1.pdf"), group_of("方案_终稿(2).pdf"));
        assert!(group_of("方案_v1.pdf").is_some());
        assert_eq!(group_of("report_20261225.md"), group_of("report_copy.md"));
        assert_eq!(group_of("alpha.txt"), group_of("completely_different.txt"));
        assert!(group_of("unrelated_photo.png").is_none());
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn similar_mode_indexed_bigrams_match_near_names() {
        let root = temp_dir("sim-bg");
        fs::write(root.join("product_roadmap_draft.pdf"), b"v1").unwrap();
        fs::write(root.join("product_roadmap_review_2026.pdf"), b"v2-longer").unwrap();
        fs::write(root.join("季度经营复盘报告.pptx"), b"ppt-1").unwrap();
        fs::write(root.join("季度经营复盘总结报告.pptx"), b"ppt-2-longer").unwrap();
        fs::write(root.join("完全无关表格.xlsx"), b"xlsx").unwrap();

        let args = vec![
            "core".into(),
            "scan".into(),
            "7".into(),
            "".into(),
            "0".into(),
            "0".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let rows = v["rows"].as_array().unwrap();
        let group_of = |suffix: &str| {
            rows.iter()
                .find(|r| Path::new(r["path"].as_str().unwrap()).ends_with(suffix))
                .map(|r| r["group"].as_u64().unwrap())
        };
        assert_eq!(
            group_of("product_roadmap_draft.pdf"),
            group_of("product_roadmap_review_2026.pdf")
        );
        assert!(group_of("product_roadmap_draft.pdf").is_some());
        assert_eq!(
            group_of("季度经营复盘报告.pptx"),
            group_of("季度经营复盘总结报告.pptx")
        );
        assert!(group_of("季度经营复盘报告.pptx").is_some());
        assert!(group_of("完全无关表格.xlsx").is_none());
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn inspect_reads_zip_entries_and_diffs() {
        let root = temp_dir("inspect");
        let z1 = root.join("bundle_v1.zip");
        let z2 = root.join("bundle_v2.zip");
        {
            let mut w = zip::ZipWriter::new(File::create(&z1).unwrap());
            let opts = zip::write::SimpleFileOptions::default();
            w.start_file("shared.txt", opts).unwrap();
            w.write_all(b"hello").unwrap();
            w.start_file("only_v1.txt", opts).unwrap();
            w.write_all(b"old").unwrap();
            w.finish().unwrap();
        }
        {
            let mut w = zip::ZipWriter::new(File::create(&z2).unwrap());
            let opts = zip::write::SimpleFileOptions::default();
            w.start_file("shared.txt", opts).unwrap();
            w.write_all(b"hello").unwrap();
            w.start_file("only_v2.txt", opts).unwrap();
            w.write_all(b"new").unwrap();
            w.finish().unwrap();
        }
        let args = vec![
            "core".into(),
            "inspect".into(),
            z1.to_string_lossy().to_string(),
            z2.to_string_lossy().to_string(),
        ];
        let v = inspect(&args).unwrap();
        let comp = v["comparison"].as_str().unwrap();
        assert!(comp.contains("共有 1 个包内条目"));
        assert!(comp.contains("only_v1.txt"));
        assert!(comp.contains("only_v2.txt"));
        assert_eq!(v["items"][0]["entry_count"].as_u64(), Some(2));
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn stale_mode_classifies_unopened_files() {
        let root = temp_dir("stale");
        let old_dmg = root.join("old_installer.dmg");
        let old_doc = root.join("archive_note.txt");
        let fresh_dmg = root.join("fresh_installer.dmg");
        let small_old = root.join("tiny_old.dmg");
        fs::write(&old_dmg, vec![1u8; 1_100_000]).unwrap();
        fs::write(&old_doc, vec![2u8; 1_100_000]).unwrap();
        fs::write(&fresh_dmg, vec![3u8; 1_100_000]).unwrap();
        fs::write(&small_old, vec![4u8; 1024]).unwrap();
        for p in [&old_dmg, &old_doc, &small_old] {
            let status = Command::new("touch")
                .args(["-t", "202501010000"])
                .arg(p)
                .status()
                .unwrap();
            assert!(status.success());
        }
        let args = vec![
            "core".into(),
            "scan".into(),
            "8".into(),
            "".into(),
            "30".into(),
            "1".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let rows = v["rows"].as_array().unwrap();
        let find = |suffix: &str| {
            rows.iter()
                .find(|r| Path::new(r["path"].as_str().unwrap()).ends_with(suffix))
        };
        assert_eq!(find("old_installer.dmg").unwrap()["tier"].as_str(), Some("safe"));
        assert_eq!(find("archive_note.txt").unwrap()["tier"].as_str(), Some("keep"));
        assert!(find("fresh_installer.dmg").is_none());
        assert!(find("tiny_old.dmg").is_none());
        assert_eq!(v["truncated"].as_bool(), Some(false));
        let _ = fs::remove_dir_all(root);
    }

    #[test]
    fn stale_mode_respects_agent_tool_open_traces() {
        let mut extracted = HashSet::new();
        let sample = br#"{"tool":"read_file","path":"/Users/tester/Docs/My Report.pdf"} file:///Users/tester/Slides/Q4%20Deck.pptx#L1-L10"#;
        extract_home_paths_from_bytes(sample, "/Users/tester/", &mut extracted);
        assert!(extracted.contains(Path::new("/Users/tester/Docs/My Report.pdf")));
        assert!(extracted.contains(Path::new("/Users/tester/Slides/Q4 Deck.pptx")));
    }

    #[test]
    fn surgical_workbuddy_and_browser_cache_rules() {
        let root = temp_dir("surgical");
        fs::create_dir_all(root.join("sessions/abc/modify_backup_v2")).unwrap();
        fs::write(root.join("sessions/abc/modify_backup_v2/snap.pptx"), vec![1u8; 512]).unwrap();
        fs::create_dir_all(root.join("xhs-profile/Default/Cache/Cache_Data")).unwrap();
        fs::write(root.join("xhs-profile/Default/Cache/Cache_Data/f_001"), vec![2u8; 512]).unwrap();
        fs::create_dir_all(root.join("xhs-profile/Default/Service Worker/CacheStorage")).unwrap();
        fs::write(
            root.join("xhs-profile/Default/Service Worker/CacheStorage/entry"),
            vec![3u8; 512],
        )
        .unwrap();
        fs::write(root.join("xhs-profile/Default/Cookies"), b"keep-me").unwrap();
        fs::write(root.join("MEMORY.md"), b"keep-memory").unwrap();

        let args = vec![
            "core".into(),
            "scan".into(),
            "6".into(),
            "".into(),
            "0".into(),
            "0".into(),
            root.to_string_lossy().to_string(),
        ];
        let v = scan(&args).unwrap();
        let rows = v["rows"].as_array().unwrap();
        let find = |suffix: &str| {
            rows.iter()
                .find(|r| Path::new(r["path"].as_str().unwrap()).ends_with(suffix))
        };
        assert_eq!(find("modify_backup_v2").unwrap()["tier"].as_str(), Some("caution"));
        assert_eq!(find("Default/Cache").unwrap()["tier"].as_str(), Some("safe"));
        assert_eq!(find("CacheStorage").unwrap()["tier"].as_str(), Some("caution"));
        assert!(find("Cookies").is_none());
        assert!(find("MEMORY.md").is_none());

        assert_eq!(
            classify_stale_file(Path::new("/Users/u/.workbuddy/MEMORY.md"), 60).0,
            "keep"
        );
        assert_eq!(
            classify_stale_file(Path::new("/Users/u/.workbuddy/workbuddy.db"), 60).0,
            "keep"
        );
        assert_eq!(
            classify_stale_file(
                Path::new("/Users/u/.workbuddy/workspace/sessions/1/modify_backup_v2/a.pptx"),
                60
            )
            .0,
            "caution"
        );
        let (chat_tier, _, chat_advice) = classify_stale_file(
            Path::new("/Users/u/.workbuddy/projects/demo/chat.jsonl"),
            60,
        );
        assert_eq!(chat_tier, "caution");
        assert!(chat_advice.contains("MEMORY.md"));
        let _ = fs::remove_dir_all(root);
    }
}
