# Verification (0.6.3)

Published repository: <https://github.com/protongit/harbour-jellyfin>
(public, branch `main`, tags `v0.1.0`…`v0.3.0`).

All checks below were run against the real build products, not mocks.
Target: `SailfishOS-5.1.0.11-aarch64` (and `i486` for headless runtime checks),
SDK build engine via `sfdk build-shell`. Live server: `https://demo.jellyfin.org/stable`
(Jellyfin 12.4.0, user `demo`, empty password).

## 1. Build

```
$ sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
Wrote: .../RPMS/harbour-jellyfin-0.3.0-1.aarch64.rpm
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
$ sfdk -c target=SailfishOS-5.1.0.11-aarch64 check -s harbour RPMS/harbour-jellyfin-0.3.0-1.aarch64.rpm
...
Validation succeeded: .../harbour-jellyfin-0.3.0-1.aarch64.rpm
```

Sandboxing, RPATH, architecture and vendor checks: PASSED.

## On-device verification (Jolla Phone, Sailfish OS 5.2, aarch64)

The binary and QML tree were copied to `~/jf-test/` (no root needed) and run
over SSH against the live demo server:

```
$ ~/jf-test/bin/harbour-jellyfin --selftest https://demo.jellyfin.org/stable demo ""
LOGIN OK user=demo server=Stable Demo version=12.4.0
...
SELFTEST PASSED

$ ~/jf-test/bin/harbour-jellyfin --demo --uidump
...
FULLSCREEN before=0 orient=15 after=1 orient=2 exited=0
UIDUMP PASSED
```

Real pixel captures (Wayland GL on the device), saved in `screenshots/`:

- `screenshots/home.png` — home with Continue watching (progress bars),
  **Recently added** row with real posters, and the library list.
- `screenshots/library.png` — Shows library grid with poster art.

```
$ QT_QPA_PLATFORM=wayland ~/jf-test/bin/harbour-jellyfin --demo \
    --screenshot=.../home.png --screenshot2=.../library.png
Screenshot saved: .../home.png
Screenshot saved: .../library.png
```

Notes:

- mce lives on the **system** bus; `setDisplayBlanking()` was fixed accordingly
  (verified with `dbus-send --system ... get_display_status` → `"on"`).
- Windows launched over SSH without `invoker` are not managed like launcher
  apps: lipstick paints a plain accent band where the status bar goes and
  minimizes the window after a few seconds (hence short grab delays). The
  installed app launched from the grid does not have these artifacts.

## 0.2.2 additions

- Full screen toggle moved to the bottom control bar as a monochrome
  corner-bracket icon (`qml/images/fullscreen-{enter,exit}.png`), next to
  play/pause and the time label; the top bar keeps back + title only.
- `formatTime()` clamps unknown/negative durations (was showing `0-1:0-1`).
- Capture modes: `--player-shot=` (player without media pipeline),
  `--screenshot3=` (tour incl. player), display-blanking prevention during
  captures, retrying page pushes.
- On-device captures after ~03:40 were black because the phone **locked**
  (mce `get_display_status` = "off"); captures require an unlocked device.
  Verified good home/library captures earlier while unlocked; the player
  capture at 03:36 shows the bottom bar with play, time and the new
  full screen icon.

## 0.3.0 additions (verified on device)

```
FULLSCREEN before=0 orient=15 after=1 orient=2 exited=0
AUDIO playing pos=329 title=Bend
AUDIO paused=… active_after_stop=0
UIDUMP PASSED
```

- Global audio session really plays on the phone (GStreamer/pulseaudio),
  pauses and stops; playback reporting fires (`/Sessions/Playing`).
- Audio URL fix: `/Audio/universal` returns 401 with `api_key` query auth
  (header-only endpoint); `/Audio/{id}/stream?static=true&api_key=…` and
  `/Audio/{id}/stream.mp3?static=false&audioCodec=mp3&api_key=…` return 200
  (checked with curl) and play on device.
- Harbour validation passes with the new `Audio` sailjail permission.
- Pixel screenshots regenerated with the phone unlocked: `screenshots/`
  home, library, player (full screen icon in the bottom bar) and audio
  ("Now playing" with album art, real playback). `--audio-shot=` captures
  the audio page in a fresh window (early grabs are the reliable ones).

## 0.4.0 additions (verified on device)

- Spanish locale run (`LC_ALL=es_ES.UTF-8 --demo --uidump`) shows
  "Continuar viendo", "Añadido recientemente", "Reproducir", "Reanudar",
  "Reproducir álbum" and ends `UIDUMP PASSED`; English run unchanged.
- Watched state round-trip checked against the API with curl
  (`POST /Users/{id}/PlayedItems/{item}` → 200, `UserData.Played: true`).
- Remux stream URL (`AllowVideoStreamCopy=true&AllowAudioStreamCopy=false&
  audioCodec=aac`) and `StartTimeTicks` resume verified against the demo
  server (HTTP 200).

## 0.5.0 additions (verified on device)

```
FULLSCREEN before=0 orient=15 after=1 orient=2 exited=0
AUDIO playing pos=172 title=Bend
AUDIO next title=Thunderdays index=1
AUDIO paused=2 active_after_stop=0
UIDUMP PASSED
```

- Global video session + cover controls: cover binds to the `Playback`
  singleton (video) and `jf.audio*` (audio), with progress and two cover
  actions (play/pause, next/stop).
- Queue advance verified live: playing "Bend" then `nextAudio()` switches
  to "Thunderdays" (queue index 1).
- Auto-advance setting persisted in `settings.ini` (`autoAdvance`,
  default true), honoured by both sessions at EndOfMedia.

## 0.5.1 playback regression fix

- Root cause: the 0.5.0 QML singleton player had no access to the `jf`
  context (`null`) and its MediaPlayer was played without a VideoOutput
  attached, so the GStreamer pipeline never left LoadingMedia (device:
  `vstatus=2`, `pos=0`, `droidvdec codec signaled EOS`).
- Fix verified at QML level (`--qmlcheck`), API level (`--selftest`) and
  runtime navigation/queue level (`--uidump` PASSED).
- Stall watchdog verified on device: with a pipeline that cannot start,
  the player shows "The video is taking too long to start..." after 12 s
  instead of spinning forever.
- Note: windows launched over SSH are **not sandboxed**; the MediaTek
  hardware decoder needs the sailjail `Audio` binder rules, so video
  playback can only be fully validated with the installed app launched
  from the app grid.

## 0.6.0: Android-style PlaybackInfo + HLS

Client selftest against the demo server (aarch64 binary on the phone):

```
# MP4/H.264/AAC item
PLAYBACKINFO sid=a2ef... directPlay=1 directStream=1 transcoding=1 method=DirectPlay
# mpeg4/mp3 item (requires transcoding)
PLAYBACKINFO sid=40cf... directPlay=0 directStream=0 transcoding=1 method=HLS
HLSURL https://demo.jellyfin.org/stable/videos/788ae1cd.../master.m3u8?...
```

HLS playback on the device (fresh run, `--playtest-item`):

```
active=true state=1 pos=300 dur=721955 vstatus=4 method=Transcode hls=1
active=true state=1 pos=737 dur=721955 vstatus=4 method=Transcode hls=1
```

Server-side validation of the HLS chain (curl): PlaybackInfo 200 →
`/Sessions/Playing` 204 → master.m3u8 200 → media playlist with 241
segments → first segment 200 (242 KB). The demo server was saturated while
testing (first segment up to 32 s), which the player now tolerates with a
20 s non-destructive hint and auto-clears it when the position advances.

Full navigation/queue check on device: `UIDUMP PASSED` (including
`AUDIO next title=Thunderdays index=1`).

## 0.6.1: sustained playback on a controlled server

A local Jellyfin 10.10 container (host, unsaturated) with two generated
clips was used to prove both playback paths on the phone:

- `direct.mp4` (MP4/H.264/AAC, faststart) → DirectPlay:
  ```
  pos=1040 dur=30000 vstatus=6 method=DirectPlay
  pos=2368 dur=30000 vstatus=6 method=DirectPlay
  pos=6570 dur=30000 vstatus=6 method=DirectPlay
  pos=12480 dur=30000 vstatus=6 method=DirectPlay
  ```
- `transcode.mkv` (MKV/MPEG-4/MP3) → HLS transcode:
  ```
  pos=1530 dur=30025 vstatus=4 method=Transcode hls=1
  pos=4648 dur=30025 vstatus=6 method=Transcode hls=1
  pos=10704 dur=30025 vstatus=6 method=Transcode hls=1
  pos=18738 dur=30025 vstatus=6 method=Transcode hls=1
  pos=26754 dur=30025 vstatus=6 method=Transcode hls=1
  ```
- Same client binary, same API/login, `--playtest-server=... --playtest-item=...`.

Robustness added in 0.6.1: 8 s DirectPlay stall threshold, automatic
transcode retry, persisted `preferHls` after the first fallback, and the
"Always transcode (HLS)" setting.

## 0.6.2: seek, resume and full screen indicator (device evidence)

Local Jellyfin with 30 s clips, aarch64 binary on the phone:

- DirectPlay resume at 15 s (`--playtest-start=150000000`):
  ```
  pos=15391 dur=30000 vstatus=6 method=DirectPlay
  pos=17279 dur=30000 ...
  ```
- DirectPlay seek to 15 s (`--playtest-seek=15000`):
  ```
  PLAYTEST seeking to 15000 ms
  pos=16344 dur=30000 vstatus=6 method=DirectPlay
  ```
- HLS resume at 15 s:
  ```
  pos=15000 dur=30025 method=Transcode hls=1
  pos=16588 dur=30025 vstatus=6
  ```
- HLS seek to 15 s (earlier run): `pos=15692` after seeking.
- Full screen indicator (`--indicator-test`):
  ```
  INDICATOR fullScreen=1 before=1 after=0
  INDICATOR PASSED
  ```

## 0.6.3: dialog layout and cover artwork (device evidence)

- Tracks dialog geometry (`--dialog-test`):
  ```
  DIALOG headerBottom=206 contentTop=206 contentHeight=2066 ok=1
  DIALOG PASSED
  ```
  The content starts exactly below the header and scrolls (no overlap with
  Cancel/Apply).
- Cover card (`--cover-test`, real Silica cover window):
  ```
  COVER bridge active=1 cover=1 art=1
  COVER source=http://192.168.1.60:8096/Items/c541.../Images/Primary?maxWidth=400... visible=1 width=212
  COVER PASSED
  ```
  Audio playback uses the same artwork component with the album image.

## Pending: on-device install

The device is reachable over SSH, but installing needs root via `devel-su`
(developer-mode password), which only the user can type. `pkcon` as
`defaultuser` fails with "Failed to obtain authentication" over SSH.
The RPM is already copied to the device; run in your own terminal:

```bash
ssh -t defaultuser@192.168.1.39 \
  'devel-su pkcon install-local -y /home/defaultuser/harbour-jellyfin-0.3.0-1.aarch64.rpm'
```

Then open **Jellyfin** from the app grid. After that, the launcher-managed
window can be re-captured without the SSH artifacts.