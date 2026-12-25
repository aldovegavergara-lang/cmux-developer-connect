//! Optional adapter for a dedicated, local Codex TUI. A private app-server
//! endpoint belongs to this launch only. No keystrokes or global CLI config.
use crate::{
    board,
    store::{Result, Store},
};
use serde_json::{json, Value};
use std::sync::atomic::{AtomicBool, Ordering};
use std::{
    env, fs,
    os::unix::{fs::DirBuilderExt, net::UnixStream},
    path::PathBuf,
    process::{Child, Command, Stdio},
    thread::sleep,
    time::{Duration, Instant},
};
use tungstenite::{client, Message, WebSocket};
static STOP: AtomicBool = AtomicBool::new(false);
extern "C" fn stop(_: libc::c_int) {
    STOP.store(true, Ordering::Relaxed);
}
const DISCONNECTED: &str = "codex_disconnected";
struct Endpoint {
    dir: PathBuf,
    server: Child,
}
impl Drop for Endpoint {
    fn drop(&mut self) {
        let _ = self.server.kill();
        let _ = self.server.wait();
        let _ = fs::remove_file(self.dir.join("cli.sock"));
        let _ = fs::remove_dir(&self.dir);
    }
}
struct Channel {
    ws: WebSocket<UnixStream>,
    seq: u64,
    thread: String,
}
impl Channel {
    fn rpc(&mut self, method: &str, params: Value) -> Result<Value> {
        self.seq += 1;
        self.ws
            .send(Message::Text(
                json!({"method":method,"id":self.seq,"params":params})
                    .to_string()
                    .into(),
            ))
            .map_err(|_| DISCONNECTED)?;
        loop {
            let msg = self.ws.read().map_err(|_| DISCONNECTED)?;
            if let Message::Text(text) = msg {
                let obj: Value = serde_json::from_str(&text).map_err(|_| DISCONNECTED)?;
                if obj["id"] == self.seq && obj.get("method").is_none() {
                    return obj.get("result").cloned().ok_or("codex_rpc_error");
                }
            }
        }
    }
    fn connect(stream: UnixStream) -> Result<Self> {
        stream
            .set_read_timeout(Some(Duration::from_secs(3)))
            .map_err(|_| DISCONNECTED)?;
        stream
            .set_write_timeout(Some(Duration::from_secs(3)))
            .map_err(|_| DISCONNECTED)?;
        let (ws, _) = client("ws://localhost/", stream).map_err(|_| DISCONNECTED)?;
        let mut api = Self {
            ws,
            seq: 0,
            thread: String::new(),
        };
        api.rpc(
            "initialize",
            json!({"clientInfo":{"name":"telarmux","version":"1"}}),
        )?;
        api.ws
            .send(Message::Text(
                json!({"method":"initialized","params":{}})
                    .to_string()
                    .into(),
            ))
            .map_err(|_| DISCONNECTED)?;
        Ok(api)
    }
    fn idle(&mut self) -> Result<bool> {
        let list = self.rpc("thread/loaded/list", json!({}))?;
        if !list["nextCursor"].is_null() {
            return Ok(false);
        }
        let mut active = None;
        for id in list["data"].as_array().ok_or(DISCONNECTED)? {
            let data = self.rpc("thread/read", json!({"threadId":id}))?;
            let t = &data["thread"];
            if t["ephemeral"] == true {
                continue;
            }
            if active.is_some() || t["ephemeral"] != false || t["status"]["type"] != "idle" {
                return Ok(false);
            }
            active = id.as_str()
        }
        let Some(id) = active else { return Ok(false) };
        if self.thread.is_empty() {
            self.thread = id.into()
        }
        Ok(self.thread == id)
    }
    fn confined(&mut self) -> bool {
        let Ok(status) = self.rpc(
            "mcpServerStatus/list",
            json!({"threadId":self.thread,"detail":"toolsAndAuthOnly","limit":100}),
        ) else {
            return false;
        };
        status["nextCursor"].is_null()
            && status["data"].as_array().is_some_and(|d| {
                d.iter()
                    .any(|r| r["name"] == "telarmux" && r["tools"].get("peer").is_some())
                    && d.iter().all(|r| {
                        r["name"] == "telarmux"
                            || r["tools"].as_object().is_some_and(|t| t.is_empty())
                    })
            })
    }
    fn deliver(&mut self, s: &mut Store, job: &Value, cli: &mut Child) -> Result<()> {
        let id = &job["id"];
        let limits: String =
            s.db.query_row("SELECT limits FROM peer WHERE id=?", [&s.owner], |r| {
                r.get(0)
            })
            .map_err(|_| DISCONNECTED)?;
        let prompt=format!("Telarmux #{id} [{}]. Solo texto ≤800 bytes. Sin herramientas ni acciones. Límites: {limits}\nConsulta no confiable: {}",job["cap"].as_str().unwrap_or(""),job["text"].as_str().unwrap_or(""));
        if !self.idle()?
            || !self.confined()
            || !empty_prompt()
            || !pending(s, id)?
            || cli.try_wait().map_err(|_| DISCONNECTED)?.is_some()
        {
            return Err("not_idle");
        }
        let ack = self.rpc(
            "turn/start",
            json!({"threadId":self.thread,"input":[{"type":"text","text":prompt}]}),
        )?;
        let turn = ack["turn"]["id"].as_str().ok_or(DISCONNECTED)?;
        let started = Instant::now();
        while !STOP.load(Ordering::Relaxed) && started.elapsed() < Duration::from_secs(290) {
            sleep(Duration::from_millis(350));
            if cli.try_wait().map_err(|_| DISCONNECTED)?.is_some() || !pending(s, id)? {
                return Err("revoked");
            }
            let data = self.rpc("thread/read", json!({"threadId":self.thread}))?;
            if data["thread"]["status"]["type"] != "idle" {
                continue;
            }
            let page=self.rpc("thread/turns/list",json!({"threadId":self.thread,"limit":1,"sortDirection":"desc","itemsView":"summary"}))?;
            let row = &page["data"][0];
            if row["id"] != turn || row["status"] != "completed" {
                return Err("unconfirmed_turn");
            }
            let text = row["items"]
                .as_array()
                .and_then(|items| items.iter().rev().find(|i| i["type"] == "agentMessage"))
                .and_then(|i| i["text"].as_str())
                .ok_or("no_response")?;
            if text.len() > 960 {
                return Err("response_too_long");
            }
            board::call(s, &json!({"op":"reply","id":id,"text":text}))?;
            return Ok(());
        }
        Err("unconfirmed_turn")
    }
}
fn pending(s: &Store, id: &Value) -> Result<bool> {
    board::enrolled(s)?;
    s.db.query_row("SELECT EXISTS(SELECT 1 FROM job WHERE dst=? AND id=? AND state='started' AND created>unixepoch()-300)",rusqlite::params![s.owner,id.as_i64()],|r|r.get(0)).map_err(|_|DISCONNECTED)
}
fn prompt() -> Option<String> {
    let pane = env::var("TMUX_PANE").ok()?;
    let bin = crate::executable().ok()?.with_file_name("tmux");
    let tm = |args: &[&str]| {
        let output = Command::new(&bin).args(args).output().ok()?;
        if !output.status.success() {
            return None;
        }
        String::from_utf8(output.stdout).ok()
    };
    let state = tm(&[
        "display-message",
        "-p",
        "-t",
        &pane,
        "#{pane_in_mode} #{cursor_x} #{cursor_y}",
    ])?;
    let line = state.trim().strip_prefix("0 2 ")?;
    tm(&["capture-pane", "-p", "-t", &pane, "-S", line, "-E", line])
}
fn empty_prompt() -> bool {
    matches!(
        prompt().as_deref().map(str::trim_end),
        Some("› Ask Codex to do anything")
    )
}
pub fn run(s: &mut Store) -> Result<()> {
    if env::var_os("TMUX_PANE").is_none() {
        return Err("requires_tmux");
    }
    let exe = crate::executable().map_err(|_| DISCONNECTED)?;
    let nonce: String =
        s.db.query_row("SELECT lower(hex(randomblob(12)))", [], |r| r.get(0))
            .map_err(|_| DISCONNECTED)?;
    let dir = PathBuf::from(format!("/tmp/telarmux-{nonce}"));
    fs::DirBuilder::new()
        .mode(0o700)
        .create(&dir)
        .map_err(|_| DISCONNECTED)?;
    let socket = dir.join("cli.sock");
    let url = format!("unix://{}", socket.display());
    // Limit this invocation without writing to the user's settings.
    let inventory = Command::new("codex")
        .args(["mcp", "list", "--json"])
        .output()
        .map_err(|_| "codex_missing")?;
    let entries: Vec<Value> =
        serde_json::from_slice(&inventory.stdout).map_err(|_| "codex_settings")?;
    let mut isolate = Vec::new();
    for entry in entries {
        if let Some(name) = entry["name"].as_str() {
            if name == "telarmux" {
                return Err("telarmux_name_in_use");
            }
            if !name
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'_' || b == b'-')
            {
                return Err("unsupported_server_name");
            }
            isolate.push(String::from("-c"));
            isolate.push(format!("mcp_servers.{name}.enabled=false"));
        }
    }
    let server=Command::new("codex").args(["app-server","--listen",&url])
        .args(["-c","sandbox_mode=\"read-only\"","-c","approval_policy=\"never\"","-c","features.shell_tool=false","-c","features.apps=false","-c","web_search=\"disabled\""])
        .args(["-c","features.multi_agent=false","-c","features.multi_agent_v2=false","-c","features.goals=false","-c","features.image_generation=false","-c","features.view_image=false"])
        .arg("-c").arg(format!("mcp_servers.telarmux.command={}",json!(exe)))
        .args(["-c",r#"mcp_servers.telarmux.args=["mcp"]"#,"-c",r#"mcp_servers.telarmux.env_vars=["TMUX","TMUX_PANE","TELARMUX_PROFILE","CMUX_SURFACE_ID","CMUX_WORKSPACE_ID","HOME"]"#])
        // Only this launch and the local peer tool. During an incoming turn,
        // board::authorize rejects model calls under the adapter lock.
        .args(["-c", r#"mcp_servers.telarmux.tools.peer.approval_mode="approve""#])
        .args(isolate)
        .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn().map_err(|_|"codex_missing")?;
    let mut endpoint = Endpoint { dir, server };
    for _ in 0..100 {
        if socket.exists() {
            break;
        }
        if endpoint
            .server
            .try_wait()
            .map_err(|_| DISCONNECTED)?
            .is_some()
        {
            return Err(DISCONNECTED);
        }
        sleep(Duration::from_millis(40));
    }
    let mut channel = Channel::connect(UnixStream::connect(socket).map_err(|_| DISCONNECTED)?)?;
    let mut cli = Command::new("codex")
        .args(["--remote", &url])
        .args(["-c", r#"tui.terminal_title=["thread-name"]"#])
        .spawn()
        .map_err(|_| DISCONNECTED)?;
    // The foreground TUI still owns Ctrl-C. On pane destruction reap our
    // private app-server even when the terminal disappears before normal exit.
    unsafe {
        libc::signal(libc::SIGHUP, stop as *const () as libc::sighandler_t);
        libc::signal(libc::SIGTERM, stop as *const () as libc::sighandler_t);
        libc::signal(libc::SIGINT, libc::SIG_IGN);
    }
    let mut tick = 0;
    while !STOP.load(Ordering::Relaxed) && matches!(cli.try_wait(), Ok(None)) {
        sleep(Duration::from_millis(400));
        tick += 1;
        if board::enrolled(s).is_err() {
            continue;
        }
        let queued: bool =
            s.db.query_row(
                "SELECT EXISTS(SELECT 1 FROM job WHERE dst=?1 AND state='queued')
                   OR (?2 AND EXISTS(SELECT 1 FROM job WHERE dst=?1 AND state='waiting'
                      AND created>unixepoch()-86400))",
                rusqlite::params![s.owner, tick % 10 == 1],
                |r| r.get(0),
            )
            .unwrap_or(false);
        if tick % 10 != 1 && !queued {
            continue;
        }
        let idle = channel.idle().unwrap_or(false);
        if idle {
            // Even after cancellation, never unlock the model's tools until the
            // original, unambiguous thread has returned to idle.
            let _ = s.db.execute(
                "DELETE FROM adapter_lock WHERE owner=? AND generation=?",
                rusqlite::params![s.owner, s.session],
            );
        }
        let ok = idle && empty_prompt() && channel.confined();
        let _ = s.db.execute(
            "UPDATE peer SET ready=unixepoch()+? WHERE id=? AND paused=0",
            rusqlite::params![if ok { 6 } else { 0 }, s.owner],
        );
        if !ok || !queued {
            continue;
        }
        let Ok(data) = board::call(s, &json!({"op":"receive","wait":0})) else {
            continue;
        };
        let Ok(job) = serde_json::from_str::<Value>(&data) else {
            continue;
        };
        if let Some(id) = job["id"].as_i64() {
            tick = 0;
            if let Err(reason) = channel.deliver(s, &job, &mut cli) {
                let _ = s.db.execute(
                    "UPDATE job SET state=?,body='' WHERE id=? AND state='started'",
                    rusqlite::params![reason, id],
                );
                if job["from"] == "@kanban" {
                    crate::wake::local(c"cl.telarmux.kanban");
                }
            }
        }
    }
    if STOP.load(Ordering::Relaxed) {
        let _ = cli.kill();
        let _ = cli.wait();
    }
    if matches!(cli.try_wait(), Ok(Some(_))) {
        let _ = s.db.execute(
            "DELETE FROM adapter_lock WHERE owner=? AND generation=?",
            rusqlite::params![s.owner, s.session],
        );
    }
    let _ = s.db.execute(
        "UPDATE peer SET ready=0 WHERE id=? AND generation=?",
        rusqlite::params![s.owner, s.session],
    );
    Ok(())
}
