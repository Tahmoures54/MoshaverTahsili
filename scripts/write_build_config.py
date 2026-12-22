#!/usr/bin/env python3
"""Write non-secret Flutter build defines only.

AI credentials and provider endpoints/models are runtime user settings. They
must never be emitted as Dart compiler defines or included in an APK.
"""
from __future__ import annotations

import json
import os
import re
import sys
import tempfile
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: write_build_config.py <absolute-output-path>", file=sys.stderr)
        return 2

    output = Path(sys.argv[1]).expanduser()
    if not output.is_absolute() or any(part == ".." for part in output.parts):
        print("::error::Output path must be absolute and traversal-free.", file=sys.stderr)
        return 1

    root = Path.cwd().resolve()
    try:
        resolved_parent = output.parent.resolve(strict=False)
        if resolved_parent == root or root in resolved_parent.parents:
            raise ValueError("output must be outside repository")
        pubspec = (root / "pubspec.yaml").read_text(encoding="utf-8")
        matches = re.findall(
            r"^version:\s*([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([0-9]+)\s*$",
            pubspec,
            re.M,
        )
        if len(matches) != 1:
            raise ValueError("invalid pubspec version")
        version, build = matches[0]
        config = {
            "APP_VERSION": version,
            "APP_BUILD_NUMBER": build,
            "BAZAAR_RSA_PUBLIC_KEY": os.environ.get("BAZAAR_RSA_PUBLIC_KEY", "").strip(),
            "BAZAAR_CATALOG_CONFIRMED": os.environ.get("BAZAAR_CATALOG_CONFIRMED", "").strip().lower() in {"true", "1", "yes", "on"},
        }
        output.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        fd, temporary = tempfile.mkstemp(prefix=".app-build-config-", dir=output.parent, text=True)
        try:
            if os.name == "posix":
                os.fchmod(fd, 0o600)
            with os.fdopen(fd, "w", encoding="utf-8") as stream:
                json.dump(config, stream, separators=(",", ":"))
                stream.write("\n")
                stream.flush()
                os.fsync(stream.fileno())
            os.replace(temporary, output)
        finally:
            try:
                os.unlink(temporary)
            except FileNotFoundError:
                pass
        print("Non-secret build configuration prepared.")
        if not config["BAZAAR_RSA_PUBLIC_KEY"]:
            print("::warning::Bazaar RSA public key is not configured.")
        if not config["BAZAAR_CATALOG_CONFIRMED"]:
            print("::warning::Bazaar catalog has not been confirmed.")
        return 0
    except (OSError, ValueError):
        print("::error::Could not prepare non-secret build configuration.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
