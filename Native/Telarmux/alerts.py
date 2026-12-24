"""Check event routing on a private tmux server including a detached split."""
import os, secrets, subprocess as sp, sys, tempfile, time
from pathlib import Path

def main():
    binary = Path(sys.argv[1]).resolve()
    name = "telarmux-" + secrets.token_hex(6)
    with tempfile.TemporaryDirectory() as root:
        env = dict(HOME=root, ZDOTDIR=root, SHELL="/bin/sh", PATH="/usr/bin:/bin",
                   USER=os.environ["USER"], TELARMUX_PROFILE=name, TERM="xterm-256color")
        def tm(*args):
            return sp.check_output([binary/"tmux","-L",name,"-f","/dev/null",*args],
                                   env=env, text=True,cwd=root).strip()
        def event():
            return tm("show-options","-pqv","-t",target,"@telar-event")
        def emit(sequence, kind=None):
            old=event()
            (Path(root)/"sample").write_bytes(sequence)
            tm("send-keys","-t",target,"cat sample; touch ready","Enter")
            for _ in range(100):
                if (Path(root)/"ready").exists():break
                time.sleep(.02)
            (Path(root)/"ready").unlink()
            value=event()
            if kind:
                assert value!=old and value.split(":")[0]==kind and value.split(":")[1].isdecimal(), (kind,value)
            else:assert value==old
            assert "SECRET" not in value
        tm("new-session","-d","-s","test","-x","120","-y","50")
        try:
            target=tm("split-window","-d","-P","-F","#{pane_id}")
            tm("new-session","-d","-s","other")
            # Claude Code sends this probe before publishing any lifecycle states.
            probe=Path(root)/"probe.py"
            probe.write_text(r"""
import os, select, tty
from pathlib import Path
tty.setraw(0)
for end in (b"\x07", b"\x1b\\"):
    query=b"\x1b]7501;?"+end
    os.write(1,query)
    assert select.select([0],[],[],1)[0] and os.read(0,128)==query
Path("supported").touch()
""")
            tm("send-keys","-t",target,"python3 probe.py","Enter")
            for _ in range(100):
                if (Path(root)/"supported").exists():break
                time.sleep(.02)
            assert (Path(root)/"supported").exists(), "missing OSC 7501 capability reply"
            assert not event()
            print("PASS OSC 7501 capability replies for BEL and ST")
            emit(b"\033]7501;state=blocked:app=claude-code:kind=permission:msg="+b"X"*800+b"\007","permission")
            emit(b"\033]7501;state=blocked:kind=question:app=opencode:title="+b"X"*256+b"\007","question")
            emit(b"\033]7501;state=working:id=ses_a:app=opencode\007")
            emit(b"\033]7501;state=clear:id=ses_a\007")
            emit(b"\033]7501;state=idle:app=opencode\007","idle")
            emit(b"\033]7501;state=done:app=opencode\007","done")
            emit(b"Question: SECRET?\n")
            emit(b"\033]7501;state=working:app=codex\033\\","working")
            emit(b"\033]7501;state=blocked:app=codex:kind=question\007","question")
            emit(b"\033Ptmux;\033\033]7501;state=blocked:kind=permission:app=SECRET\007\033\\","permission")
            emit(b"\033]7501;state=working:app=codex\007","working")
            emit(b"\033]7501;state=done:app=codex\007","done")
            emit(b"\033]7501;state=idle:app=codex\007","idle")
            emit(b"\033]7501;state=error:app=codex\007","attention")
            emit(b"\033]7501;state=clear\033\\","idle")
            emit(b"\033]7501;state=done-later\007")
            emit(b"\033]7501;description=state=working\007")
            emit(b"\033]9;4;1;40\007")
            emit(b"\033]0;SECRET\007")
            emit(b"\033Ptmux;\033\033]9;Approval requested: SECRET\007\033\\", "permission")
            emit(b"\033]9;Question: SECRET\007","question")
            emit(b"\033]9;Plan mode prompt: SECRET\007","question")
            emit(b"\033]777;notify;Codex;SECRET\033\\","done")
            emit(b"\033]9;Codex wants to edit SECRET\007","permission")
            assert not tm("show-options","-pqv","-t","%0","@telar-event")
            assert tm("show-options","-wpv","-t",target,"allow-passthrough") in ("off","")
            address=tm("display-message","-t",target,"-p","#{socket_path},#{pid},0")
            ctx=dict(env,TMUX=address,TMUX_PANE=target)
            for kind in ("working","permission","question","done","idle"):
                assert not sp.check_output([binary/"telar","notify",kind],env=ctx)
                assert event().split(":")[0]==kind
            previous=event()
            for args,context in [(["bad"],ctx),(["done","SECRET"],ctx),(["done"],env)]:
                assert sp.run([binary/"telar","notify",*args],env=context,capture_output=True).returncode
            assert previous==event()
            print("PASS notifications in background pane, payload discarded, progress ignored")
        finally:tm("kill-server")

if __name__=="__main__":main()
