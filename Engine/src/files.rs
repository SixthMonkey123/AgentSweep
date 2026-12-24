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
pub(crate) fn scan(args: &[String]) -> R<V> {
    if args.len() < 7 {
        return Err("Select a folder".into());
    }
    let mode = args[2].parse::<u8>()?;
    let query = args[3].to_lowercase();
    let since = args[4].parse::<u64>()?;
    let until = args[5].parse::<u64>()?;
    let video = if mode == 4 { Some(ffmpeg()?) } else { None };
    let mut skipped = 0usize;
    let mut files = Vec::new();
    let mut seen = HashSet::new();
    let mut sizes = HashMap::new();
    #[cfg(unix)]
    let mut links = HashSet::new();
    for root in &args[6..] {
        if !Path::new(root).is_absolute() || !Path::new(root).is_dir() {
            return Err("Invalid folder".into());
        }
        let mut iter = WalkDir::new(root).follow_root_links(false).into_iter();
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
                0 | 1 => true,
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
            if files.len() >= 200000 {
                return Err("Select a smaller folder (200,000+)".into());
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
            })
        }
        return Ok(json!({"rows":rows,"skipped":skipped,"total":total}));
    }
    let mut groups: Vec<(Signature, Vec<Row>)> = vec![];
    let mut by_hash = HashMap::new();
    let mut text_memory = 0usize;
    for (path, size, _, ext) in files {
        if mode == 1 && sizes[&size] < 2 {
            continue;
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
        });
    }
    for (i, (_, g)) in groups.into_iter().filter(|(_, g)| g.len() > 1).enumerate() {
        for mut r in g {
            r.group = i + 1;
            rows.push(r)
        }
    }
    let total = rows.len();
    rows.truncate(1000);
    Ok(json!({"rows":rows,"total":total,"skipped":skipped}))
}
