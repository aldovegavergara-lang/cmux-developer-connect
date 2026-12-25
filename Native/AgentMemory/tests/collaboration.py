"""macOS MCP workload with synthetic sessions, no provider or personal files."""
import argparse
import json
import sqlite3
import statistics
import subprocess
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, closing
from pathlib import Path
from uuid import UUID

from measure import call, rpc, sample


def group(clients):
    return tuple(map(sum, zip(*(sample(p) for p in clients))))


def peer(proc, op, **args):
    return json.loads(call(proc, "peer", op=op, **args))


def connect(stack, home, binary, index):
    agent = str(UUID(int=index + 1))
    env = dict(HOME=home, CMUX_SURFACE_ID=agent, CMUX_WORKSPACE_ID="fixture")
    subprocess.run([binary, "join", f"Revisión {index}", "api,pruebas",
                    "Explica el problema y sugiere una solución sin modificar archivos."],
                   env=env, stdout=subprocess.DEVNULL, check=True)
    p = stack.enter_context(subprocess.Popen([binary, "mcp"], env=env,
                            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True))
    stack.callback(p.stdin.close)
    rpc(p, "initialize", {"protocolVersion": "2025-11-25"})
    rpc(p, "notifications/initialized")
    return agent, p


def run(binary, count, rounds, tokens, mixed):
    with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
        ids, clients = zip(*(connect(stack, home, binary, i) for i in range(count)))
        db = next(Path(home).rglob("sessions.sqlite3"))
        toolset = rpc(clients[0], "tools/list", {})
        print("agents", count, "binary", binary.stat().st_size, "initial MiB", round(group(clients)[1], 2))
        if mixed:
            assert count >= 3
            with ThreadPoolExecutor(max_workers=count) as pool:
                waits = [pool.submit(peer, p, "receive", wait=5) for p in clients[2:]]
                time.sleep(.85)
                start = time.monotonic()
                cpu = group(clients[2:])[0]
                for i in range(60):
                    task = peer(clients[0], "ask", key=f"t{i}", cap="api", to=ids[1], text="Campos")
                    incoming = peer(clients[1], "receive", wait=0)
                    assert incoming["id"] == task["id"]
                    peer(clients[1], "reply", id=task["id"], text="Nombre y correo")
                    assert peer(clients[0], "status", id=task["id"])["text"] == "Nombre y correo"
                    time.sleep(.01)
                assert not any(f.done() for f in waits)
                print("mixed60_wall_s", round(time.monotonic()-start, 3),
                      "uninvolved_cpu_ms", round(1000*(group(clients[2:])[0]-cpu), 2))
                assert all(f.result() == {} for f in waits)
            return
        question = "¿Qué campos son obligatorios en el formulario de inscripción?"
        response = "Nombre y correo son obligatorios. El teléfono es opcional."
        target = dict(to=ids[1], cap="api", text=question)
        cpu = group(clients)[0]
        start = time.monotonic()
        durations = []
        for n in range(rounds):
            for i, src in enumerate(clients):
                stamp = time.monotonic()
                j = (i+1) % count
                dst = clients[j]
                task = peer(src, "ask", to=ids[j], key=f"t-{n}", cap="api", text=question)
                incoming = peer(dst, "receive", wait=0)
                assert incoming == dict(id=task["id"], text=question, cap="api", **{"from": ids[i]})
                peer(dst, "reply", id=task["id"], text=response)
                assert peer(src, "status", id=task["id"])["text"] == response
                durations.append(1000 * (time.monotonic()-stamp))
        elapsed = time.monotonic()-start
        print("jobs", len(durations), "cpu_ms", round((group(clients)[0]-cpu)*1000, 2),
              "wall_s", round(elapsed, 2), "p50_ms", round(statistics.median(durations), 3),
              "p95_ms", round(sorted(durations)[int(.95*len(durations))-1], 3))
        cpu = group(clients)[0]
        for n in range(300):
            hits = peer(clients[n % count], "find", cap="api")
            assert len(hits) == min(count-1, 5)
        print("find300_cpu_ms", round((group(clients)[0]-cpu)*1000, 2),
              "warm MiB", round(group(clients)[1], 2), "db_bytes", db.stat().st_size,
              "allocated", db.stat().st_blocks*512, flush=True)
        with ThreadPoolExecutor(max_workers=count) as pool:
            waits = [pool.submit(peer, p, "receive", wait=4) for p in clients]
            time.sleep(.65)
            cpu = group(clients)[0]
            start = time.monotonic()
            time.sleep(2.5)
            print("waiting_cpu_pct", round(100*(group(clients)[0]-cpu)/(time.monotonic()-start), 4),
                  "waiting MiB", round(group(clients)[1], 2))
            assert all(f.result() == {} for f in waits)
            waiter = pool.submit(peer, clients[1], "receive", wait=4)
            lookup = dict(op="find", cap="api")
            for _ in range(60):
                matches = peer(clients[0], **lookup)
                if matches[0]["state"] == "ready":
                    break
                time.sleep(.02)
            assert matches[0]["id"] == ids[1] and matches[0]["state"] == "ready"
            args = dict(op="ask", key="end", wait=4, **target)
            start = time.monotonic()
            pending = pool.submit(peer, clients[0], **args)
            incoming = waiter.result(timeout=5)
            peer(clients[1], "reply", id=incoming["id"], text=response)
            answer = pending.result(timeout=5)
            assert answer["text"] == response and answer["id"] == incoming["id"]
            assert peer(clients[0], **args) == answer
            print("wake_ms", round(1000*(time.monotonic()-start), 2))
        if tokens:
            import tiktoken
            codec = tiktoken.get_encoding("o200k_base")
            def cost(obj):
                return len(codec.encode(json.dumps(obj, ensure_ascii=False, separators=(",", ":"))))
            print("tokens catalog, lookup, directory, ask, answer, exchange",
                  cost(toolset), cost(lookup), cost(matches), cost(args), cost(answer),
                  sum(map(cost, [lookup, matches, args, answer])))
        with closing(sqlite3.connect(db)) as con:
            assert con.execute("PRAGMA quick_check").fetchone() == ("ok",)
            assert con.execute("SELECT count(*) FROM job WHERE state='done' AND body=''").fetchone()[0] == rounds*count+1


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("binary", type=Path)
    cli.add_argument("--agents", type=int, default=30)
    cli.add_argument("--rounds", type=int, default=40)
    cli.add_argument("--tokens", action="store_true")
    cli.add_argument("--mixed", action="store_true", help="Measure two working peers while the rest wait")
    args = cli.parse_args()
    run(args.binary.resolve(), args.agents, args.rounds, args.tokens, args.mixed)
