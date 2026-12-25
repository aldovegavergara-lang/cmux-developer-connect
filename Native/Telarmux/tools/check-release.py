"""Check the actual release tree, including compiled dependencies, before packaging."""
import os
from pathlib import Path
import sys


# Match SDK symbols, library paths and exporter configuration. Ghostty fonts
# include glyphs named after developer tools, so bare product names misfire.
INSTRUMENTATION = (
    b"sentry_init", b"sentry_options_new", b"sentrysdk", b"sentry.framework",
    b"ingest.sentry.io", b"posthogsdk", b"posthog.framework", b"i.posthog.com",
    b"opentelemetrysdk", b"opentelemetry.framework", b"otel_exporter_",
    b"crashlytics.framework", b"crashpad_handler", b"datadogcore.framework",
)


def check(root):
    # Do not print the matching bytes, which may contain private identifiers.
    markers = [b"/Users/", b"/home/", b"/var/folders/"]
    if Path.home() != Path("/"):
        markers.append(os.fsencode(Path.home()) + b"/")
    markers += [path.decode().encode("utf-16le") for path in markers]
    for directory, dirs, files in os.walk(root, onerror=fail):
        for name in dirs + files:
            path = Path(directory, name)
            if any(part in os.fsencode(name).lower() for part in INSTRUMENTATION):
                raise ValueError("Unexpected instrumentation in release tree")
            if path.is_symlink():
                if path == root / "Applications" and os.readlink(path) == "/Applications":
                    continue
                raise ValueError("Unexpected symbolic link")
            if name.startswith(".") or name in {"layout.json", "terminal.conf", "auth.json"} or (
                name.endswith((".log", ".sqlite", ".sqlite3", ".db", "-wal", "-shm", ".jsonl"))
            ):
                raise ValueError("Unexpected local state or hidden file")
            if path.is_file():
                data = path.read_bytes()
                if any(marker in data for marker in markers):
                    raise ValueError("Local path embedded in a release file")
                data = data.lower()
                if any(part in data for part in INSTRUMENTATION):
                    raise ValueError("Unexpected instrumentation in release file")
                del data


def fail(error):
    raise ValueError("Could not inspect a release directory") from error


if __name__ == "__main__":
    root = Path(sys.argv[1]).resolve(strict=True)
    if not root.is_dir():
        sys.exit("Expected a release directory")
    try:
        check(root)
    except ValueError as error:
        sys.exit(str(error))
    print("PASS release path, local-state and instrumentation checks")
