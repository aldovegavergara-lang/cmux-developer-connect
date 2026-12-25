mod activity;
mod answer;
mod automations;
mod board;
mod codex;
mod kanban;
mod mcp;
mod recovery;
mod store;
mod wake;

use std::{env, io, path::PathBuf, process::ExitCode};
use store::{Result, Store};

// macOS may return the launch symlink. Resolve it before locating the
// bundled tmux or starting an MCP transport from an adapter.
fn executable() -> io::Result<PathBuf> {
    env::current_exe()?.canonicalize()
}

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(code) => {
            eprintln!("{code}");
            ExitCode::FAILURE
        }
    }
}

fn run() -> Result<()> {
    let args: Vec<_> = env::args_os()
        .skip(1)
        .map(|a| a.into_string().map_err(|_| "invalid_arguments"))
        .collect::<Result<_>>()?;
    let Some(home) = env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
    else {
        return Err("missing_home");
    };
    match args.as_slice() {
        [cmd, tab, owner] if cmd == "capture-codex" => {
            return recovery::capture_codex(&home, tab, owner);
        }
        [cmd, provider] if cmd == "remember-session" => {
            recovery::remember(&home, provider)?;
            println!("{{}}");
            return Ok(());
        }
        [cmd] if cmd == "resume-list" => return recovery::list(&home, None),
        [cmd, tab] if cmd == "resume-list" => return recovery::list(&home, Some(tab)),
        _ => {}
    }
    if args.first().is_some_and(|a| a == "automations") {
        return automations::cli(&home, &args[1..]);
    }
    let root = home.join("Library/Application Support/Telarmux/Memory");
    if matches!(
        args.first().map(String::as_str),
        Some("board" | "answer" | "codex" | "mcp" | "join" | "notify" | "subagent")
    ) {
        return board::cli(&root, &args);
    }
    let [action, project, agent, rest @ ..] = args.as_slice() else {
        return Err("invalid_arguments");
    };
    let open = || Store::open(&root, project, agent);
    let revision = |id: &str| {
        id.parse::<i64>()
            .ok()
            .filter(|v| *v > 0)
            .ok_or("invalid_revision")
    };
    match (action.as_str(), rest) {
        ("serve", []) => mcp::serve(&mut open()?, io::stdin().lock(), io::stdout().lock())
            .map_err(|_| "transport_error"),
        ("inspect", [key]) => {
            println!("{}", open()?.inspect(key)?);
            Ok(())
        }
        ("share" | "revoke", [id, reader]) => {
            open()?.authorize(revision(id)?, reader, action == "share")
        }
        ("forget", [id]) => open()?.forget(revision(id)?),
        _ => Err("invalid_arguments"),
    }
}
