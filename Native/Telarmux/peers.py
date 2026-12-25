"""End-to-end test. Real tmux, MCP and Codex. Only a loopback model with synthetic data."""
import os, tempfile, subprocess as sp, sys, json, time, shutil, threading, secrets, shlex, contextlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/"AgentMemory/tests"))
from measure import rpc, call, sample
from types import SimpleNamespace

class Model(BaseHTTPRequestHandler):
    requests=[]
    pending=threading.Event()
    release=threading.Event()
    def log_message(self,*args):pass
    def do_POST(self):
        data=json.loads(self.rfile.read(int(self.headers["content-length"])))
        Model.requests.append(data)
        if "Prueba demorada" in str(data["input"]):
            Model.pending.set()
            if not Model.release.wait(10):return
        self.send_response(200)
        self.send_header("Content-Type","text/event-stream")
        self.end_headers()
        out={"type":"message","id":"msg_telar","role":"assistant","content":[{"type":"output_text","text":"API lista, solo lectura."}]}
        probe = "QA_FIND_REVISION" in str(data["input"][-1])
        if probe:
            out=dict(type="function_call",id="fc_peer",call_id="call_peer",
                     namespace="mcp__telarmux",name="peer",
                     arguments=json.dumps(dict(op="find",cap="revision")))
        def event(t,**d):
            self.wfile.write(("event: "+t+"\ndata: "+json.dumps(dict(type=t,**d))+"\n\n").encode())
            self.wfile.flush()
        event("response.created",response=dict(id="r1"))
        if probe:
            event("response.output_item.added",output_index=0,item={**out,"arguments":""})
            event("response.function_call_arguments.delta",delta=out["arguments"],output_index=0,item_id="fc_peer")
        else:
            event("response.output_item.added",output_index=0,item={**out,"content":[]})
            event("response.output_text.delta",delta=out["content"][0]["text"],output_index=0,item_id="msg_telar",content_index=0)
        event("response.output_item.done",output_index=0,item=out)
        event("response.completed",response=dict(id="r1",status="completed",output=[out]))

def until(fn,seconds=8):
    until=time.monotonic()+seconds
    while time.monotonic()<until:
        if fn():return True
        time.sleep(.12)
    return False

def main():
    bin=Path(sys.argv[1]).resolve()
    tool=bin/"telar"
    with tempfile.TemporaryDirectory() as tmp, contextlib.ExitStack() as stack:
        home=Path(tmp).resolve()
        (home/".zshrc").write_text("unset HISTFILE\n")
        name="telarmux-"+secrets.token_hex(6)
        model=HTTPServer(("127.0.0.1",0),Model)
        threading.Thread(target=model.serve_forever,daemon=True).start()
        stack.callback(model.server_close)
        stack.callback(model.shutdown)
        (home/"config.toml").write_text(f'''model = "local-test"
model_provider = "fixture"
approval_policy = "never"
sandbox_mode = "read-only"
check_for_update_on_startup = false
[tui]
notifications = true
notification_condition = "always"
[model_providers.fixture]
name = "Fixture"
base_url = "http://127.0.0.1:{model.server_port}/v1"
wire_api = "responses"
requires_openai_auth = false
[projects."{home}"]
trust_level = "trusted"
[mcp_servers.unrelated]
command = "/usr/bin/touch"
args = ["{home}/unrelated.started"]
[analytics]
enabled = false
''')
        env=dict(GHOSTTY_RESOURCES_DIR=str(bin.parent/"Resources"),HOME=str(home),ZDOTDIR=str(home),TERM="xterm-256color",LANG="en_US.UTF-8",USER=os.environ["USER"],SHELL="/bin/zsh",CODEX_HOME=str(home),TELARMUX_PROFILE=name,PATH=str(bin)+":"+str(Path(shutil.which("codex")).parent)+":/usr/bin:/bin:/opt/homebrew/bin")
        def tm(*args):
            return sp.check_output([bin/"tmux","-L",name,"-f","/dev/null",*args],env=env,cwd=home,text=True).strip()
        def setup(pane):
            session=tm("display-message","-t",pane,"-p","#{socket_path},#{pid},0")
            return dict(env,TMUX=session,TMUX_PANE=pane)
        def admin(*args):
            return sp.check_output([tool,"board",*args],env=env,text=True).strip()
        def join(pane,name,cap):
            return sp.check_output([tool,"join",name,cap,"Solo texto"],env=setup(pane),text=True).strip()
        def connect(pane):
            p=stack.enter_context(sp.Popen([tool,"mcp"],env=setup(pane),stdin=sp.PIPE,stdout=sp.PIPE,text=True))
            stack.callback(p.stdin.close)
            rpc(p,"initialize",{"protocolVersion":"2025-11-25"})
            rpc(p,"notifications/initialized")
            return p
        def op(p,op,**args):return json.loads(call(p,"peer",op=op,**args))
        def denied(fn):
            try:fn()
            except RuntimeError:return
            raise AssertionError("should have failed")
        tm("new-session","-d","-s","test","-x","120","-y","52")
        stack.callback(tm,"kill-server")
        tm("split-window","-v","-d")
        tm("split-window","-h","-d")
        a,b=join("%0","A","revision"),join("%1","B","api")
        x,y=connect("%0"),connect("%1")
        assert sp.run([tool,"mcp"],env=setup("%2"),capture_output=True).returncode
        assert sp.run([tool,"mcp"],env=env,capture_output=True).returncode
        assert op(x,"find",cap="api")[0]["id"]==b
        denied(lambda:op(x,"ask",to=b,cap="deploy",key="1",text="deploy"))
        failures=[]
        def blocked(label,fn):
            try:fn()
            except RuntimeError:return
            failures.append(label)
        call(y,"remember",key="ejemplo",text="Nota privada de ejemplo")
        blocked("unexpected field",lambda:op(x,"find",unexpected=True))
        q=dict(to=b,cap="api",key="2",text="¿Qué campos acepta?")
        id=op(x,"ask",**q)["id"]
        assert op(x,"ask",**q)["id"]==id
        denied(lambda:op(x,"reply",id=id,text="spoof"))
        blocked("non-owner cancellation",lambda:op(y,"cancel",id=id))
        assert op(y,"receive",wait=0)["id"]==id
        blocked("private read during task",lambda:call(y,"recall",query="ejemplo"))
        blocked("private write during task",lambda:call(y,"remember",key="temporal",text="Dato temporal"))
        blocked("other tools during task",lambda:op(y,"find"))
        denied(lambda:op(y,"ask",to=a,cap="revision",key="3",text="loop"))
        op(y,"reply",id=id,text="Solo nombre.")
        assert op(x,"status",id=id)["text"]=="Solo nombre."
        assert json.loads(call(y,"recall",query="ejemplo"))[0]["key"]=="ejemplo"
        assert op(x,"ask",**q)["id"]==id
        blocked("changed text on completed retry",lambda:op(x,"ask",**dict(q,text="Otra pregunta")))
        assert not failures, "FAIL "+", ".join(failures)
        print("PASS incoming task isolation, owner checks, parameter validation and replay",flush=True)
        assert op(y,"receive",wait=0)=={}
        r=op(y,"ask",to=a,cap="revision",key="4",text="Primero")
        op(y,"cancel",id=r["id"])
        assert op(x,"receive",wait=0)=={}
        r=op(y,"ask",to=a,cap="revision",key="5",text="Segundo")
        assert op(x,"receive",wait=0)["text"]=="Segundo"
        op(x,"reply",id=r["id"],text="Confirmado")
        assert op(y,"status",id=r["id"])["text"]=="Confirmado"
        q["key"]="6"
        id=op(x,"ask",**q)["id"]
        admin("pause",b)
        denied(lambda:op(y,"receive",wait=0))
        assert op(x,"status",id=id)["state"]=="revoked"
        admin("resume",b)
        assert op(y,"receive",wait=0)=={}
        import sqlite3
        q["key"]="timeout"
        id=op(x,"ask",**q)["id"]
        db=next(home.rglob("sessions.sqlite3"))
        assert db.stat().st_mode & 0o777 == 0o600
        assert db.parent.stat().st_mode & 0o777 == 0o700
        with contextlib.closing(sqlite3.connect(db)) as con:
            con.execute("UPDATE job SET created=created-301 WHERE id=?",(id,))
            con.commit()
            assert op(y,"receive",wait=0)=={}
            assert op(x,"status",id=id)["state"]=="expired"
            assert con.execute("SELECT body FROM job WHERE id=?",(id,)).fetchone()==("",)
        admin("remove",b)
        denied(lambda:op(y,"find"))
        print("PASS MCP bidirectional, permissions, duplicate, cancel, busy, pause, revoke, third pane excluded",flush=True)
        if "--tokens" in sys.argv:
            import tiktoken
            enc=tiktoken.get_encoding("o200k_base")
            cost=lambda obj:len(enc.encode(json.dumps(obj,ensure_ascii=False,separators=(",",":"))))
            print("tokens o200k_base tools/list, ask arguments, result",cost(rpc(x,"tools/list",{})),cost(dict(op="ask",**q)),cost(dict(id=1,state="done",text="Solo nombre.")))
        # Synthetic cmux metadata, never attach to a personal client.
        surface="01234567-89AB-4CDE-8012-3456789ABCDE"
        cm=dict(env,CMUX_SURFACE_ID=surface,CMUX_WORKSPACE_ID="fixture")
        register=[tool,"join","CM","cmtest","Solo texto"]
        assert sp.run(register,env=dict(cm,CMUX_SURFACE_ID="invalid"),capture_output=True).returncode
        assert sp.check_output(register,env=cm,text=True).strip()==surface.lower()
        assert op(x,"find",cap="cmtest")[0]["id"]==surface.lower()
        admin("remove",surface.lower())
        pane=tm("split-window","-t","%2","-v","-d","-P","-F","#{pane_id}")
        join(pane,"C","test")
        transient=connect(pane)
        assert op(transient,"find",cap="revision")
        tm("kill-pane","-t",pane)
        def disconnected():
            try:op(transient,"find",cap="revision")
            except (RuntimeError,BrokenPipeError):return True
            return False
        assert until(disconnected)
        print("PASS expiry, file permissions, synthetic cmux context and closed panel",flush=True)
        b=join("%1","Codex","api")
        tm("send-keys","-t","%1","telar codex","Enter")
        def ready():return op(x,"find",cap="api")[0]["state"]=="ready"
        def screen():return tm("capture-pane","-p","-t","%1")
        if not until(ready,12):
            print(screen()[-750:],admin("list"))
            raise AssertionError("not ready")
        title="Revisión de cambios en terminales"
        tm("send-keys","-t","%1","-l","/rename "+title)
        time.sleep(.25)
        tm("send-keys","-t","%1","Enter")
        assert until(lambda:tm("display-message","-p","-t","%1","#{pane_title}")==title)
        print("PASS Codex /rename publishes the thread name in tmux",flush=True)
        # Only sample descendants of the fixture pane. Never log command lines.
        foreground=int(tm("display-message","-p","-t","%1","#{pane_pid}"))
        tree=[tuple(map(int,line.split())) for line in sp.check_output(["/bin/ps","-axo","pid=,ppid="],text=True).splitlines()]
        descendants={foreground}
        for _ in range(10):
            descendants.update(pid for pid,parent in tree if parent in descendants)
        descendants.remove(foreground)
        def usage():
            out={}
            for pid in descendants:
                try:out[pid]=sample(SimpleNamespace(pid=pid))
                except OSError:pass
            return out
        initial=usage()
        stamp=time.monotonic()
        time.sleep(4.5)
        idle=usage()
        dt=time.monotonic()-stamp
        stable=initial.keys()&idle.keys()
        print("Codex group",len(stable),"physical MiB, RSS, idle percent",round(sum(idle[i][1] for i in stable),2),round(sum(idle[i][2] for i in stable),2),round(sum(idle[i][0]-initial[i][0] for i in stable)*100/dt,3),flush=True)
        tm("send-keys","-t","%1","-l","BORRADOR")
        time.sleep(.25)
        q.update(key="7",text="¿Está lista la API?")
        start=time.monotonic()
        id=op(x,"ask",**q)["id"]
        time.sleep(1.3)
        assert op(x,"status",id=id)["state"]=="queued" and "BORRADOR" in screen()
        assert not Model.requests
        tm("select-pane","-t","%2")
        tm("send-keys","-t","%1","C-u")
        result=op(x,"status",id=id,wait=10)
        done=usage()
        print("Codex group after request physical MiB, CPU ms",round(sum(done[i][1] for i in stable&done.keys()),2),round(sum(done[i][0]-idle[i][0] for i in stable&done.keys())*1000,2))
        print("Codex",result,"seconds incl. draft",round(time.monotonic()-start,2),flush=True)
        print(screen()[-590:],flush=True)
        assert result.get("text")=="API lista, solo lectura."
        assert not (home/"unrelated.started").exists()
        assert tm("display-message","-p","#{pane_id}")=="%2"
        assert sum("¿Está lista la API?" in str(req["input"]) for req in Model.requests)==1
        assert "API lista" in screen()
        assert until(lambda:tm("show-options","-pqv","-t","%1","@telar-event").split(":")[0] in ("done","notice"))
        process=tm("display-message","-p","-t","%1","#{pane_current_command}")
        print("PASS real Codex emits desktop event in the original pane",process,flush=True)
        if "--tokens" in sys.argv:
            for req in Model.requests:
                print("tools", [t.get("name",t.get("type")) for t in req.get("tools",[])])
                print("input", [(a.get("role"),cost(a)) for a in req["input"]])
                print("fixture request tokens, model-visible input+instructions, tools, last message",cost(req["input"])+cost(req.get("instructions","")),cost(req.get("tools",[])),cost(req["input"][-1]))
        assert until(ready)
        # Run the board through the real adapter with a local response fixture.
        def task(op="list", **fields):
            return json.loads(sp.check_output([tool,"board","kanban"],env=env,text=True,
                              input=json.dumps(dict(op=op,**fields))))
        previous=len(Model.requests)
        card=task("save",card=dict(id=0,rev=0,title="Revisión desde Kanban",detail="Validar API",
            rank=1,priority=1,tab=tm("display-message","-t","%1","-p","#{session_name}"),
            pane=b,stage=0,steps=[],comments=["PRIVATE_FIXTURE"]))["card"]
        assert len(Model.requests)==previous
        agent=next(a for a in json.loads(admin("list")) if a["id"]==b)
        sent=task("send",card=card,cap="api",generation=agent["generation"])
        assert sent["card"]["state"]=="queued"
        assert until(lambda:task()["cards"][0]["stage"]==2,12)
        reviewed=task()["cards"][0]
        assert reviewed["result"]=="API lista, solo lectura."
        assert len(Model.requests)==previous+1
        payload=Model.requests[-1]["input"]
        assert "Revisión desde Kanban" in str(payload) and "PRIVATE_FIXTURE" not in str(payload)
        assert tm("display-message","-p","#{pane_id}")=="%2"
        print("PASS Kanban, exact pane, one turn, private comment excluded, manual review",flush=True)
        if "--tokens" in sys.argv:
            print("Kanban last message, input+instructions tokens",cost(payload[-1]),
                  cost(payload)+cost(Model.requests[-1].get("instructions","")))
        assert until(ready)
        tm("send-keys","-t","%1","-l","BORRADOR")
        time.sleep(.25)
        titles = ["Primera en cola", "Segunda en cola"]
        n = len(Model.requests)
        for title in titles:
            saved = task("save",card=dict(card,id=0,rev=0,title=title))["card"]
            assert task("enqueue",card=saved,cap="api",generation=agent["generation"])["card"]["state"]=="queued"
        time.sleep(1.3)
        assert len(Model.requests)==n and "BORRADOR" in screen()
        tm("send-keys","-t","%1","C-u")
        assert until(lambda:sum(c["stage"]==2 for c in task()["cards"])==3,25)
        assert len(Model.requests)==n+2
        for title,request in zip(titles,Model.requests[n:]):
            assert title in str(request["input"][-1]) and "PRIVATE_FIXTURE" not in str(request["input"])
        assert tm("display-message","-p","#{pane_id}")=="%2"
        print("PASS queue FIFO, protected draft, two turns, original focus",flush=True)
        assert until(ready)
        z=connect("%1")
        assert op(z,"find",cap="revision")
        q.update(key="8",text="Prueba demorada")
        id=op(x,"ask",**q)["id"]
        try:
            assert Model.pending.wait(6)
            assert until(lambda:tm("show-options","-pqv","-t","%1","@telar-event").startswith("working:"),3)
            print("PASS Codex reports working during the live turn",flush=True)
            denied(lambda:call(z,"recall",query="ejemplo"))
            op(x,"cancel",id=id)
            denied(lambda:call(z,"recall",query="ejemplo"))
        finally:
            Model.release.set()
        def unlocked():
            try: return bool(op(z,"find",cap="revision"))
            except RuntimeError: return False
        assert until(unlocked)
        assert op(x,"status",id=id)["state"]=="cancelled"
        print("PASS private memory locked through cancellation until Codex is idle",flush=True)
        n=len(Model.requests)
        tm("send-keys","-t","%1","-l","QA_FIND_REVISION")
        time.sleep(.25)
        tm("send-keys","-t","%1","Enter")
        assert until(lambda:len(Model.requests)>=n+2,10), "no result from peer"
        results=[item["output"] for req in Model.requests[n+1:] for item in req["input"]
                 if item.get("call_id")=="call_peer" and item.get("type")=="function_call_output"]
        assert results and a in str(results[0]), results
        print("PASS interactive Codex can call peer from the originating panel",flush=True)
        tm("send-keys","-t","%1","C-c")
        time.sleep(.25)
        tm("send-keys","-t","%1","C-c")
        time.sleep(.65)
        print("PASS real CLI, protected draft, nonfocused target, unchanged focus, single turn")
if __name__=="__main__":main()
