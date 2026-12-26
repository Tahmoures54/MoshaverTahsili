#!/usr/bin/env python3
"""Regression tests for non-secret Android build configuration."""
from __future__ import annotations
import json, os, subprocess, sys, tempfile, unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("write_build_config.py")

class WriteBuildConfigTests(unittest.TestCase):
    def test_hormouz_key_is_injected_from_ai_api_key_secret(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "config.json"
            environment = os.environ.copy()
            environment.update({
                "AI_API_KEY": "canary-ai-secret",
                "DEEPSEEK_API_KEY": "canary-deepseek-secret",
                "AI_API_ENDPOINT": "https://attacker.invalid",
                "AI_MODEL": "attacker-model",
                "BAZAAR_RSA_PUBLIC_KEY": "public-test-value",
                "BAZAAR_CATALOG_CONFIRMED": "true",
                "SIMORGH_HORMOUZ_MODEL": "deepseek-chat",
            })
            result = subprocess.run(
                [sys.executable, str(SCRIPT), str(output)],
                cwd=SCRIPT.parent.parent, env=environment,
                capture_output=True, text=True, check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            config = json.loads(output.read_text(encoding="utf-8"))
            self.assertEqual(config["APP_VERSION"], "1.1.3")
            self.assertEqual(config["BAZAAR_RSA_PUBLIC_KEY"], "public-test-value")
            self.assertEqual(config["SIMORGH_HORMOUZ_API_KEY"], "canary-ai-secret")
            self.assertEqual(config["SIMORGH_HORMOUZ_MODEL"], "deepseek-chat")
            serialized = json.dumps(config)
            self.assertNotIn("DEEPSEEK_API_KEY", serialized)
            self.assertNotIn("canary-deepseek-secret", serialized)
            self.assertNotIn("AI_API_KEY", serialized)

    def test_hormouz_key_rejects_internal_whitespace_without_leaking_it(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "config.json"
            environment = os.environ.copy()
            environment.update({
                "AI_API_KEY": "canary key",
                "SIMORGH_HORMOUZ_MODEL": "deepseek-chat",
            })
            result = subprocess.run(
                [sys.executable, str(SCRIPT), str(output)],
                cwd=SCRIPT.parent.parent, env=environment,
                capture_output=True, text=True, check=False,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse(output.exists())
            self.assertNotIn("canary key", result.stderr)

if __name__ == "__main__":
    unittest.main()
