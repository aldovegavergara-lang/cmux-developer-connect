"""Refresh the Rust inventory offline or submit public identifiers to OSV on demand."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys
import urllib.request

root = Path(__file__).resolve().parents[1]
agent = root / "Native/AgentMemory"
report = root / "docs/dependencies.md"


def inventory():
    # Cargo.lock includes the local crate and packages for other targets.
    lock = (agent / "Cargo.lock").read_text()
    crates = re.findall(r'(?m)^name = "([\w-]+)"\nversion = "([^"]+)"\nsource = "registry\+https://github.com/rust-lang/crates.io-index"', lock)
    if not crates or len(crates) + 1 != lock.count("[[package]]"):
        sys.exit("Review unknown lockfile sources before auditing")
    direct = set(re.findall(r'(?m)^([\w-]+) = ', (agent / "Cargo.toml").read_text().split("[dependencies]")[1].split("\n[")[0]))
    rows = ["| Crate | Version | Dependency |", "|---|---|---|"]
    for name, version in crates:
        kind = "Direct" if name in direct else "Transitive"
        rows.append(f"| [{name}](https://crates.io/crates/{name}/{version}) | {version} | {kind} |")
    return crates, "\n".join(rows)


def audit(crates, native):
    subprocess.run(["cargo", "audit"], cwd=agent, check=True)
    labels = [f"{name} {version}" for name, version in crates] + [name for name, _ in native]
    queries = [{"package": {"ecosystem": "crates.io", "name": n}, "version": v} for n, v in crates]
    queries.extend({"commit": rev} for _, rev in native)
    request = urllib.request.Request("https://api.osv.dev/v1/querybatch",
        data=json.dumps({"queries": queries}).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=45) as response:
        results = json.load(response)["results"]
    if len(results) != len(queries) or any("next_page_token" in row or "error" in row for row in results):
        sys.exit("Incomplete OSV results")
    print(f"OSV checked {len(crates)} Rust packages and {len(native)} upstream commits")
    findings = [(name, v["id"]) for name, row in zip(labels, results) for v in row.get("vulns", [])]
    for name, advisory in findings:
        print(name, "https://osv.dev/vulnerability/" + advisory)
    if findings:
        sys.exit("Review every OSV match against the linked upstream notices")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="refresh the generated Rust table")
    parser.add_argument("--audit", action="store_true", help="run RustSec and query OSV over HTTPS")
    args = parser.parse_args()
    crates, table = inventory()
    text = report.read_text()
    head, sep, _ = text.partition("<!-- cargo-lock -->\n")
    native = re.findall(r"(?m)^\| ([^|]+?) \| [^|]+ \| `([0-9a-f]{40})` \|", head)
    if not sep or len(native) != 19:
        sys.exit("Review the native inventory and its commit identifiers")
    sources = "".join(p.read_text() for p in [agent / "cargo.sh", root / "Native/Telarmux/tools/ghostty.sh"])
    for name, rev in native:
        if name in {"Ghostty", "SQLite"} and f"rev={rev}\n" not in sources:
            sys.exit(f"Review {name} pin")
    expected = head + sep + table + "\n"
    if args.write:
        report.write_text(expected)
    elif expected != text:
        sys.exit("Stale crate inventory. Run python3 scripts/dependencies.py --write")
    print(f"Inventory covers {len(crates)} locked crates and {len(native)} Git revisions")
    if args.audit:
        audit(crates, native)


if __name__ == "__main__":
    main()
