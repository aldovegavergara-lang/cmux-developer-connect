"""FIFO delivery and revocation against isolated real SQLite and MCP transports."""
import json
import sqlite3
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, closing
from pathlib import Path

from collaboration import connect, peer

binary = Path(sys.argv[1]).resolve()


def board(op="list", card=None, cap="api", error=None, generation=1):
    output = subprocess.check_output([binary, "board", "kanban"], env=dict(HOME=home),
        input=json.dumps(dict(op=op, card=card, cap=cap, generation=generation)), text=True, timeout=5)
    data = json.loads(output)
    assert data.get("error") == error, data
    return data.get("card", data.get("cards"))


def card(i, pane):
    return board("save", dict(id=0, rev=0, title=f"API {i}", detail="Solo leer", pane=pane,
        tab="fixture" if pane else "", stage=0, rank=i, priority=1,
        steps=[dict(text="PRIVATE", done=False)], comments=["PRIVATE"]))


with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
    agent, first = connect(stack, home, binary, 1)
    other, second = connect(stack, home, binary, 2)
    a, b, c = [card(i, agent) for i in range(3)]
    assert peer(first, "receive", wait=0) == {}
    q = board("enqueue", c)
    assert q["state"] == "queued"
    board("enqueue", c, error="changed")
    board("enqueue", q, error="busy")
    board("enqueue", card(4, ""), error="unavailable")
    board("enqueue", a, cap="missing", error="unavailable")
    board("enqueue", a, generation=999, error="unavailable")
    assert peer(second, "receive", wait=0) == {}
    db = stack.enter_context(closing(sqlite3.connect(next(Path(home).rglob("sessions.sqlite3")))))
    with db:
        db.execute("UPDATE peer SET ready=unixepoch()+20 WHERE id=?", (agent,))
        db.execute("UPDATE job SET created=unixepoch()-600 WHERE state='waiting'")
    board("send", a, error="unavailable")
    incoming = peer(first, "receive", wait=0)
    assert incoming["text"] == "API 2\nSolo leer" and incoming["id"] == q["sequence"]
    assert "PRIVATE" not in str(incoming)
    with ThreadPoolExecutor() as pool:
        attempts = list(pool.map(lambda _: subprocess.check_output([binary, "board", "kanban"],
            env=dict(HOME=home), text=True, input=json.dumps(dict(op="enqueue", card=b, cap="api",
            generation=1))), range(6)))
    assert sum("sequence" in x for x in attempts) == 1
    assert sum("changed" in x for x in attempts) == 5
    cancelled = board("enqueue", a)
    assert board("cancel", cancelled)["state"] == "cancelled"
    try:
        peer(first, "receive", wait=0)
        raise AssertionError("second delivery while busy")
    except RuntimeError as exc:
        assert "restricted_during_task" in str(exc)
    peer(first, "reply", id=incoming["id"], text="OK")
    following = peer(first, "receive", wait=0)
    assert following["text"] == "API 1\nSolo leer"
    peer(first, "reply", id=following["id"], text="OK")
    assert peer(first, "receive", wait=0) == {}
    assert sum(x["stage"] == 2 for x in board()) == 2
    def reviews():
        return json.loads(subprocess.check_output([binary, "board", "kanban"],
            env=dict(HOME=home), text=True, input='{"op":"reviews"}', timeout=5))["reviews"]
    assert reviews() == [{"id": c["id"], "title": c["title"]}, {"id": b["id"], "title": b["title"]}]
    done = next(x for x in board() if x["id"] == c["id"])
    board("move", dict(done, stage=3))
    assert reviews() == [{"id": b["id"], "title": b["title"]}]
    queued = [board("enqueue", card(i+5, agent)) for i in range(8)]
    board("enqueue", card(13, agent), error="full")
    with db:
        db.execute("UPDATE job SET created=unixepoch()-86401 WHERE id=?", (queued[0]["sequence"],))
    assert any(x["state"] == "expired" for x in board())
    subprocess.run([binary, "board", "pause", agent], env=dict(HOME=home), check=True)
    assert sum(x["state"] == "revoked" for x in board()) == 7
    board("enqueue", card(14, agent), error="unavailable")
    board("enqueue", card(15, other))
    _, replacement = connect(stack, home, binary, 2)
    assert peer(replacement, "receive", wait=0) == {}
    assert sum(x["state"] == "revoked" for x in board()) == 8
    assert db.execute("SELECT count(*) FROM job WHERE body<>''").fetchone()[0] == 0
    assert db.execute("PRAGMA quick_check").fetchone()[0] == "ok"
    print("OK FIFO, private fields, isolation, concurrent duplicates, busy, cancel, cap, expiry, revocation")
