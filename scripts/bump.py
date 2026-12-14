#!/usr/bin/env python3
"""Point the package at a new Fluxer release.

Usage: scripts/bump.py <upstream-version>

Updates the Dockerfile's base image tag, the manifest's upstreamVersion and
version (next minor), and adds a CHANGELOG.md entry. Prints the new package
version, or nothing if the package already uses that release.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "CloudronManifest.json"
DOCKERFILE = ROOT / "Dockerfile"
CHANGELOG = ROOT / "CHANGELOG.md"
FROM_RE = re.compile(r"^FROM ghcr\.io/fluxerapp/fluxer:(\S+)$", re.M)


def main() -> None:
    upstream = sys.argv[1]
    if not re.fullmatch(r"\d{4}\.\d+\.\d+", upstream):
        sys.exit(f"not a Fluxer version: {upstream}")

    manifest = json.loads(MANIFEST.read_text())
    if manifest["upstreamVersion"] == upstream:
        return

    major, minor, _patch = (int(x) for x in manifest["version"].split("."))
    version = f"{major}.{minor + 1}.0"

    dockerfile = DOCKERFILE.read_text()
    if not FROM_RE.search(dockerfile):
        sys.exit("Dockerfile has no FROM ghcr.io/fluxerapp/fluxer:<tag> line")
    DOCKERFILE.write_text(FROM_RE.sub(f"FROM ghcr.io/fluxerapp/fluxer:{upstream}", dockerfile))

    manifest["version"] = version
    manifest["upstreamVersion"] = upstream
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")

    entry = f"[{version}]\n* Update Fluxer to {upstream}\n\n"
    CHANGELOG.write_text(entry + CHANGELOG.read_text())

    print(version)


if __name__ == "__main__":
    main()
