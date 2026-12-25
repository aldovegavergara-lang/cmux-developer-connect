"""Two hours of synthetic traffic in 30 isolated terminals. No provider required."""
import json
import os
import plistlib
import signal
import subprocess as sp
import sys
import tempfile
import time
from contextlib import ExitStack
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parent.parent/"AgentMemory/tests"))
from measure import sample, call, rpc

app = Path(sys.argv[1]).resolve()/"Contents"
tag = plistlib.loads((app/"Info.plist").read_bytes())["Profile"]
assert tag.startswith("telarcheck-")
binary = app/"MacOS"
mux = [binary/"tmux", "-L", "telarmux-"+tag]
assert sp.run(mux+["list-sessions"],capture_output=True).returncode

def tm(*args):
    return sp.check_output(mux+list(args),text=True,stderr=sp.DEVNULL).strip()

def stop(*_):
    raise SystemExit(2)

def stats(ids):
    samples = [sample(SimpleNamespace(pid=pid)) for pid in ids]
    return [round(sum(x[k] for x in group),4) for group in (samples[:1],samples) for k in (0,1)]

def terminate(process):
    if process.poll() is None:
        process.terminate()
        process.wait(timeout=5)

signal.signal(signal.SIGTERM,stop)
with tempfile.TemporaryDirectory() as home, ExitStack() as stack:
    env = dict(HOME=home,ZDOTDIR=home,SHELL="/bin/zsh",USER=os.environ["USER"],
               PATH="/usr/bin:/bin",LANG="en_US.UTF-8",TMPDIR=os.environ["TMPDIR"],
               TELARMUX_CHECK_ENDURANCE="1")
    Path(home,".zshrc").write_text("unset HISTFILE\nPROMPT='QA > '\n")
    peers, owners = [], []
    app_process = sp.Popen([binary/"Telarmux"],env=env,cwd=home)
    stack.callback(sp.run,mux+["kill-server"],capture_output=True)
    stack.callback(terminate,app_process)
    for _ in range(100):
        time.sleep(.2)
        try:
            rows = tm("list-panes","-a","-F","#{socket_path},#{pid},0 #{pane_id} #{pane_pid}").splitlines()
        except sp.CalledProcessError:
            continue
        if len(rows)==30:
            break
    else:
        raise RuntimeError("30 panels did not attach")
    for row in rows:
        addr, pane, pid = row.split()
        local = dict(env,TMUX=addr,TMUX_PANE=pane,TELARMUX_PROFILE="telarmux-"+tag)
        owner = sp.check_output([binary/"telar","join",pane,"test","Text"],env=local,text=True)
        owners.append(owner.strip())
        client = stack.enter_context(sp.Popen([binary/"telar","mcp"],env=local,
                                              stdin=sp.PIPE,stdout=sp.PIPE,text=True))
        stack.callback(client.stdin.close)
        peers.append(client)
        rpc(client,"initialize",dict(protocolVersion="2025-11-25"))
        rpc(client,"notifications/initialized")
    ids = [app_process.pid,int(addr.split(",")[1]),int(tm("list-clients","-F","#{client_pid}"))]
    ids += [int(row.split()[2]) for row in rows]+[c.pid for c in peers]
    assert len(set(ids)) == 63
    start = time.monotonic()
    seen = set()
    print("elapsed,requests,app_cpu_s,app_MiB,all_cpu_s,all_MiB,home_KiB")
    for i in range(241):
        x, y = i%30, (i+1)%30
        call(peers[x],"peer",op="ask",to=owners[y],key="q"+str(i),cap="test",text="OK?")
        job = json.loads(call(peers[y],"peer",op="receive",wait=0))
        call(peers[y],"peer",op="reply",id=job["id"],text="OK")
        status = json.loads(call(peers[x],"peer",op="status",id=job["id"]))
        assert status["state"]=="done" and status["text"]=="OK"
        assert len(tm("list-panes","-a").splitlines())==30
        seen.add(tm("list-clients","-F","#{session_name}"))
        used = sp.check_output(["du","-sk",home],text=True).split()[0]
        print(round(time.monotonic()-start,2),i+1,*stats(ids),used,sep=",",flush=True)
        if i<240:
            time.sleep(max(0,30*(i+1)-(time.monotonic()-start)))
    assert len(seen)>=20
    print("PASS",len(seen),"distinct sessions observed",file=sys.stderr)
