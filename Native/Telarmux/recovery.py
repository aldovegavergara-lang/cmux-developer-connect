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

burst = "--burst" in sys.argv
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

    # Two Codex processes can share a cwd and title. Only the file held by
    # each foreground process can identify it, even after app relaunch.
    def check_direct_codex():
        cli = home / ".local/bin/codex"
        sp.run(["/usr/bin/cc","-x","c","-o",cli,"-"],input="""
            #include <fcntl.h>
            #include <unistd.h>
            int main(int n,char **argv) {
                if (n!=2 || open(argv[1],O_RDONLY)<0) return 1;
                sleep(45);
            }
        """,text=True,check=True)
        directory = home/".codex/sessions"
        directory.mkdir(parents=True)
        path = home/".codex/state_5.sqlite"
        pairs = {uid():str(uuid.uuid4()) for _ in range(10 if burst else 2)}
        spaces = []
        proc = None
        try:
            with sqlite3.connect(path) as db:
                db.execute("CREATE TABLE threads(id,name,updated_at,archived,rollout_path,agent_role,cwd,source,thread_source)")
                for tab,sid in pairs.items():
                    file = directory/f"rollout-test-{sid}.jsonl"
                    file.write_text("PRIVATE")
                    db.execute("INSERT INTO threads VALUES (?,'Same title',123,0,?,NULL,?,'cli','user')",
                               (sid,str(file),str(home)))
                    spaces.append(dict(id=uid(),name="Codex",tabs=[dict(id=tab,name="CLI")],selected=tab))
                    tm("new-session","-d","-s",tab,"-c",str(home),str(cli),str(file))
            db.close()
            layout = dict(groups=[dict(id=uid(),name="QA",folded=False,spaces=spaces)],
                          current=next(iter(pairs)),light=False,size=14,cursor="bar",alertsEnabled=False)
            (state/"layout.json").write_text(json.dumps(layout))
            assert not catalog()
            proc = launch("live")
            wait(proc,"CHECK ready")
            assert {r["tab"]:r["id"] for r in catalog()} == pairs
            print("PASS hook-free foreground Codex lookup, identical directories and titles")
            # A pane may report many status changes for the same conversation.
            # Test a real change in the same process as a positive control.
            def change():
                tab = next(iter(pairs))
                old = directory/f"rollout-test-{pairs[tab]}.jsonl"
                pairs[tab] = str(uuid.uuid4())
                new = directory/f"rollout-test-{pairs[tab]}.jsonl"
                old.rename(new)
                with sqlite3.connect(path) as db:
                    db.execute("INSERT INTO threads VALUES (?,'Next',234,0,?,NULL,?,'cli','user')",
                               (pairs[tab],str(new),str(home)))
                db.close()
                status("done")
                for _ in range(50):
                    time.sleep(.1)
                    if {r["tab"]:r["id"] for r in catalog()} == pairs:
                        return
                raise AssertionError("new conversation missed")

            def status(kind):
                mark = f"{kind}:{time.time_ns()//1000}"
                args = []
                for tab in pairs:
                    if args:
                        args.append(";")
                    args.extend(["set-option","-p","-t",tab+":","@telar-event",mark])
                tm(*args)
                sp.run(["/usr/bin/notifyutil","-p","cl.telarmux.events"],check=True)
                time.sleep(.45)

            def stamps():
                return [(state/"Recovery"/tab).stat().st_mtime_ns for tab in pairs]

            time.sleep(.5)
            baseline = stamps()
            writes = 0
            for kind in ["working","done"] * (5 if burst else 1):
                status(kind)
                current = stamps()
                writes += sum(x!=y for x,y in zip(baseline,current))
                baseline = current
            print("Repeated status updates rewrote",writes,"bookmarks",flush=True)
            change()
            assert writes == 0, "unchanged Codex sessions should not rewrite bookmarks"
            print("PASS status deduplication and new thread in the same process")

        finally:
            if proc:
                proc.kill()
                proc.wait(timeout=4)
            stop()
            cli.unlink()
            path.unlink()
            for tab in pairs:
                (state/"Recovery"/tab).unlink(missing_ok=True)
            for file in directory.glob("rollout-test-*"):
                file.unlink()
            directory.rmdir()

    check_direct_codex()
    if burst:
        sys.exit(0)

    records = {}
    spaces = []
    project = home / "project with spaces"
    project.mkdir()
    try:
        for client, action in [("codex","--no-daemon resume"),("claude","--resume"),("opencode","--session")]:
            cli = home / ".local/bin" / client
            cli.write_text('#!/bin/sh\nprintf "%s %s %s\\n" "$0" "$*" "$PWD" >> "$HOME/calls"\nexec /bin/sleep 60\n')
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
                        db.execute("CREATE TABLE threads(id,name,updated_at,archived,rollout_path,agent_role,cwd,source,thread_source)")
                        db.execute("INSERT INTO threads VALUES (?,'Build',123,0,?,NULL,?,'cli','user')",(sid,str(file),str(project)))
                    db.close()
                    def capture(paths):
                        return sp.run([binary/"telar","capture-codex",tab,"42-24-1"],env=env,
                                      input=json.dumps(paths),text=True,capture_output=True).returncode
                    assert capture([]) and capture([str(file)]*2)
                    assert capture([str(file)]) == 0
                    saved = (state/"Recovery"/tab).read_bytes()
                    assert capture([str(file)+".bak"])
                    assert saved == (state/"Recovery"/tab).read_bytes()
            for event, valid in [(data,client != "codex"),(dict(data,agent_id="child"),False),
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
