#!/usr/bin/env python3
"""Pick the testing version that is ready to publish.

Usage: scripts/promote.py [soak-days]

Prints the newest version in CloudronVersions.json whose publishState is
"testing", that has been in testing for at least soak-days (default 2), and
that is newer than every published version. Prints nothing if there is none.
Fluxer releases several times a day, so older testing versions are simply
passed over: installs move straight to the newest one that has soaked.
"""
import json
import sys
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

VERSIONS = Path(__file__).resolve().parent.parent / "CloudronVersions.json"


def semver(v: str) -> tuple[int, ...]:
    return tuple(int(x) for x in v.split("."))


def main() -> None:
    soak = timedelta(days=float(sys.argv[1]) if len(sys.argv) > 1 else 2)
    versions = json.loads(VERSIONS.read_text())["versions"]
    now = datetime.now(timezone.utc)

    published = [v for v, e in versions.items() if e.get("publishState") == "published"]
    floor = max(map(semver, published), default=(0,))

    ready = []
    for v, entry in versions.items():
        if entry.get("publishState") != "testing" or semver(v) <= floor:
            continue
        # The Cloudron CLI writes dates like "Sun, 13 Dec 2026 21:08:54 GMT".
        created = parsedate_to_datetime(entry["creationDate"])
        if now - created >= soak:
            ready.append(v)

    if ready:
        print(max(ready, key=semver))


if __name__ == "__main__":
    main()
