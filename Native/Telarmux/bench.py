"""Run only on an isolated CHECK build. Uses a fresh home and a private tmux server."""
import sys, subprocess as sp, tempfile, os, time, plistlib, json
from pathlib import Path
from contextlib import ExitStack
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
    if "--automations" in sys.argv:
        import sqlite3
        env.update(TELARMUX_CHECK_AUTOMATIONS="1",HOME=str(home.resolve()))
        # Center the example daily schedule on the next local 09:00.
        import datetime
        now=datetime.datetime.now()
        morning=now.replace(hour=9,minute=0,second=0,microsecond=0)
        if morning<=now:
            morning+=datetime.timedelta(days=1)
        when=int(morning.timestamp()*1000)
        def setup(file,table,columns,entries):
            file.parent.mkdir(parents=True,exist_ok=True)
            with sqlite3.connect(file) as db:
                db.execute(f"CREATE TABLE {table} ({columns})")
                db.executemany(f"INSERT INTO {table} VALUES (?,?,?,?,?,?,?,?)",entries)
            db.close()
        setup(home/".codex/sqlite/codex.db","automations",
              "id,name,status,next_run_at,last_run_at,updated_at,kind,prompt",[
            ("a","Follow up on release","ACTIVE",when-3600000,None,1,"heartbeat","private"),
            ("b","Review pull requests","ACTIVE",when,when-86400000,2,"cron","secret"),
            ("c","Weekly report","PAUSED",None,None,3,"cron","secret")])
        setup(home/".local/share/opencode/opencode.db","automation",
              "id,name,status,next_due_at,last_run_at,time_updated,trigger,action",[
            ("aut_x","Check build progress","active",when+14400000,None,4,"","secret"),
            ("aut_y","Review dependencies","paused",None,None,5,"","secret")])
        with sqlite3.connect(home/".codex/sqlite/codex.db") as db:
            db.execute("ALTER TABLE automations ADD COLUMN rrule TEXT DEFAULT 'RRULE:FREQ=DAILY;BYHOUR=9;BYMINUTE=0'")
            db.execute("ALTER TABLE automations ADD COLUMN model TEXT")
            db.execute("UPDATE automations SET prompt='Review the open pull requests and summarize blockers.' WHERE id='b'")
            db.execute("CREATE TABLE automation_runs(automation_id,created_at,status,inbox_summary)")
            db.executemany("INSERT INTO automation_runs VALUES ('b',?,?,?)",[
                (when-(day+1)*86400000,"PENDING_REVIEW" if day==0 else "ARCHIVED",
                 "Two changes are ready to review.") for day in range(12)])
        db.close()
        with sqlite3.connect(home/".local/share/opencode/opencode.db") as db:
            db.execute("ALTER TABLE automation ADD COLUMN run_count INTEGER DEFAULT 0")
            db.execute("ALTER TABLE automation ADD COLUMN last_outcome TEXT")
            db.execute("ALTER TABLE automation ADD COLUMN tz TEXT")
            db.execute("UPDATE automation SET trigger=?,action=?",
                       (json.dumps({"type":"every","every":"2 hours"}),json.dumps({"type":"prompt","prompt":"Check progress."})))
        db.close()
        skill=home/".claude/scheduled-tasks/local-review/SKILL.md"
        skill.parent.mkdir(parents=True)
        skill.write_text("private")
    if "--experience" in sys.argv:
        env["TELARMUX_CHECK_EXPERIENCE"]="1"
    if "--strip" in sys.argv:
        env["TELARMUX_CHECK_STRIP"]="1"
    if "--recovery" in sys.argv:
        env["TELARMUX_CHECK_RECOVERY"]="1"
    if "--activity" in sys.argv:
        env["TELARMUX_CHECK_ACTIVITY"]="1"
    if "--pending" in sys.argv or "--inbox" in sys.argv:
        env["TELARMUX_CHECK_PENDING"]="1"
    if "--board" in sys.argv:
        env["TELARMUX_CHECK_BOARD"]="1"
    start=time.monotonic()
    language="(en)" if "--english" in sys.argv else "(es)"
    p=sp.Popen([bin/"Telarmux","-AppleLanguages",language],env=env,stderr=sp.PIPE,text=True)
    done=False
    try:
        for line in p.stderr:
            if line.strip()=="CHECK done":done=True
            print(line.strip(),flush=True)
            if "CHECK attached" in line:
                assert not (home/"Library/Application Support/Telarmux/terminal.conf").exists(), "unexpected terminal configuration file"
                print("attached ms",round((time.monotonic()-start)*1000))
            if "CHECK a new shell keeps the default tab name" in line:
                elapsed=time.monotonic()-start
                print("first shell title ms",round(elapsed*1000),flush=True)
                # Include title resolution, which can stall long after tmux attaches.
                assert elapsed < 10, "startup stalled before first shell title"
            if line.startswith("CHECK STRIP idle"):
                first=sample(p)
                t=time.monotonic()
                time.sleep(3)
                last=sample(p)
                print("Strip MiB, idle CPU %", round(last[1],2),
                      round(100*(last[0]-first[0])/(time.monotonic()-t),3),flush=True)
            if line.startswith("CHECK ACTIVITY events"):
                def local_env(pane):
                    addr=sp.check_output(mux+["display-message","-p","-t",pane,"#{socket_path},#{pid},0"],text=True).strip()
                    return dict(env,TELARMUX_PROFILE="telarmux-"+tag,TMUX=addr,TMUX_PANE=pane)
                def hook(event,child,**kw):
                    data=dict(hook_event_name="Subagent"+event,agent_id=child,agent_type="reviewer",**kw)
                    assert json.loads(sp.check_output([bin/"telar","subagent"],env=local_env("%0"),
                                      input=json.dumps(data),text=True))=={}
                with ExitStack() as stack:
                    def connect(pane):
                        e=local_env(pane)
                        owner=sp.check_output([bin/"telar","join","API "+pane,"api","Read only"],env=e,text=True).strip()
                        client=stack.enter_context(sp.Popen([bin/"telar","mcp"],env=e,stdin=sp.PIPE,stdout=sp.PIPE,text=True))
                        rpc(client,"initialize",{"protocolVersion":"2025-11-25"})
                        rpc(client,"notifications/initialized")
                        return owner,client
                    _,src=connect("%0")
                    owner,dst=connect("%1")
                    # Keep both agents registered on both sides of the comparison.
                    time.sleep(2)
                    baseline=sample(p)
                    for n in ["one","two"]:
                        call(src,"peer",op="ask",to=owner,cap="api",key=n,text="Private")
                        job=json.loads(call(dst,"peer",op="receive",wait=0))
                        call(dst,"peer",op="reply",id=job["id"],text="OK")
                    hook("Start","a")
                    hook("Start","b",parent_agent_id="a")
            if line.startswith("CHECK ACTIVITY idle"):
                t=time.monotonic()
                first=sample(p)
                time.sleep(3.2)
                last=sample(p)
                cpu = 100*(last[0]-first[0])/(time.monotonic()-t)
                print("Drawer physical MiB empty/populated/delta, idle CPU %",*[round(x,3) for x in
                    (baseline[1],last[1],last[1]-baseline[1],cpu)],flush=True)
                if "--check-idle" in sys.argv:
                    # Opt in on an otherwise quiet machine, using a background CHECK build.
                    assert cpu < 0.25, "display refresh persisted while the drawer was idle"
            if line.startswith("CHECK ACTIVITY stop"):
                for child in ["b","a"]:hook("Stop",child)
            if line.startswith("CHECK ACTIVITY closed"):
                hook("Start","c")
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
        assert done,"app exited before the last check"
    finally:
        if p.poll() is None:p.terminate()
        sp.run(mux+["kill-server"],capture_output=True)
