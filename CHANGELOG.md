# Changelog

## 0.6.3

- Fixed the audio/subtitle dialog overlapping the Cancel/Apply buttons: the
  content now lives in a SilicaFlickable anchored below the DialogHeader and
  scrolls when needed.
- Cover card shows the artwork: the video poster or the album cover is
  displayed above the title/progress, so you can see what is playing when
  the app is in the background.
- Fix: leftover Playback singleton reference in the cover's audio branch.
- Test modes: `--dialog-test` (geometry check) and `--cover-test` (inspects
  the real cover window and its artwork).

## 0.6.2

- Seek and resume fixed: the player now loads the media, applies the start
  position and only then starts playback (no more starting from the
  beginning). Client-side seeking works for both DirectPlay and HLS; the
  slider jumps to the requested position.
- Full screen hides the Sailfish back-navigation glow (the top-left
  indicator) via `showNavigationIndicator`.
- Fix: leftover reference to the removed Playback singleton in the cover.
- Test harness: `--playtest-start`, `--playtest-seek`, `--indicator-test`.

## 0.6.1

- DirectPlay stall detection is faster and remembers the failure: a direct
  attempt that has not started after 8 s is retried via HLS, and the device
  then prefers HLS for subsequent playback (`preferHls`, persisted).
- New setting "Always transcode (HLS)" to force it manually or reset.
- Verified on a local, unloaded Jellyfin server with purpose-made clips:
  DirectPlay sustained 12.5 s and HLS transcode sustained 26.8 s of a 30 s
  clip (`pos` advancing, status Buffered) — evidence in docs/VERIFICATION.md.

## 0.6.0

- Playback now follows the Jellyfin Android client model: the app asks the
  server with `POST /Items/{id}/PlaybackInfo` and a Sailfish DeviceProfile
  (MP4/H.264/AAC direct play; HLS H.264/AAC transcode) and uses the
  server-provided session id and URLs instead of hand-built streams.
- HLS transcoding (GStreamer hlsdemux is present on Sailfish), with the
  playback session reported before opening the stream (required for HLS
  delivery).
- Automatic fallback: if direct playback stalls or errors, the player
  retries once through the transcoder without user intervention.
- H.264 profile compatibility: High-profile transcodes are requested as
  Main, which the MediaTek hardware decoder accepts reliably.
- Longer, non-destructive start watchdog (20 s): it only hints; playback
  starts as soon as the server produces the first segment, and the hint
  clears when the position advances.
- docs/AUDIT.md updated with the Android comparison and server findings.

## 0.5.1

- Fix: videos did not play. The 0.5.0 global QML singleton had no access
  to the `jf` context property and its MediaPlayer was detached from the
  page's VideoOutput; the pipeline only owns the video sink when it lives
  next to it. Back to a page-owned player, with a C++ state bridge so the
  cover still shows and controls video.
- Player: stall watchdog (12 s) with an actionable message.
- Settings: "Direct playback" (original file, no server transcoding) as a
  fallback when remuxing/transcoding fails.
- Fix: tracks button used a non-existent theme icon (`icon-m-settings`).
- Fix: shutdown QML TypeError when the context property was already gone.
- Fix: audio resume lost the start position (new `playAudioQueueAt`).
- Cover: time format supports videos longer than an hour.
- docs/AUDIT.md: findings and improvement backlog.

## 0.5.0

- Cover card shows what is playing (video or audio) with title, subtitle,
  progress bar and time, plus cover actions: play/pause and next (or stop
  when there is no next item).
- Global video session (QML singleton `Playback`): video keeps playing
  when the player page is closed or the app is covered.
- Play queues: next/previous episode or track from the player controls,
  with context from seasons, albums and playlists; automatic advance at
  end of media.
- Settings: new "Auto-advance" switch (persisted, on by default) to
  control automatic next episode/track playback.
- Player: stop button; prev/next buttons appear only when a queue exists.

## 0.4.0

- Watched state: reliable `played` property, "✓ Watched" indicator on the
  item page and watched badges on library posters and home rows; the
  pull-down menu now toggles Mark watched / Mark unwatched correctly.
- Audio during video playback: default stream is now an MP4 remux with
  video copy + AAC audio conversion (fixes silent playback with AC3/EAC3
  and other unsupported audio codecs); full H.264/AAC transcode remains
  as the forced option.
- Resume actually resumes: `StartTimeTicks` server-side offset, also used
  for seeking (slider reloads the stream at the requested position).
- Audio track and subtitle selection dialog in the player; SRT subtitles
  rendered as an outline overlay synced to playback position.
- Richer item pages: tagline, community/official rating, episode/track
  counts, director, cast, studio, premiere date and series status.
- Home posters shown complete (PreserveAspectFit); library grid uses the
  2:3 poster ratio.
- Playback error hint disappears once playback starts; the buffering
  spinner hides while playing (also with transcoding).
- Full screen icon redrawn with the visual weight of the theme icons.
- English and Spanish UI (Qt Linguist catalogues, system locale).

## 0.3.1

- Native on-device screenshots in the README (home, library, player with
  the bottom-bar full screen icon, audio now-playing).
- Capture modes: `--audio-shot=` and `--screenshot4=`; more tolerant grab
  retries for headless captures.

## 0.3.0

- Global audio session in the C++ backend: music keeps playing when the
  player page is closed or the app is covered; the cover shows the current
  track and offers a play/pause cover action.
- Audio streams switched from `/Audio/universal` (rejects `api_key` query
  auth, which GStreamer cannot header-authenticate) to `/Audio/{id}/stream`
  (direct) and `/Audio/{id}/stream.mp3` (forced transcoding).
- Video player: "Retry with transcoding" button on playback errors.
- Home page shows server/network errors instead of failing silently.
- `Audio` sailjail permission for background playback policy.
- Headless tests: audio stage in `--uidump` (play/pause/stop of the global
  session), pushes guarded against page-transition races.

## 0.2.2

- Restore the native Sailfish background: pages are transparent again so
  lipstick paints the ambience wallpaper; only the video player keeps a
  solid black background. Fixes the white flash during page transitions
  introduced by the opaque backgrounds in 0.2.1.
- Headless screenshot mode forces a solid background (`solidBackground`
  context property) so captures stay readable without an ambience.

## 0.2.1

- Fix: display blanking prevention now talks to mce on the **system** bus
  (it was silently failing on the session bus).
- Pages use an opaque theme background (solid dark look, readable regardless
  of ambience; black for the video player).
- Screenshot mode: retry grabs and shorter delays (SSH-launched windows get
  minimized by lipstick after a few seconds).

## 0.2.0

- Home: new "Recently added" row (server-wide latest items, poster art).
- Video player: full screen mode (landscape lock, all chrome hidden,
  tap to bring controls back, exit from the top bar).
- Settings shows the app version reported by the backend.

## 0.1.0

- Initial release.
- Server login with persistent session.
- Library browsing (movies, shows, music, playlists, collections).
- Continue watching row with progress.
- Item details with overview, genres, runtime and watched state.
- Video player with seek, resume and optional forced transcoding.
- Audio player with album art.
- Playback progress reporting to the server.
- Search, settings, sign out, Silica cover.