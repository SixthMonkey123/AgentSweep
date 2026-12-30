// SPDX-License-Identifier: LicenseRef-PineJetty-1.2
// Copyright (c) 2026 AgentSweep contributors
// See Resources/LICENSES.txt for the original MIT grant on earlier code.
//! Read-only fallback monitor for WorkBuddy / WorkBuddy AI local `workbuddy.db`.
//! Never mutates WorkBuddy data and never reads chat message bodies.
use super::*;

fn prefix(source: &str) -> &'static str {
    if source == "WorkBuddyAI" {
        "wa"
    } else {
        "wb"
    }
}

fn db_path(source: &str) -> PathBuf {
    let dir = if source == "WorkBuddyAI" {
        ".workbuddy-ai"
    } else {
        ".workbuddy"
    };
    home().join(dir).join("workbuddy.db")
}

fn to_secs(raw: u64) -> u64 {
    if raw > 10_000_000_000 {
        raw / 1000
    } else {
        raw
    }
}

fn map_status(raw: &str) -> Option<&'static str> {
    match raw.trim().to_ascii_lowercase().as_str() {
        "active" | "running" => Some("running"),
        "completed" | "done" => Some("ended"),
        "error" | "failed" => Some("failed"),
        "terminated" | "cancelled" | "canceled" | "aborted" => Some("interrupted"),
        _ => None,
    }
}

fn clean_wb_title(raw: &str) -> String {
    let collapsed = raw.split_whitespace().collect::<Vec<_>>().join(" ");
    let trimmed = collapsed.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    let mut chars = trimmed.chars();
    let head: String = chars.by_ref().take(48).collect();
    if chars.next().is_some() {
        format!("{head}…")
    } else {
        head
    }
}

fn query_db(source: &str, db: &Path, cutoff_secs: u64) -> R<Vec<Task>> {
    if !db.is_file() || db.is_symlink() {
        return Ok(Vec::new());
    }
    let cutoff_ms = cutoff_secs.saturating_mul(1000);
    let sql = format!(
        "SELECT id, COALESCE(status,''), COALESCE(created_at,0), \
         COALESCE(NULLIF(last_activity_at,0), updated_at, 0), \
         replace(replace(replace(COALESCE(NULLIF(custom_title,''), title, ''), char(31), ' '), char(10), ' '), char(13), ' '), \
         replace(replace(replace(COALESCE(cwd,''), char(31), ''), char(10), ''), char(13), '') \
         FROM sessions \
         WHERE deleted_at IS NULL \
           AND ( \
             (COALESCE(NULLIF(last_activity_at,0), updated_at, 0) > 10000000000 AND COALESCE(NULLIF(last_activity_at,0), updated_at, 0) >= {cutoff_ms}) \
             OR (COALESCE(NULLIF(last_activity_at,0), updated_at, 0) <= 10000000000 AND COALESCE(NULLIF(last_activity_at,0), updated_at, 0) >= {cutoff_secs}) \
           ) \
         ORDER BY COALESCE(NULLIF(last_activity_at,0), updated_at, 0) DESC \
         LIMIT 64;"
    );

    #[cfg(unix)]
    let bin = if Path::new("/usr/bin/sqlite3").is_file() {
        "/usr/bin/sqlite3"
    } else {
        "sqlite3"
    };
    #[cfg(not(unix))]
    let bin = "sqlite3.exe";

    let mut cmd = std::process::Command::new(bin);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        cmd.creation_flags(0x08000000);
    }
    let out = match cmd
        .arg("-readonly")
        .arg("-cmd")
        .arg(".timeout 250")
        .arg("-separator")
        .arg("\x1f")
        .arg(db)
        .arg(&sql)
        .output()
    {
        Ok(o) => o,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e.into()),
    };
    if !out.status.success() {
        return Err("workbuddy sqlite3 read failed".into());
    }
    let current = now();
    let stdout = String::from_utf8_lossy(&out.stdout);
    let mut tasks = Vec::new();
    for line in stdout.lines() {
        if line.is_empty() {
            continue;
        }
        let cols: Vec<&str> = line.splitn(6, '\x1f').collect();
        if cols.len() < 6 {
            continue;
        }
        let sid = cols[0].trim();
        let Some(status) = map_status(cols[1]) else {
            continue;
        };
        let created = to_secs(cols[2].trim().parse::<u64>().unwrap_or(0));
        let act = to_secs(cols[3].trim().parse::<u64>().unwrap_or(0));
        if sid.is_empty() || act == 0 || act > current + 60 || current.saturating_sub(act) > 86400 {
            continue;
        }
        let title = clean_wb_title(cols[4]);
        let cwd_raw = cols[5].trim();
        let cwd = if Path::new(cwd_raw).is_absolute() {
            cwd_raw.to_string()
        } else {
            String::new()
        };
        tasks.push(Task {
            key: token(&format!("{source}/{sid}")),
            source: source.into(),
            turn: format!("wb-{act}"),
            cwd,
            title,
            start: if created == 0 || created > act {
                act
            } else {
                created
            },
            time: act,
            status: status.into(),
            evidence: "session".into(),
            ..Default::default()
        });
    }
    Ok(tasks)
}

pub(super) fn dismiss_key(source: &str, task: &Task) -> String {
    format!("{}dismiss-{}-{}", prefix(source), task.key, task.time)
}

pub(super) fn changes(source: &str, state: &State) -> R<Vec<(String, u64, Option<Task>)>> {
    let db = db_path(source);
    let cutoff = now().saturating_sub(86400);
    let rows = query_db(source, &db, cutoff)?;
    let pfx = prefix(source);
    let mut out = Vec::new();
    for task in rows {
        let dk = dismiss_key(source, &task);
        if state.seen.contains_key(&dk) {
            continue;
        }
        let seen_key = format!("{pfx}{}-{}-{}", task.key, task.status, task.time);
        if state.seen.contains_key(&seen_key) {
            continue;
        }
        out.push((seen_key, task.time, Some(task)));
    }
    Ok(out)
}

pub(super) fn merge(state: &mut State, mut incoming: Task) {
    if let Some(i) = state.tasks.iter().position(|t| t.key == incoming.key) {
        let old = &state.tasks[i];
        if incoming.status == "running"
            && matches!(old.status.as_str(), "waiting" | "checking" | "verify")
            && now().saturating_sub(old.time) < 1800
        {
            return;
        }
        if old.time >= incoming.time && old.status == incoming.status {
            return;
        }
        if old.time > incoming.time && old.evidence != "session" {
            return;
        }
        if incoming.cwd.is_empty() {
            incoming.cwd = old.cwd.clone();
        }
        if incoming.title.is_empty() {
            incoming.title = old.title.clone();
        }
        if incoming.start == incoming.time && old.start < incoming.start {
            incoming.start = old.start;
        }
        if !old.outputs.is_empty() {
            incoming.outputs = old.outputs.clone();
        }
        state.tasks[i] = incoming;
    } else {
        state.tasks.push(incoming);
    }
}

#[cfg(test)]
#[cfg(unix)]
mod tests {
    use super::*;

    fn temp_db(name: &str) -> PathBuf {
        let dir = env::temp_dir().join(format!(
            "pinejetty-wb-test-{name}-{}-{}",
            std::process::id(),
            now()
        ));
        fs::create_dir_all(&dir).unwrap();
        dir.join("workbuddy.db")
    }

    #[test]
    fn reads_statuses_ignores_stale_activity_and_merges_safely() {
        let db = temp_db("merge");
        let ts = now() - 120;
        let old = now() - 172_800;
        let init_sql = format!(
            "CREATE TABLE sessions (id TEXT, status TEXT, created_at INTEGER, updated_at INTEGER, last_activity_at INTEGER, deleted_at INTEGER, title TEXT, custom_title TEXT, cwd TEXT);\
             INSERT INTO sessions VALUES ('s1', 'completed', {}, {}, {}, NULL, '今日新闻', '', '/tmp');\
             INSERT INTO sessions VALUES ('s2', 'error', {}, {}, {}, NULL, '失败任务', '', '/tmp');\
             INSERT INTO sessions VALUES ('s3', 'terminated', {}, {}, {}, NULL, '中断任务', '自定义标题', '/tmp');\
             INSERT INTO sessions VALUES ('s4', 'completed', {}, {}, {}, NULL, '同步摸过旧会话', '', '/tmp');",
            (ts - 30) * 1000, ts * 1000, ts * 1000,
            (ts - 20) * 1000, ts * 1000, ts * 1000,
            (ts - 10) * 1000, ts * 1000, ts * 1000,
            old * 1000, ts * 1000, old * 1000,
        );
        let st = std::process::Command::new("sqlite3")
            .arg(&db)
            .arg(&init_sql)
            .status()
            .unwrap();
        assert!(st.success());

        let rows = query_db("WorkBuddy", &db, now() - 86400).unwrap();
        assert_eq!(rows.len(), 3, "cloud-sync updated_at bump must be ignored");
        let s1 = rows.iter().find(|t| t.title == "今日新闻").unwrap();
        assert_eq!(s1.status, "ended");
        let s2 = rows.iter().find(|t| t.title == "失败任务").unwrap();
        assert_eq!(s2.status, "failed");
        let s3 = rows.iter().find(|t| t.title == "自定义标题").unwrap();
        assert_eq!(s3.status, "interrupted");

        let mut state = State::default();
        let key = s1.key.clone();
        state.tasks.push(Task {
            key: key.clone(),
            source: "WorkBuddy".into(),
            status: "waiting".into(),
            evidence: "Notification".into(),
            time: ts - 10,
            outputs: vec!["/tmp/a.txt".into()],
            ..Default::default()
        });
        let running = Task {
            key: key.clone(),
            source: "WorkBuddy".into(),
            status: "running".into(),
            evidence: "session".into(),
            time: ts,
            ..Default::default()
        };
        merge(&mut state, running);
        assert_eq!(state.tasks[0].status, "waiting");

        state.tasks[0].status = "running".into();
        merge(&mut state, s1.clone());
        assert_eq!(state.tasks[0].status, "ended");
        assert_eq!(state.tasks[0].evidence, "session");
        assert_eq!(state.tasks[0].outputs, vec!["/tmp/a.txt".to_string()]);

        let _ = fs::remove_dir_all(db.parent().unwrap());
    }
}
