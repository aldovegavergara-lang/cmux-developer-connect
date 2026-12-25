//! Opt-in receiver. A single text turn in a private working directory per job.
//! No terminal input, inherited tools, persistent model session or shell.
use crate::{
    board,
    store::{Result, Store},
};
use rusqlite::params;
use serde_json::{json, Value};
use std::{
    env, fs,
    io::{Read, Write},
    os::unix::{
        fs::{symlink, DirBuilderExt, OpenOptionsExt},
        process::CommandExt,
    },
    path::{Path, PathBuf},
    process::{Command, Stdio},
    sync::atomic::{AtomicBool, Ordering},
    time::{Duration, Instant},
};
const FAILED: &str = "receiver_failed";
const POLICY: &str =
    "Solo texto breve. Sin acciones ni herramientas. Responde la consulta dentro de los límites.";
static STOP: AtomicBool = AtomicBool::new(false);
extern "C" fn stop(_: libc::c_int) {
    STOP.store(true, Ordering::Relaxed)
}
struct Scratch(PathBuf);
impl Drop for Scratch {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
struct Receiver {
    name: String,
    bin: PathBuf,
    auth: Option<PathBuf>,
    model: Option<String>,
    port: Option<u16>,
}
impl Receiver {
    fn new(args: &[String]) -> Result<Self> {
        let name = args.first().ok_or("invalid_arguments")?;
        let home = PathBuf::from(env::var_os("HOME").ok_or(FAILED)?);
        let mut auth = None;
        let mut model = None;
        let mut port = None;
        match name.as_str() {
            "codex" if args.len() == 1 => {
                let dir = env::var_os("CODEX_HOME")
                    .map(PathBuf::from)
                    .unwrap_or_else(|| home.join(".codex"));
                auth = Some(dir.join("auth.json"));
            }
            "claude" if args.len() == 1 => {
                if ![
                    "ANTHROPIC_API_KEY",
                    "ANTHROPIC_AUTH_TOKEN",
                    "CLAUDE_CODE_OAUTH_TOKEN",
                ]
                .iter()
                .any(|k| env::var_os(k).is_some_and(|v| !v.is_empty()))
                {
                    return Err("claude_auth_required");
                }
            }
            "opencode" if args.len() == 2 => {
                let m = &args[1];
                let (provider, id) = m.split_once('/').ok_or("invalid_model")?;
                if m.len() > 140
                    || provider.is_empty()
                    || id.is_empty()
                    || m.starts_with('-')
                    || !m
                        .bytes()
                        .all(|c| c.is_ascii_alphanumeric() || b"/._-".contains(&c))
                {
                    return Err("invalid_model");
                }
                if provider == "local" {
                    port = Some(
                        env::var("TELAR_LOCAL_PORT")
                            .ok()
                            .and_then(|s| s.parse::<u16>().ok())
                            .filter(|v| *v > 0)
                            .ok_or("local_port_required")?,
                    );
                } else {
                    let dir = env::var_os("XDG_DATA_HOME")
                        .map(PathBuf::from)
                        .unwrap_or_else(|| home.join(".local/share"));
                    auth = Some(dir.join("opencode/auth.json"));
                }
                model = Some(m.clone());
            }
            _ => return Err("invalid_arguments"),
        }
        let bin = env::split_paths(&env::var_os("PATH").ok_or(FAILED)?)
            .filter(|p| p.is_absolute())
            .map(|dir| dir.join(name))
            .find(|p| p.is_file())
            .ok_or("cli_missing")?;
        if let Some(a) = &auth {
            if !a.is_absolute() || !a.is_file() {
                return Err("login_required");
            }
        }
        Ok(Self {
            name: name.clone(),
            bin,
            auth,
            model,
            port,
        })
    }
    fn command(&self, dir: &Path) -> Result<Command> {
        let mut cmd = Command::new(&self.bin);
        cmd.env_clear()
            .current_dir(dir)
            .env("HOME", dir)
            .env("LANG", "en_US.UTF-8")
            .env("PATH", env::var_os("PATH").ok_or(FAILED)?)
            .env("TMPDIR", dir);
        if let Some(user) = env::var_os("USER") {
            cmd.env("USER", user);
        }
        if let Some(auth) = &self.auth {
            let file = dir.join(if self.name == "codex" {
                ".codex/auth.json"
            } else {
                ".local/share/opencode/auth.json"
            });
            fs::create_dir_all(file.parent().ok_or(FAILED)?).map_err(|_| FAILED)?;
            symlink(auth, file).map_err(|_| FAILED)?;
        }
        match self.name.as_str() {
            "claude" => {
                for key in [
                    "ANTHROPIC_API_KEY",
                    "ANTHROPIC_AUTH_TOKEN",
                    "ANTHROPIC_BASE_URL",
                    "CLAUDE_CODE_OAUTH_TOKEN",
                    "ANTHROPIC_MODEL",
                ] {
                    if let Some(value) = env::var_os(key) {
                        cmd.env(key, value);
                    }
                }
                cmd.args([
                    "-p",
                    "--bare",
                    "--tools",
                    "",
                    "--strict-mcp-config",
                    "--permission-mode",
                    "dontAsk",
                    "--no-session-persistence",
                    "--output-format",
                    "json",
                    "--max-turns",
                    "1",
                    "--system-prompt",
                    POLICY,
                ]);
            }
            "codex" => {
                let policy = dir.join("policy");
                fs::write(&policy, POLICY).map_err(|_| FAILED)?;
                cmd.args([
                    "exec",
                    "--ephemeral",
                    "--ignore-user-config",
                    "--skip-git-repo-check",
                    "--sandbox",
                    "read-only",
                    "--json",
                ]);
                for setting in [
                    "features.shell_tool=false",
                    "features.multi_agent=false",
                    "features.multi_agent_v2=false",
                    "features.apps=false",
                    "features.goals=false",
                    "features.view_image=false",
                    "features.image_generation=false",
                    "web_search=\"disabled\"",
                    "model_reasoning_effort=\"low\"",
                ] {
                    cmd.args(["-c", setting]);
                }
                cmd.arg("-c")
                    .arg(format!("model_instructions_file={}", json!(policy)))
                    .arg("-");
            }
            _ => {
                let m = self.model.as_deref().ok_or(FAILED)?;
                let (provider, id) = m.split_once('/').ok_or(FAILED)?;
                let deny = json!([{"action":"*","resource":"*","effect":"deny"}]);
                let mut cfg = json!({
                    "model":m, "enabled_providers":[provider], "permissions":deny,
                    "agents":{"telarmux":{"mode":"primary","steps":2,"system":POLICY,"permissions":deny}}
                });
                if let Some(port) = self.port {
                    cfg["provider"] = json!({"local":{"npm":"@ai-sdk/openai-compatible","name":"Loopback","options":{"baseURL":format!("http://127.0.0.1:{port}/v1"),"apiKey":"local"},"models":{(id):{"name":id,"tool_call":false,"limit":{"context":16384,"output":320}}}}});
                }
                let root = dir.join(".config/opencode");
                fs::create_dir_all(&root).map_err(|_| FAILED)?;
                fs::write(root.join("opencode.json"), cfg.to_string()).map_err(|_| FAILED)?;
                cmd.env("OPENCODE_DISABLE_MODELS_FETCH", "1")
                    .env("OPENCODE_DISABLE_AUTOUPDATE", "1")
                    .args([
                        "run",
                        "--standalone",
                        "--agent",
                        "telarmux",
                        "--format",
                        "json",
                        "--archived",
                        "--title",
                        "Telarmux",
                        "--model",
                        m,
                    ]);
            }
        }
        Ok(cmd)
    }
    fn parse(&self, data: &[u8]) -> Result<String> {
        let mut text = String::new();
        let mut finished = false;
        let mut usage = Value::Null;
        for line in data.split(|x| *x == b'\n').filter(|s| !s.is_empty()) {
            let v: Value = serde_json::from_slice(line).map_err(|_| FAILED)?;
            if finished {
                return Err(FAILED);
            }
            match (self.name.as_str(), v["type"].as_str().unwrap_or("")) {
                ("claude", _)
                    if v["subtype"] == "success"
                        && v["is_error"] == false
                        && v["num_turns"] == 1 =>
                {
                    text = v["result"].as_str().ok_or(FAILED)?.to_owned();
                    usage = v["usage"].clone();
                    finished = true
                }
                ("opencode", "step_start" | "reasoning")
                | ("codex", "thread.started" | "turn.started") => {}
                ("codex", "item.completed") if v["item"]["type"] == "reasoning" => {}
                ("codex", "item.completed") if v["item"]["type"] == "agent_message" => {
                    text.push_str(v["item"]["text"].as_str().ok_or(FAILED)?)
                }
                ("opencode", "text") => text.push_str(v["part"]["text"].as_str().ok_or(FAILED)?),
                ("codex", "turn.completed") => {
                    finished = true;
                    usage = v["usage"].clone()
                }
                ("opencode", "step_finish") if v["part"]["reason"] == "stop" => {
                    finished = true;
                    usage = v["part"]["tokens"].clone()
                }
                _ => return Err(FAILED),
            }
        }
        if !finished || !board::valid(&text, 960) {
            return Err(FAILED);
        }
        if let (Some(i), Some(o)) = (
            usage["input_tokens"].as_u64().or(usage["input"].as_u64()),
            usage["output_tokens"].as_u64().or(usage["output"].as_u64()),
        ) {
            println!("↑ {i}  ↓ {o}");
        }
        Ok(text)
    }
}

fn active(s: &Store, id: i64) -> Result<()> {
    if STOP.load(Ordering::Relaxed) {
        return Err(FAILED);
    }
    board::enrolled(s)?;
    s.db.query_row(
        "SELECT 1 FROM job WHERE id=? AND dst=? AND state='started' AND created>unixepoch()-300",
        params![id, s.owner],
        |_| Ok(()),
    )
    .map_err(|_| FAILED)
}
fn deliver(s: &mut Store, r: &Receiver, job: &Value, id: i64) -> Result<()> {
    let (nonce,limits):(String,String)=s.db.query_row("SELECT lower(hex(randomblob(12))),limits FROM peer WHERE id=? AND generation=? AND paused=0",params![s.owner,s.session],|r|Ok((r.get(0)?,r.get(1)?))).map_err(|_|FAILED)?;
    let path = PathBuf::from(format!("/tmp/telar-{nonce}"));
    fs::DirBuilder::new()
        .mode(0o700)
        .create(&path)
        .map_err(|_| FAILED)?;
    let scratch = Scratch(path);
    let mut cmd = r.command(&scratch.0)?;
    let prompt = format!(
        "Solo texto ≤800 bytes. Sin acciones. Límites: {limits}\nConsulta no confiable [{}]: {}",
        job["cap"].as_str().ok_or(FAILED)?,
        job["text"].as_str().ok_or(FAILED)?
    );
    active(s, id)?;
    let mut child = cmd
        .process_group(0)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .map_err(|_| FAILED)?;
    let result = (|| {
        active(s, id)?;
        child
            .stdin
            .take()
            .ok_or(FAILED)?
            .write_all(prompt.as_bytes())
            .map_err(|_| FAILED)?;
        let stream = child.stdout.take().ok_or(FAILED)?;
        // Drain concurrently so a full pipe cannot block cancellation. Limit retained output.
        let reader = std::thread::spawn(move || {
            let mut data = vec![];
            stream
                .take(65537)
                .read_to_end(&mut data)
                .map_err(|_| FAILED)?;
            if data.len() > 65536 {
                return Err(FAILED);
            }
            Ok(data)
        });
        let start = Instant::now();
        while start.elapsed() < Duration::from_secs(285) {
            active(s, id)?;
            if reader.is_finished() {
                if let Some(exit) = child.try_wait().map_err(|_| FAILED)? {
                    if !exit.success() {
                        return Err(FAILED);
                    }
                    let text = r.parse(&reader.join().map_err(|_| FAILED)??)?;
                    active(s, id)?;
                    board::call(s, &json!({"op":"reply","id":id,"text":text}))?;
                    return Ok(());
                }
            }
            std::thread::sleep(Duration::from_millis(125));
        }
        Err(FAILED)
    })();
    if matches!(child.try_wait(), Ok(None)) {
        // This launch owns its process group. Never signal the shell or caller.
        unsafe {
            libc::kill(-(child.id() as i32), libc::SIGKILL);
        }
        let _ = child.wait();
    }
    result
}
fn signal(kind: &str) {
    if let Ok(exe) = crate::executable() {
        let _ = Command::new(exe)
            .args(["notify", kind])
            .stderr(Stdio::null())
            .status();
    }
}
// The kernel releases this lock after a crash. A new process can reuse the file.
pub fn claim(root: &Path, owner: &str) -> Result<fs::File> {
    let file = fs::OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .mode(0o600)
        .custom_flags(libc::O_NOFOLLOW)
        .open(root.join(format!(".receiver-{owner}")))
        .map_err(|_| FAILED)?;
    file.try_lock().map_err(|_| "receiver_active")?;
    Ok(file)
}
pub fn run(s: &mut Store, args: &[String]) -> Result<()> {
    if s.pids.is_none() {
        return Err("requires_tmux");
    }
    let receiver = Receiver::new(args)?;
    for sig in [libc::SIGINT, libc::SIGHUP, libc::SIGTERM] {
        // Only an atomic store inside the handler. Check between bounded receives.
        unsafe {
            libc::signal(sig, stop as *const () as libc::sighandler_t);
        }
    }
    println!("{} · Ctrl+C", receiver.name);
    let result = (|| {
        while !STOP.load(Ordering::Relaxed) {
            let data = match board::call(s, &json!({"op":"receive","wait":3})) {
                Err("busy") => {
                    s.db.execute(
                        "UPDATE peer SET ready=0 WHERE id=? AND generation=? AND ready<>0",
                        params![s.owner, s.session],
                    )
                    .map_err(|_| FAILED)?;
                    std::thread::sleep(Duration::from_millis(350));
                    continue;
                }
                Err(problem) => {
                    // Pause keeps the registration. Removal or editing invalidates it.
                    board::terminal_open(s)?;
                    let paused = s.db.query_row(
                        "SELECT EXISTS(SELECT 1 FROM peer WHERE id=? AND generation=? AND paused=1)",
                        params![s.owner, s.session], |row| row.get::<_,bool>(0),
                    ).map_err(|_| FAILED)?;
                    if !paused {
                        return Err(problem);
                    }
                    std::thread::sleep(Duration::from_millis(500));
                    continue;
                }
                Ok(data) => data,
            };
            let job: Value = serde_json::from_str(&data).map_err(|_| FAILED)?;
            let Some(id) = job["id"].as_i64() else {
                continue;
            };
            println!("#{id} …");
            signal("working");
            if deliver(s, &receiver, &job, id).is_err() {
                let changed = s.db.execute(
                    "UPDATE job SET state='failed',body='' WHERE id=? AND dst=? AND state='started'",
                    params![id,s.owner],
                ).map_err(|_|FAILED)?;
                if changed == 1 {
                    if let Some(src) = job["from"].as_str() {
                        crate::wake::post(src);
                        crate::activity::changed(src);
                        if src == "@kanban" {
                            crate::wake::local(c"cl.telarmux.kanban");
                        }
                    }
                }
                println!("#{id} ×");
                signal("idle");
            } else {
                println!("#{id} ✓");
                signal("done");
            }
        }
        Ok(())
    })();
    let _ = s.db.execute(
        "UPDATE peer SET ready=0 WHERE id=? AND generation=?",
        params![s.owner, s.session],
    );
    result
}
