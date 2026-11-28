# Changelog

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