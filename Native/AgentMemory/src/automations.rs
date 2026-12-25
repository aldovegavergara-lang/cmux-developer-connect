//! Local inventory for the macOS drawer. Never published through MCP.
use crate::store::Result;
use rusqlite::{Connection, OpenFlags};
use serde_json::{json, Value};
use std::{
    env, io,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

const UNAVAILABLE: &str = "automation_source_unavailable";
const STALE: &str = "automation_changed";
const MAX: usize = 200;

// Distinguish an absent profile from an unreadable profile. Do not create
// provider databases or use immutable mode (the provider may be writing WAL).
pub(crate) fn database(path: &Path) -> Result<Option<Connection>> {
    match path.symlink_metadata() {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(None),
        Ok(m) if m.is_file() => (),
        _ => return Err(UNAVAILABLE),
    }
    let db = Connection::open_with_flags(
        path,
        OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NOFOLLOW,
    )
    .map_err(|_| UNAVAILABLE)?;
    db.busy_timeout(Duration::from_millis(40))
        .map_err(|_| UNAVAILABLE)?;
    Ok(Some(db))
}

fn read(path: &Path, sql: &str) -> Result<Vec<Value>> {
    let Some(db) = database(path)? else {
        return Ok(vec![]);
    };
    let mut stmt = db.prepare(sql).map_err(|_| UNAVAILABLE)?;
    let rows = stmt
        .query_map([MAX as i64 + 1], |r| {
            Ok(json!({
                "id": r.get::<_,String>(0)?, "name": r.get::<_,String>(1)?,
                "paused": r.get::<_,bool>(2)?, "next": r.get::<_,Option<i64>>(3)?,
                "last": r.get::<_,Option<i64>>(4)?, "revision": r.get::<_,i64>(5)?,
                "followUp": r.get::<_,bool>(6)?
            }))
        })
        .map_err(|_| UNAVAILABLE)?;
    rows.collect::<rusqlite::Result<_>>()
        .map_err(|_| UNAVAILABLE)
}

fn profile(home: &Path, var: &str, default: &str) -> PathBuf {
    env::var_os(var)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home.join(default))
}

fn codex_path(home: &Path) -> PathBuf {
    profile(home, "CODEX_HOME", ".codex").join("sqlite/codex.db")
}

fn codex(home: &Path) -> Result<Vec<Value>> {
    read(
        &codex_path(home),
        "SELECT substr(id,1,256),substr(name,1,160),status='PAUSED',next_run_at,last_run_at,
         updated_at,kind='heartbeat' FROM automations WHERE status IN ('ACTIVE','PAUSED')
         ORDER BY status,next_run_at IS NULL,next_run_at,id LIMIT ?",
    )
}

fn opencode_path(home: &Path) -> PathBuf {
    profile(home, "XDG_DATA_HOME", ".local/share").join("opencode/opencode.db")
}

fn opencode(home: &Path) -> Result<Vec<Value>> {
    read(
        &opencode_path(home),
        "SELECT id,substr(name,1,160),status='paused',next_due_at,last_run_at,time_updated,0
         FROM automation WHERE status IN ('active','paused') AND length(CAST(id AS BLOB))<=256
         ORDER BY status,next_due_at IS NULL,next_due_at,id LIMIT ?",
    )
}

// Keep run history and free text out of the inventory. All queries are
// scoped to one provider, task id and observed provider revision.
fn detail(
    home: &Path,
    source: &str,
    id: &str,
    revision: &str,
    field: Option<&str>,
) -> Result<Value> {
    let rev = revision.parse::<i64>().map_err(|_| STALE)?;
    let path = match source {
        "codex" => codex_path(home),
        "opencode" => opencode_path(home),
        _ => return Err("invalid_arguments"),
    };
    let db = database(&path)?.ok_or(STALE)?;
    let tx = db.unchecked_transaction().map_err(|_| UNAVAILABLE)?;
    let mut result =
        if source == "opencode" {
            tx.query_row(
            "SELECT substr(coalesce(json_extract(trigger,'$.cron'),json_extract(trigger,'$.every'),
             json_extract(trigger,'$.at'),json_extract(trigger,'$.type')),1,256),
             substr(tz,1,80),run_count,substr(last_outcome,1,60)
             FROM automation WHERE id=? AND time_updated=? AND status IN ('active','paused')",
            (id,rev), |r| Ok(json!({"schedule":r.get::<_,Option<String>>(0)?,
                "zone":r.get::<_,Option<String>>(1)?, "count":r.get::<_,Option<i64>>(2)?,
                "outcome":r.get::<_,Option<String>>(3)?})))
        } else {
            tx.query_row(
                "SELECT substr(rrule,1,512),substr(model,1,128) FROM automations
             WHERE id=? AND updated_at=? AND status IN ('ACTIVE','PAUSED')",
                (id, rev),
                |r| {
                    Ok(json!({"schedule":r.get::<_,Option<String>>(0)?,
                "model":r.get::<_,Option<String>>(1)?}))
                },
            )
        }
        .map_err(|_| STALE)?;
    if let Some(field) = field {
        let text = match (source, field) {
            ("codex", "instructions") => tx.query_row(
                "SELECT substr(prompt,1,16385) FROM automations WHERE id=?",
                [id],
                |r| r.get::<_, String>(0),
            ),
            ("opencode", "instructions") => tx.query_row(
                "SELECT substr(json_extract(action,'$.prompt'),1,16385) FROM automation
                 WHERE id=? AND json_extract(action,'$.type')='prompt'",
                [id],
                |r| r.get(0),
            ),
            ("codex", key) => {
                let run = key.parse::<i64>().map_err(|_| "invalid_arguments")?;
                tx.query_row(
                    "SELECT substr(inbox_summary,1,16385) FROM automation_runs
                     WHERE automation_id=? AND rowid=?",
                    (id, run),
                    |r| r.get(0),
                )
            }
            _ => return Err("invalid_arguments"),
        }
        .map_err(|_| UNAVAILABLE)?;
        return Ok(json!({"text":text}));
    }
    if source == "codex" {
        // A missing history table or a follow-up with no retained runs tells
        // us nothing about lifetime executions. Never manufacture a zero.
        if let Ok(runs) = history(&tx, id) {
            if let Some(first) = runs.first() {
                result["count"] = first["total"].clone()
            }
            result["runs"] = Value::Array(runs);
        }
    }
    Ok(result)
}

fn history(db: &Connection, id: &str) -> rusqlite::Result<Vec<Value>> {
    let mut q = db.prepare(
        "SELECT rowid,created_at,substr(status,1,60),count(*) OVER (),
         inbox_summary IS NOT NULL AND inbox_summary != '' FROM automation_runs
         WHERE automation_id=? ORDER BY created_at DESC,rowid DESC LIMIT 10",
    )?;
    let rows = q.query_map([id], |r| {
        Ok(json!({
            "id":r.get::<_,i64>(0)?, "time":r.get::<_,i64>(1)?, "status":r.get::<_,String>(2)?,
            "total":r.get::<_,i64>(3)?, "summary":r.get::<_,bool>(4)?
        }))
    })?;
    rows.collect()
}

fn executable(home: &Path) -> Option<PathBuf> {
    [
        home.join(".opencode/bin/opencode"),
        home.join(".local/bin/opencode"),
        PathBuf::from("/opt/homebrew/bin/opencode"),
        PathBuf::from("/usr/local/bin/opencode"),
    ]
    .into_iter()
    .find(|p| p.is_file())
}

// Use the provider's API for state changes. No shell, no fallback SQL writes,
// no prompts, no start/run operation. Refuse a stale selection before acting.
fn change(home: &Path, action: &str, id: &str, revision: &str) -> Result<()> {
    let pause = match action {
        "pause" => true,
        "resume" => false,
        _ => return Err("invalid_arguments"),
    };
    if !id.starts_with("aut_")
        || !(5..=128).contains(&id.len())
        || !id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
    {
        return Err("invalid_arguments");
    }
    let expected = revision.parse::<i64>().map_err(|_| STALE)?;
    if !opencode(home)?
        .iter()
        .any(|r| r["id"] == id && r["paused"] == !pause && r["revision"] == expected)
    {
        return Err(STALE);
    }
    let mut child = Command::new(executable(home).ok_or(UNAVAILABLE)?)
        .current_dir(home)
        .args([
            "api",
            &format!("experimental.automation.{action}"),
            "--param",
            &format!("automationID={id}"),
        ])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|_| UNAVAILABLE)?;
    let start = Instant::now();
    loop {
        if let Ok(Some(status)) = child.try_wait() {
            if status.success()
                && opencode(home)?
                    .iter()
                    .any(|r| r["id"] == id && r["paused"] == pause)
            {
                return Ok(());
            }
            return Err(UNAVAILABLE);
        }
        if start.elapsed() > Duration::from_secs(8) {
            let _ = child.kill();
            let _ = child.wait();
            return Err(UNAVAILABLE);
        }
        std::thread::sleep(Duration::from_millis(40));
    }
}

pub fn cli(home: &Path, args: &[String]) -> Result<()> {
    match args {
        [] => {
            let mut codex = codex(home).ok();
            let mut opencode = opencode(home).ok();
            let mut truncated = false;
            for rows in [&mut codex, &mut opencode].into_iter().flatten() {
                truncated |= rows.len() > MAX;
                rows.truncate(MAX);
            }
            println!(
                "{}",
                json!({"codex":codex, "opencode":opencode, "limited":truncated,
                "canChange":executable(home).is_some()})
            );
            Ok(())
        }
        [cmd, source, id, revision, rest @ ..] if cmd == "detail" && rest.len() <= 1 => {
            println!(
                "{}",
                detail(home, source, id, revision, rest.first().map(String::as_str))?
            );
            Ok(())
        }
        [action, id, revision] => change(home, action, id, revision),
        _ => Err("invalid_arguments"),
    }
}
