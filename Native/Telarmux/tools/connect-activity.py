"""Opt-in setup for lifecycle events. Preserve all unrelated CLI preferences."""
import argparse
import hashlib
import json
import os
import stat
from pathlib import Path
import tempfile

here = Path(__file__).resolve().parent
home = Path.home()
cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("clients", choices=("codex", "claude", "opencode"), nargs="+")
cli.add_argument("--remove", action="store_true")
cli.add_argument("--resume-only", action="store_true",
                 help="Set up manual resume without adding subagent hooks to Codex or Claude")
args = cli.parse_args()


def read_settings(path):
    if not path.is_absolute():
        raise SystemExit("Client configuration directories must be absolute")
    try:
        # Do not follow the settings file or block on a named pipe.
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
        try:
            if not stat.S_ISREG(os.fstat(fd).st_mode):
                raise SystemExit("Expected a regular configuration file")
            with os.fdopen(fd, "rb", closefd=False) as file:
                return file.read()
        finally:
            os.close(fd)
    except FileNotFoundError:
        return None
    except OSError as error:
        raise SystemExit("Cannot safely read client settings") from error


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
            if read_settings(path) != previous:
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


# Install once, never from shell startup. A non-Telarmux shell doesn't define
# the function, even inside an unrelated tmux server. Keep utility subcommands
# and explicit remote connections on the original CLI path.
zsh_block = b"""
# >>> Telarmux Codex >>>
if [[ -o interactive && ${TELARMUX_PROFILE:-} == telarmux-?* &&
      ${${TMUX:-}%%,*} == */"${TELARMUX_PROFILE}" && ${TMUX_PANE:-} == %<-> &&
      -x ${TELARMUX_BIN:-} ]] && (( ! $+aliases[codex] && ! $+functions[codex] && $+commands[codex] )); then
  function codex {
    case "${1:-}" in
      ""|resume|fork) command codex --no-daemon "$@" ;;
      *) command codex "$@" ;;
    esac
  }
fi
# <<< Telarmux Codex <<<
"""


def setup_zsh():
    path = Path(os.environ.get("ZDOTDIR", home)) / ".zshrc"
    previous = read_settings(path)
    body = previous or b""
    if zsh_block in body:
        if args.remove:
            write(path, previous, body.replace(zsh_block, b"", 1))
    elif b"# >>> Telarmux Codex >>>" in body:
        raise SystemExit("Custom Telarmux section in .zshrc, left unchanged")
    elif not args.remove:
        write(path, previous, body + zsh_block)


for client in dict.fromkeys(args.clients):
    if client == "opencode":
        base = Path(os.environ.get("XDG_CONFIG_HOME", home/".config"))
        path = base/"opencode/plugins/telarmux/tui.ts"
        data = (here/"opencode/tui.ts").read_bytes()
        previous = read_settings(path)
        # Upgrade only byte-for-byte matches for earlier published connectors.
        if previous is not None and previous != data and (
            args.remove or hashlib.sha256(previous).hexdigest() not in {
                "6dfe0fb0912de493c019f31a4cbeeb5151d7e37edc753acd83db65946382cdad",
                "bf9c3e197bdc3c0b7070376ae7d6ba510e975d14d2226c1ea59fa4d51ca1a634",
            }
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
        raw = read_settings(path)
        cfg = json.loads(raw, object_pairs_hook=pairs) if raw is not None else {}
        hooks = cfg.setdefault("hooks", {})
        changed = False
        additions = json.loads((here/"subagents.json").read_bytes())["hooks"]
        command = ('case "${TELARMUX_PROFILE:-}:${TMUX_PANE:-}" in telarmux-*:%*) '
                   f'"$HOME/.local/bin/telar" remember-session {client} 2>/dev/null '
                   "|| printf '{}' ;; *) printf '{}' ;; esac")
        additions["UserPromptSubmit"] = [{"hooks":[{"type":"command","command":command,"timeout":3}]}]
        for event, groups in additions.items():
            if args.resume_only and event != "UserPromptSubmit":
                continue
            if event == "SessionEnd" and client != "codex":
                continue
            entries = hooks.get(event, [])
            if not isinstance(entries, list):
                raise SystemExit(f"Formato desconocido en {path}")
            # A shared Codex daemon may inherit another tab's environment.
            # Retire only our exact previous prompt hook, including on upgrade.
            remove = args.remove or (client == "codex" and event == "UserPromptSubmit")
            if remove and groups[0] in entries:
                entries.remove(groups[0])
                if not entries:
                    del hooks[event]
                changed = True
            elif not remove and groups[0] not in entries:
                hooks[event] = entries + groups
                changed = True
        if changed:
            write(path, raw, (json.dumps(cfg, ensure_ascii=False, indent=2)+"\n").encode())
    if client == "codex":
        setup_zsh()
    print(client, path)
