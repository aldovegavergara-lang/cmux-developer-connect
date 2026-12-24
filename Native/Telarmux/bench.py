"""Run only on an isolated CHECK build. Uses a fresh home and a private tmux server."""
import sys, subprocess as sp, tempfile, os, time, plistlib, json
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/"AgentMemory/tests"))
from measure import sample

app=Path(sys.argv[1]).resolve()/"Contents"
tag=plistlib.loads((app/"Info.plist").read_bytes())["Profile"]
assert tag.startswith("telarcheck")
bin=app/"MacOS"
mux=[bin/"tmux","-L","telarmux-"+tag]
assert sp.run(mux+["list-sessions"],capture_output=True).returncode
with tempfile.TemporaryDirectory() as tmp:
    home=Path(tmp)
    (home/".zshrc").write_text("PROMPT='telarmux %~ ❯ '\n")
    env=dict(HOME=tmp,ZDOTDIR=tmp,SHELL="/bin/zsh",USER=os.environ["USER"],LANG="en_US.UTF-8",PATH="/usr/bin:/bin",TMPDIR=os.environ.get("TMPDIR","/tmp"))
    start=time.monotonic()
    p=sp.Popen([bin/"Telarmux","-AppleLanguages","(es)"],env=env,stderr=sp.PIPE,text=True)
    try:
        for line in p.stderr:
            print(line.strip(),flush=True)
            if "CHECK attached" in line:print("attached ms",round((time.monotonic()-start)*1000))
            if line.startswith("CHECK SAMPLE"):
                _,_,count,server,client=line.split()
                time.sleep(.2)
                ids=[p.pid,int(server),int(client)]
                ids.extend(map(int,sp.check_output(mux+["list-panes","-a","-F","#{pane_pid}"],text=True).splitlines()))
                before={i:sample(SimpleNamespace(pid=i)) for i in ids}
                t=time.monotonic()
                time.sleep(4)
                after={i:sample(SimpleNamespace(pid=i)) for i in ids}
                for group in (ids[:1],ids[:3],ids):
                    print("n",count,"pids",len(group),"footprint/rSS MiB, idle CPU %",*[round(sum(after[i][k] for i in group),2) for k in (1,2)],round(100*sum(after[i][0]-before[i][0] for i in group)/(time.monotonic()-t),3),flush=True)
        assert p.wait(timeout=3)==0
    finally:
        if p.poll() is None:p.terminate()
        sp.run(mux+["kill-server"],capture_output=True)
