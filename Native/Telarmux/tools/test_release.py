"""Regression checks for the same scanner used by the build and disk image."""
import runpy
import tempfile
import unittest
from pathlib import Path

check = runpy.run_path(str(Path(__file__).with_name("check-release.py")))["check"]


class ReleaseTests(unittest.TestCase):
    def test_reject_instrumentation(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for marker in (b"_sentry_init", b"PostHogSDK", b"OTEL_EXPORTER_OTLP_ENDPOINT",
                           b"Sentry.framework/Sentry", b"ingest.sentry.io", b"OpenTelemetrySDK"):
                with self.subTest(marker=marker), self.assertRaisesRegex(ValueError, "instrumentation"):
                    (root / "executable").write_bytes(b"\x00" + marker + b"\x00")
                    check(root)

    def test_allow_font_glyph_names(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "font").write_bytes(b"dev-sentry\0dev-opentelemetry\0md-google_analytics")
            check(root)

    def test_reject_user_state(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "memory.sqlite").touch()
            with self.assertRaises(ValueError):
                check(root)


if __name__ == "__main__":
    unittest.main()
