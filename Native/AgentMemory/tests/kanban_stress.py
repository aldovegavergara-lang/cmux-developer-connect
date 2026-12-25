"""Content limits, races and interrupted dispatch in fresh temporary databases."""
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


def request(op="list", card=None, **fields):
    data = json.dumps(dict(op=op, card=card, **fields), ensure_ascii=False)
    output = subprocess.check_output([binary, "board", "kanban"], env=dict(HOME=home),
                                     input=data, text=True, timeout=8)
    return json.loads(output)


def row(i):
    return dict(id=0, rev=0, title=f"Tarea {i} 🌿", stage=i % 4, rank=i,
                priority=i % 3, tab="", pane="", detail="á中", steps=[], comments=[])


def put(card):
    return request("save", card)


with tempfile.TemporaryDirectory() as home, ThreadPoolExecutor(12) as pool:
    created = list(pool.map(put, map(row, range(96))))
    assert all("card" in data for data in created)
    cards = request()["cards"]
    assert len({c["id"] for c in cards}) == len({c["title"] for c in cards}) == 96
    copy = cards[0]
    edits = list(pool.map(put, [dict(copy, title=str(i)) for i in range(20)]))
    assert sum("card" in data for data in edits) == 1
    assert sum(data.get("error") == "changed" for data in edits) == 19
    for day in (20230229, 20260230, 21000229, 20261232, 20261301, 20260100, -1):
        assert put(dict(row(1), due=day)) == {"error": "invalid"}
    for day in (20000229, 20240229, 20261231, 20270101):
        card = put(dict(row(0), start=day, due=day))["card"]
        assert card["start"] == card["due"] == day
    # Moving must only change position, even if a caller has an edited copy.
    original = cards[1]
    request_move = dict(original, title="draft", comments=["private edit"], stage=3, rank=7)
    assert request("move", request_move, spaceBefore=-1) == {"error": "changed"}
    assert original in request()["cards"]
    moved = request("move", request_move)["card"]
    assert moved == dict(original, stage=3, rank=7, rev=original["rev"]+1)
    assert request("move", original) == {"error": "changed"}
    assert request("move", dict(moved, stage=4)) == {"error": "invalid"}
    assert request("move", dict(moved, rank=None)) == {"error": "invalid"}
    print("PASS atomic drop, stale target, no silent edit")
    print("PASS concurrent creation, optimistic updates, dates and Unicode", flush=True)

    # The metadata added by the app or an agent must not make saved content uneditable.
    big = dict(row(0), comments=[""])
    size = len(json.dumps(big, ensure_ascii=False, separators=(",", ":")).encode())
    big["comments"] = ["x" * (65536-size)]
    saved = put(big)["card"]
    moved = put(dict(saved, stage=3))
    assert "card" in moved, moved.get("error")
    saved = moved["card"]
    assert request("delete", saved) == {}
    restored = request("restore", saved)["card"]
    assert restored["comments"] == big["comments"] and restored["stage"] == 3
    assert put(dict(saved, comments=["x"*66000])) == {"error": "changed"}
    assert put(dict(restored, comments=["x"*66000])) == {"error": "invalid"}
    print("PASS near-limit save, move, delete, restore and size enforcement", flush=True)

with tempfile.TemporaryDirectory() as home, ExitStack() as stack, ThreadPoolExecutor(10) as pool:
    target, proc = connect(stack, home, binary, 1)
    db = stack.enter_context(closing(sqlite3.connect(next(Path(home).rglob("sessions.sqlite3")))))
    def ready():
        with db:
            db.execute("UPDATE peer SET ready=unixepoch()+45 WHERE id=?", (target,))
    def send(card, generation=1):
        return request("send", card, cap="api", generation=generation)
    cards = [put(dict(row(i*4), pane=target, tab="demo", title="🌱"*120, detail="x"*479,
                      comments=[str(i)]))["card"] for i in range(10)]
    ready()
    assert send(cards[0], 2) == {"error": "unavailable"}
    too_long = put(dict(cards.pop(), detail="x"*480))["card"]
    assert send(too_long) == {"error": "length"}
    assert db.execute("SELECT count(*) FROM job").fetchone() == (0,)
    for same in (True, False):
        ready()
        sends = list(pool.map(send, [cards[0]]*10 if same else cards[1:]))
        queued, = [s["card"] for s in sends if "card" in s]
        assert all(s.get("error") == ("changed" if same else "unavailable")
                   for s in sends if "card" not in s)
        incoming = peer(proc, "receive", wait=0)
        assert len(incoming["text"].encode()) == 960
        active, = [r for r in request()["cards"] if r["id"] == queued["id"]]
        assert active["state"] == "started"
        assert request("move", dict(active, stage=3)) == {"error": "busy"}
        if same:
            assert request("cancel", active)["card"]["state"] == "cancelled"
            try:
                peer(proc, "reply", id=incoming["id"], text="late reply")
                raise AssertionError("late response accepted")
            except RuntimeError:
                pass
        else:
            peer(proc, "reply", id=incoming["id"], text="ok")
    assert peer(proc, "receive", wait=0) == {}
    with db:
        db.execute("UPDATE job SET created=unixepoch()-90000")
    rows = request()["cards"]
    assert sum(c["state"] == "done" and c["result"] == "ok" for c in rows) == 1
    assert sum(c["state"] == "cancelled" and not c["result"] for c in rows) == 1
    assert db.execute("SELECT count(*) FROM job").fetchone() == (0,)
    assert db.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    print("PASS duplicate and competing sends, UTF-8 limits, late reply, history expiry, integrity")
