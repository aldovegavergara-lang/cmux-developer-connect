"""Check the actual release tree, including compiled dependencies, before packaging."""
import os
import plistlib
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


PRIVATE_SUFFIXES = (
    ".log", ".sqlite", ".sqlite3", ".db", "-wal", "-shm", "-journal", ".jsonl",
    ".key", ".pem", ".p12", ".pfx", ".provisionprofile", ".mobileprovision",
)


def distribution(app, tag):
    with (app / "Contents/Info.plist").open("rb") as file:
        info = plistlib.load(file)
    if (tag.startswith("telarcheck") or info.get("Profile") != tag or
            info.get("CFBundleIdentifier") != "cl.telarmux." + tag or
            info.get("TelarmuxBuild") != "release"):
        raise ValueError("Expected a release build matching the requested profile")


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
            lower = name.casefold()
            if (lower.startswith(".") or lower in {"layout.json", "terminal.conf", "auth.json"}
                    or lower.endswith(PRIVATE_SUFFIXES)):
                raise ValueError("Unexpected local state or hidden file")
            if path.is_dir():
                continue
            if not path.is_file():
                raise ValueError("Unexpected special file")
            data = path.read_bytes()
            if any(marker in data for marker in markers):
                raise ValueError("Local path embedded in a release file")
            if path.parts[-3:] == ("Contents", "MacOS", "telar") and (
                b"a2fd5c54594b009f857200e6fb41e4d5e4823df7efeceadcd56d1b50f25da8fe" not in data
            ):
                raise ValueError("Unreviewed SQLite source in telar")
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
        if len(sys.argv) == 3:
            distribution(root, sys.argv[2])
        check(root)
    except ValueError as error:
        sys.exit(str(error))
    print("PASS release path, local-state and instrumentation checks")
