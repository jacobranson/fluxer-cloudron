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

Everything is automated with GitHub Actions:

1. **Release** (daily): if Fluxer has a newer release, `scripts/bump.py` updates the
   base image tag and bumps the package's minor version. The image is built for amd64,
   started the way Cloudron would start it by `scripts/smoke-test.sh`, both as a fresh install
   and as an update from the last published version, pushed to
   `ghcr.io/jacobranson/fluxer-cloudron`, and added to `CloudronVersions.json` as **testing**.
2. **Promote** (weekly, on Tuesdays): `scripts/promote.py` picks the newest testing version
   that has been out for at least two days and marks it **published**. Installs following the
   versions URL then update to it. Fluxer releases several times a day, so in-between versions
   are skipped. For an urgent fix, run Promote by hand.

If either fails, it opens a GitHub issue, or comments on the one that's already open. Pull requests
run the same tests as Release.

Both workflows can be run by hand from the Actions tab: Release takes a specific Fluxer
version, Promote a shorter soak time. Release refuses a Fluxer version older than the packaged one
unless you tick the box to allow it, because installs would be moved back to older software.

To keep a bad testing version from being published, add it to `blocked-versions.txt` on `main`.
Later versions aren't blocked, so list each one that has the problem.

To withdraw a published release: `cloudron versions revoke --version <version>`, then commit and push
`CloudronVersions.json`. Installs that already updated keep running; Cloudron backed them up
before the update.

For a package-only fix, edit the files, bump the patch version in `CloudronManifest.json`, add a
`CHANGELOG.md` entry and run the Release workflow; it releases any manifest version that is not
yet in `CloudronVersions.json`.

## License

Copyright (C) 2026 jacobranson. The packaging in this repository is licensed under the
GNU Affero General Public License v3.0 or later, matching Fluxer; see [LICENSE](LICENSE).
Fluxer itself is © Fluxer Platform AB, also under AGPL-3.0-or-later.
