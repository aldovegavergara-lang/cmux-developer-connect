"""Exercise app interruption and cold restart only on a fresh telarcheck build."""
import json, os, plistlib, signal, subprocess as sp, sys, tempfile, time
from pathlib import Path

app = Path(sys.argv[1]).resolve()/"Contents"
tag = plistlib.loads((app/"Info.plist").read_bytes())["Profile"]
assert tag.startswith("telarcheck-")
binary = app/"MacOS"
tmux = [binary/"tmux", "-L", "telarmux-"+tag]
assert sp.run(tmux+["list-sessions"], capture_output=True).returncode

def tm(*args):
    return sp.check_output(tmux+list(args), text=True, stderr=sp.DEVNULL).strip()

with tempfile.TemporaryDirectory() as tmp:
    layout = Path(tmp)/"Library/Application Support/Telarmux/layout.json"
    env = dict(HOME=tmp, SHELL="/bin/zsh", ZDOTDIR=tmp, USER=os.environ["USER"],
               PATH="/usr/bin:/bin", TMPDIR=os.environ["TMPDIR"], LANG="en_US.UTF-8",
               TELARMUX_CHECK_RESTART="1")
    def launch():
        global proc
        proc = sp.Popen([binary/"Telarmux"], env=env, cwd=tmp, stderr=sp.PIPE, text=True)
        for line in proc.stderr:
            if "CHECK restart ready" in line:
                return
            assert "FAIL" not in line, line
        raise AssertionError("restart check never attached")
    proc = None
    try:
        launch()
        before = json.loads(layout.read_text())
        assert len(before["groups"][0]["spaces"]) == 2
        assert before["groups"][0]["spaces"][0]["selected"] == before["current"]
        before_id = tm("list-clients","-F","#{session_name}:#{pane_pid}")
        assert before_id.startswith(before["current"]+":")
        tm("send-keys","-l","draft-qa")
        proc.send_signal(signal.SIGSTOP)
        time.sleep(.5)
        proc.send_signal(signal.SIGCONT)
        time.sleep(.5)
        assert "draft-qa" in tm("capture-pane","-p")
        proc.kill()
        proc.wait(timeout=5)
        launch()
        assert tm("list-clients","-F","#{session_name}:#{pane_pid}") == before_id
        assert "draft-qa" in tm("capture-pane","-p")
        assert json.loads(layout.read_text())["groups"] == before["groups"]
        print("PASS suspended process and app crash preserve session, shell, draft and organization")
        proc.terminate()
        proc.wait(timeout=5)
        tm("kill-server")
        launch()
        assert json.loads(layout.read_text())["groups"] == before["groups"]
        assert tm("list-clients","-F","#{session_name}") == before["current"]
        assert "draft-qa" not in tm("capture-pane","-p")
        print("PASS cold start restores organization with a fresh shell, no input replay")
    finally:
        if proc and proc.poll() is None:
            proc.kill()
            proc.wait(timeout=5)
        sp.run(tmux+["kill-server"],capture_output=True)
