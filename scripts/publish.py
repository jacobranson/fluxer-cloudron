#!/usr/bin/env python3
"""Mark a testing version in CloudronVersions.json as published.

Usage: scripts/publish.py <package-version>

Edits the file directly because `cloudron versions update` also replaces the
version's manifest with the current CloudronManifest.json, which by now usually
belongs to a newer version.
"""
import json
import sys
from datetime import datetime, timezone
from email.utils import format_datetime
from pathlib import Path

VERSIONS = Path(__file__).resolve().parent.parent / "CloudronVersions.json"


def main() -> None:
    version = sys.argv[1]
    root = json.loads(VERSIONS.read_text())
    entry = root["versions"].get(version)
    if entry is None:
        sys.exit(f"{version} is not in {VERSIONS.name}")
    if entry.get("publishState") != "testing":
        sys.exit(f"{version} is {entry.get('publishState')}, not testing")

    entry["publishState"] = "published"
    entry["ts"] = format_datetime(datetime.now(timezone.utc), usegmt=True)
    # Same formatting as the Cloudron CLI, to keep diffs small.
    VERSIONS.write_text(json.dumps(root, indent=4, ensure_ascii=False))


if __name__ == "__main__":
    main()
