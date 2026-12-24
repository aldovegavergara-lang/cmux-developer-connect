CREATE TABLE notes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner TEXT NOT NULL,
    name TEXT NOT NULL,
    body TEXT NOT NULL,
    source TEXT NOT NULL,
    saved INTEGER NOT NULL,
    expires INTEGER,
    UNIQUE (owner, name)
);
CREATE INDEX expiry ON notes(expires) WHERE expires IS NOT NULL;

-- A grant applies to a single immutable version. Deleting that version
-- invalidates all grants, even if the same name is used again.
CREATE TABLE grants (
    note INTEGER NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
    reader TEXT NOT NULL,
    PRIMARY KEY (note, reader)
) WITHOUT ROWID;

CREATE VIRTUAL TABLE search USING fts5(
    name, body, content='notes', content_rowid='id',
    tokenize='unicode61 remove_diacritics 2'
);
CREATE TRIGGER notes_insert AFTER INSERT ON notes BEGIN
    INSERT INTO search(rowid,name,body) VALUES(new.id,new.name,new.body);
END;
CREATE TRIGGER notes_delete AFTER DELETE ON notes BEGIN
    INSERT INTO search(search,rowid,name,body)
    VALUES('delete',old.id,old.name,old.body);
END;
PRAGMA user_version=1;
