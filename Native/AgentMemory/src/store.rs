use rusqlite::{params, Connection, OpenFlags, OptionalExtension, TransactionBehavior};
use serde_json::{json, Value};
use std::{
    fs::{DirBuilder, OpenOptions},
    os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt},
    path::Path,
    time::Duration,
};

pub type Result<T> = std::result::Result<T, &'static str>;
pub const RESPONSE_BYTES: usize = 1536;
pub const MAX_NOTES: i64 = 2048;
const DB_ERROR: &str = "storage_error";

// Restrict IDs before using them as path components on case-insensitive APFS.
pub fn identifier(id: &str) -> Result<&str> {
    if (1..=48).contains(&id.len())
        && id
            .bytes()
            .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-' || b == b'_')
    {
        Ok(id)
    } else {
        Err("invalid_identifier")
    }
}

fn private_path(path: &Path, directory: bool) -> Result<()> {
    let m = path.symlink_metadata().map_err(|_| DB_ERROR)?;
    if m.uid() != unsafe { libc::geteuid() }
        || m.mode() & 0o077 != 0
        || (directory && !m.is_dir())
        || (!directory && (!m.is_file() || m.nlink() != 1))
    {
        return Err("unsafe_storage_path");
    }
    Ok(())
}

pub struct Store {
    pub(crate) adapter: bool,
    pub(crate) pids: Option<[i32; 2]>,
    pub(crate) session: Option<i64>,
    pub(crate) db: Connection,
    pub(crate) owner: String,
}

impl Store {
    pub fn open(root: &Path, project: &str, owner: &str) -> Result<Self> {
        let project = identifier(project)?;
        identifier(owner)?;
        DirBuilder::new()
            .recursive(true)
            .mode(0o700)
            .create(root)
            .map_err(|_| DB_ERROR)?;
        private_path(root, true)?;
        // macOS temporary homes can start at /var (a symlink to /private/var).
        // Resolve the validated parent, never the database file itself.
        let file = root
            .canonicalize()
            .map_err(|_| DB_ERROR)?
            .join(format!("{project}.sqlite3"));
        match OpenOptions::new()
            .create_new(true)
            .write(true)
            .mode(0o600)
            .open(&file)
        {
            Ok(_) => (),
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => (),
            Err(_) => return Err(DB_ERROR),
        }
        private_path(&file, false)?;
        let mut db = Connection::open_with_flags(
            &file,
            OpenFlags::SQLITE_OPEN_READ_WRITE
                | OpenFlags::SQLITE_OPEN_NO_MUTEX
                | OpenFlags::SQLITE_OPEN_NOFOLLOW,
        )
        .map_err(|_| DB_ERROR)?;
        db.busy_timeout(Duration::from_secs(2))
            .map_err(|_| DB_ERROR)?;
        db.execute_batch("PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON; PRAGMA cache_size=-512; PRAGMA mmap_size=0;")
            .map_err(|_| DB_ERROR)?;
        // Concurrent CLI starts can race on the initial empty file.
        if Self::version(&db)? == 0 {
            let tx = db
                .transaction_with_behavior(TransactionBehavior::Immediate)
                .map_err(|_| DB_ERROR)?;
            if Self::version(&tx)? == 0 {
                tx.execute_batch(include_str!("schema.sql"))
                    .map_err(|_| DB_ERROR)?;
            }
            tx.commit().map_err(|_| DB_ERROR)?;
        }
        if Self::version(&db)? != 1 {
            return Err("incompatible_schema");
        }
        Ok(Self {
            session: None,
            adapter: false,
            pids: None,
            db,
            owner: owner.to_owned(),
        })
    }

    fn version(db: &Connection) -> Result<i64> {
        db.query_row("PRAGMA user_version", [], |r| r.get(0))
            .map_err(|_| DB_ERROR)
    }

    pub fn save(&mut self, name: &str, body: &str, source: &str, ttl: Option<u32>) -> Result<i64> {
        identifier(name)?;
        if body.trim().is_empty()
            || body.len() > 640
            || source.len() > 128
            || json!([body, source]).to_string().len() > 1280
            || body.chars().chain(source.chars()).any(char::is_control)
            || ttl.is_some_and(|t| !(1..=31_536_000).contains(&t))
        {
            return Err("invalid_note");
        }
        let tx = self
            .db
            .transaction_with_behavior(TransactionBehavior::Immediate)
            .map_err(|_| DB_ERROR)?;
        crate::board::authorize(&tx, &self.owner, self.session, false)?;
        let now: i64 = tx
            .query_row("SELECT unixepoch()", [], |r| r.get(0))
            .map_err(|_| DB_ERROR)?;
        // Clean up on writes only. Reads always apply the deadline independently.
        tx.execute(
            "DELETE FROM notes WHERE id IN (SELECT id FROM notes WHERE expires<=? LIMIT 64)",
            [now],
        )
        .map_err(|_| DB_ERROR)?;
        if ttl.is_none() {
            let same=tx.query_row("SELECT id FROM notes WHERE owner=? AND name=? AND body=? AND source=? AND expires IS NULL",
                params![self.owner,name,body,source], |r|r.get(0)).optional().map_err(|_| DB_ERROR)?;
            if let Some(id) = same {
                tx.commit().map_err(|_| DB_ERROR)?;
                return Ok(id);
            }
        }
        tx.execute(
            "DELETE FROM notes WHERE owner=? AND name=?",
            params![self.owner, name],
        )
        .map_err(|_| DB_ERROR)?;
        let count: i64 = tx
            .query_row(
                "SELECT count(*) FROM notes WHERE owner=? AND (expires IS NULL OR expires>?)",
                params![self.owner, now],
                |r| r.get(0),
            )
            .map_err(|_| DB_ERROR)?;
        if count >= MAX_NOTES {
            return Err("note_limit");
        }
        let expires = ttl.map(|seconds| now + seconds as i64);
        let id=tx.query_row("INSERT INTO notes(owner,name,body,source,saved,expires) VALUES(?,?,?,?,?,?) RETURNING id",
            params![self.owner,name,body,source,now,expires],|r|r.get(0)).map_err(|_| DB_ERROR)?;
        tx.commit().map_err(|_| DB_ERROR)?;
        Ok(id)
    }

    // Owner-only operations. Neither the identity nor the ACL is an MCP argument.
    pub fn authorize(&self, id: i64, reader: &str, grant: bool) -> Result<()> {
        identifier(reader)?;
        if reader == self.owner {
            return Err("invalid_reader");
        }
        let sql = if grant {
            "INSERT INTO grants(note,reader)
             SELECT id,?3 FROM notes WHERE id=?1 AND owner=?2 AND (expires IS NULL OR expires>unixepoch())
             ON CONFLICT(note,reader) DO UPDATE SET reader=excluded.reader"
        } else {
            "DELETE FROM grants WHERE note=?1 AND reader=?3 AND EXISTS(SELECT 1 FROM notes WHERE id=?1 AND owner=?2)"
        };
        let n = self
            .db
            .execute(sql, params![id, self.owner, reader])
            .map_err(|_| DB_ERROR)?;
        if n == 0 {
            return Err("not_found");
        }
        Ok(())
    }

    pub fn forget(&self, id: i64) -> Result<()> {
        if self
            .db
            .execute(
                "DELETE FROM notes WHERE id=? AND owner=?",
                params![id, self.owner],
            )
            .map_err(|_| DB_ERROR)?
            == 0
        {
            return Err("not_found");
        }
        Ok(())
    }

    pub fn inspect(&self, name: &str) -> Result<Value> {
        identifier(name)?;
        self.db
            .query_row(
                "SELECT id, body, source, saved, expires,
          (SELECT group_concat(reader) FROM grants WHERE note=notes.id)
          FROM notes WHERE owner=? AND name=? AND (expires IS NULL OR expires>unixepoch())",
                params![self.owner, name],
                |r| {
                    Ok(json!({"revision":r.get::<_,i64>(0)?,
            "text":r.get::<_,String>(1)?,"source":r.get::<_,String>(2)?,"saved":r.get::<_,i64>(3)?,
            "expires":r.get::<_,Option<i64>>(4)?,"readers":r.get::<_,Option<String>>(5)?}))
                },
            )
            .optional()
            .map_err(|_| DB_ERROR)?
            .ok_or("not_found")
    }

    pub fn recall(&self, query: &str, limit: u32) -> Result<String> {
        if query.len() > 160 || !(1..=5).contains(&limit) {
            return Err("invalid_query");
        }
        // Convert user text into literal terms, never execute supplied FTS syntax.
        let terms: Vec<_> = query
            .split(|c: char| !c.is_alphanumeric())
            .filter(|t| !t.is_empty())
            .collect();
        if !(1..=12).contains(&terms.len()) {
            return Err("invalid_query");
        }
        let _snapshot = self.db.unchecked_transaction().map_err(|_| DB_ERROR)?;
        crate::board::authorize(&self.db, &self.owner, self.session, false)?;
        let hits = self.lookup(&terms, limit)?;
        if hits != "[]" {
            return Ok(hits);
        }
        // Only relax Spanish articles after an empty exact search. Keep negation,
        // identifiers and numbers. Never expand a multi-word search to one term.
        let core: Vec<_> = terms
            .iter()
            .copied()
            .filter(|word| {
                !matches!(
                    word.to_ascii_lowercase().as_str(),
                    "del" | "de" | "el" | "la" | "los" | "las" | "un" | "una"
                )
            })
            .collect();
        if core.len() >= 2 && core.len() < terms.len() {
            return self.lookup(&core, limit);
        }
        Ok(hits)
    }

    fn lookup(&self, terms: &[&str], limit: u32) -> Result<String> {
        let expression = terms
            .iter()
            .map(|t| format!("\"{t}\""))
            .collect::<Vec<_>>()
            .join(" AND ");
        let mut stmt = self
            .db
            .prepare(
                "SELECT n.owner, n.name, n.body, n.source, n.saved, n.expires FROM search
             JOIN notes n ON n.id=search.rowid
             WHERE search MATCH ?1 AND (n.expires IS NULL OR n.expires>unixepoch())
             AND (n.owner=?2 OR EXISTS (SELECT 1 FROM grants WHERE note=n.id AND reader=?2))
             ORDER BY bm25(search,4.0,1.0), n.id DESC LIMIT ?3",
            )
            .map_err(|_| DB_ERROR)?;
        let mut rows = stmt
            .query(params![expression, self.owner, limit])
            .map_err(|_| DB_ERROR)?;
        let mut out = String::from("[");
        while let Some(r) = rows.next().map_err(|_| DB_ERROR)? {
            let get = |col| r.get::<_, String>(col).map_err(|_| DB_ERROR);
            let mut hit = json!({"author":get(0)?,"key":get(1)?,"text":get(2)?,
                "saved":r.get::<_,i64>(4).map_err(|_| DB_ERROR)?});
            let src = get(3)?;
            if !src.is_empty() {
                hit["source"] = Value::String(src);
            }
            if let Some(expiry) = r.get::<_, Option<i64>>(5).map_err(|_| DB_ERROR)? {
                hit["expires"] = expiry.into();
            }
            let encoded = hit.to_string();
            if out.len() + encoded.len() + 2 > RESPONSE_BYTES {
                break;
            }
            if out.len() > 1 {
                out.push(',')
            }
            out.push_str(&encoded);
        }
        out.push(']');
        Ok(out)
    }
}
