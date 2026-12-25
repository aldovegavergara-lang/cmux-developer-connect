"""CLI lifecycle contract tests with synthetic fixtures, private tmux, no model."""
import json
import os
import secrets
import shutil
import subprocess as sp
import sys
import tempfile
from pathlib import Path

here = Path(__file__).resolve().parent
bin_dir = Path(sys.argv[1]).resolve()
hooks = json.loads((here/"tools/subagents.json").read_text())["hooks"]
name = "telarmux-" + secrets.token_hex(6)
with tempfile.TemporaryDirectory() as root:
    home = Path(root)
    link = home/".local/bin/telar"
    link.parent.mkdir(parents=True)
    link.symlink_to(bin_dir/"telar")
    env = dict(HOME=root, SHELL="/bin/sh", USER=os.environ["USER"], PATH="/usr/bin:/bin",
               TELARMUX_PROFILE=name, TERM="xterm-256color")

    def tm(*args):
        return sp.check_output([bin_dir/"tmux","-L",name,"-f","/dev/null",*args],
                               text=True, env=env, cwd=root).strip()

    tm("new-session","-d","-s","test")
    try:
        socket, pid, shell, pane = tm("display-message","-p",
            "#{socket_path} #{pid} #{pane_pid} #{pane_id}").split()
        local = dict(env, TMUX=f"{socket},{pid},0", TMUX_PANE=pane)
        owner = f"{pid}-{shell}-{pane[1:]}"

        def children():
            data = sp.check_output([link,"board","activity",owner],env=env,text=True)
            assert "PRIVATE" not in data
            return json.loads(data)["children"]

        def hook(event, environment):
            command = hooks[event][0]["hooks"][0]["command"]
            event = dict(hook_event_name=event, agent_type="explorer", agent_id="abc-123",
                session_id="session123", last_assistant_message="PRIVATE", transcript_path="PRIVATE")
            output = sp.check_output(["/bin/sh","-c",command],env=environment,input=json.dumps(event),
                                     cwd=root,timeout=5,text=True)
            assert json.loads(output) == {}

        hook("SubagentStart",env)
        assert not children()
        hook("SubagentStart",local)
        assert children()[0]["state"] == "started"
        hook("SubagentStop",local)
        assert children()[0]["state"] == "done"
        print("PASS hook commands, CLI event format, panel identity, no transcript or extra output")

        fixture = home/"mock.ts"
        fixture.write_text("""
import plugin from "./tui.ts"
Object.defineProperty(process.stdout, "isTTY", {value:true})
const listeners = new Map()
const visible = new Set(["root","a","b","c"])
const session = {
  get: id => visible.has(id) ? {parentID: {a:"root",b:"a",c:"a",d:"a",e:"a"}[id], title:"PRIVATE"} : undefined,
  status: () => "idle"
}
const dispose=plugin.setup({data:{session,on:(event,callback)=>{
  listeners.set(event,callback)
  return () => listeners.delete(event)
}}})
function emit(type,id) {listeners.get("session.execution."+type)({data:{sessionID:id}})}
for (const id of ["root","a","b","c"]) emit("started",id)
// OpenCode can publish execution.started before its session cache knows the parent.
emit("started","d")
emit("started","e")
emit("interrupted","e")
await Bun.sleep(30)
visible.add("d")
visible.add("e")
await Bun.sleep(200)
emit("succeeded","d")
emit("failed","b")
emit("interrupted","c")
emit("succeeded","a")
emit("succeeded","root")
await Bun.sleep(500)
dispose()
if (listeners.size) throw Error("listener leak")
""")
        shutil.copy(here/"tools/opencode/tui.ts", home/"tui.ts")
        out = sp.check_output([shutil.which("bun"),fixture],cwd=root,env=local,timeout=6)
        assert out.count(b"state=done") == 1
        rows = [row for row in children() if row["name"] == "OpenCode"]
        assert sorted(r["state"] for r in rows) == ["cancelled","cancelled","done","done","failed"], rows
        parent = next(row for row in rows if row["parent"] not in {x["id"] for x in rows})
        assert sum(r["parent"] == parent["id"] for r in rows) == 4
        print("PASS OpenCode TUI fixture with nested children, ordered fast stops, one top-level notice")
    finally:
        tm("kill-server")

# Repeated setup and removal preserve third-party entries and unrelated preferences.
with tempfile.TemporaryDirectory() as root:
    home = Path(root)
    env = dict(HOME=root, PATH="/usr/bin:/bin")
    codex = home/".codex/hooks.json"
    claude = home/".claude/settings.json"
    plugin = home/".config/opencode/plugins/telarmux/tui.ts"
    previous = {"hooks":{"SubagentStart":[{"hooks":[{"type":"command","command":"true"}]}]},
                "other":{"name":"fixture"}}
    for path in (codex,claude):
        path.parent.mkdir()
        path.write_text(json.dumps(previous))

    def setup(*options):
        sp.run([sys.executable,here/"tools/connect-activity.py","codex","claude","opencode",*options],
               env=env,stdout=sp.DEVNULL,check=True)

    rc = home/".zshrc"
    rc.write_bytes(b"# existing setup")
    shim = home/"codex"
    shim.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
    shim.chmod(0o700)
    setup()
    after = rc.read_bytes()
    setup()
    assert after == rc.read_bytes()
    def launch(args, **extra):
        local = dict(env, PATH=root+":/usr/bin:/bin", ZDOTDIR=root, **extra)
        return sp.check_output(["/bin/zsh","-ic","codex "+args],env=local,text=True).splitlines()
    terminal = dict(TELARMUX_PROFILE="telarmux-test", TMUX_PANE="%1", TELARMUX_BIN=str(shim),
                    TMUX="/tmp/example/telarmux-test,1234,0")
    assert launch("") == [""]
    assert launch("resume x", TMUX="/tmp/tmux-0/default,111,0", TMUX_PANE="%1") == ["resume","x"]
    assert launch("resume x", **dict(terminal,TMUX="/tmp/default,1234,0")) == ["resume","x"]
    assert launch("", **terminal) == ["--no-daemon"]
    assert launch("resume 'two words'", **terminal) == ["--no-daemon","resume","two words"]
    assert launch("exec test", **terminal) == ["exec","test"]
    print("PASS stock zsh, unrelated tmux, inherited profile, Telarmux zsh and argument forwarding")
    assert plugin.read_bytes()==(here/"tools/opencode/tui.ts").read_bytes()
    for path in (codex,claude):
        cfg = json.loads(path.read_bytes())
        prompts = cfg["hooks"].get("UserPromptSubmit", [])
        if path == codex:
            assert not prompts, "Shared Codex daemon cannot attribute prompts to panes"
        else:
            assert len(prompts) == 1
        assert len(cfg["hooks"]["SubagentStart"]) == 2
        assert len(cfg["hooks"]["SubagentStop"]) == 1
        assert ("SessionEnd" in cfg["hooks"]) == (path == codex)
        assert len(list(path.parent.glob(".telarmux-backup-*"))) == 1
    setup("--remove")
    assert rc.read_bytes() == b"# existing setup"
    assert not plugin.exists()
    assert all(json.loads(p.read_bytes())==previous for p in [claude,codex])
    before_codex = codex.read_bytes()
    setup("--resume-only")
    assert codex.read_bytes() == before_codex
    assert rc.read_bytes() == after
    assert json.loads(claude.read_bytes())["hooks"]["SubagentStart"] == previous["hooks"]["SubagentStart"]
    setup("--resume-only","--remove")
    assert rc.read_bytes() == b"# existing setup"
    print("PASS isolated installer, resume only, backup, idempotence and removal preserve unrelated hooks")

# Refuse ambiguous paths before reading or editing a client's preferences.
with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp)
    for client, variable, relative in (
        ("codex", "CODEX_HOME", "hooks.json"),
        ("claude", "CLAUDE_CONFIG_DIR", "settings.json"),
        ("opencode", "XDG_CONFIG_HOME", "opencode/plugins/telarmux/tui.ts"),
    ):
        base = home / client
        config = base / relative
        config.parent.mkdir(parents=True)
        target = home / "fixture"
        target.write_bytes(b"{}")
        config.symlink_to(target)
        for directory in (str(base), "relative"):
            result = sp.run([sys.executable, here/"tools/connect-activity.py", client, "--remove"],
                            cwd=tmp, env={"HOME":tmp, variable:directory, "PATH":"/usr/bin:/bin"},
                            capture_output=True, timeout=4)
            assert result.returncode != 0 and b"Traceback" not in result.stderr, client
            assert config.is_symlink() and target.read_bytes() == b"{}"
    print("PASS all three connectors reject relative paths and symlinked settings")
