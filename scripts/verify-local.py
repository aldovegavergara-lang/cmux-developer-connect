"""Offline Telarmux source checks. Run native builds and integration tests separately."""
import ast
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from urllib.parse import unquote

root = Path(__file__).resolve().parents[1]
app = root / "Native/Telarmux"


def run(*args, cwd=root):
    subprocess.run(args, cwd=cwd, check=True)


def main():
    for folder in (root / "scripts", app, root / "Native/AgentMemory/tests"):
        for script in folder.rglob("*.py"):
            ast.parse(script.read_text(), filename=str(script))
    run(sys.executable, "scripts/dependencies.py")
    for script in (root / "Native").rglob("*.sh"):
        run("bash", "-n", script)
    for doc in [*root.glob("*.md"), root / "llms.txt", *root.glob("docs/*.md"),
                *root.glob("Native/AgentMemory/*.md")]:
        for url in re.findall(r'\]\(([^)]+)\)', doc.read_text()):
            if url.startswith("https://"):
                continue
            target = (doc.parent / unquote(url.partition("#")[0])).resolve()
            if root not in target.parents or not target.exists():
                sys.exit(f"Broken local link in {doc.name}: {url}")
    with tempfile.TemporaryDirectory() as temp:
        run(sys.executable, "localize.py", temp, cwd=app)
    run(sys.executable, app / "check_guide.py")
    run(sys.executable, app / "tools/test_release.py")
    print("PASS source checks. Run native builds and integration tests separately.")


if __name__ == "__main__":
    main()
