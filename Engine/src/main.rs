// SPDX-License-Identifier: LicenseRef-PineJetty-1.2
// Copyright (c) 2026 AgentSweep contributors
// See Resources/LICENSES.txt for the original MIT grant on earlier code.
use serde::{Deserialize, Serialize};
use serde_json::{Value as V, json};
use sha2::{Digest, Sha256};
use std::{
    env,
    fs::{self, File, OpenOptions},
    io::{self, Read, Write},
    path::{Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};
type R<T> = Result<T, Box<dyn std::error::Error>>;
fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs()
}
fn token(s: &str) -> String {
    format!("{:x}", Sha256::digest(s.as_bytes()))[..20].to_string()
}
fn home() -> PathBuf {
    env::home_dir().expect("home")
}
fn store() -> PathBuf {
    home().join(".agentsweep")
}
fn write_private(path: &Path, data: &[u8]) -> R<()> {
    let tmp = path.with_extension(format!("sweep-{}.tmp", std::process::id()));
    let mut opts = OpenOptions::new();
    opts.create_new(true).write(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        opts.mode(0o600);
    }
    let mut f = opts.open(&tmp)?;
    let result = (|| {
        f.write_all(data)?;
        f.sync_all()?;
        drop(f);
        fs::rename(&tmp, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(tmp);
    }
    Ok(result?)
}
fn lock() -> R<File> {
    let dir = store();
    if dir.is_symlink() {
        return Err("Invalid state folder".into());
    }
    fs::create_dir_all(&dir)?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        fs::set_permissions(&dir, fs::Permissions::from_mode(0o700))?;
    }
    let f = OpenOptions::new()
        .create(true)
        .truncate(false)
        .write(true)
        .open(dir.join("events.lock"))?;
    f.lock()?;
    Ok(f)
}
#[derive(Clone, Serialize, Deserialize, Default, Debug)]
struct Task {
    key: String,
    source: String,
    turn: String,
    cwd: String,
    #[serde(default)]
    title: String,
    start: u64,
    time: u64,
    status: String,
    #[serde(default)]
    evidence: String,
    #[serde(default)]
    outputs: Vec<String>,
}
#[derive(Default, Serialize, Deserialize)]
struct State {
    tasks: Vec<Task>,
    enabled: Vec<String>,
    seen: std::collections::BTreeMap<String, u64>,
}
impl State {
    fn read() -> R<Self> {
        let p = store().join("tasks.json");
        if !p.exists() {
            return Ok(Self::default());
        }
        Ok(serde_json::from_slice(&fs::read(p)?)?)
    }
    fn save(&mut self) -> R<()> {
        self.tasks.sort_by_key(|t| std::cmp::Reverse(t.time));
        self.tasks.truncate(256);
        self.seen.retain(|_, v| *v + 604800 > now());
        write_private(&store().join("tasks.json"), &serde_json::to_vec(self)?)
    }
    fn event(&mut self, source: &str, v: &V, time: u64) {
        let get = |keys: &[&str]| keys.iter().find_map(|k| v[*k].as_str()).unwrap_or("");
        let sid = get(&["session_id", "sessionId", "conversationId", "thread_id"]);
        let root = get(&["rootConversationId"]);
        let event = get(&["hook_event_name", "hookEventName"]);
        if sid.is_empty()
            || (!root.is_empty() && root != sid)
            || v["agent_type"].as_str().is_some_and(|a| a == "subagent")
        {
            return;
        }
        let key = token(&format!("{source}/{sid}"));
        let tid = get(&["turn_id", "turnId"]);
        let turn = if tid.is_empty() {
            String::new()
        } else {
            token(tid)
        };
        let old = self.tasks.iter().position(|t| t.key == key);
        let mut task = old.map(|i| self.tasks[i].clone()).unwrap_or_else(|| Task {
            key,
            source: source.into(),
            start: time,
            ..Default::default()
        });
        let begins = event == "UserPromptSubmit"
            || (event == "PreInvocation"
                && (task.status.is_empty()
                    || matches!(
                        task.status.as_str(),
                        "ended" | "interrupted" | "failed" | "unknown"
                    )
                    || (!turn.is_empty() && task.turn != turn)));
        if begins && !turn.is_empty() && task.turn == turn {
            return;
        }
        let end = matches!(event, "Stop" | "Interrupt" | "Failed" | "SessionEnd");
        let closed = matches!(
            task.status.as_str(),
            "ended" | "failed" | "interrupted" | "unknown"
        );
        if !begins && !turn.is_empty() && !task.turn.is_empty() && turn != task.turn {
            return;
        }
        if closed && !begins && event != "PreInvocation" {
            return;
        }
        if old.is_none() && end {
            return;
        }
        if begins || closed {
            task.start = time;
            task.turn = turn.clone();
            task.outputs.clear();
            task.cwd.clear()
        }
        if !turn.is_empty() {
            task.turn = turn
        }
        let cwd = get(&["cwd"]);
        if Path::new(cwd).is_absolute() {
            task.cwd = cwd.into()
        }
        // Accept only an explicit successful file tool, never parse chat text or shell commands.
        if event == "PostToolUse"
            && matches!(
                get(&["tool_name", "toolName"]),
                "Write" | "Edit" | "write_file" | "edit_file" | "MultiEdit"
            )
            && v["tool_response"]["is_error"] != true
            && v["tool_response"]["success"] != false
            && v["error"].is_null()
        {
            let input = v.get("tool_input").or_else(|| v.get("toolInput"));
            if let Some(path) = input
                .and_then(|i| i["file_path"].as_str().or(i["path"].as_str()))
                .filter(|p| {
                    Path::new(p).is_absolute()
                        && !p.starts_with("//")
                        && !p.starts_with(r"\")
                        && Path::new(p).is_file()
                })
            {
                if task.outputs.len() < 24 && !task.outputs.iter().any(|p| p == path) {
                    task.outputs.push(path.into())
                }
            }
        }
        let reason =
            get(&["terminationReason", "termination_reason", "status"]).to_ascii_lowercase();
        let error = match &v["error"] {
            V::Null | V::Bool(false) => false,
            V::Number(n) => n.as_i64() != Some(0),
            V::String(s) => !matches!(s.trim(), "" | "null" | "false"),
            V::Object(o) => !o.is_empty(),
            V::Array(a) => !a.is_empty(),
            _ => true,
        };
        let status = match event {
            "PermissionRequest" => "checking",
            "Notification"
                if matches!(
                    get(&["notification_type", "notificationType"]),
                    "permission_prompt" | "elicitation_dialog"
                ) =>
            {
                "waiting"
            }
            "PreToolUse"
                if matches!(
                    get(&["tool_name", "toolName"]),
                    "AskUserQuestion" | "request_user_input" | "ask_user_question"
                ) =>
            {
                "waiting"
            }
            "PreInvocation" | "UserPromptSubmit" | "PreToolUse" | "PostToolUse"
            | "PostToolUseFailure" => "running",
            "Stop"
                if matches!(
                    reason.as_str(),
                    "user_canceled"
                        | "user_cancelled"
                        | "aborted"
                        | "interrupted"
                        | "canceled"
                        | "cancelled"
                ) =>
            {
                "interrupted"
            }
            "Stop"
                if matches!(
                    reason.as_str(),
                    "error"
                        | "failed"
                        | "max_invocations"
                        | "max_forced_invocations"
                        | "max_token_budget_exceeded"
                ) =>
            {
                "failed"
            }
            "Stop" if error && reason.is_empty() => "failed",
            "Stop"
                if !reason.is_empty()
                    && !matches!(
                        reason.as_str(),
                        "completed"
                            | "success"
                            | "succeeded"
                            | "ended"
                            | "no_tool_call"
                            | "terminal_step_type"
                            | "terminal_custom_hook"
                            | "injected_response"
                            | "stop"
                    ) =>
            {
                "unknown"
            }
            "Stop" => "ended",
            "Failed" => "failed",
            "Interrupt" => "interrupted",
            "SessionEnd" => "unknown",
            "Approval" => "waiting",
            _ => return,
        };
        if task.status == status && status != "running" {
            return;
        }
        task.time = time;
        task.status = status.into();
        // Only event names in the allowlist above can reach persistence.
        task.evidence = event.into();
        if let Some(i) = old {
            self.tasks[i] = task
        } else {
            self.tasks.push(task)
        }
    }
}
fn config(source: &str) -> R<PathBuf> {
    Ok(match source {
        "Codex" => env::var_os("CODEX_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home().join(".codex"))
            .join("hooks.json"),
        "WorkBuddy" => home().join(".workbuddy/settings.json"),
        "WorkBuddyAI" => home().join(".workbuddy-ai/settings.json"),
        "Antigravity" => home().join(".gemini/config/hooks.json"),
        "DeepSeek" => env::var_os("DSH_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| home().join(".dsh"))
            .join("sessions"),
        _ => return Err("Unsupported agent".into()),
    })
}
fn adjust(source: &str, enable: bool) -> R<()> {
    let path = config(source)?;
    if source == "DeepSeek" {
        if enable && !path.is_dir() {
            return Err("Sessions directory unavailable".into());
        }
        return Ok(());
    }
    if path.is_symlink() || !path.is_absolute() {
        return Err("Use a local absolute settings file".into());
    }
    if !enable && !path.exists() {
        return Ok(());
    }
    let parent = path.parent().unwrap();
    let before = if path.exists() {
        fs::read(&path)?
    } else {
        b"{}".to_vec()
    };
    let mut v: V = serde_json::from_slice(&before)?;
    let original = v.clone();
    let mut events = vec![
        "UserPromptSubmit",
        "PreToolUse",
        "PostToolUse",
        "PermissionRequest",
        "Stop",
    ];
    match source {
        "Antigravity" => events = vec!["PreInvocation", "Stop"],
        "Codex" => events.extend(["Interrupt", "SessionEnd"]),
        _ => events.extend(["Notification", "SessionEnd", "PostToolUseFailure"]),
    };
    let exe = env::current_exe()?;
    let raw = exe.to_str().ok_or("Invalid executable path")?;
    if raw.contains(['\r', '\n', '"', '%', '!', '$', '\u{60}']) {
        return Err("Move AgentSweep to a plain folder first".into());
    }
    let suffix = format!("agentsweep-core{}\" hook {source}", env::consts::EXE_SUFFIX);
    let command = format!("\"{raw}\" hook {source}");
    let top = v.as_object_mut().ok_or("Invalid settings")?;
    let section = if source == "Antigravity" {
        "agentsweep-monitor"
    } else {
        "hooks"
    };
    let map = top
        .entry(section)
        .or_insert(json!({}))
        .as_object_mut()
        .ok_or("Unsupported hooks format")?;
    for event in events {
        let flat = source == "Antigravity";
        let groups = map
            .entry(event)
            .or_insert(json!([]))
            .as_array_mut()
            .ok_or("Unsupported event format")?;
        let owned = |x: &V| {
            x["command"]
                .as_str()
                .is_some_and(|c| c.ends_with(&suffix) && c.starts_with('"'))
        };
        groups.retain_mut(|g| {
            if flat {
                return !owned(g);
            }
            if let Some(h) = g["hooks"].as_array_mut() {
                let n = h.len();
                h.retain(|x| !owned(x));
                return n == 0 || !h.is_empty();
            }
            true
        });
        if enable {
            let h = json!({"type":"command","command":command,"timeout":3});
            groups.push(if flat { h } else { json!({"hooks":[h]}) })
        }
        if groups.is_empty() {
            map.remove(event);
        }
    }
    if map.is_empty() {
        top.remove(section);
    }
    if original == v {
        return Ok(());
    }
    fs::create_dir_all(parent)?;
    if path.exists() && fs::read(&path)? != before {
        return Err("Settings changed. Retry".into());
    }
    write_private(&path, &serde_json::to_vec_pretty(&v)?)
}
mod codex;
mod deepseek;
mod files;
mod workbuddy;

/// 判断用户配置里属于本应用的 hook 是否指向已失效（不存在）的旧路径。
fn find_stale_owned_hook(source: &str, v: &V, current_exe: &str) -> bool {
    let suffix = format!("agentsweep-core{}\" hook {source}", env::consts::EXE_SUFFIX);
    let section = if source == "Antigravity" {
        "agentsweep-monitor"
    } else {
        "hooks"
    };
    let Some(map) = v.get(section).and_then(|x| x.as_object()) else {
        return false;
    };
    let check_cmd = |item: &V| -> bool {
        let Some(cmd) = item["command"].as_str() else {
            return false;
        };
        if !cmd.starts_with('"') || !cmd.ends_with(&suffix) {
            return false;
        }
        let Some(end_q) = cmd[1..].find('"') else {
            return false;
        };
        let old_exe = &cmd[1..1 + end_q];
        old_exe != current_exe && !Path::new(old_exe).exists()
    };
    for groups in map.values() {
        let Some(arr) = groups.as_array() else {
            continue;
        };
        for g in arr {
            if check_cmd(g) {
                return true;
            }
            if let Some(inner) = g.get("hooks").and_then(|x| x.as_array()) {
                if inner.iter().any(check_cmd) {
                    return true;
                }
            }
        }
    }
    false
}

/// 当应用改名或移动后（旧路径已不存在），自动把已启用来源的 hook 修复到当前可执行路径。
fn repair_stale_hooks(enabled: &[String]) {
    let Ok(exe) = env::current_exe() else {
        return;
    };
    let Some(current) = exe.to_str() else {
        return;
    };
    for source in enabled {
        if !matches!(
            source.as_str(),
            "WorkBuddy" | "WorkBuddyAI" | "Codex" | "Antigravity"
        ) {
            continue;
        }
        let Ok(path) = config(source) else {
            continue;
        };
        if path.is_symlink() || !path.is_file() {
            continue;
        }
        let Ok(bytes) = fs::read(&path) else {
            continue;
        };
        let Ok(v) = serde_json::from_slice::<V>(&bytes) else {
            continue;
        };
        if find_stale_owned_hook(source, &v, current) {
            let _ = adjust(source, true);
        }
    }
}
fn run(args: &[String]) -> R<V> {
    if args.get(1).map(String::as_str) == Some("deep-review") {
        return files::deep_review(args);
    }
    if args.get(1).map(String::as_str) == Some("scan") {
        return files::scan(args);
    }
    if args.get(1).map(String::as_str) == Some("inspect") {
        return files::inspect(args);
    }
    if args.get(1).map(String::as_str) == Some("recent-opens") {
        return files::recent_opens(args);
    }
    let arg = |n: usize| args.get(n).map(String::as_str).unwrap_or("");
    let source = arg(2);
    if arg(1) == "hook" {
        let v: V = serde_json::from_reader(io::stdin().take(4 * 1024 * 1024))?;
        let _l = lock()?;
        let mut state = State::read()?;
        if state.enabled.iter().any(|s| s == source) {
            state.event(source, &v, now());
            state.save()?
        }
        return Ok(V::Null);
    }
    let _l = lock()?;
    let mut state = State::read()?;
    match arg(1) {
        "enable" | "disable" => {
            let on = arg(1) == "enable";
            adjust(source, on)?;
            state.enabled.retain(|s| s != source);
            if on {
                state.enabled.push(source.into())
            } else {
                state.tasks.retain(|t| t.source != source);
                if source == "DeepSeek" {
                    state
                        .seen
                        .retain(|k, _| k.starts_with("cx") || k.starts_with("wb") || k.starts_with("wa"))
                } else if source == "Codex" {
                    state.seen.retain(|k, _| !k.starts_with("cx"))
                } else if source == "WorkBuddy" {
                    state.seen.retain(|k, _| !k.starts_with("wb"))
                } else if source == "WorkBuddyAI" {
                    state.seen.retain(|k, _| !k.starts_with("wa"))
                }
            }
            state.save()?
        }
        "dismiss" => {
            if let Some(t) = state.tasks.iter().find(|t| t.key == source) {
                if t.source == "Codex" {
                    state
                        .seen
                        .insert(format!("cxdismiss-{}-{}", t.key, t.turn), now());
                } else if matches!(t.source.as_str(), "WorkBuddy" | "WorkBuddyAI") {
                    state.seen.insert(workbuddy::dismiss_key(&t.source, t), now());
                }
            }
            state.tasks.retain(|t| t.key != source);
            state.save()?
        }
        "board" => {}
        _ => return Err("Unknown command".into()),
    }
    drop(_l);
    if arg(1) == "board" {
        repair_stale_hooks(&state.enabled);
    }
    let mut skipped = 0;
    for wb_src in ["WorkBuddy", "WorkBuddyAI"] {
        if state.enabled.iter().any(|s| s == wb_src) {
            match workbuddy::changes(wb_src, &state) {
                Ok(changes) if !changes.is_empty() => {
                    let _guard = lock()?;
                    state = State::read()?;
                    if state.enabled.iter().any(|s| s == wb_src) {
                        for (id, time, task) in changes {
                            if let Some((prefix, _)) = id.split_once('-') {
                                state.seen.retain(|k, _| !k.starts_with(prefix));
                            }
                            state.seen.insert(id, time);
                            if let Some(t) = task {
                                workbuddy::merge(&mut state, t);
                            }
                        }
                        state.save()?;
                    }
                }
                Err(_) => skipped += 1,
                _ => {}
            }
        }
    }
    if state.enabled.iter().any(|s| s == "Codex") {
        match codex::changes(&state) {
            Ok(changes) if !changes.is_empty() => {
                let _guard = lock()?;
                state = State::read()?;
                if state.enabled.iter().any(|s| s == "Codex") {
                    for (id, time, task) in changes {
                        if let Some((prefix, _)) = id.split_once('-') {
                            state.seen.retain(|k, _| !k.starts_with(prefix))
                        }
                        state.seen.insert(id, time);
                        if let Some(t) = task {
                            codex::merge(&mut state, t)
                        }
                    }
                    state.save()?
                }
            }
            Err(_) => skipped += 1,
            _ => {}
        }
    }
    if state.enabled.iter().any(|s| s == "DeepSeek") {
        let (changes, errors) = deepseek::read(&state)?;
        skipped += errors;
        if !changes.is_empty() {
            let _l = lock()?;
            state = State::read()?;
            if state.enabled.iter().any(|s| s == "DeepSeek") {
                for (id, time, task) in changes {
                    if let Some((prefix, _)) = id.split_once('-') {
                        state.seen.retain(|k, _| !k.starts_with(prefix));
                    }
                    state.seen.insert(id, time);
                    if let Some(t) = task {
                        state.tasks.retain(|x| x.key != t.key);
                        state.tasks.push(t)
                    }
                }
                state.save()?
            }
        }
    }
    for t in &mut state.tasks {
        let age = now().saturating_sub(t.time);
        if matches!(t.status.as_str(), "running" | "checking" | "waiting") && age > 1800 {
            t.status = "unknown".into();
            t.evidence = "stale".into()
        } else if t.status == "checking" && age > 8 {
            t.status = "verify".into()
        }
    }
    state.tasks.sort_by_key(|t| {
        (
            match t.status.as_str() {
                "waiting" => 0,
                "running" | "checking" => 1,
                "verify" | "unknown" => 2,
                _ => 3,
            },
            std::cmp::Reverse(t.time),
        )
    });
    Ok(json!({"tasks":state.tasks,"enabled":state.enabled,"skipped":skipped}))
}
fn main() {
    let args: Vec<_> = env::args().collect();
    let r = run(&args);
    if args.get(1).map(String::as_str) == Some("hook") {
        return;
    }
    println!("{}", r.unwrap_or_else(|e| json!({"error":e.to_string()})))
}

#[cfg(test)]
mod hook_repair_tests {
    use super::*;

    #[test]
    fn detects_stale_deleted_hook_and_ignores_absent_hook() {
        let suffix = env::consts::EXE_SUFFIX;
        let missing = format!("/nonexistent/AgentSweep.app/Contents/MacOS/agentsweep-core{suffix}");
        let current = &format!("/Applications/PineJetty.app/Contents/MacOS/agentsweep-core{suffix}");
        let wb_stale = json!({
            "hooks": {
                "Stop": [{
                    "hooks": [{
                        "type": "command",
                        "command": format!("\"{missing}\" hook WorkBuddy"),
                        "timeout": 3
                    }]
                }]
            }
        });
        assert!(find_stale_owned_hook("WorkBuddy", &wb_stale, current));

        let ag_stale = json!({
            "agentsweep-monitor": {
                "Stop": [{
                    "type": "command",
                    "command": format!("\"{missing}\" hook Antigravity"),
                    "timeout": 3
                }]
            }
        });
        assert!(find_stale_owned_hook("Antigravity", &ag_stale, current));

        let wb_current = json!({
            "hooks": {
                "Stop": [{
                    "hooks": [{
                        "type": "command",
                        "command": format!("\"{current}\" hook WorkBuddy"),
                        "timeout": 3
                    }]
                }]
            }
        });
        assert!(!find_stale_owned_hook("WorkBuddy", &wb_current, current));
        assert!(!find_stale_owned_hook("WorkBuddy", &json!({}), current));
    }
}
