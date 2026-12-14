#!/bin/bash
# Prints the newest Fluxer release that has an amd64 image on ghcr.io.
set -euo pipefail

feed=$(curl -fsSL https://fluxer.dev/releases.json)
version=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["latest"])' <<<"$feed")

if [[ ! "$version" =~ ^[0-9]{4}\.[0-9]+\.[0-9]+$ ]]; then
    echo "Unexpected version in release feed: $version" >&2
    exit 1
fi

# The feed can run ahead of the image; only report releases we can build on.
platforms=$(docker buildx imagetools inspect "ghcr.io/fluxerapp/fluxer:${version}" 2>/dev/null || true)
if [[ "$platforms" != *"linux/amd64"* ]]; then
    echo "ghcr.io/fluxerapp/fluxer:${version} has no amd64 image yet" >&2
    exit 1
fi

echo "$version"
