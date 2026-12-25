"""Measure the signed helper in a temporary profile. No external model is called."""
import json
import sqlite3
import statistics
import subprocess
import sys
import tempfile
import time
from contextlib import ExitStack, closing
from pathlib import Path

from collaboration import connect, peer

binary = Path(sys.argv[1]).resolve()


def request(op, card=None):
    data = dict(op=op, card=card, cap="api", generation=1)
    return json.loads(subprocess.check_output([binary, "board", "kanban"], env=dict(HOME=home),
        input=json.dumps(data), text=True, timeout=5))


def submit(op):
    card = request("save", dict(id=0, rev=0, title="Revisar API", detail="Validar campos",
        stage=0, rank=0, priority=1, steps=[], comments=["privado"], tab="fixture", pane=agent))["card"]
    start = time.monotonic()
    queued = request(op, dict(id=card["id"], rev=card["rev"]))
    assert queued["card"]["state"] == "queued"
    elapsed = time.monotonic() - start
    message = peer(receiver, "receive", wait=0)
    peer(receiver, "reply", id=message.pop("id"), text="OK")
    return message, 1000 * elapsed


with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
    agent, receiver = connect(stack, home, binary, 1)
    db = stack.enter_context(closing(sqlite3.connect(next(Path(home).rglob("sessions.sqlite3")))))
    with db:
        db.execute("UPDATE peer SET ready=unixepoch()+30 WHERE id=?", (agent,))
    direct, _ = submit("send")
    times = []
    for _ in range(100):
        message, ms = submit("enqueue")
        assert message == direct
        times.append(ms)
    print("enqueue100 p50/p95 ms", round(statistics.median(times), 2), round(sorted(times)[94], 2))
    reviews = request("reviews")
    assert len(reviews["reviews"]) == 101
    def size(value):
        return len(json.dumps(value, separators=(",", ":"), ensure_ascii=False).encode())
    print("reviews vs full board bytes", size(reviews), size(request("list")))
    print("identical direct and queued payload except job ID", direct)
    # Many senders with closed tasks for one receiver. Isolate the cost of an empty receive.
    with db:
        db.executemany("INSERT INTO job(src,dst,nonce,cap,body,state) VALUES(?,?,?,'api','','done')",
                       ((f"sender-{n//400}", agent, str(n),) for n in range(10000)))
    times = []
    for _ in range(250):
        start = time.monotonic()
        assert peer(receiver, "receive", wait=0) == {}
        times.append(1000*(time.monotonic() - start))
    print("receive with 10k resolved p50/p95 ms", round(statistics.median(times), 3),
          round(sorted(times)[236], 3))
