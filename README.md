# Fluxer for Cloudron

An unofficial [Cloudron](https://cloudron.io) package for [Fluxer](https://fluxer.com),
built on the official `ghcr.io/fluxerapp/fluxer` image. It is not made or supported by
Fluxer Platform AB or by Cloudron.

## Install

In your Cloudron dashboard, choose **Add custom app → Community apps** and enter:

```
https://github.com/jacobranson/fluxer-cloudron/blob/main/CloudronVersions.json
```

or from the command line:

```bash
cloudron install --versions-url https://github.com/jacobranson/fluxer-cloudron/blob/main/CloudronVersions.json
```

Requires Cloudron 10 or later, and about 3 GB of memory for the app.

## What the package sets up

| Fluxer needs        | Provided by                                                  |
|---------------------|--------------------------------------------------------------|
| Web server and TLS  | Cloudron's nginx; Fluxer runs in proxy mode on port 8080      |
| PostgreSQL          | `postgresql` addon (Fluxer's bundled database is not used)   |
| Uploads, search     | `/app/data`, included in Cloudron backups                     |
| Email               | `sendmail` addon                                              |
| Single sign-on      | `oidc` addon (optional): "Sign in with Cloudron"              |
| Voice and video     | LiveKit on 7881/tcp and 7882/udp, plus Cloudron's TURN server |

Any other [Fluxer setting](https://docs.fluxer.com/operator/settings/) can go in
`/app/data/cloudron.env` as `KEY=value` lines; it is read last, so it overrides the package.
It is plain text, not a shell script: `$` and spaces need no escaping, and quotes around a value
are optional. Lines that aren't Fluxer settings are ignored, with a note in the app's log.

After installing, open the app's Terminal and run `fluxerd setup-token` to get the token the
setup wizard asks for.

## How releases work

The **Release** workflow runs every Tuesday. If Fluxer has a newer release:

1. `scripts/bump.py` updates the base image tag and bumps the package's minor version.
2. The image is built for amd64 and `scripts/smoke-test.sh` starts it the way Cloudron would,
   both as a fresh install and as an update from the last published version.
3. If both tests pass, the image is pushed to `ghcr.io/jacobranson/fluxer-cloudron` and the
   version is published in `CloudronVersions.json`. Installs following the versions URL then
   update to it.

If it fails, nothing is published and it opens a GitHub issue, or comments on the one that's
already open. Pull requests run the same tests.

For an urgent update, run Release by hand from the Actions tab; it can also take a specific Fluxer
version. It refuses one older than the packaged version unless you tick the box to allow it,
because installs would be moved back to older software.

Only add published versions to `CloudronVersions.json`. Cloudron offers installs the next version
in the file whatever its state, and never installs a testing version automatically, so one testing
version holds up every update after it.

Never remove a version from the file either: installs still on it would no longer be offered any
updates.

If a release is bad, publish a fixed one if you can. To withdraw it instead, run
`cloudron versions revoke --version <version>`, then commit and push `CloudronVersions.json`.
Installs already on a revoked version keep running but are no longer offered updates.

For a package-only fix, edit the files, bump the patch version in `CloudronManifest.json`, add a
`CHANGELOG.md` entry and run the Release workflow; it releases any manifest version that is not
yet in `CloudronVersions.json`.

## License

Copyright (C) 2026 jacobranson. The packaging in this repository is licensed under the
GNU Affero General Public License v3.0 or later, matching Fluxer; see [LICENSE](LICENSE).
Fluxer itself is © Fluxer Platform AB, also under AGPL-3.0-or-later.
