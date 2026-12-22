import tempfile
import unittest
import zipfile
from pathlib import Path

from check_apk_ai_secrets import scan_apk


class ApkAiSecretScanTests(unittest.TestCase):
    def _apk(self, content: bytes) -> Path:
        temp = tempfile.NamedTemporaryFile(suffix=".apk", delete=False)
        temp.close()
        path = Path(temp.name)
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("classes.dex", content)
        self.addCleanup(path.unlink, missing_ok=True)
        return path

    def test_clean_apk_passes(self) -> None:
        self.assertEqual(scan_apk(self._apk(b"ordinary compiled app")), [])

    def test_legacy_build_marker_is_detected_in_dex(self) -> None:
        findings = scan_apk(self._apk(b"prefix AI_API_KEY suffix"))
        self.assertTrue(any("AI_API_KEY" in item for item in findings))

    def test_custom_canary_is_detected(self) -> None:
        findings = scan_apk(
            self._apk(b"compiled canary-value"),
            (b"canary-value",),
        )
        self.assertTrue(any("custom canary #1" in item for item in findings))
        self.assertFalse(any("canary-value" in item for item in findings))

    def test_invalid_archive_fails_closed(self) -> None:
        with tempfile.NamedTemporaryFile(suffix=".apk") as temp:
            temp.write(b"not an apk")
            temp.flush()
            with self.assertRaises(ValueError):
                scan_apk(Path(temp.name))

    def test_empty_file_fails_closed(self) -> None:
        with tempfile.NamedTemporaryFile(suffix=".apk") as temp:
            with self.assertRaises(ValueError):
                scan_apk(Path(temp.name))


if __name__ == "__main__":
    unittest.main()
