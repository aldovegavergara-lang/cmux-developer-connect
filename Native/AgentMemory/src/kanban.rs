//! Local operator only. A task has no peer, transcript or prompt by default.
//! The reserved sender cannot be a peer identifier. Replies survive job expiry.
use crate::board::valid;
use crate::store::{identifier, Result, Store};
use rusqlite::{params, OptionalExtension, Transaction, TransactionBehavior};
use serde_json::{json, Value};
use std::io::Read;

const DB: &str = "storage_error";
const INVALID: &str = "invalid";
const SETUP: &str = "
CREATE TABLE IF NOT EXISTS kanban(
 id INTEGER PRIMARY KEY AUTOINCREMENT, rev INTEGER NOT NULL DEFAULT 1,
 payload TEXT NOT NULL, job_id INTEGER UNIQUE);
CREATE INDEX IF NOT EXISTS kanban_reviews ON kanban(job_id)
 WHERE rev>0 AND json_extract(payload,'$.state')='done' AND json_extract(payload,'$.stage')=2;
CREATE TRIGGER IF NOT EXISTS kanban_progress AFTER UPDATE OF state ON job
WHEN NEW.src='@kanban' AND NEW.state<>OLD.state
BEGIN
 UPDATE kanban SET rev=rev+1, payload=json_set(payload,
 '$.state',NEW.state, '$.result',NEW.result,
 '$.stage',CASE NEW.state WHEN 'started' THEN 1 WHEN 'done' THEN 2 ELSE 0 END)
 WHERE job_id=NEW.id;
END;
-- Even a pre-queue client can change a registration or run the daily purge.
CREATE TRIGGER IF NOT EXISTS kanban_revoke AFTER UPDATE OF paused,generation ON peer
WHEN NEW.paused<>0 OR NEW.generation<>OLD.generation
BEGIN
 UPDATE job SET state='revoked',body='' WHERE dst=NEW.id AND state='waiting';
END;
CREATE TRIGGER IF NOT EXISTS kanban_expire BEFORE DELETE ON job WHEN OLD.state='waiting'
BEGIN
 UPDATE kanban SET rev=rev+1, payload=json_set(payload,'$.state','expired','$.stage',0)
 WHERE job_id=OLD.id;
END;";

fn valid_date(n: &Value) -> bool {
    if n.is_null() {
        return true;
    }
    let Some(d) = n.as_u64() else { return false };
    let year = d / 10000;
    let days = match d / 100 % 100 {
        2 if year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) => 29,
        2 => 28,
        4 | 6 | 9 | 11 => 30,
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        _ => 0,
    };
    (1..=9999).contains(&year) && (1..=days).contains(&(d % 100))
}

fn validate(c: &Value) -> Result<()> {
    let string = |k: &str| c[k].as_str().ok_or(INVALID);
    let pane = string("pane")?;
    let tab = string("tab")?;
    if !valid(string("title")?, 512)
        || string("detail")?.len() > 16384
        || pane.is_empty() != tab.is_empty()
        || (!pane.is_empty() && identifier(pane).is_err())
        || tab.len() > 100
        || c["priority"].as_u64().is_none_or(|n| n > 2)
        || c["stage"].as_u64().is_none_or(|n| n > 3)
        || !c["rank"].is_number()
        || !valid_date(&c["start"])
        || !valid_date(&c["due"])
        || (c["due"].is_number() && c["start"].as_u64() > c["due"].as_u64())
        || !c["comments"]
            .as_array()
            .is_some_and(|a| a.iter().all(Value::is_string))
        || !c["steps"].as_array().is_some_and(|a| {
            a.iter()
                .all(|s| s["text"].is_string() && s["done"].is_boolean())
        })
        // Bound user content independently of the revision, rank and agent's receipt.
        || ["title", "detail", "comments", "steps"].iter()
            .map(|key| c[*key].to_string().len()).sum::<usize>() > 65536
    {
        return Err(INVALID);
    }
    Ok(())
}

// Two cards can share a rank after a status edit. Repeated midpoint insertions
// can also exhaust the gap between two consecutive floats. Only in those cases
// make space in this lane in the same transaction as the move. Keep the original
// slot of the moving card free for Undo.
fn space_before(tx: &Transaction, id: i64, stage: i64, before: i64) -> Result<(Vec<i64>, i64)> {
    let mut stmt = tx
        .prepare(
            "SELECT id FROM kanban WHERE rev>0 AND json_extract(payload,'$.stage')=?
        ORDER BY json_extract(payload,'$.rank'), id",
        )
        .map_err(|_| DB)?;
    let order: Vec<i64> = stmt
        .query_map([stage], |r| r.get(0))
        .map_err(|_| DB)?
        .collect::<rusqlite::Result<_>>()
        .map_err(|_| DB)?;
    let index = if before == 0 {
        order.len()
    } else {
        order
            .iter()
            .position(|v| *v == before && *v != id)
            .ok_or("changed")?
    };
    let mut update = tx
        .prepare("UPDATE kanban SET payload=json_set(payload,'$.rank',?1),rev=rev+1 WHERE id=?2")
        .map_err(|_| DB)?;
    for (i, other) in order.iter().enumerate() {
        if *other != id {
            update
                .execute(params![2 * i as i64, other])
                .map_err(|_| DB)?;
        }
    }
    Ok((order, 2 * index as i64 - 1))
}

fn change(tx: &Transaction, req: &Value) -> Result<(Value, Option<String>)> {
    let op = req["op"].as_str().ok_or(INVALID)?;
    let input = &req["card"];
    let mut id = input["id"].as_i64().ok_or(INVALID)?;
    let rev = input["rev"].as_i64().ok_or(INVALID)?;
    if rev < 0 || id < 0 {
        return Err(INVALID);
    }
    let mut c = if op == "restore" && id > 0 && rev > 0 {
        // Keep just the deleted revision in SQLite. Only the in-memory undo
        // action holds its contents, and restoration never requeues a job.
        if tx
            .execute(
                "UPDATE kanban SET rev=?1 WHERE id=?2 AND rev=-?1",
                params![rev, id],
            )
            .map_err(|_| DB)?
            != 1
        {
            return Err("changed");
        }
        let result = input["result"]
            .as_str()
            .filter(|s| s.len() <= 960)
            .ok_or(INVALID)?;
        json!({"state":if result.is_empty(){""}else{"done"},"result":result})
    } else if id == 0 && rev == 0 && op == "save" {
        json!({"state":"","result":""})
    } else {
        let raw: String = tx
            .query_row(
                "SELECT payload FROM kanban WHERE id=? AND rev=?",
                params![id, rev],
                |r| r.get(0),
            )
            .optional()
            .map_err(|_| DB)?
            .ok_or("changed")?;
        serde_json::from_str(&raw).map_err(|_| DB)?
    };
    let mut wake = None;
    let mut normalized = None;
    let active = matches!(c["state"].as_str(), Some("queued" | "started"));
    if active && op != "cancel" {
        return Err("busy");
    }
    match op {
        "delete" => {
            tx.execute("DELETE FROM kanban WHERE rev<0", [])
                .map_err(|_| DB)?;
            tx.execute(
                "UPDATE kanban SET payload='{}',job_id=NULL,rev=-rev WHERE id=?",
                [id],
            )
            .map_err(|_| DB)?;
            return Ok((json!({}), None));
        }
        "move" => {
            let stage = input["stage"]
                .as_i64()
                .filter(|n| (0..4).contains(n))
                .ok_or(INVALID)?;
            let rank = input["rank"]
                .as_f64()
                .filter(|r| r.is_finite())
                .ok_or(INVALID)?;
            c["stage"] = json!(stage);
            c["rank"] = json!(rank);
            if let Some(anchor) = req.get("spaceBefore") {
                let (order, position) =
                    space_before(tx, id, stage, anchor.as_i64().ok_or(INVALID)?)?;
                normalized = Some(order);
                c["rank"] = json!(position);
            }
            tx.execute(
                "UPDATE kanban SET payload=?, rev=rev+1 WHERE id=?",
                params![c.to_string(), id],
            )
            .map_err(|_| DB)?;
        }
        "save" | "restore" => {
            validate(input)?;
            for key in [
                "title", "detail", "pane", "tab", "stage", "priority", "rank", "start", "due",
                "steps", "comments",
            ] {
                c[key] = input[key].clone();
            }
            if id == 0 {
                tx.execute("INSERT INTO kanban(payload) VALUES(?)", [c.to_string()])
                    .map_err(|_| DB)?;
                id = tx.last_insert_rowid();
            } else {
                tx.execute(
                    "UPDATE kanban SET payload=?, rev=rev+1 WHERE id=?",
                    params![c.to_string(), id],
                )
                .map_err(|_| DB)?;
            }
        }
        "send" | "enqueue" => {
            let deny = "unavailable";
            let dst = c["pane"].as_str().ok_or(deny)?;
            let cap = identifier(req["cap"].as_str().ok_or(deny)?).map_err(|_| deny)?;
            let generation = req["generation"].as_i64().ok_or(deny)?;
            let body = format!(
                "{}\n{}",
                c["title"].as_str().ok_or(INVALID)?,
                c["detail"].as_str().ok_or(INVALID)?
            );
            if !valid(body.trim(), 960) {
                return Err("length");
            }
            if dst.is_empty() || c["stage"] == 3 || c["state"] == "done" {
                return Err(deny);
            }
            let wait = op == "enqueue";
            if wait
                && tx
                    .query_row(
                        "SELECT count(*)>=8 FROM job WHERE dst=? AND state='waiting'",
                        [dst],
                        |r| r.get::<_, bool>(0),
                    )
                    .map_err(|_| DB)?
            {
                return Err("full");
            }
            // Immediate sends must not jump an existing queue. A waiting
            // job starts its normal five-minute lease only on receipt.
            let (sequence,created): (i64, i64) = tx.query_row("INSERT INTO job(src,dst,nonce,cap,body,state)
              SELECT '@kanban',id,lower(hex(randomblob(16))),?2,?3,
                     CASE WHEN ?5 THEN 'waiting' ELSE 'queued' END FROM peer
              WHERE id=?1 AND generation=?4 AND paused=0
              AND instr(','||cap||',',','||?2||',')>0
              AND (?5 OR (ready>unixepoch() AND NOT EXISTS(
                SELECT 1 FROM job WHERE (dst=?1 OR src=?1) AND state IN ('queued','started','waiting'))))
              AND (SELECT count(*) FROM job WHERE src='@kanban')<512 RETURNING id,created",
              params![dst,cap,body.trim(),generation,wait], |r| Ok((r.get(0)?,r.get(1)?)))
              .optional().map_err(|_|DB)?.ok_or(deny)?;
            wake = Some(dst.to_owned());
            c["state"] = json!("queued");
            c["sequence"] = json!(sequence);
            c["queuedUntil"] = json!(created + if wait { 86400 } else { 300 });
            tx.execute(
                "UPDATE kanban SET payload=?,rev=rev+1,job_id=? WHERE id=?",
                params![c.to_string(), sequence, id],
            )
            .map_err(|_| DB)?;
        }
        "cancel" if active => {
            tx.execute("UPDATE job SET state='cancelled',body='' WHERE id=(SELECT job_id FROM kanban WHERE id=?) AND src='@kanban' AND state IN ('queued','started','waiting')",[id]).map_err(|_|DB)?;
            let raw: String = tx
                .query_row("SELECT payload FROM kanban WHERE id=?", [id], |r| r.get(0))
                .map_err(|_| DB)?;
            c = serde_json::from_str(&raw).map_err(|_| DB)?;
        }
        _ => return Err(INVALID),
    }
    c["id"] = json!(id);
    c["rev"] = json!(rev + 1);
    let mut answer = json!({"card":c});
    if let Some(order) = normalized {
        answer["normalized"] = json!(order);
    }
    Ok((answer, wake))
}

pub fn cli(s: &mut Store) -> Result<()> {
    let mut buf = Vec::new();
    std::io::stdin()
        .take(131073)
        .read_to_end(&mut buf)
        .map_err(|_| INVALID)?;
    if buf.len() > 131072 {
        return Err(INVALID);
    }
    let req: Value = serde_json::from_slice(&buf).map_err(|_| INVALID)?;
    s.db.execute_batch(SETUP).map_err(|_| DB)?;
    if req["op"] == "reviews" {
        // The closed board needs neither notes nor replies to show a review link.
        let rows: String = s.db.query_row(
            "SELECT json_group_array(json_object('id',id,'title',json_extract(payload,'$.title')))
             FROM (SELECT id,payload FROM kanban WHERE rev>0
               AND json_extract(payload,'$.state')='done' AND json_extract(payload,'$.stage')=2
               ORDER BY job_id,id)",
            [], |r| r.get(0)).map_err(|_| DB)?;
        println!("{{\"reviews\":{rows}}}");
        return Ok(());
    }
    if req["op"] == "list" {
        let cards: String =
            s.db.query_row(
                "SELECT json_group_array(json_set(payload,'$.id',id,'$.rev',rev)) FROM kanban WHERE rev>0",
                [],
                |r| r.get(0),
            )
            .map_err(|_| DB)?;
        println!("{{\"cards\":{cards}}}");
        return Ok(());
    }
    let tx =
        s.db.transaction_with_behavior(TransactionBehavior::Immediate)
            .map_err(|_| DB)?;
    match change(&tx, &req) {
        Ok((answer, wake)) => {
            tx.commit().map_err(|_| DB)?;
            if let Some(dst) = wake {
                crate::wake::post(&dst)
            }
            println!("{answer}");
        }
        Err(error) => println!("{}", json!({"error":error})),
    }
    Ok(())
}
