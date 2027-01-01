#!/bin/bash
# Prints the newest Fluxer release, or the one already packaged if the newest has
# no amd64 image on ghcr.io yet.
set -euo pipefail
cd "$(dirname "$0")/.."

feed=$(curl -fsSL https://fluxer.dev/releases.json)
version=$(python3 -c 'import json,sys; print(json.load(sys.stdin)["latest"])' <<<"$feed")

if [[ ! "$version" =~ ^[0-9]{4}\.[0-9]+\.[0-9]+$ ]]; then
    echo "Unexpected version in release feed: $version" >&2
    exit 1
fi

# The feed can run ahead of the image. That sorts itself out, so wait for a later
# run; any other error is a real failure.
if ! platforms=$(docker buildx imagetools inspect "ghcr.io/fluxerapp/fluxer:${version}" 2>&1); then
    if [[ "$platforms" != *"not found"* ]]; then
        echo "$platforms" >&2
        exit 1
    fi
fi
if [[ "$platforms" != *"linux/amd64"* ]]; then
    echo "::warning::Fluxer ${version} has no amd64 image yet; staying on the packaged release" >&2
    version=$(python3 -c 'import json; print(json.load(open("CloudronManifest.json"))["upstreamVersion"])')
fi

echo "$version"
