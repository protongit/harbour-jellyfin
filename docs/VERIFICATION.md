# Verification (0.2.0)

All checks below were run against the real build products, not mocks.
Target: `SailfishOS-5.1.0.11-aarch64` (and `i486` for headless runtime checks),
SDK build engine via `sfdk build-shell`. Live server: `https://demo.jellyfin.org/stable`
(Jellyfin 12.4.0, user `demo`, empty password).

## 1. Build

```
$ sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
Wrote: .../RPMS/harbour-jellyfin-0.2.0-1.aarch64.rpm
```

## 2. QML check (every page/component compiled against Silica + QtMultimedia)

```
$ ./harbour-jellyfin --qmlcheck
OK harbour-jellyfin.qml
OK cover/CoverPage.qml
OK pages/AudioPlayerPage.qml
OK pages/HomePage.qml
OK pages/ItemPage.qml
OK pages/LibraryPage.qml
OK pages/LoginPage.qml
OK pages/PlayerPage.qml
OK pages/SearchPage.qml
OK pages/SettingsPage.qml
OK components/ItemRow.qml
OK components/PosterImage.qml
QML CHECK PASSED
```

## 3. Live API selftest (C++ client, aarch64 binary under qemu)

```
$ ./harbour-jellyfin --selftest https://demo.jellyfin.org/stable demo ""
LOGIN OK user=demo server=Stable Demo version=12.4.0
VIEWS 4
  Shows [tvshows]
  Movies [movies]
  Music [music]
  Playlists [playlists]
ITEMS total=11
  The Boy in the Plastic Bubble (1976)
  Caminandes: Gran Dillama (2013)
  Caminandes: Llama Drama (2013)
IMAGE https://demo.jellyfin.org/stable/Items/edb39341.../Images/Primary?maxWidth=320&quality=90&tag=...&api_key=...
VIDEO https://demo.jellyfin.org/stable/Videos/edb39341.../stream?static=true&api_key=...
AUDIO https://demo.jellyfin.org/stable/Audio/edb39341.../universal?UserId=...&MaxStreamingBitrate=320000&Container=mp3,aac,mp4&AudioCodec=aac,mp3&api_key=...
SELFTEST PASSED
```

## 4. Runtime UI navigation with live data (`--uidump`, i486, minimal platform)

Logs in, then navigates home → first library → first item, dumping the live
QML object tree (labels and model counts). Full log: [uidump.log](uidump.log).

```
UIDUMP home
  text: Stable Demo
  text: Continue watching
  count[QQuickListView]: 3
  text: Recently added
  count[QQuickListView]: 3
  text: Libraries
  count[QQuickRepeater]: 4
UIDUMP library
  count[SilicaGridView...]: 1
  text: Shows
UIDUMP item
  text: Pioneer One
  text: 2010 · 35 min
  text: Sci-Fi & Fantasy · War & Politics · Drama
  text: ✓ Watched
  text: Pioneer One is a 2010 American web series produced by Josh Bernhard an...
  text: Seasons
FULLSCREEN before=0 orient=15 after=1 orient=2 exited=0
UIDUMP PASSED
```

The `FULLSCREEN` line exercises the 0.2.0 full screen toggle on the live
player page: `fullScreen` false→true→false and `allowedOrientations`
15 (All) → 2 (Landscape) → back.

## 5. Harbour validation

```
$ sfdk -c target=SailfishOS-5.1.0.11-aarch64 check -s harbour RPMS/harbour-jellyfin-0.2.0-1.aarch64.rpm
...
Validation succeeded: .../harbour-jellyfin-0.2.0-1.aarch64.rpm
```

Sandboxing, RPATH, architecture and vendor checks: PASSED.

## Pending: on-device install

The test device (192.168.1.39) was powered off during this verification, so
the RPM has not been installed on hardware yet. Once it is reachable:

```bash
scp RPMS/harbour-jellyfin-0.2.0-1.aarch64.rpm defaultuser@192.168.1.39:/home/defaultuser/
ssh -t defaultuser@192.168.1.39 'devel-su pkcon install-local -y /home/defaultuser/harbour-jellyfin-0.2.0-1.aarch64.rpm'
```

Pixel screenshots (`--screenshot=...`) also require the device GL context;
the SDK engine has no GL-capable headless platform (Qt 5.6 has no software
scene graph backend).