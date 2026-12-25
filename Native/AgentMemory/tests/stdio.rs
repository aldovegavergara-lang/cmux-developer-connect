use serde_json::{json, Value};
use std::{
    fs,
    io::{BufRead, BufReader, Write},
    os::unix::fs::{symlink, PermissionsExt},
    path::PathBuf,
    process::{Child, ChildStdout, Command, Stdio},
    sync::atomic::{AtomicUsize, Ordering},
};

struct Home(PathBuf);
impl Home {
    fn new() -> Self {
        static NEXT: AtomicUsize = AtomicUsize::new(0);
        let path = std::env::temp_dir().join(format!(
            "connect-test-{}-{}",
            std::process::id(),
            NEXT.fetch_add(1, Ordering::Relaxed)
        ));
        fs::create_dir(&path).unwrap();
        Self(path)
    }
    fn command(&self, args: &[&str]) -> Command {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_cmux-memory"));
        cmd.env("HOME", &self.0).args(args);
        cmd
    }
    fn file(&self) -> PathBuf {
        self.0
            .join("Library/Application Support/Telarmux/Memory/demo.sqlite3")
    }
    fn admin(&self, args: &[&str], ok: bool) -> String {
        let o = self.command(args).output().unwrap();
        assert_eq!(o.status.success(), ok, "{args:?} {o:?}");
        String::from_utf8(o.stdout).unwrap()
    }
    fn client(&self, agent: &str) -> Client {
        let mut c = Client::new(self, agent);
        c.init();
        c
    }
}
impl Drop for Home {
    fn drop(&mut self) {
        fs::remove_dir_all(&self.0).unwrap();
    }
}

struct Client(Child, BufReader<ChildStdout>);
impl Drop for Client {
    fn drop(&mut self) {
        self.0.stdin.take();
        assert!(self.0.wait().unwrap().success());
    }
}
impl Client {
    fn new(home: &Home, agent: &str) -> Self {
        let mut child = home
            .command(&["serve", "demo", agent])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let out = BufReader::new(child.stdout.take().unwrap());
        Self(child, out)
    }
    fn send(&mut self, body: &str) {
        writeln!(self.0.stdin.as_mut().unwrap(), "{body}").unwrap();
    }
    fn next(&mut self) -> Value {
        let mut line = String::new();
        self.1.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    }
    fn rpc(&mut self, method: &str, p: Value) -> Value {
        self.send(&json!({"jsonrpc":"2.0","id":"sample","method":method,"params":p}).to_string());
        let reply = self.next();
        assert_eq!(reply["id"], "sample");
        reply
    }
    fn init(&mut self) {
        let init=self.rpc("initialize",json!({"protocolVersion":"2025-11-25","clientInfo":{"name":"test","version":"1"},"capabilities":{}}));
        assert_eq!(init["result"]["protocolVersion"], "2025-11-25");
        self.send(r#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#);
    }
    fn call(&mut self, name: &str, args: Value, ok: bool) -> String {
        let r = self.rpc("tools/call", json!({"name":name,"arguments":args}));
        assert_eq!(r["result"]["isError"], !ok, "{r}");
        r["result"]["content"][0]["text"]
            .as_str()
            .unwrap()
            .to_owned()
    }
    fn save(&mut self, key: &str, text: &str) -> String {
        let reply = self.call("remember", json!({"key":key,"text":text}), true);
        serde_json::from_str::<Value>(&reply).unwrap()["revision"].to_string()
    }
    fn find(&mut self, query: &str) -> Vec<Value> {
        serde_json::from_str(&self.call("recall", json!({"query":query}), true)).unwrap()
    }
}

#[test]
fn spanish_connectors_accents_and_literal_negation() {
    let h = Home::new();
    let mut a = h.client("api");
    a.save("checkout", "Revisión de formulario de registro");
    assert_eq!(a.find("revision formulario").len(), 1);
    assert_eq!(a.find("revisión del formulario").len(), 1);
    assert!(a.find("no revision del formulario").is_empty());
    assert!(a.find("revision del calendario").is_empty());
}

#[test]
fn grants_follow_exact_versions_and_do_not_cross_projects() {
    let h = Home::new();
    let mut a = h.client("api");
    let mut b = h.client("frontend");
    let mut c = h.client("testing");
    let id = a.save("policy", "Teléfono opcional");
    assert!(b.find("telefono").is_empty());
    h.admin(&["share", "demo", "frontend", &id, "testing"], false);
    h.admin(&["share", "demo", "api", &id, "frontend"], true);
    assert_eq!(b.find("telefono")[0]["author"], "api");
    assert!(c.find("telefono").is_empty());
    let inspected = h.admin(&["inspect", "demo", "api", "policy"], true);
    assert!(inspected.contains("frontend"));
    assert_eq!(a.save("policy", "Teléfono opcional"), id);
    assert_eq!(b.find("telefono").len(), 1);
    h.admin(&["revoke", "demo", "api", &id, "frontend"], true);
    assert!(b.find("telefono").is_empty());
    h.admin(&["share", "demo", "api", &id, "frontend"], true);
    let rev = a.save("policy", "Teléfono obligatorio");
    assert_ne!(id, rev);
    h.admin(&["share", "demo", "api", &id, "frontend"], false);
    assert!(b.find("telefono").is_empty());
    assert!(a.find("opcional").is_empty());
    h.admin(&["inspect", "other", "api", "policy"], false);
    drop(a);
    let mut reopened = h.client("api");
    assert_eq!(reopened.find("telefono")[0]["text"], "Teléfono obligatorio");
    h.admin(&["forget", "demo", "api", &rev], true);
    assert!(reopened.find("telefono").is_empty());
}

#[test]
fn expired_facts_are_not_returned_or_shared() {
    let h = Home::new();
    let mut a = h.client("backend");
    a.call(
        "remember",
        json!({"key":"host","text":"servidor local","ttl_seconds":30}),
        true,
    );
    assert!(a.find("servidor")[0]["expires"].is_number());
    let db = rusqlite::Connection::open(h.file()).unwrap();
    db.execute("UPDATE notes SET expires=unixepoch()-1", [])
        .unwrap();
    assert!(a.find("servidor").is_empty());
    h.admin(&["share", "demo", "backend", "1", "front"], false);
    a.save("other", "puerto de pruebas");
    assert_eq!(
        db.query_row("SELECT COUNT(*) FROM notes", [], |r| r.get::<_, i64>(0))
            .unwrap(),
        1
    );
}

#[test]
fn result_limits_and_untrusted_inputs() {
    let h = Home::new();
    let mut a = h.client("api");
    for i in 0..8 {
        a.save(&format!("key{i}"), "correo");
    }
    assert_eq!(a.find("correo").len(), 3);
    for i in 0..6 {
        a.save(&format!("long{i}"), &format!("largo {}", "é".repeat(310)));
    }
    let raw = a.call("recall", json!({"query":"largo","limit":5}), true);
    assert!(raw.len() <= 1536);
    let rows: Vec<Value> = serde_json::from_str(&raw).unwrap();
    assert_eq!(rows.len(), 2);
    assert_eq!(rows[0]["text"].as_str().unwrap().len(), 626);
    for args in [
        json!({"query":"***"}),
        json!({"query":"correo","limit":6}),
        json!({"query":"correo","agent":"other"}),
    ] {
        a.call("recall", args, false);
    }
    for args in [
        json!({"key":"secret","text":"test","reader":"other"}),
        json!({"key":"big","text":"x".repeat(641)}),
        json!({"key":"bad","text":"\u{001b}[0m"}),
    ] {
        a.call("remember", args, false);
    }
    assert!(a.find("correo OR otro").is_empty());
}

#[test]
fn mcp_lifecycle_and_frame_recovery() {
    let h = Home::new();
    let mut a = Client::new(&h, "api");
    assert!(a.rpc("tools/list", json!({}))["error"].is_object());
    a.init();
    let tools = a.rpc("tools/list", json!({}));
    assert_eq!(tools["result"]["tools"].as_array().unwrap().len(), 2);
    assert!(a.rpc("tools/call", json!({"name":"share"}))["error"].is_object());
    a.send("{oops");
    assert_eq!(a.next()["error"]["code"], -32700);
    a.send(&"X".repeat(20_000));
    assert_eq!(a.next()["error"]["code"], -32600);
    assert_eq!(a.rpc("ping", json!({}))["result"], json!({}));
}

#[test]
fn private_files_and_rejected_aliases() {
    let h = Home::new();
    h.admin(&["serve", "../demo", "api"], false);
    h.admin(&["serve", "Demo", "api"], false);
    drop(h.client("api"));
    let db = h.file();
    for (p, mode) in [(db.as_path(), 0o600), (db.parent().unwrap(), 0o700)] {
        assert_eq!(p.metadata().unwrap().permissions().mode() & 0o777, mode);
    }
    fs::set_permissions(&db, fs::Permissions::from_mode(0o644)).unwrap();
    h.admin(&["serve", "demo", "api"], false);
    fs::remove_file(&db).unwrap();
    let outside = h.0.join("unrelated");
    fs::write(&outside, b"unchanged").unwrap();
    symlink(&outside, &db).unwrap();
    h.admin(&["serve", "demo", "api"], false);
    assert_eq!(fs::read(&outside).unwrap(), b"unchanged");
}

#[test]
fn concurrent_agents_keep_same_key_independent() {
    let h = Home::new();
    std::thread::scope(|scope| {
        for id in ["one", "two", "three", "four"] {
            let home = &h;
            scope.spawn(move || {
                let mut a = home.client(id);
                for i in 0..12 {
                    a.save("same", &format!("sharedterm {id} {i}"));
                    let rows = a.find("sharedterm");
                    assert_eq!(rows.len(), 1);
                    assert_eq!(rows[0]["author"], id);
                }
            });
        }
    });
}

#[test]
fn focused_directory_preserves_choices_and_limits() {
    let h = Home::new();
    let owner = "00000000-0000-0000-0000-000000000001";
    for id in [owner, "ready", "offline", "second", "elsewhere"] {
        let cap = if id == "elsewhere" { "other" } else { "api" };
        h.admin(&["board", "register", id, id, cap, "Read only"], true);
    }
    let mut child = h
        .command(&["mcp"])
        .env_remove("TMUX")
        .env("CMUX_WORKSPACE_ID", "fixture")
        .env("CMUX_SURFACE_ID", owner)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let out = BufReader::new(child.stdout.take().unwrap());
    let mut c = Client(child, out);
    c.init();
    let db = rusqlite::Connection::open(h.file().with_file_name("sessions.sqlite3")).unwrap();
    let mut find = |args| serde_json::from_str::<Vec<Value>>(&c.call("peer", args, true)).unwrap();
    let query = json!({"op":"find","cap":"api"});
    assert_eq!(find(query.clone()).len(), 3);
    db.execute("UPDATE peer SET ready=unixepoch()+40 WHERE id='ready'", [])
        .unwrap();
    let one = find(query.clone());
    assert_eq!(one.len(), 1);
    assert_eq!(
        one[0],
        json!({"id":"ready","name":"ready","cap":"api","limits":"Read only","state":"ready"})
    );
    assert_eq!(find(json!({"op":"find"})).len(), 4);
    assert_eq!(find(json!({"op":"find","cap":"api","limit":5})).len(), 3);
    db.execute("UPDATE peer SET ready=unixepoch()+40 WHERE id='second'", [])
        .unwrap();
    assert_eq!(find(query).len(), 2);
    assert_eq!(find(json!({"op":"find","cap":"api","limit":1})).len(), 1);
    for bad in [json!(0), json!(6), json!(null), json!(1.5)] {
        c.call("peer", json!({"op":"find","limit":bad}), false);
    }
}

#[test]
fn active_index_upgrade_keeps_existing_tasks_and_retention() {
    let h = Home::new();
    h.admin(
        &["board", "register", "demo", "Demo", "api", "Read only"],
        true,
    );
    let db = rusqlite::Connection::open(h.file().with_file_name("sessions.sqlite3")).unwrap();
    // Reproduce the full index used by 1.0.11 and keep a connection open.
    db.execute_batch(
        "DROP INDEX outgoing; DROP INDEX history_age;
        CREATE INDEX outgoing ON job(src,state,id);
        INSERT INTO job(src,dst,nonce,cap,body,state,created) VALUES
        ('src','demo','a','api','current','queued',unixepoch()),
        ('src','demo','b','api','pending','started',unixepoch()-301),
        ('src','demo','c','api','','done',unixepoch()-86401);
        INSERT INTO request_digest(job_id,digest) VALUES(3,zeroblob(32));",
    )
    .unwrap();
    h.admin(&["board", "list"], true);
    let state = |id| {
        db.query_row("SELECT state,body FROM job WHERE id=?", [id], |r| {
            Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
        })
        .unwrap()
    };
    assert_eq!(state(1), ("queued".into(), "current".into()));
    assert_eq!(state(2), ("expired".into(), String::new()));
    assert_eq!(
        db.query_row("SELECT count(*) FROM job", [], |r| r.get::<_, i64>(0))
            .unwrap(),
        2
    );
    assert_eq!(
        db.query_row("SELECT count(*) FROM request_digest", [], |r| r
            .get::<_, i64>(0))
            .unwrap(),
        0
    );
    h.admin(&["board", "pause", "demo"], true);
    assert_eq!(state(1), ("revoked".into(), String::new()));
}

#[test]
fn sqlite_has_reviewed_fts5_fixes() {
    let db = rusqlite::Connection::open_in_memory().unwrap();
    let source: String = db
        .query_row("SELECT sqlite_source_id()", [], |row| row.get(0))
        .unwrap();
    assert!(
        source.ends_with("a2fd5c54594b009f857200e6fb41e4d5e4823df7efeceadcd56d1b50f25da8fe"),
        "unexpected SQLite source {source}"
    );
    db.execute_batch(
        "CREATE VIRTUAL TABLE docs USING fts5(body);
                      INSERT INTO docs VALUES ('search test'), ('another search');",
    )
    .unwrap();
    let results: Vec<i64> = db
        .prepare("SELECT rowid FROM docs WHERE docs MATCH 'search' ORDER BY rank")
        .unwrap()
        .query_map([], |r| r.get(0))
        .unwrap()
        .collect::<Result<_, _>>()
        .unwrap();
    assert_eq!(results.len(), 2);
}
