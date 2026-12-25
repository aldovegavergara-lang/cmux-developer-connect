"""Isolated tests of local tasks and explicit MCP handoff. No model or terminal required."""
import json
import sqlite3
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, closing
from pathlib import Path

from collaboration import connect, peer

binary = Path(sys.argv[1]).resolve()


def board(op="list", card=None, cap="", error=None):
    result = subprocess.run([binary, "board", "kanban"], env=dict(HOME=home),
                            input=json.dumps(dict(op=op, card=card, cap=cap, generation=1)), text=True,
                            capture_output=True, timeout=4, check=True)
    data = json.loads(result.stdout)
    assert data.get("error") == error, data
    return data.get("card", data.get("cards"))


with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
    assert board() == []
    local = dict(id=0, rev=0, title="Revisar pago", detail="Validar el total",
                 stage=0, rank=1, pane="", tab="", priority=1, steps=[dict(text="Private", done=False)],
                 comments=["Private note"])
    board("save", dict(local, title="  "), error="invalid")
    board("save", dict(local, start=20270305, due=20270304), error="invalid")
    task = board("save", local)
    assert board() == [task] and task["pane"] == ""
    board("send", task, "api", "unavailable")
    for stage in (1, 2, 3, 0):
        stale = task
        task = board("save", dict(task, stage=stage))
        assert board()[0]["stage"] == stage
        board("save", stale, error="changed")
    agent, proc = connect(stack, home, binary, 1)
    linked = board("save", dict(task, tab="session", pane=agent))
    assert peer(proc, "receive", wait=0) == {}
    board("send", linked, "api", "unavailable")
    with ThreadPoolExecutor() as pool:
        waiting = pool.submit(peer, proc, "receive", wait=5)
        for _ in range(60):
            if "ready" in subprocess.check_output([binary, "board", "list"], env=dict(HOME=home), text=True):
                break
            time.sleep(.03)
        board("send", linked, "other", "unavailable")
        sent = board("send", linked, "api")
        assert sent["state"] == "queued"
        incoming = waiting.result(timeout=6)
        assert incoming["text"] == local["title"] + "\n" + local["detail"]
        assert "Private" not in json.dumps(incoming)
        board("send", linked, "api", "changed")
        active = board()[0]
        assert active["state"] == "started" and active["stage"] == 1
        board("delete", active, error="busy")
        peer(proc, "reply", id=incoming["id"], text="Validado")
        review = board()[0]
        assert review["stage"] == 2 and review["result"] == "Validado"
    detached = board("save", dict(review, tab="", pane="", stage=3))
    assert detached["result"] == "Validado" and board() == [detached]
    board("delete", detached)
    assert board() == []
    restored = board("restore", detached)
    assert restored["id"] == detached["id"] and restored["result"] == detached["result"]
    board("restore", detached, error="changed")
    board("delete", restored)
    pending = board("save", dict(local, tab="fixture", pane=agent))
    with closing(sqlite3.connect(next(Path(home).rglob("sessions.sqlite3")))) as db:
        # Simulate a receiver disappearing just after it announced readiness.
        with db:
            db.execute("UPDATE peer SET ready=unixepoch()+30 WHERE id=?", (agent,))
        queued = board("send", pending, "api")
        cancelled = board("cancel", queued)
        assert cancelled["state"] == "cancelled" and peer(proc, "receive", wait=0) == {}
        with db:
            db.execute("UPDATE peer SET ready=unixepoch()+30 WHERE id=?", (agent,))
        queued = board("send", cancelled, "api")
        with db:
            db.execute("UPDATE job SET created=unixepoch()-310 WHERE state='queued'")
        expired = board()[0]
        assert expired["state"] == "expired" and expired["stage"] == 0
        queued = board("send", expired, "api")
        subprocess.run([binary, "board", "pause", agent], env=dict(HOME=home), check=True)
        revoked = board()[0]
        assert revoked["state"] == "revoked" and revoked["stage"] == 0
        board("send", revoked, "api", "unavailable")
        assert db.execute("SELECT count(*) FROM job WHERE body<>''").fetchone()[0] == 0
        assert db.execute("PRAGMA quick_check").fetchone()[0] == "ok"
    print("OK: cancellation, expiry, pause, SQLite")
    print("OK: offline, no session, revision conflicts, explicit dispatch, privacy, reply, unlink, delete")
