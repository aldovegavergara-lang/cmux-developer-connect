//! A bookmark is metadata, never a command. The user initiates recovery in Swift.
use crate::{automations::database, store::Result};
use rusqlite::Connection;
use serde_json::{json, Value};
use std::{
    env,
    fs::{self, DirBuilder, OpenOptions},
    io::{Read, Write},
    os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt},
    path::{Path, PathBuf},
    process::Command,
    time::{SystemTime, UNIX_EPOCH},
};

const INVALID: &str = "invalid_session";
const ERROR: &str = "session_storage_error";

fn uuid(id: &str) -> bool {
    id.len() == 36
        && id.bytes().enumerate().all(|(i, c)| {
            if matches!(i, 8 | 13 | 18 | 23) {
                c == b'-'
            } else {
                c.is_ascii_hexdigit()
            }
        })
}
fn valid_tab(id: &str) -> bool {
    id.strip_prefix('t').is_some_and(uuid)
}
fn valid_id(cli: &str, id: &str) -> bool {
    match cli {
        "codex" | "claude" => uuid(id),
        "opencode" => id.strip_prefix("ses_").is_some_and(|s| {
            (8..=100).contains(&s.len())
                && s.bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
        }),
        _ => false,
    }
}
fn folder(home: &Path) -> PathBuf {
    home.join("Library/Application Support/Telarmux/Recovery")
}
fn private(path: &Path) -> bool {
    path.symlink_metadata()
        .is_ok_and(|s| s.is_dir() && s.uid() == unsafe { libc::geteuid() } && s.mode() & 0o077 == 0)
}
fn profile(home: &Path, client: &str) -> PathBuf {
    let (key, relative) = match client {
        "codex" => ("CODEX_HOME", ".codex"),
        "claude" => ("CLAUDE_CONFIG_DIR", ".claude"),
        _ => ("XDG_DATA_HOME", ".local/share"),
    };
    env::var_os(key)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home.join(relative))
}

// Reject aliases, child threads, guessed IDs, and foreign profile paths.
fn transcript(home: &Path, cli: &str, id: &str, p: &Path) -> bool {
    let dir = profile(home, cli).join(if cli == "codex" {
        "sessions"
    } else {
        "projects"
    });
    let Ok(sub) = p.strip_prefix(&dir) else {
        return false;
    };
    sub.components()
        .all(|c| matches!(c, std::path::Component::Normal(_)))
        && sub
            .file_name()
            .and_then(|n| n.to_str())
            .is_some_and(|name| {
                if cli == "codex" {
                    name.starts_with("rollout-") && name.ends_with(&format!("-{id}.jsonl"))
                } else {
                    name == format!("{id}.jsonl") && sub.components().count() == 2
                }
            })
}

pub fn remember(home: &Path, cli: &str) -> Result<()> {
    if !matches!(cli, "claude" | "opencode")
        || env::var_os("CMUX_SURFACE_ID").is_some()
        || env::var_os("TELARMUX_PROFILE").is_none()
    {
        return Err(INVALID);
    }
    let mut buf = Vec::new();
    std::io::stdin()
        .take(1_048_577)
        .read_to_end(&mut buf)
        .map_err(|_| INVALID)?;
    if buf.len() > 1_048_576 {
        return Err(INVALID);
    }
    let input: Value = serde_json::from_slice(&buf).map_err(|_| INVALID)?;
    if !input["agent_id"].is_null()
        || !input["parent_id"].is_null()
        || !(input["hook_event_name"] == "UserPromptSubmit"
            || (input["hook_event_name"] == "SessionStart" && input["source"] == "resume"))
    {
        return Err(INVALID);
    }
    let id = input["session_id"].as_str().ok_or(INVALID)?;
    if !valid_id(cli, id) {
        return Err(INVALID);
    }
    let cwd = input["cwd"]
        .as_str()
        .filter(|v| {
            Path::new(v).is_absolute() && v.len() < 4096 && !v.chars().any(char::is_control)
        })
        .ok_or(INVALID)?;
    let file = if cli == "opencode" {
        ""
    } else {
        input["transcript_path"]
            .as_str()
            .filter(|s| transcript(home, cli, id, Path::new(s)))
            .ok_or(INVALID)?
    };
    let owner = crate::board::context()?;
    let pane = env::var("TMUX_PANE").map_err(|_| INVALID)?;
    let out = Command::new(
        crate::executable()
            .map_err(|_| ERROR)?
            .with_file_name("tmux"),
    )
    .args(["display-message", "-p", "-t", &pane, "#{session_name}"])
    .output()
    .map_err(|_| ERROR)?;
    let tab = std::str::from_utf8(&out.stdout)
        .map_err(|_| INVALID)?
        .trim();
    if !out.status.success() || !valid_tab(tab) {
        return Err(INVALID);
    }
    save(home, tab, &owner, cli, id, cwd, file)
}

// The native app supplies only rollout paths open in this pane's foreground
// process. A shared daemon, a title or a directory is never a session key.
pub fn capture_codex(home: &Path, tab: &str, owner: &str) -> Result<()> {
    if !valid_tab(tab)
        || owner.split('-').count() != 3
        || !owner.split('-').all(|v| v.parse::<u32>().is_ok())
        || !env::var("TELARMUX_PROFILE").is_ok_and(|v| v.starts_with("telarmux-"))
    {
        return Err(INVALID);
    }
    let files: Vec<String> =
        serde_json::from_reader(std::io::stdin().take(65537)).map_err(|_| INVALID)?;
    if files.is_empty() || files.len() > 32 {
        return Err(INVALID);
    }
    let db = database(&profile(home, "codex").join("state_5.sqlite"))?.ok_or(INVALID)?;
    let mut root = None;
    for file in files {
        let Some(id) = file
            .strip_suffix(".jsonl")
            .and_then(|v| v.get(v.len().checked_sub(36)?..))
        else {
            continue;
        };
        if !uuid(id) || !transcript(home, "codex", id, Path::new(&file)) {
            continue;
        }
        let cwd: String = match db.query_row(
            "SELECT cwd FROM threads WHERE id=? AND rollout_path=? AND archived=0 AND agent_role IS NULL AND thread_source='user' AND source='cli'",
            (id,&file),|r|r.get(0)) {
            Ok(v)=>v,
            Err(rusqlite::Error::QueryReturnedNoRows)=>continue,
            Err(_)=>return Err(INVALID),
        };
        if root.is_some()
            || !Path::new(&cwd).is_dir()
            || !Path::new(&cwd).is_absolute()
            || cwd.chars().any(char::is_control)
        {
            return Err(INVALID);
        }
        root = Some((id.to_owned(), cwd, file));
    }
    let (id, cwd, file) = root.ok_or(INVALID)?;
    save(home, tab, owner, "codex", &id, &cwd, &file)
}

fn save(
    home: &Path,
    tab: &str,
    owner: &str,
    cli: &str,
    id: &str,
    cwd: &str,
    file: &str,
) -> Result<()> {
    let dest = folder(home);
    if !dest.parent().is_some_and(private) {
        return Err(ERROR);
    }
    if !dest.exists() {
        DirBuilder::new()
            .mode(0o700)
            .create(&dest)
            .or_else(|e| if private(&dest) { Ok(()) } else { Err(e) })
            .map_err(|_| ERROR)?
    }
    if !private(&dest) {
        return Err(ERROR);
    }
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|_| ERROR)?
        .as_micros() as u64;
    let record = json!({"tab":tab,"client":cli,"id":id,"cwd":cwd,"file":file,
                      "direct":cli=="codex","owner":owner,"profile":profile(home,cli),"stamp":stamp});
    let tmp = dest.join(format!(".{tab}.{stamp}.{}", std::process::id()));
    let mut f = OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(&tmp)
        .map_err(|_| ERROR)?;
    if f.write_all(record.to_string().as_bytes())
        .and_then(|()| fs::rename(&tmp, dest.join(tab)))
        .is_err()
    {
        let _ = fs::remove_file(tmp);
        return Err(ERROR);
    }
    // The native caller reloads once after its Codex batch. External
    // connectors still need to wake the app after their individual writes.
    if cli != "codex" {
        crate::wake::local(c"cl.telarmux.recovery");
    }
    Ok(())
}

#[derive(Default)]
struct Catalog {
    codex: Option<Connection>,
    opencode: Option<Connection>,
}
impl Catalog {
    fn entry(&mut self, home: &Path, p: &Path, tab: &str) -> Option<Value> {
        let stat = p.symlink_metadata().ok()?;
        if !stat.is_file()
            || stat.len() > 32768
            || stat.mode() & 0o077 != 0
            || stat.uid() != unsafe { libc::geteuid() }
        {
            return None;
        }
        let value: Value = serde_json::from_slice(&fs::read(p).ok()?).ok()?;
        let id = value["id"].as_str()?;
        let cli = value["client"].as_str()?;
        let cwd = value["cwd"].as_str()?;
        let root = profile(home, cli);
        if (cli == "codex" && value["direct"] != true)
            || !valid_id(cli, id)
            || value["tab"] != tab
            || value["profile"].as_str()? != root.to_str()?
            || !Path::new(cwd).is_absolute()
            || !Path::new(cwd).is_dir()
            || cwd.chars().any(char::is_control)
        {
            return None;
        }
        if cli != "opencode" {
            let file = Path::new(value["file"].as_str()?);
            if !transcript(home, cli, id, file)
                || !file
                    .symlink_metadata()
                    .is_ok_and(|s| s.is_file() && s.len() > 0)
            {
                return None;
            }
        }
        let (title, updated): (Option<String>, i64) = match cli {
            "codex" => {
                if self.codex.is_none() {
                    self.codex = database(&root.join("state_5.sqlite")).ok().flatten()
                }
                self.codex.as_ref()?.query_row(
                    "SELECT substr(name,1,160),updated_at*1000 FROM threads WHERE id=? AND archived=0 AND rollout_path=? AND agent_role IS NULL",
                    (id,value["file"].as_str()?),|row|Ok((row.get(0)?,row.get(1)?))).ok()?
            }
            "opencode" => {
                if self.opencode.is_none() {
                    self.opencode = database(&root.join("opencode/opencode.db")).ok().flatten()
                }
                let db = self.opencode.as_ref()?;
                let table = if db.table_exists(None, "session_v2").ok()? {
                    "session_v2"
                } else {
                    "session"
                };
                db.query_row(&format!(
                    "SELECT substr(title,1,160),time_updated FROM {table} WHERE id=? AND parent_id IS NULL AND time_archived IS NULL AND directory=?"),
                    (id, cwd), |row| Ok((row.get(0)?,row.get(1)?))).ok()?
            }
            _ => (
                None,
                Path::new(value["file"].as_str()?)
                    .metadata()
                    .ok()?
                    .modified()
                    .ok()?
                    .duration_since(UNIX_EPOCH)
                    .ok()?
                    .as_millis() as i64,
            ),
        };
        Some(
            json!({"tab":tab,"client":cli,"id":id,"cwd":cwd,"title":title,"updated":updated,
            "owner":value["owner"].as_str()?,"stamp":value["stamp"].as_u64()?}),
        )
    }
}
pub fn list(home: &Path, tab: Option<&String>) -> Result<()> {
    let dir = folder(home);
    let mut catalog = Catalog::default();
    let mut rows = Vec::new();
    if private(&dir) {
        for e in fs::read_dir(&dir).map_err(|_| ERROR)?.flatten() {
            let Ok(name) = e.file_name().into_string() else {
                continue;
            };
            if valid_tab(&name) && tab.is_none_or(|s| s == &name) {
                if let Some(v) = catalog.entry(home, &e.path(), &name) {
                    rows.push(v);
                }
            }
        }
    }
    println!("{}", Value::Array(rows));
    Ok(())
}
