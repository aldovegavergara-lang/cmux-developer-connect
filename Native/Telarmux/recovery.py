"""Cold recovery through the native button. Only synthetic data and fake clients."""
import json
import os
from pathlib import Path
import plistlib
import select
import sqlite3
import subprocess as sp
import sys
import tempfile
import time
import uuid

app = Path(sys.argv[1]).resolve() / "Contents"
tag = plistlib.loads((app / "Info.plist").read_bytes())["Profile"]
assert tag.startswith("telarcheck-")
binary = app / "MacOS"
profile = "telarmux-" + tag
mux = [binary / "tmux", "-L", profile, "-f", "/dev/null"]
assert sp.run(mux + ["list-sessions"], capture_output=True).returncode

def uid():
    return "t" + str(uuid.uuid4())

with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp).resolve()
    env = dict(HOME=str(home), SHELL="/bin/zsh", ZDOTDIR=str(home), USER=os.environ["USER"],
               PATH="/usr/bin:/bin", TMPDIR=os.environ["TMPDIR"], LANG="en_US.UTF-8",
               TELARMUX_PROFILE=profile)
    state = home / "Library/Application Support/Telarmux"
    state.mkdir(mode=0o700, parents=True)
    (home / ".local/bin").mkdir(parents=True)
    calls = home / "calls"
    def tm(*args):
        return sp.check_output(mux + list(args), env=env, cwd=home, text=True, stderr=sp.DEVNULL).strip()

    def stop():
        sp.run(mux + ["kill-server"], env=env, capture_output=True)
        time.sleep(.2)

    def wait(proc, marker):
        end = time.monotonic() + 12
        while time.monotonic() < end:
            if select.select([proc.stderr], [], [], .2)[0]:
                line = proc.stderr.readline().decode(errors="replace")
                if not line or "FAIL" in line:
                    raise AssertionError(line)
                if marker in line:
                    return
        raise AssertionError(marker)

    def launch(mode):
        return sp.Popen([binary / "Telarmux", "-AppleLanguages", "(en)"], env=dict(env,
            TELARMUX_CHECK_RESUME=mode), cwd=home, stderr=sp.PIPE, bufsize=0)

    def catalog():
        return json.loads(sp.check_output([binary / "telar", "resume-list"], env=env))

    records = {}
    spaces = []
    project = home / "project with spaces"
    project.mkdir()
    try:
        for client, action in [("codex","resume"),("claude","--resume"),("opencode","--session")]:
            cli = home / ".local/bin" / client
            cli.write_text('#!/bin/sh\nprintf "%s %s %s %s\\n" "$0" "$1" "$2" "$PWD" >> "$HOME/calls"\nexec /bin/sleep 60\n')
            cli.chmod(0o700)
            tab = uid()
            sid = "ses_a0123456789" if client == "opencode" else str(uuid.uuid4())
            records[tab] = (cli, action, sid)
            spaces.append(dict(id=uid(), name=client, tabs=[dict(id=tab, name="Terminal")], selected=tab))
            tm("new-session","-d","-s",tab,"-c",str(project))
            socket,pane = tm("display-message","-p","-t",tab+":","#{socket_path},#{pid},0 #{pane_id}").split()
            local = dict(env, TMUX=socket, TMUX_PANE=pane)
            data = dict(hook_event_name="UserPromptSubmit",session_id=sid,cwd=str(project),prompt="DO_NOT_STORE")
            if client == "opencode":
                path = home / ".local/share/opencode/opencode.db"
                path.parent.mkdir(parents=True)
                with sqlite3.connect(path) as db:
                    db.execute("CREATE TABLE session_v2(id,title,time_updated,parent_id,time_archived,directory)")
                    db.execute("INSERT INTO session_v2 VALUES (?,'Build',123,NULL,NULL,?)",(sid,str(project)))
                db.close()
            else:
                rel = f".codex/sessions/rollout-qa-{sid}.jsonl" if client == "codex" else f".claude/projects/sample/{sid}.jsonl"
                file = home / rel
                file.parent.mkdir(parents=True)
                file.write_text("DO_NOT_STORE")
                data["transcript_path"] = str(file)
                if client == "codex":
                    codex = file
                    with sqlite3.connect(home / ".codex/state_5.sqlite") as db:
                        db.execute("CREATE TABLE threads(id,name,updated_at,archived,rollout_path,agent_role)")
                        db.execute("INSERT INTO threads VALUES (?,'Build',123,0,?,NULL)",(sid,str(file)))
                    db.close()
            for event, valid in [(data,True),(dict(data,agent_id="child"),False),
                                 (dict(data,session_id="--last"),False),(dict(data,session_id=";echo unsafe"),False)]:
                result = sp.run([binary/"telar","remember-session",client],input=json.dumps(event),
                                env=local, text=True,capture_output=True)
                assert (result.returncode == 0) == valid
            assert "DO_NOT_STORE" not in (state/"Recovery"/tab).read_text()
        assert len(catalog()) == 3
    finally:
        stop()
    group = dict(id=uid(),name="Activity",folded=False,spaces=spaces)
    for tab, (cli,action,sid) in records.items():
        (state/"layout.json").write_text(json.dumps(dict(groups=[group],current=tab,light=False,
                                                         size=14,cursor="bar",alertsEnabled=False)))
        calls.unlink(missing_ok=True)
        proc = launch("click")
        try:
            wait(proc,"CHECK ready")
            assert not calls.exists()
            wait(proc,"CHECK resumed")
            assert calls.read_text().splitlines()==[f"{cli} {action} {sid} {project}"]
            proc.kill()
            proc.wait(timeout=4)
            proc = launch("live")
            wait(proc, "CHECK ready")
            assert len(calls.read_text().splitlines()) == 1
            print("PASS",cli.name,"cold start, navigation, exact ID and directory, live reconnect")
        finally:
            proc.kill()
            proc.wait(timeout=4)
            stop()
    calls.unlink()
    proc = launch("deleted")
    try:
        wait(proc,"CHECK ready")
        with sqlite3.connect(path) as db:
            db.execute("DELETE FROM session_v2")
        db.close()
        wait(proc,"CHECK done")
        assert not calls.exists()
        codex.unlink()
        assert len(catalog())==1
        print("PASS missing provider history and stale click")
    finally:
        proc.kill()
        proc.wait(timeout=4)
        stop()
