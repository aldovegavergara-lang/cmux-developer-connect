mod board;
mod codex;
mod kanban;
mod mcp;
mod store;
mod wake;

use std::{env, io, path::PathBuf, process::ExitCode};
use store::{Result, Store};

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
    let root = home.join("Library/Application Support/Telarmux/Memory");
    if matches!(
        args.first().map(String::as_str),
        Some("board" | "codex" | "mcp" | "join" | "notify")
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
