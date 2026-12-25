"""Run only on an isolated CHECK build. Uses a fresh home and a private tmux server."""
import sys, subprocess as sp, tempfile, os, time, plistlib, json
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/"AgentMemory/tests"))
from measure import sample,rpc,call

app=Path(sys.argv[1]).resolve()/"Contents"
tag=plistlib.loads((app/"Info.plist").read_bytes())["Profile"]
assert tag.startswith("telarcheck")
bin=app/"MacOS"
mux=[bin/"tmux","-L","telarmux-"+tag]
assert sp.run(mux+["list-sessions"],capture_output=True).returncode
with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp)
    (home/".zshrc").write_text("unset HISTFILE\nPROMPT='telarmux %~ ❯ '\n")
    env=dict(HOME=tmp,ZDOTDIR=tmp,SHELL="/bin/zsh",USER=os.environ["USER"],LANG="en_US.UTF-8",PATH="/usr/bin:/bin",TMPDIR=os.environ.get("TMPDIR","/tmp"))
    if "--inbox" in sys.argv:
        env["TELARMUX_CHECK_INBOX"]="1"
    if "--board" in sys.argv:
        env["TELARMUX_CHECK_BOARD"]="1"
    start=time.monotonic()
    p=sp.Popen([bin/"Telarmux","-AppleLanguages","(es)"],env=env,stderr=sp.PIPE,text=True)
    try:
        for line in p.stderr:
            print(line.strip(),flush=True)
            if "CHECK attached" in line:
                print("attached ms",round((time.monotonic()-start)*1000))
            if "CHECK a new shell keeps the default tab name" in line:
                elapsed=time.monotonic()-start
                print("first shell title ms",round(elapsed*1000),flush=True)
                # Include title resolution, which can stall long after tmux attaches.
                assert elapsed < 10, "startup stalled before first shell title"
            if line.startswith("CHECK MCP review"):
                addr,pane=sp.check_output(mux+["list-panes","-F","#{socket_path},#{pid},0 #{pane_id}"],text=True).split()
                local=dict(env,TELARMUX_PROFILE="telarmux-"+tag,TMUX=addr,TMUX_PANE=pane)
                with sp.Popen([bin/"telar","mcp"],env=local,stdin=sp.PIPE,stdout=sp.PIPE,text=True) as peer:
                    rpc(peer,"initialize",{"protocolVersion":"2025-11-25"})
                    rpc(peer,"notifications/initialized")
                    incoming=json.loads(call(peer,"peer",op="receive",wait=0))
                    assert incoming["text"]=="FIFO 4.0"
                    call(peer,"peer",op="reply",id=incoming["id"],text="OK")
            if line.startswith("CHECK SAMPLE"):
                _,_,count,server,client=line.split()
                clients=[]
                def measure_group():
                    time.sleep(.12)
                    ids=[p.pid,int(server),int(client)]
                    ids.extend(map(int,sp.check_output(mux+["list-panes","-a","-F","#{pane_pid}"],text=True).splitlines()))
                    allids=ids+[c.pid for c in clients]
                    before={i:sample(SimpleNamespace(pid=i)) for i in allids}
                    t=time.monotonic()
                    time.sleep(3)
                    after={i:sample(SimpleNamespace(pid=i)) for i in allids}
                    for group in (ids[:1],ids[:3],ids,ids+[c.pid for c in clients]):
                        print("n",count,"pids",len(group),"footprint/RSS MiB, idle CPU %",*[round(sum(after[i][k] for i in group),2) for k in (1,2)],round(100*sum(after[i][0]-before[i][0] for i in group)/(time.monotonic()-t),3),flush=True)
                measure_group()
                if count not in ("drawer", "board"):
                    panes=sp.check_output(mux+["list-panes","-a","-F","#{socket_path},#{pid},0 #{pane_id}"],text=True).splitlines()
                    for row in panes:
                        addr,pane=row.split()
                        local=dict(env,TELARMUX_PROFILE="telarmux-"+tag,TMUX=addr,TMUX_PANE=pane)
                        sp.check_output([bin/"telar","join",pane,"test","Text"],env=local)
                        peer=sp.Popen([bin/"telar","mcp"],env=local,stdin=sp.PIPE,stdout=sp.PIPE,text=True)
                        rpc(peer,"initialize",{"protocolVersion":"2025-11-25"})
                        rpc(peer,"notifications/initialized")
                        rpc(peer,"tools/list",{})
                        clients.append(peer)
                    print("REGISTERED",count,flush=True)
                    measure_group()
                    for c in clients:c.stdin.close()
                    for c in clients:c.wait(timeout=3)
        assert p.wait(timeout=3)==0
    finally:
        if p.poll() is None:p.terminate()
        sp.run(mux+["kill-server"],capture_output=True)
