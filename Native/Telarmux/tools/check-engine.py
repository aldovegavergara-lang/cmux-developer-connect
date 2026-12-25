"""Check the unstripped static archive before dead stripping can hide dependencies."""
from pathlib import Path
import subprocess
import sys

archive = Path(sys.argv[1]) / "libghostty-internal.a"
exports = subprocess.check_output(["nm", "-gjU", archive], text=True).splitlines()
if "_ghostty_surface_new" not in exports:
    sys.exit("Missing Ghostty engine symbols")
excluded = ("_png_", "_FT_", "_hb_", "_glslang_", "_spvc_", "_zlibVersion", "_inflate")
found = sorted(prefix for prefix in excluded if any(s.startswith(prefix) for s in exports))
if found:
    sys.exit("Unexpected native dependency symbols " + ", ".join(found))
