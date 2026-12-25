//! Local metadata for the current pane. No new MCP tools or messages.
use crate::store::{identifier, Result, Store};
use rusqlite::params;
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::io::Read;

const DB: &str = "storage_error";
const INVALID: &str = "invalid_event";
pub const SETUP: &str = "
CREATE TABLE IF NOT EXISTS peer_boundary(
 owner TEXT PRIMARY KEY, last_job INTEGER NOT NULL) WITHOUT ROWID;
CREATE TRIGGER IF NOT EXISTS peer_replaced AFTER UPDATE OF generation ON peer
WHEN NEW.generation<>OLD.generation
BEGIN
 INSERT INTO peer_boundary VALUES(NEW.id,coalesce((SELECT max(id) FROM job),0))
 ON CONFLICT(owner) DO UPDATE SET last_job=excluded.last_job;
END;
CREATE TABLE IF NOT EXISTS child_activity(
 owner TEXT NOT NULL, child TEXT NOT NULL, parent TEXT, label TEXT NOT NULL,
 state TEXT NOT NULL, started INTEGER NOT NULL, updated INTEGER NOT NULL,
 PRIMARY KEY(owner,child)) WITHOUT ROWID;
CREATE INDEX IF NOT EXISTS child_age ON child_activity(updated);
";

pub fn changed(owner: &str) {
    if identifier(owner).is_ok() {
        let topic = std::ffi::CString::new(format!("cl.telarmux.activity.{owner}")).unwrap();
        crate::wake::local(&topic);
    }
}

fn key(id: &str) -> Result<String> {
    if id.is_empty()
        || id.len() > 128
        || !id
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b"-_.:/".contains(&c))
    {
        return Err(INVALID);
    }
    Ok(format!("{:x}", Sha256::digest(id))[..32].to_string())
}

// Both Codex and Claude supply additional data on stdin. Keep only the type,
// opaque child identity and an optional explicit parent. Never follow paths.
pub fn record(s: &mut Store) -> Result<()> {
    let mut buf = Vec::new();
    std::io::stdin()
        .take(1048577)
        .read_to_end(&mut buf)
        .map_err(|_| INVALID)?;
    if buf.len() > 1048576 {
        return Err(INVALID);
    }
    let event: Value = serde_json::from_slice(&buf).map_err(|_| INVALID)?;
    // Codex may close its parent process before the child has sent a
    // final event. Never infer success or cancellation from the exit.
    if event["hook_event_name"] == "SessionEnd" {
        let session = key(event["session_id"].as_str().ok_or(INVALID)?)?;
        let n =
            s.db.execute(
                "UPDATE child_activity SET state='unconfirmed',updated=unixepoch()
              WHERE owner=? AND parent=? AND state='started'",
                params![s.owner, session],
            )
            .map_err(|_| DB)?;
        if n > 0 {
            changed(&s.owner)
        }
        println!("{{}}");
        return Ok(());
    }
    let child = key(event["agent_id"].as_str().ok_or(INVALID)?)?;
    let parent = event["parent_agent_id"]
        .as_str()
        .or_else(|| event["session_id"].as_str())
        .map(key)
        .transpose()?
        .filter(|p| p != &child);
    let label = event["agent_type"].as_str().unwrap_or("").trim();
    if label.len() > 96
        || !label
            .chars()
            .all(|c| c.is_alphanumeric() || " -_:./".contains(c))
    {
        return Err(INVALID);
    }
    let tx =
        s.db.transaction_with_behavior(rusqlite::TransactionBehavior::Immediate)
            .map_err(|_| DB)?;
    let n = match event["hook_event_name"].as_str() {
        Some("SubagentStart") => {
            let n=tx.execute("INSERT INTO child_activity VALUES(?1,?2,?3,?4,'started',unixepoch(),unixepoch())
              ON CONFLICT(owner,child) DO UPDATE SET state='started',label=excluded.label,
              parent=excluded.parent,started=unixepoch(),updated=unixepoch() WHERE state<>'started'",
              params![s.owner,child,parent,label]).map_err(|_|DB)?;
            tx.execute(
                "DELETE FROM child_activity WHERE owner=?1 AND child IN
              (SELECT child FROM child_activity WHERE owner=?1 ORDER BY (state='started') DESC,
               updated DESC,child=?2 DESC,child LIMIT -1 OFFSET 64)",
                params![s.owner, child],
            )
            .map_err(|_| DB)?;
            n
        }
        Some("SubagentStop") => {
            let state = match event["status"].as_str() {
                Some("failed") => "failed",
                Some("interrupted" | "cancelled") => "cancelled",
                _ => "done",
            };
            tx.execute("UPDATE child_activity SET state=?,updated=unixepoch() WHERE owner=? AND child=? AND state IN ('started','unconfirmed')",
                params![state,s.owner,child]).map_err(|_|DB)?
        }
        _ => return Err(INVALID),
    };
    tx.commit().map_err(|_| DB)?;
    if n > 0 {
        changed(&s.owner)
    }
    println!("{{}}");
    Ok(())
}

pub fn show(s: &Store, owner: &str) -> Result<()> {
    identifier(owner)?;
    let tx = s.db.unchecked_transaction().map_err(|_| DB)?;
    // Active work wins over the newest completed job. Group only outgoing
    // requests and never attribute a past identity's work to a replacement.
    let calls: String = tx
        .query_row(
            "WITH ranked AS (
      SELECT j.dst,p.name,j.cap,j.state,j.created,j.id,
        count(*) OVER(PARTITION BY j.dst) AS total,
        row_number() OVER(PARTITION BY j.dst ORDER BY
          (j.state='started') DESC,(j.state='queued') DESC,j.id DESC) AS pos
      FROM job j JOIN peer p ON p.id=j.dst AND p.paused<>2
      WHERE j.src=?1 AND j.created>unixepoch()-86400
        AND j.id>coalesce((SELECT last_job FROM peer_boundary WHERE owner=?1),0)
        AND j.id>coalesce((SELECT last_job FROM peer_boundary WHERE owner=j.dst),0))
      SELECT json_group_array(json_object('id',dst,'name',name,'cap',cap,'state',state,
        'count',total,'at',created)) FROM (SELECT * FROM ranked WHERE pos=1
        ORDER BY (state IN ('started','queued')) DESC,id DESC LIMIT 64)",
            [owner],
            |r| r.get(0),
        )
        .map_err(|_| DB)?;
    let children: String = tx
        .query_row(
            "SELECT json_group_array(json_object('id',child,'parent',parent,
      'name',label,'state',state,'at',updated,'elapsed',updated-started))
      FROM (SELECT * FROM child_activity WHERE owner=? AND updated>unixepoch()-86400
        ORDER BY (state='started') DESC,updated DESC,child LIMIT 64)",
            [owner],
            |r| r.get(0),
        )
        .map_err(|_| DB)?;
    println!("{{\"calls\":{calls},\"children\":{children}}}");
    Ok(())
}
