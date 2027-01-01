#!/usr/bin/env python3
"""Print the newest published version in CloudronVersions.json, or nothing if there is none."""
import json

from promote import VERSIONS, semver

versions = json.loads(VERSIONS.read_text())["versions"]
published = [v for v, e in versions.items() if e.get("publishState") == "published"]
if published:
    print(max(published, key=semver))
