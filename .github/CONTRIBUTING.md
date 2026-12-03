# Contributing

Contributions are **welcome** and will be fully **credited**.

We accept contributions via Pull Requests on [GitHub](https://github.com/casdr/thinksmart-view-kiosk).

## Testing a change

Push your checkout to a running display, without building and flashing a new image:

```sh
scripts/04-update.sh <device>
```

Changes to `scripts/lib/stage-*.sh` or `packages.txt` need a new image (`scripts/02-prepare-image.sh`).

## Pull Requests

- **Document any change in behaviour**: keep `README.md` up to date.
- **Follow [SemVer v2.0.0](https://semver.org/)**: displays update from GitHub releases.
- **Create feature branches**: don't ask us to pull from your main branch.
- **One pull request per feature**: send several pull requests for several changes.
- **Label your pull request**: the release notes are drafted from the labels.
- **Keep personal data out**: no Wi-Fi keys, passwords, IP addresses or MAC addresses in
  commits, logs or screenshots.
