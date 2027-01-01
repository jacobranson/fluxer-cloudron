#!/usr/bin/env python3
"""Pick the testing version that is ready to publish.

Usage: scripts/promote.py [soak-days]

Prints the newest version in CloudronVersions.json whose publishState is
"testing", that has been in testing for at least soak-days (default 2), and
that is newer than every published version. Prints nothing if there is none.
Fluxer releases several times a day, so older testing versions are simply
passed over: installs move straight to the newest one that has soaked.

Versions listed in blocked-versions.txt are never picked.
"""
import json
import sys
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSIONS = ROOT / "CloudronVersions.json"
BLOCKED = ROOT / "blocked-versions.txt"


def semver(v: str) -> tuple[int, ...]:
    return tuple(int(x) for x in v.split("."))


def blocked_versions(known: dict) -> set[str]:
    lines = (line.split("#")[0].strip() for line in BLOCKED.read_text().splitlines())
    blocked = {line for line in lines if line}
    # A typo would otherwise let the version it was meant to block go out.
    if unknown := blocked - known.keys():
        sys.exit(f"{BLOCKED.name}: not in {VERSIONS.name}: {', '.join(sorted(unknown))}")
    return blocked


def main() -> None:
    soak = timedelta(days=float(sys.argv[1]) if len(sys.argv) > 1 else 2)
    versions = json.loads(VERSIONS.read_text())["versions"]
    blocked = blocked_versions(versions)
    now = datetime.now(timezone.utc)

    published = [v for v, e in versions.items() if e.get("publishState") == "published"]
    floor = max(map(semver, published), default=(0,))

    ready = []
    for v, entry in versions.items():
        if entry.get("publishState") != "testing" or semver(v) <= floor:
            continue
        if v in blocked:
            print(f"{v} is blocked; skipping it", file=sys.stderr)
            continue
        # The Cloudron CLI writes dates like "Sun, 13 Dec 2026 21:08:54 GMT".
        created = parsedate_to_datetime(entry["creationDate"])
        if now - created >= soak:
            ready.append(v)

    if ready:
        print(max(ready, key=semver))


if __name__ == "__main__":
    main()
