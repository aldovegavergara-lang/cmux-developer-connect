"""Collect license texts from the locked Apple Silicon Rust dependency tree."""
import json
from pathlib import Path
import subprocess
import sys

tools = Path(__file__).resolve().parent
metadata = subprocess.check_output([
    "cargo", "+stable", "metadata", "--offline", "--locked", "--format-version", "1",
    "--filter-platform", "aarch64-apple-darwin",
], cwd=tools.parents[1] / "AgentMemory")
graph = json.loads(metadata)
notices = {}
for package in graph["packages"]:
    if package["id"] == graph["resolve"]["root"]:
        continue
    label = package["name"] + " " + package["version"]
    folder = Path(package["manifest_path"]).parent
    files = [folder / "LICENSE-MIT"]
    if not files[0].is_file():
        files = [folder / "LICENSE"]
    if package["license"] == "(MIT OR Apache-2.0) AND Unicode-3.0":
        files.append(folder / "LICENSE-UNICODE")
    elif package["license"] not in {
        "MIT", "MIT OR Apache-2.0", "MIT/Apache-2.0", "Unlicense OR MIT", "BSD-2-Clause OR Apache-2.0 OR MIT"
    }:
        sys.exit("Review license terms for " + label)
    for path in files:
        if path.is_symlink() or not path.is_file() or not path.stat().st_size:
            sys.exit("Review missing license for " + label)
        notices.setdefault(path.read_text().strip(), []).append(label)

if not notices:
    sys.exit("No Rust dependency notices collected")
with Path(sys.argv[1]).open("w", encoding="utf-8") as out:
    out.write((tools / "engine-notices.txt").read_text())
    for text, packages in notices.items():
        out.write("\n=== " + ", ".join(packages) + " ===\n\n" + text + "\n")
