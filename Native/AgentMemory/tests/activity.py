"""Exercise pane isolation, hierarchy and privacy against real local MCP clients."""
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

tool = Path(sys.argv[1]).resolve()


def activity(owner):
    return json.loads(subprocess.check_output([tool, "board", "activity", owner],
        text=True, env=dict(HOME=home), timeout=4))


def hook(owner, event, child="child-123", kind="reviewer", ok=True, **extras):
    data = dict(hook_event_name=event, agent_id=child, agent_type=kind,
                last_assistant_message="PRIVATE_REPLY", transcript_path="/PRIVATE_PATH", **extras)
    proc = subprocess.run([tool, "subagent"], input=json.dumps(data), text=True,
        env=dict(HOME=home, CMUX_SURFACE_ID=owner, CMUX_WORKSPACE_ID="fixture"),
        capture_output=True, timeout=4)
    assert (proc.returncode == 0) == ok, proc.stderr
    if ok:
        assert json.loads(proc.stdout) == {}


with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
    a, x = connect(stack, home, tool, 1)
    b, y = connect(stack, home, tool, 2)
    c, z = connect(stack, home, tool, 3)
    assert activity(a) == {"calls": [], "children": []}
    for key in ["m1", "m2"]:
        job = dict(to=b, cap="api", key=key, text="PRIVATE_BODY")
        q = peer(x, "ask", **job)
        assert peer(x, "ask", **job) == q
        row = activity(a)["calls"][0]
        assert row["state"] == "queued" and row["id"] == b and row["name"] == "Revisión 2"
        assert peer(y, "receive", wait=0)["id"] == q["id"]
        assert activity(a)["calls"][0]["state"] == "started"
        peer(y, "reply", id=q["id"], text="PRIVATE_RESULT")
    assert activity(a)["calls"][0]["count"] == 2
    assert activity(a)["calls"][0]["state"] == "done"
    assert not activity(c)["calls"] and not activity(b)["calls"]
    cancelled = peer(x, "ask", to=c, cap="api", key="m3", text="PRIVATE_BODY")
    peer(x, "cancel", id=cancelled["id"])
    assert activity(a)["calls"][0]["state"] == "cancelled"
    hook(a, "SubagentStart")
    hook(a, "SubagentStart")
    hook(a, "SubagentStart", "child-999", "explorer", parent_agent_id="child-123")
    hook(b, "SubagentStart")
    hook(a, "SubagentStop")
    rows = activity(a)["children"]
    assert len(rows) == 2 and len(activity(b)["children"]) == 1
    parent = next(r for r in rows if r["name"] == "reviewer")
    child = next(r for r in rows if r["name"] == "explorer")
    assert parent["state"] == "done" and child["state"] == "started"
    assert child["parent"] == parent["id"]
    assert activity(b)["children"][0]["state"] == "started"
    assert "PRIVATE" not in json.dumps(activity(a)) and "child-123" not in str(rows)
    hook(a, "Other", ok=False)
    hook(a, "SubagentStart", kind="bad\nname", ok=False)
    hook(a, "SubagentStart", child="a"*200, ok=False)
    hook(a, "SubagentStop", "unknown")
    assert len(activity(a)["children"]) == 2
    # Codex can exit before a SubagentStop. A session end must not
    # overwrite normal outcomes or affect other sessions in this pane.
    hook(a, "SubagentStart", "stopped", session_id="first")
    hook(a, "SubagentStop", "stopped", session_id="first")
    hook(a, "SubagentStart", "pending", session_id="first")
    hook(a, "SubagentStart", "next", session_id="second")
    end = subprocess.run([tool, "subagent"], text=True, capture_output=True,
        input=json.dumps(dict(hook_event_name="SessionEnd", session_id="first")),
        env=dict(HOME=home, CMUX_SURFACE_ID=a, CMUX_WORKSPACE_ID="fixture"))
    assert end.returncode == 0 and json.loads(end.stdout) == {}
    assert sorted(r["state"] for r in activity(a)["children"]) == [
        "done", "done", "started", "started", "unconfirmed"]
    db = stack.enter_context(closing(sqlite3.connect(next(Path(home).rglob("sessions.sqlite3")))))
    with db:
        db.execute("UPDATE child_activity SET updated=unixepoch()-86401 WHERE owner=?", (a,))
    assert not activity(a)["children"] and activity(b)["children"]
    for i in range(68):
        hook(c,"SubagentStart",f"worker-{i}")
    assert len(activity(c)["children"]) == 64
    assert "PRIVATE_REPLY" not in "\n".join(db.iterdump())
    _, replacement = connect(stack, home, tool, 2)
    assert all(r["id"] != b for r in activity(a)["calls"])
    with db:
        db.execute("UPDATE job SET created=unixepoch()-86401")
    assert not activity(a)["calls"]
    assert db.execute("PRAGMA quick_check").fetchone()[0] == "ok"
    print("PASS outgoing only, states, retries, privacy, parent, pane isolation, replacement, expiry")
    with db:
        db.executemany("INSERT INTO job(src,dst,nonce,cap,body,state) VALUES(?,?,?,'api','','done')",
            ((a if i < 500 else f"other-{i//500}", b, str(i)) for i in range(10000)))
    times = []
    for _ in range(100):
        t = time.monotonic()
        row = activity(a)
        times.append((time.monotonic()-t)*1000)
        assert row["calls"][0]["count"] == 500
    print("10k jobs, 500 relevant, helper p50/p95 ms", round(statistics.median(times),2),
          round(sorted(times)[94],2), "response bytes", len(json.dumps(row).encode()))
