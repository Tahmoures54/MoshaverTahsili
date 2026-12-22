#!/usr/bin/env python3
"""Fail closed when legacy AI build credentials are embedded in an APK."""
from __future__ import annotations

import argparse
import sys
import zipfile
from pathlib import Path

LEGACY_MARKERS = (
    b"AI_API_KEY",
    b"DEEPSEEK_API_KEY",
    b"AI_API_ENDPOINT",
    b"DEEPSEEK_API_ENDPOINT",
    b"AI_MODEL",
    b"DEEPSEEK_MODEL",
)
DEFAULT_CANARIES = (
    b"canary-ai-secret",
    b"canary-deepseek-secret",
    b"canary-provider-key",
)


def scan_apk(path: Path, canaries: tuple[bytes, ...] = ()) -> list[str]:
    if not path.is_file() or path.stat().st_size == 0:
        raise ValueError("APK path is missing or empty.")
    findings: set[str] = set()
    needles = [
        (marker.decode("ascii"), marker)
        for marker in (*LEGACY_MARKERS, *DEFAULT_CANARIES)
    ]
    needles.extend(
        (f"custom canary #{index}", marker)
        for index, marker in enumerate(canaries, start=1)
    )
    try:
        with zipfile.ZipFile(path) as archive:
            bad = archive.testzip()
            if bad is not None:
                raise ValueError("APK archive CRC validation failed.")
            for entry in archive.infolist():
                if entry.is_dir():
                    continue
                with archive.open(entry) as stream:
                    data = stream.read()
                for label, needle in needles:
                    if needle in data:
                        findings.add(f"{entry.filename}: {label}")
        raw = path.read_bytes()
        for label, needle in needles:
            if needle in raw:
                findings.add(f"<apk-bytes>: {label}")
    except zipfile.BadZipFile as error:
        raise ValueError("Input is not a valid APK/ZIP archive.") from error
    return sorted(findings)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument(
        "--canary",
        action="append",
        default=[],
        help="Additional sensitive test marker; may be supplied more than once.",
    )
    args = parser.parse_args()
    canaries = tuple(value.encode("utf-8") for value in args.canary if value)
    try:
        findings = scan_apk(args.apk, canaries)
    except (OSError, ValueError) as error:
        print(f"APK secret scan failed: {error}", file=sys.stderr)
        return 2
    if findings:
        print("Forbidden AI build marker(s) found in APK:", file=sys.stderr)
        for finding in findings:
            print(f" - {finding}", file=sys.stderr)
        return 1
    print("APK AI credential scan: PASSED (no legacy markers or canaries found).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
