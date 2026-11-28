# Contributing

Thanks for considering a contribution!

## Workflow

1. Fork / branch from `main`.
2. Keep the Qt 5.6 / Silica constraints in mind (see README and
   `docs/VERIFICATION.md`): no Qt ≥ 5.8 APIs, no `Qt.callLater`, Silica
   control quirks, network on the main thread only.
3. Build and run the headless checks before submitting:

   ```bash
   sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
   sfdk -c target=SailfishOS-5.1.0.11-aarch64 build-shell sh -c './harbour-jellyfin --qmlcheck'
   sfdk -c target=SailfishOS-5.1.0.11-aarch64 build-shell sh -c './harbour-jellyfin --selftest <server> <user> <pass>'
   ```

   For UI changes also run `--demo --uidump` (i486 target) and, on a device,
   `--demo --screenshot=...` to eyeball the result.
4. Commit with a descriptive message; bump `Version` in
   `rpm/harbour-jellyfin.spec` and `kClientVersion` in
   `src/jellyfinclient.cpp` together, and add a CHANGELOG entry.
5. Open a pull request against `main`.

## Style

- QML: Silica controls, `Theme.*` colors/sizes, `qsTr()` for every user
  visible string (English source text).
- C++: Qt 5.6-compatible API only, async networking on the main thread,
  explicit `QSettings` path inside `AppDataLocation`.
- No new sailjail permissions without a discussion in the PR.

## Reporting bugs

Open a GitHub issue with: app version, Sailfish OS version, server version,
steps to reproduce, and the output of `--selftest` / `--uidump` if relevant.