"""Measure the macOS release executable with synthetic data and an isolated HOME."""
import argparse
import ctypes
import json
import os
from pathlib import Path
import sqlite3
import statistics
import struct
import subprocess
import tempfile
import time
from contextlib import ExitStack


class Timebase(ctypes.Structure):
    _fields_ = [("numer", ctypes.c_uint32), ("denom", ctypes.c_uint32)]


base = Timebase()
ctypes.CDLL("/usr/lib/libSystem.B.dylib").mach_timebase_info(ctypes.byref(base))
usage = ctypes.CDLL("/usr/lib/libproc.dylib", use_errno=True).proc_pid_rusage
usage.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_void_p]


def sample(process):
    buf = ctypes.create_string_buffer(1024)
    if usage(process.pid, 4, ctypes.byref(buf)):
        raise OSError(ctypes.get_errno(), "proc_pid_rusage")
    fields = struct.unpack_from("=16s8Q", buf.raw)
    return ((fields[1] + fields[2]) * base.numer / base.denom / 1e9,
            fields[8] / 1048576, fields[7] / 1048576)


def start(stack, binary, home, owner):
    proc = stack.enter_context(subprocess.Popen(
        [binary, "serve", "demo", owner], env=dict(os.environ, HOME=home),
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True))
    stack.callback(proc.stdin.close)
    rpc(proc, "initialize", {"protocolVersion": "2025-11-25", "capabilities": {},
                             "clientInfo": {"name": "bench", "version": "1"}})
    rpc(proc, "notifications/initialized")
    return proc


def rpc(proc, method, params=None):
    data = {"jsonrpc": "2.0", "method": method}
    if params is not None:
        data.update(id=1, params=params)
    proc.stdin.write(json.dumps(data) + "\n")
    proc.stdin.flush()
    if params is not None:
        result = json.loads(proc.stdout.readline())["result"]
        if result.get("isError"):
            raise RuntimeError(result)
        return result


def call(proc, name, **args):
    return rpc(proc, "tools/call", {"name": name, "arguments": args})["content"][0]["text"]


def compare_index(con):
    # Compare identical visible IDs for unambiguous synthetic words. No MCP or
    # JSON cost in either SQL timing. The exact-match scan here is a baseline,
    # not a replacement for accent-aware tokenization or relevance ranking.
    acl = """AND (n.expires IS NULL OR n.expires > unixepoch())
             AND (n.owner = 'agent-0' OR EXISTS
              (SELECT 1 FROM grants WHERE note=n.id AND reader='agent-0'))"""
    indexed = "SELECT n.id FROM search JOIN notes n ON n.id=search.rowid WHERE search MATCH ?" + acl
    scan = "SELECT n.id FROM notes n WHERE instr(n.body, ?) > 0 " + acl
    samples = {"indexed": [], "scan": []}
    for i in range(500):
        term = f"cliente{i * 13 % 2000}"
        plans = [("indexed", indexed, term), ("scan", scan, term + ".")]
        results = []
        for label, sql, needle in (plans if i % 2 else reversed(plans)):
            before = time.perf_counter()
            results.append(con.execute(sql, (needle,)).fetchall())
            samples[label].append(1000 * (time.perf_counter() - before))
        assert len(results[0]) == 1 and results[0] == results[1]
    for label, times in samples.items():
        print(label, "SQL only ms p50 / p95", round(statistics.median(times), 4),
              round(sorted(times)[474], 4))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("--tokens", action="store_true", help="Optional development dependency: tiktoken")
    args = parser.parse_args()
    binary = args.binary.resolve()
    with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
        processes = [start(stack, binary, home, f"agent-{i}") for i in range(5)]
        start_time = time.perf_counter()
        for i, proc in enumerate(processes):
            for j in range(2000):
                call(proc, "remember", key=f"doc-{j}",
                     text=f"Proyecto de prueba {i}, registro {j}. Revisión de formulario, cliente{j}.",
                     source=f"docs/{j}.md")
        print("seed_seconds", round(time.perf_counter() - start_time, 2), flush=True)
        proc = processes[0]
        db = Path(home) / "Library/Application Support/Telarmux/Memory/demo.sqlite3"
        print("binary_bytes", binary.stat().st_size, "db_bytes", db.stat().st_size)
        for p in processes[1:]:
            p.stdin.close()
            p.wait(timeout=3)
        durations = []
        cpu = sample(proc)[0]
        for i in range(500):
            term = f"cliente{i * 13 % 2000}"
            before = time.perf_counter()
            answer = call(proc, "recall", query=term)
            durations.append(1000 * (time.perf_counter() - before))
            rows = json.loads(answer)
            assert len(rows) == 1 and rows[0]["author"] == "agent-0" and term+"." in rows[0]["text"]
        print("500 targeted MCP queries, ms p50/p95", round(statistics.median(durations), 3),
              round(sorted(durations)[474], 3), "server_cpu_ms", round(1000*(sample(proc)[0]-cpu), 2))
        broad = call(proc, "recall", query="formulario")
        single = call(proc, "recall", query="formulario", limit=1)
        assert json.loads(single) == json.loads(broad)[:1]
        print("common term hits", len(json.loads(broad)))
        for query in ("revision", "revision formulario", "revisión del formulario", "ficha"):
            print(query, len(json.loads(call(proc, "recall", query=query))))
        idle, footprint, rss = sample(proc)
        time.sleep(3)
        print("one warm process: physical_mib, rss_mib, idle_cpu_ms_over_3s",
              round(footprint, 2), round(rss, 2), round(1000*(sample(proc)[0]-idle), 3))
        clients = [proc] + [start(stack, binary, home, f"agent-{i}") for i in range(1, 10)]
        for client in clients:
            call(client, "recall", query="formulario")
        print("ten processes, sum physical_mib", round(sum(sample(p)[1] for p in clients), 2))
        if args.tokens:
            import tiktoken
            enc = tiktoken.get_encoding("o200k_base")
            tools = json.dumps(rpc(proc, "tools/list", {}), separators=(",", ":"))
            print("o200k_base: tools/list result, narrow text, broad limit 1, broad limit 3",
                  *[len(enc.encode(x)) for x in (tools, answer, single, broad)])
        with sqlite3.connect(db) as con:
            compare_index(con)
            assert con.execute("PRAGMA quick_check").fetchone()[0] == "ok"


if __name__ == "__main__":
    main()
