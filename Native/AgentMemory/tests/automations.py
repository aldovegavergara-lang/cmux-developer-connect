"""Exercise the native inventory with disposable profiles and a fake OpenCode CLI."""
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile

binary = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
    home = Path(tmp).resolve()
    env = dict(HOME=str(home), PATH="/usr/bin:/bin")
    codex = home / ".codex/sqlite/codex.db"
    oc = home / ".local/share/opencode/opencode.db"
    calls = home / "calls"
    cli = home / ".opencode/bin/opencode"

    def run(*args, ok=True):
        result = subprocess.run([binary, "automations", *args], env=env, cwd=home,
                                capture_output=True, text=True, timeout=12)
        assert (result.returncode == 0) == ok, (args, result.stderr)
        assert "SENSITIVE" not in result.stdout + result.stderr
        if not args or args[0] == "detail" and ok:
            return json.loads(result.stdout)

    assert run()["codex"] == [] and not list(home.iterdir())
    codex.parent.mkdir(parents=True)
    oc.parent.mkdir(parents=True)
    cli.parent.mkdir(parents=True)
    cli.write_text('#!/bin/sh\nexit 91\n')
    cli.chmod(0o700)
    with sqlite3.connect(codex) as db:
        db.execute("CREATE TABLE automations(id,name,status,next_run_at,last_run_at,updated_at,kind,prompt)")
        db.executemany("INSERT INTO automations VALUES (?,?,?,200,100,2,?,'SENSITIVE')", [
            ("1","Upcoming","ACTIVE","cron"),("2","Follow up","PAUSED","heartbeat"),
            ("3","SENSITIVE","DELETED","heartbeat")])
        db.execute("ALTER TABLE automations ADD COLUMN rrule TEXT DEFAULT 'FREQ=DAILY'")
        db.execute("ALTER TABLE automations ADD COLUMN model TEXT DEFAULT 'sample'")
        db.execute("UPDATE automations SET prompt='Example instruction' WHERE id='1'")
        db.execute("CREATE TABLE automation_runs(automation_id,created_at,status,inbox_summary)")
        db.executemany("INSERT INTO automation_runs VALUES ('1',?,'ARCHIVED',?)",
                       [(i, f"Summary {i}") for i in range(12)])
        db.execute("INSERT INTO automation_runs VALUES ('3',101,'ARCHIVED','SENSITIVE')")
    db.close()
    detail = run("detail","codex","1","2")
    assert detail["count"] == 12 and len(detail["runs"]) == 10 and detail["schedule"] == "FREQ=DAILY"
    assert [r["time"] for r in detail["runs"]] == list(range(11,1,-1))
    assert "Example instruction" not in str(detail) and "Summary" not in str(detail)
    assert "count" not in run("detail","codex","2","2")
    assert run("detail","codex","1","2","instructions") == {"text":"Example instruction"}
    assert run("detail","codex","1","2","12") == {"text":"Summary 11"}
    run("detail","codex","1","2","13",ok=False)
    run("detail","codex","2","2","12",ok=False)
    run("detail","codex","1","0",ok=False)
    run("detail","codex","3","2",ok=False)
    with sqlite3.connect(oc) as db:
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("CREATE TABLE automation(id,name,status,next_due_at,last_run_at,time_updated,action)")
        db.execute("INSERT INTO automation VALUES ('aut_1','Example','active',400,300,4,'SENSITIVE')")
        db.execute("ALTER TABLE automation ADD COLUMN trigger TEXT")
        db.execute("ALTER TABLE automation ADD COLUMN tz TEXT")
        db.execute("ALTER TABLE automation ADD COLUMN run_count INTEGER DEFAULT 0")
        db.execute("ALTER TABLE automation ADD COLUMN last_outcome TEXT")
        db.execute("UPDATE automation SET trigger=?,action=?",
                   (json.dumps({"type":"every","every":"3 hours"}),json.dumps({"type":"shell","command":"SENSITIVE"})))
        db.commit()
        oc_result=run("detail","opencode","aut_1","4")
        assert oc_result["count"] == 0 and oc_result["schedule"] == "3 hours"
        run("detail","opencode","aut_1","4","instructions",ok=False)
        db.execute("UPDATE automation SET run_count=76,last_outcome='success'")
        db.commit()
        assert run("detail","opencode","aut_1","4")["count"] == 76
        before = db.execute("PRAGMA data_version").fetchone()
        inventory = run()
        assert db.execute("PRAGMA data_version").fetchone() == before
        assert inventory["canChange"] and not inventory["limited"]
        assert [t["paused"] for t in inventory["codex"]] == [False, True]
        assert inventory["codex"][1]["followUp"] and inventory["opencode"][0]["next"] == 400
        cli.write_text('''#!/bin/sh
set -eu
echo "$@" >> "$HOME/calls"
test "$1" = api && test "$3" = --param && test "$4" = automationID=aut_1 || exit 3
case "$2" in
 experimental.automation.pause) status=paused ;;
 experimental.automation.resume) status=active ;;
 *) exit 4 ;;
esac
/usr/bin/sqlite3 "$HOME/.local/share/opencode/opencode.db" "UPDATE automation SET status='$status', time_updated=time_updated+1 WHERE id='aut_1'"
''')
        for args in [("start","aut_1","4"),("pause","aut_1","3"),("resume","aut_1","4"),
                     ("pause","aut_1;whoami","4"),("pause","1","2"),("pause","aut_2","4")]:
            run(*args, ok=False)
        assert not calls.exists()
        run("pause","aut_1","4")
        run("pause","aut_1","4",ok=False)
        assert run()["opencode"][0]["paused"]
        run("resume","aut_1","5")
        assert not run()["opencode"][0]["paused"] and len(calls.read_text().splitlines()) == 2
        cli.write_text("#!/bin/sh\nexit 0\n")
        run("pause","aut_1","6",ok=False)
        assert not run()["opencode"][0]["paused"]
    db.close()
    env["CODEX_HOME"] = str(home / "isolated")
    assert run()["codex"] == [] and not (home / "isolated").exists()
    del env["CODEX_HOME"]
    with sqlite3.connect(codex) as db:
        db.executemany("INSERT INTO automations VALUES (?,'Item','ACTIVE',100,50,1,'cron','SENSITIVE',NULL,NULL)",
                       [(str(i),) for i in range(10,220)])
    db.close()
    assert run()["limited"] and len(run()["codex"]) == 200
    codex.rename(home / "copy")
    codex.symlink_to(home / "copy")
    assert run()["codex"] is None and len(run()["opencode"]) == 1
    codex.unlink()
    codex.write_text("unrecognized schema")
    assert run()["codex"] is None
    assert not (home / "Library").exists()
    print("PASS isolated profiles, WAL, scoped history, counters, redaction, missing schema, symlink, cap, stale actions and readback")
