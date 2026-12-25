"""Time the signed helper, including process launch and JSON, with an isolated database."""
import json
import resource
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def call(op, card=None):
    start = time.monotonic()
    result = json.loads(subprocess.check_output([binary, "board", "kanban"],
                        input=json.dumps(dict(op=op, card=card)), text=True, env=dict(HOME=home)))
    assert "error" not in result
    return result, 1000*(time.monotonic()-start)


def cpu():
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    return 1000*(usage.ru_utime+usage.ru_stime)


def report(label, timings, before):
    print(label, "p50/p95 ms", round(statistics.median(timings), 2),
          round(sorted(timings)[int(.95*len(timings))-1], 2),
          "mean child CPU ms", round((cpu()-before)/len(timings), 2))


binary = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as home:
    assert not call("list")[0]["cards"]
    db = next(Path(home).rglob("sessions.sqlite3"))
    baseline = db.stat().st_size
    before = cpu()
    saves = []
    for i in range(500):
        row = dict(id=0, rev=0, stage=i % 4, priority=i % 3, tab="", pane="", rank=i+1,
                   title=f"Revisar la tarea {i}", detail="Comprobar los campos del formulario",
                   comments=["Nota local"], steps=[dict(text="Abrir el formulario", done=True)])
        result, ms = call("save", row)
        saves.append(ms)
    report("save500", saves, before)
    print("db empty/growth bytes", baseline, db.stat().st_size-baseline)
    before = cpu()
    reads = []
    for _ in range(50):
        result, ms = call("list")
        assert len(result["cards"]) == 500
        reads.append(ms)
    report("read500", reads, before)
    card = result["cards"][0]
    before = cpu()
    moves = []
    for i in range(100):
        card["stage"] = (card["stage"]+1) % 4
        ref = {k: card[k] for k in ("id", "rev", "stage", "rank")}
        result, ms = call("move", ref)
        card = result["card"]
        moves.append(ms)
    report("move100", moves, before)
    card["comments"] = ["x"*32000]
    card = call("save", card)[0]["card"]
    for op in ("save", "move"):
        before = cpu()
        moves = []
        for i in range(60):
            card["stage"] = (card["stage"]+1) % 4
            ref = {k: card[k] for k in ("id", "rev", "stage", "rank")} if op == "move" else card
            result, ms = call(op, ref)
            card = result["card"]
            assert card["comments"] == ["x"*32000]
            moves.append(ms)
        print("request bytes", len(json.dumps(dict(op=op, card=ref)).encode()))
        report(op+"60 large", moves, before)
