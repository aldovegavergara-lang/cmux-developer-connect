"""Exercise dedicated receivers with synthetic CLIs, real tmux, MCP and SQLite."""
import json, os, secrets, subprocess as sp, sys, tempfile, time
from pathlib import Path
from contextlib import ExitStack
sys.path.insert(0, str(Path(__file__).resolve().parent.parent/"AgentMemory/tests"))
from measure import call, rpc

def test():
    binary = Path(sys.argv[1]).resolve()
    telar = binary/"telar"
    name = "telarmux-"+secrets.token_hex(6)
    with tempfile.TemporaryDirectory() as temp, ExitStack() as stack:
        home = Path(temp)
        env = dict(HOME=temp, ZDOTDIR=temp, SHELL="/bin/sh", PATH=temp+":/usr/bin:/bin",
                   USER=os.environ["USER"], TELARMUX_PROFILE=name, PRIVATE_TEST="hidden",
                   ANTHROPIC_API_KEY="fixture", TELAR_LOCAL_PORT="12345")
        def tm(*args):
            return sp.check_output([binary/"tmux","-L",name,"-f","/dev/null",*args],
                                   text=True,env=env,cwd=home).strip()
        tm("new-session","-d","-s","test")
        stack.callback(tm,"kill-server")
        tm("split-window","-dh")
        def panel(n):
            pane = "%"+str(n)
            addr = tm("display-message","-p","-t",pane,"#{socket_path},#{pid},0")
            return dict(env, TMUX=addr, TMUX_PANE=pane)
        def join(n):
            return sp.check_output([telar,"join","Test "+str(n),"api","Text only"],
                                   env=panel(n),text=True).strip()
        first=join(0)
        dest = join(1)
        src = stack.enter_context(sp.Popen([telar,"mcp"],env=panel(0),stdin=sp.PIPE,stdout=sp.PIPE,text=True))
        stack.callback(src.stdin.close)
        rpc(src,"initialize",{"protocolVersion":"2025-11-25"})
        rpc(src,"notifications/initialized")
        def peer(op,**params):
            return json.loads(call(src,"peer",op=op,**params))
        marker="memoriareservada"
        call(src,"remember",key="test",text=marker)
        assert marker in call(src,"recall",query=marker)
        assert marker not in json.dumps(rpc(src,"tools/list",{}))
        assert marker not in json.dumps(peer("find",cap="api"))
        for cli in ["claude","opencode","codex"]:
            path=home/cli
            path.write_text("#!"+sys.executable+"""
import os, json, sys, time
from pathlib import Path
assert not any(k in os.environ for k in ('PRIVATE_TEST','TMUX','TMUX_PANE'))
assert Path.cwd() == Path.home().resolve() and Path.home() != Path(sys.argv[0]).parent
assert 'private' not in str(sys.argv)
query=sys.stdin.read()
assert "memoriareservada" not in query+str(sys.argv)+str(os.environ)
assert 'Text only' in query and 'private' in query
if 'slow' in query: time.sleep(12)
if 'error' in query: print('private error');sys.exit(4)
reply='X'*961 if 'long' in query else 'OK'
client=Path(sys.argv[0]).name
if client=='claude':
    assert '--bare' in sys.argv and sys.argv[sys.argv.index('--tools')+1]==''
    print(json.dumps(dict(subtype='success',num_turns=1,is_error=False,result=reply)))
elif client=='codex':
    assert '--ephemeral' in sys.argv and 'features.shell_tool=false' in sys.argv
    print(json.dumps(dict(type='item.completed',item=dict(type='agent_message',text=reply))))
    print(json.dumps(dict(type='turn.completed')))
else:
    assert '--standalone' in sys.argv
    assert json.loads(Path('.config/opencode/opencode.json').read_text())['permissions'][0]['effect']=='deny'
    print(json.dumps(dict(type='text',part=dict(text=reply))))
    print(json.dumps(dict(type='step_finish',part=dict(reason='stop'))))
""")
            path.chmod(0o700)
            if cli=="codex":
                (home/".codex").mkdir()
                (home/".codex/auth.json").write_text("{}")
            cmd=[telar,"answer",cli]+(["local/qa"] if cli=="opencode" else [])
            def run():
                p=stack.enter_context(sp.Popen(cmd,cwd=home,env=panel(1),stdout=sp.PIPE,stderr=sp.PIPE,text=True))
                stack.callback(lambda: p.terminate() if p.poll() is None else None)
                for _ in range(100):
                    assert p.poll() is None,(cli,p.stderr.read())
                    if peer("find",cap="api")[0]["state"]=="ready":return p
                    time.sleep(.04)
                raise AssertionError("receiver did not become ready")
            p=run()
            with sp.Popen([telar,"mcp"],env=panel(1),stdin=sp.PIPE,stdout=sp.PIPE,text=True) as sender:
                rpc(sender,"initialize",{"protocolVersion":"2025-11-25"})
                rpc(sender,"notifications/initialized")
                call(sender,"remember",key="local",text=marker)
                assert marker in call(sender,"recall",query=marker)
                call(sender,"peer",op="ask",to=first,key=cli+"back",cap="api",text="check")
                incoming=peer("receive",wait=0)
                time.sleep(1.25)
                peer("reply",id=incoming["id"],text="OK")
                sender.stdin.close()
            assert p.poll() is None, "pending outgoing request stopped receiver"
            def ask(text):
                return peer("ask",to=dest,key=cli+text,cap="api",text="private "+text,wait=4)
            result=ask("ok")
            assert result["state"]=="done" and result["text"]=="OK",result
            assert ask("ok")==result
            for mode in ["long","error"]:
                bad=ask(mode)
                assert bad["state"]=="failed" and "text" not in bad,bad
            slow=peer("ask",to=dest,key=cli+"delay",cap="api",text="private slow")
            for _ in range(100):
                if peer("status",id=slow["id"])["state"]=="started":break
                time.sleep(.03)
            else: raise AssertionError("job never started")
            peer("cancel",id=slow["id"])
            assert ask("again")["text"]=="OK"
            sp.check_call([telar,"board","pause",dest],env=env)
            time.sleep(1.35)
            sp.check_call([telar,"board","resume",dest],env=env)
            assert p.poll() is None and ask("resumed")["text"]=="OK"
            duplicate=sp.run(cmd,cwd=home,env=panel(1),capture_output=True,text=True,timeout=3)
            assert duplicate.returncode and "receiver_active" in duplicate.stderr
            join(1)
            p.wait(timeout=6)
            assert "private" not in p.stdout.read()+p.stderr.read()
            print("PASS",cli,"isolated, single turn, cancellation, oversized replies, errors, revocation")
if __name__=="__main__":test()
