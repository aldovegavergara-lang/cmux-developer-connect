"""Opt-in setup for lifecycle events. Preserve all unrelated CLI preferences."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile

here = Path(__file__).resolve().parent
home = Path.home()
cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("clients", choices=("codex", "claude", "opencode"), nargs="+")
cli.add_argument("--remove", action="store_true")
args = cli.parse_args()


def write(path, previous, content):
    if path.is_symlink():
        raise SystemExit(f"Enlace simbólico, revisa manualmente {path}")
    if previous == content:
        return
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        out.write(content)
    tmp = Path(out.name)
    try:
        if previous is None:
            os.link(tmp, path)
        else:
            if path.read_bytes() != previous:
                raise SystemExit(f"Cambió durante la instalación {path}")
            with tempfile.NamedTemporaryFile(dir=path.parent, prefix=".telarmux-backup-", delete=False) as backup:
                backup.write(previous)
                print("Respaldo", backup.name)
            os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


def pairs(items):
    result = dict(items)
    if len(items) != len(result):
        raise SystemExit("Configuración con claves duplicadas. Revisa el archivo manualmente.")
    return result


for client in dict.fromkeys(args.clients):
    if client == "opencode":
        base = Path(os.environ.get("XDG_CONFIG_HOME", home/".config"))
        path = base/"opencode/plugins/telarmux/tui.ts"
        data = (here/"opencode/tui.ts").read_bytes()
        if path.is_symlink():
            raise SystemExit(f"Enlace simbólico, revisa manualmente {path}")
        previous = path.read_bytes() if path.exists() else None
        # Only upgrade a byte-for-byte match for the 1.0.16 connector.
        if previous is not None and previous != data and (
            args.remove or hashlib.sha256(previous).hexdigest() !=
            "6dfe0fb0912de493c019f31a4cbeeb5151d7e37edc753acd83db65946382cdad"
        ):
            raise SystemExit(f"Hay otro complemento en {path}. Se conserva sin cambios.")
        if args.remove:
            path.unlink(missing_ok=True)
        else:
            write(path, previous, data)
    else:
        if client == "codex":
            path = Path(os.environ.get("CODEX_HOME", home/".codex"))/"hooks.json"
        else:
            path = Path(os.environ.get("CLAUDE_CONFIG_DIR", home/".claude"))/"settings.json"
        raw = path.read_bytes() if path.exists() else None
        cfg = json.loads(raw, object_pairs_hook=pairs) if raw is not None else {}
        hooks = cfg.setdefault("hooks", {})
        changed = False
        for event, groups in json.loads((here/"subagents.json").read_bytes())["hooks"].items():
            if event == "SessionEnd" and client != "codex":
                continue
            entries = hooks.get(event, [])
            if not isinstance(entries, list):
                raise SystemExit(f"Formato desconocido en {path}")
            if args.remove and groups[0] in entries:
                entries.remove(groups[0])
                if not entries:
                    del hooks[event]
                changed = True
            elif not args.remove and groups[0] not in entries:
                hooks[event] = entries + groups
                changed = True
        if changed:
            write(path, raw, (json.dumps(cfg, ensure_ascii=False, indent=2)+"\n").encode())
    print(client, path)
