"""Regression checks for the same scanner used by the build and disk image."""
import plistlib
import runpy
import tempfile
import unittest
from pathlib import Path

scanner = runpy.run_path(str(Path(__file__).with_name("check-release.py")))
check = scanner["check"]


class ReleaseTests(unittest.TestCase):
    def test_reject_instrumentation(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for marker in (b"_sentry_init", b"PostHogSDK", b"OTEL_EXPORTER_OTLP_ENDPOINT",
                           b"Sentry.framework/Sentry", b"ingest.sentry.io", b"OpenTelemetrySDK"):
                with self.subTest(marker=marker), self.assertRaisesRegex(ValueError, "instrumentation"):
                    (root / "executable").write_bytes(b"\x00" + marker + b"\x00")
                    check(root)

    def test_reject_other_sqlite_sources(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            exe = root / "Contents/MacOS/telar"
            exe.parent.mkdir(parents=True)
            exe.write_bytes(b"older sqlite")
            with self.assertRaisesRegex(ValueError, "SQLite"):
                check(root)

    def test_allow_font_glyph_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "font").write_bytes(b"dev-sentry\0dev-opentelemetry\0md-google_analytics")
            check(root)

    def test_private_artifacts(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("Profile.KEY", "client.pem", "identity.P12", "a.provisionprofile",
                         "AUTH.JSON", "layout.JSON", "memory.db-journal", "memory.SQLITE3-WAL",
                         "database.sqlite-journal", "client.mobileprovision", "data.PFX"):
                path = root / name
                path.touch()
                with self.subTest(name=name), self.assertRaises(ValueError):
                    check(root)
                path.unlink()

    def test_distribution_identity(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp)
            info = app / "Contents/Info.plist"
            info.parent.mkdir()
            valid = dict(Profile="local", CFBundleIdentifier="cl.telarmux.local", TelarmuxBuild="release")
            for change in (dict(Profile="other"), dict(CFBundleIdentifier="example"),
                           dict(TelarmuxBuild="check"), dict(TelarmuxBuild="")):
                info.write_bytes(plistlib.dumps({**valid, **change}))
                with self.subTest(change=change), self.assertRaises(ValueError):
                    scanner["distribution"](app, "local")
            info.write_bytes(plistlib.dumps(valid))
            scanner["distribution"](app, "local")

    def test_release_symlinks(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Applications").symlink_to("/Applications")
            check(root)
            (root / "other").symlink_to(root / "missing")
            with self.assertRaises(ValueError):
                check(root)

    def test_reject_user_state(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "memory.sqlite").touch()
            with self.assertRaises(ValueError):
                check(root)


if __name__ == "__main__":
    unittest.main()
