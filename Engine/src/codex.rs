//! Read only lifecycle metadata from recent Codex rollouts when hooks are missing.
//! Never interpret assistant messages, tool arguments, credentials, or prompts.
use super::*;
use std::io::{BufRead, BufReader, Seek, SeekFrom};
use walkdir::WalkDir;

#[derive(Deserialize)]
struct Record {
    #[serde(rename = "type")]
    kind: String,
    payload: Payload,
}
#[derive(Default, Deserialize)]
#[serde(default)]
struct Payload {
    #[serde(rename = "type")]
    kind: String,
    session_id: String,
    id: String,
    turn_id: String,
    started_at: u64,
    completed_at: u64,
    source: Option<String>,
    cwd: String,
}

fn extract(path: &Path, size: u64) -> R<Option<Task>> {
    let mut f = BufReader::new(File::open(path)?);
    let mut header = Vec::new();
    (&mut f).take(1024 * 1024).read_until(b'\n', &mut header)?;
    let Ok(meta) = serde_json::from_slice::<Record>(&header) else {
        return Ok(None);
    };
    let m = meta.payload;
    let sid = if m.session_id.is_empty() {
        m.id
    } else {
        m.session_id
    };
    if meta.kind != "session_meta"
        || sid.is_empty()
        || !matches!(
            m.source.as_deref(),
            Some("cli" | "vscode" | "desktop" | "exec")
        )
    {
        return Ok(None);
    }
    let offset = size.saturating_sub(2 * 1024 * 1024);
    f.seek(SeekFrom::Start(offset))?;
    let mut tail = Vec::new();
    f.take(size - offset).read_to_end(&mut tail)?;
    // Skip an incomplete last record during a concurrent append.
    for line in tail.rsplit(|&c| c == b'\n').skip(1) {
        if !line.starts_with(b"{")
            || !line[..line.len().min(120)]
                .windows(11)
                .any(|w| w == b"\"event_msg\"")
        {
            continue;
        }
        let Ok(event) = serde_json::from_slice::<Record>(line) else {
            continue;
        };
        if event.kind != "event_msg" {
            continue;
        }
        let e = event.payload;
        let status = match e.kind.as_str() {
            "task_started" => "running",
            "task_complete" => "ended",
            "turn_aborted" => "interrupted",
            _ => continue,
        };
        let time = if status == "running" {
            e.started_at
        } else {
            e.completed_at
        };
        if time == 0
            || e.turn_id.is_empty()
            || time > now() + 30
            || now().saturating_sub(time) > 86400
        {
            return Ok(None);
        }
        return Ok(Some(Task {
            key: token(&format!("Codex/{sid}")),
            source: "Codex".into(),
            turn: token(&e.turn_id),
            cwd: if Path::new(&m.cwd).is_absolute() {
                m.cwd
            } else {
                String::new()
            },
            start: if e.started_at == 0 {
                time
            } else {
                e.started_at
            },
            time,
            status: status.into(),
            evidence: "session".into(),
            ..Default::default()
        }));
    }
    Ok(None)
}

pub(super) fn changes(state: &State) -> R<Vec<(String, u64, Option<Task>)>> {
    let dir = config("Codex")?.with_file_name("sessions");
    if !dir.is_dir() || dir.is_symlink() {
        return Ok(Vec::new());
    }
    let mut files = Vec::new();
    for entry in WalkDir::new(dir)
        .follow_root_links(false)
        .max_depth(4)
        .into_iter()
        .flatten()
    {
        if !entry.file_type().is_file() {
            continue;
        }
        let name = entry.file_name().to_string_lossy();
        if !name.starts_with("rollout-") || !name.ends_with(".jsonl") {
            continue;
        }
        let Ok(meta) = entry.metadata() else { continue };
        let stamp = meta.modified()?.duration_since(UNIX_EPOCH)?;
        if stamp.as_secs() + 86400 < now() {
            continue;
        }
        let key = format!("cx{}-{}-{}", token(&name), stamp.as_nanos(), meta.len());
        if !state.seen.contains_key(&key) {
            files.push((stamp, key, entry.into_path(), meta.len()))
        }
    }
    files.sort_by_key(|f| std::cmp::Reverse(f.0));
    let mut changes = vec![];
    for (stamp, key, path, size) in files.into_iter().take(8) {
        changes.push((key, stamp.as_secs(), extract(&path, size)?));
    }
    Ok(changes)
}

pub(super) fn merge(state: &mut State, mut t: Task) {
    if state
        .seen
        .contains_key(&format!("cxdismiss-{}-{}", t.key, t.turn))
    {
        return;
    }
    if let Some(old) = state.tasks.iter_mut().find(|i| i.key == t.key) {
        let same = old.turn == t.turn || (old.turn.is_empty() && old.start.abs_diff(t.start) <= 3);
        if same {
            if t.status == "running"
                || matches!(old.status.as_str(), "failed" | "interrupted")
                || old.status == t.status
                || t.time < old.time
            {
                return;
            }
            t.outputs = old.outputs.clone();
            if !old.cwd.is_empty() {
                t.cwd = old.cwd.clone()
            }
        } else if t.start < old.time || (t.start == old.time && old.status == "running") {
            return;
        }
        *old = t;
    } else {
        state.tasks.push(t)
    }
}
