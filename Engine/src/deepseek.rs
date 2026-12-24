use super::*;
use walkdir::WalkDir;
type Change = (String, u64, Option<Task>);

fn extract(path: &Path, id: &str, modified: u64) -> R<Option<Task>> {
    let input = File::open(path)?.take(16 * 1024 * 1024 + 1);
    let mut data = Vec::new();
    if path.extension().is_some_and(|e| e == "zstd") {
        let mut src = io::BufReader::new(input);
        use std::io::BufRead;
        while !src.fill_buf()?.is_empty() {
            let decoder = ruzstd::decoding::StreamingDecoder::new(&mut src)?;
            decoder
                .take(64 * 1024 * 1024 + 1 - data.len() as u64)
                .read_to_end(&mut data)?;
            if data.len() > 64 * 1024 * 1024 {
                return Err("Large log".into());
            }
        }
    } else {
        input.take(16 * 1024 * 1024).read_to_end(&mut data)?;
    }
    let mut t = Task {
        key: id.to_string(),
        source: "DeepSeek".into(),
        ..Default::default()
    };
    for line in data.split(|c| *c == b'\n').filter(|l| !l.is_empty()) {
        let v: V = serde_json::from_slice(line)?;
        let d = &v["data"];
        let n = v["time"].as_u64().unwrap_or(modified);
        let time = if n > 100000000000 { n / 1000 } else { n };
        let state = match v["type"].as_str().unwrap_or("") {
            "session" | "working-directory/change" => {
                if let Some(p) = d["cwd"]
                    .as_str()
                    .or(d["path"].as_str())
                    .filter(|x| Path::new(x).is_absolute())
                {
                    t.cwd = p.into()
                }
                continue;
            }
            "turn/start" => {
                t.start = time;
                t.turn = token(&d["turn"].to_string());
                "running"
            }
            "approval/asked" => "waiting",
            "approval/decided" => "running",
            "turn/end" => match d["reason"]["kind"].as_str().unwrap_or("") {
                "completed" => "ended",
                "aborted" | "interrupted" | "forked" => "interrupted",
                "blocked" => "waiting",
                "failed" | "error" => "failed",
                _ => "unknown",
            },
            _ => continue,
        };
        t.time = time;
        t.status = state.into();
        t.evidence = "session".into();
    }
    Ok((t.start > 0).then_some(t))
}
pub(super) fn read(state: &State) -> R<(Vec<Change>, usize)> {
    let mut out = vec![];
    let mut errors = 0;
    let mut paths = Vec::new();
    for entry in WalkDir::new(config("DeepSeek")?)
        .follow_root_links(false)
        .max_depth(5)
    {
        let Ok(e) = entry else {
            errors += 1;
            continue;
        };
        let n = e.file_name().to_string_lossy();
        if !e.file_type().is_file()
            || !n.starts_with("session.")
            || !(n.ends_with(".jsonl") || n.ends_with(".jsonl.zstd"))
        {
            continue;
        }
        let meta = e.metadata()?;
        let stamp = meta.modified()?.duration_since(UNIX_EPOCH)?;
        if stamp.as_secs() + 86400 < now() {
            continue;
        }
        let id = token(&e.path().parent().unwrap().to_string_lossy());
        paths.push((stamp, id, e.into_path(), meta.len()));
    }
    paths.sort_by(|a, b| b.0.cmp(&a.0));
    let mut seen = std::collections::HashSet::new();
    for (stamp, id, path, len) in paths {
        if !seen.insert(id.clone()) {
            continue;
        }
        let key = format!("{}-{}", id, stamp.as_nanos());
        if state.seen.contains_key(&key) {
            continue;
        }
        if len > 16 * 1024 * 1024 {
            errors += 1;
            continue;
        }
        match extract(&path, &id, stamp.as_secs()) {
            Ok(task) => out.push((key, stamp.as_secs(), task)),
            Err(_) => errors += 1,
        }
        if out.len() + errors >= 6 {
            break;
        }
    }
    Ok((out, errors))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn multiple_log_frames() {
        use ruzstd::encoding::{CompressionLevel, compress_to_vec};
        let file =
            std::env::temp_dir().join(format!("sweep-test-{}-{}.zstd", std::process::id(), now()));
        let mut f = File::create_new(&file).unwrap();
        for event in ["turn/start", "approval/asked", "turn/end"] {
            let s = format!(
                "{}\n",
                json!({"type":event,"data":{"reason":{"kind":"completed"}}})
            );
            f.write_all(&compress_to_vec(s.as_bytes(), CompressionLevel::Fastest))
                .unwrap();
        }
        drop(f);
        let result = extract(&file, "demo", now());
        fs::remove_file(file).unwrap();
        assert_eq!(result.unwrap().unwrap().status, "ended");
    }
}
