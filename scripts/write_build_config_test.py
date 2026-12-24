#!/usr/bin/env python3
"""Regression tests for non-secret Android build configuration."""
from __future__ import annotations
import json, os, subprocess, sys, tempfile, unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("write_build_config.py")

class WriteBuildConfigTests(unittest.TestCase):
    def test_ai_credentials_never_enter_generated_defines(self) -> None:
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
                "SIMORGH_AI_PROXY_URL": "https://gateway.example.test/v1/chat/completions",
                "SIMORGH_AI_PROXY_MODEL": "simorgh-educational",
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
            self.assertEqual(
                config["SIMORGH_AI_PROXY_URL"],
                "https://gateway.example.test/v1/chat/completions",
            )
            self.assertEqual(config["SIMORGH_AI_PROXY_MODEL"], "simorgh-educational")
            serialized = json.dumps(config)
            for forbidden in (
                "AI_API_KEY", "DEEPSEEK_API_KEY", "AI_API_ENDPOINT",
                "DEEPSEEK_API_ENDPOINT", "AI_MODEL", "DEEPSEEK_MODEL",
                "canary-ai-secret", "canary-deepseek-secret",
            ):
                self.assertNotIn(forbidden, serialized)

if __name__ == "__main__":
    unittest.main()
