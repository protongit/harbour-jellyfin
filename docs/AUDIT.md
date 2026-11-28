# Audit — 0.5.1

Scope: full pass over the QML/C++ code after the 0.5.0 regression report
("videos do not play"), plus a general improvement review.

## Root cause of the playback regression (fixed)

0.5.0 moved the video pipeline into a QML **singleton** (`Playback`) to show
it on the cover. Two problems:

1. A QML singleton is instantiated outside the window's context: `jf`
   (context property) is `null` inside it — runtime showed
   `Cannot call method 'setDisplayBlanking' of null`. Stream URLs were
   therefore never built.
2. A `MediaPlayer` owned by a singleton, played before the page's
   `VideoOutput` existed, never leaves `LoadingMedia` (GStreamer preroll
   waits for a sink). Verified on device: `vstatus=2`, `pos=0` forever,
   `droidvdec ... codec signaled EOS`.

Fix: the `MediaPlayer`/`VideoOutput` live again in `PlayerPage` (the 0.4.0
architecture that worked). The cover gets a **C++ state bridge**:
`jf.videoTitle/videoState/videoActive/videoPosition/videoDuration/
videoHasNext/videoHasPrevious` plus `requestVideoToggle/Next/Previous/Stop`
signals handled by the player page while it is alive.

## Other fixes in 0.5.1

- **Stall watchdog**: if playback has not started after 12 s, the player
  shows an actionable message instead of an endless spinner.
- **Tracks button icon**: `icon-m-settings` does not exist in the Sailfish
  theme (the button rendered empty); switched to `icon-m-menu`.
- **Shutdown crash noise**: `Component.onDestruction` called
  `jf.reportStopped` after the context property was gone; guarded.
- **Audio resume race**: `playAudioQueue()` + immediate `seekAudio()` lost
  the position on unloaded media; new `playAudioQueueAt(items, index, ticks)`
  applies the server-side start position when the media is loaded.
- **Direct playback setting**: when the server cannot transcode/remux (or
  the remuxed stream is rejected by the device decoder), the original file
  can be streamed (`/Videos/{id}/stream?static=true`) with client-side
  resume/seek.
- **Cover time format** handles videos longer than an hour.

## Known limitations (documented, not regressions)

- Subtitle overlay supports SRT only (no VTT/ASS, no styling); the demo
  server has no subtitle streams, so it is verified at API level only.
- Audio transcoding uses `/Audio/{id}/stream.mp3`; the `/universal`
  endpoint requires header auth that GStreamer's HTTP source cannot send.
- The MediaTek hardware decoder (droidvdec) can fail on some containers;
  the player offers "Retry with transcoding" and the direct-play setting.
- The access token is stored in the sandboxed settings file (Sailfish
  Secrets not used yet); documented in SECURITY.md/PRIVACY.md.
- No offline downloads, no multi-server profiles, no playback speed,
  no subtitle styling.

## 0.6.0: Android-style playback negotiation

The Jellyfin Android client does not build stream URLs by itself; it calls
`PlaybackInfo` with a DeviceProfile and lets the server choose DirectPlay /
DirectStream / Transcode, returning the session id and (for transcoding) an
HLS URL. The Sailfish client now does the same:

- `DeviceProfile`: MP4/H.264/AAC direct play, HLS (TS, H.264/AAC) transcode,
  external SRT/VTT subtitles.
- Request: `EnableDirectPlay`, `EnableDirectStream`, `EnableTranscoding`,
  `AllowVideoStreamCopy`, `StartTimeTicks` (resume), `AudioStreamIndex`.
- `PlaySessionId` reported to `/Sessions/Playing` **before** opening the
  stream; HLS sub-playlists and segments require that active session.
- Fallback chain: DirectPlay → (stall/error) → HLS transcode.
- Compatibility: `h264-profile=high` rewritten to `main` in transcoder URLs
  for the MediaTek decoder; the demo server's High-profile stream stalled
  while the Baseline transcode of another title played (`pos` advancing,
  status `Buffered`).

Measurements on the demo server while validating (curl):

| Item | method | first segment |
| ---- | ------ | ------------- |
| mpeg4/mp3 title (transcode) | HLS | 7.8 s (under load) |
| h264 title forced transcode | HLS | 32.5 s (server saturated) |

Playlist and segments validate 200; the stall watchdog now tolerates slow
transcoders instead of failing hard.

## Improvement backlog (ordered by value)

1. Next-up countdown ("playing in 10s") using the existing auto-advance.
2. Subtitle styling (size/background) and VTT support.
3. Per-library "recently added" rows and richer home sections.
4. Cast/crew page with photos (People endpoint).
5. Playback speed control and audio-only mode for video.
6. Sailfish Secrets storage for the token.
7. Offline downloads (large, needs Media permission and storage UI).
