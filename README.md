# Jellyfin for Sailfish OS

Native [Jellyfin](https://jellyfin.org) media server client for Sailfish OS,
built with Qt 5.6 / QML and the Silica UI toolkit.

## Features

- Sign in to any Jellyfin server (username + password); the session token is
  stored locally and restored on launch.
- Browse libraries: movies, shows (series → seasons → episodes), music
  (artists → albums → tracks), playlists and collections, with poster art.
- "Continue watching" row with playback progress.
- "Recently added" row with the latest items across all libraries.
- Item details: overview, year, runtime, genres, watched state.
- Video playback using the same negotiation as the Jellyfin Android client:
  `PlaybackInfo` + DeviceProfile (MP4/H.264/AAC direct play, HLS H.264/AAC
  transcode), server-side resume (`StartTimeTicks`), automatic fallback to
  HLS if direct playback stalls, and an interactive stall watchdog.
- Audio track and subtitle selection (SRT overlay) in the player.
- Full screen video mode: landscape lock with all controls hidden; tap the
  video to bring the controls back.
- English and Spanish UI, following the system locale.
- Audio playback (direct stream or forced MP3 transcoding) with album art.
- Background audio: the session lives in the backend, keeps playing across
  pages and while covered; the cover card shows the track and has a
  play/pause cover action.
- Background video too: the cover shows the current video with progress
  and play/pause + next/stop cover actions.
- Play queues with next/previous episode or track (seasons, albums,
  playlists) and configurable auto-advance at end of media.
- One-tap "Retry with transcoding" when direct video playback fails.
- Playback progress reported back to the server (resume points stay in sync).
- Mark items watched / unwatched.
- Search across the whole catalogue.
- Silica cover card, pull-down menus, native ambience background (solid
  black while playing video).

## Screenshots

Taken on a Jolla Phone (Sailfish OS 5.2) against the public demo server:

| Home | Library |
| ---- | ------- |
| ![Home](screenshots/home.png) | ![Library](screenshots/library.png) |

| Video player | Audio (background session) |
| ------------ | -------------------------- |
| ![Player](screenshots/player.png) | ![Audio](screenshots/audio.png) |

The full screen toggle is the corner-bracket icon at the bottom right of
the player controls. Regenerate captures on an **unlocked** device (a locked
or blanked display renders black frames):

```bash
harbour-jellyfin --demo --screenshot=home.png --screenshot2=library.png \
    --screenshot3=player.png
harbour-jellyfin --demo --audio-shot=audio.png
```

The player capture opens the player without a media pipeline, because an
active GStreamer video sink blocks `grabWindow()` on Wayland.

## Requirements

- Sailfish OS 4.x / 5.x (built against the 5.1 SDK, aarch64).
- A reachable Jellyfin server (10.x or newer).

## Build

```bash
cd ~/Proyectos/SailfishOS/harbour-jellyfin
DOCKER_HOST=unix:///var/run/docker.sock ~/SailfishOS/bin/sfdk \
  -c target=SailfishOS-5.1.0.11-aarch64 build
```

The RPM lands in `RPMS/`.

## Install on the device

```bash
scp RPMS/harbour-jellyfin-*.aarch64.rpm defaultuser@<device>:/home/defaultuser/
ssh -t defaultuser@<device> 'devel-su pkcon install-local -y /home/defaultuser/harbour-jellyfin-*.rpm'
```

## Testing

Headless checks (run inside the SDK build engine, `sfdk build-shell`):

```bash
# QML syntax/import check of every page and component
harbour-jellyfin --qmlcheck

# Live API check against a server
harbour-jellyfin --selftest https://demo.jellyfin.org/stable demo ""

# Runtime UI check: logs in, navigates home -> library -> item detail and
# dumps the live object tree (texts, model counts). No GL needed.
harbour-jellyfin --demo --uidump
```

Pixel screenshots need a real GL context, i.e. the device (or an EGL
capable headless setup):

```bash
harbour-jellyfin --demo --screenshot=/tmp/home.png --screenshot2=/tmp/library.png
```

When running the binary outside the installed tree, recreate the layout
`<dir>/bin/harbour-jellyfin` + `<dir>/share/harbour-jellyfin/qml/` so
`SailfishApp::pathTo()` resolves the QML sources.

## Privacy

The app talks only to the Jellyfin server you configure. The access token is
kept in the app's private data directory (`~/.local/share/org.hensip/harbour-jellyfin/`
inside the sandbox). No analytics, no third-party services.

## License

MIT — see [LICENSE](LICENSE).

## Other documents

- [PRIVACY.md](PRIVACY.md) — what is stored and sent where.
- [SECURITY.md](SECURITY.md) — reporting vulnerabilities.
- [CONTRIBUTING.md](CONTRIBUTING.md) — workflow and Qt 5.6/Silica constraints.
- [docs/VERIFICATION.md](docs/VERIFICATION.md) — how each release is tested.