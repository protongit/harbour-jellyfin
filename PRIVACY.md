# Privacy

Jellyfin for Sailfish is a client for **your own** Jellyfin server.

## What the app talks to

- Only the server address you enter on the sign-in page.
- No analytics, no telemetry, no ads, no third-party services.

## What is stored on the device

Inside the app's private sandboxed directory
(`~/.local/share/org.hensip/harbour-jellyfin/`):

- `settings.ini`: server URL, user name, user id, the session access token,
  a random device id (used in the Jellyfin client identification header) and
  the forced-transcoding preference.

The access token is equivalent to a logged-in session on your server. It is
kept in plain text inside the sandbox (readable only by the app and root);
signing out from Settings removes it.

## What is sent to the server

- Sign-in: user name and password (once, to obtain the token).
- Normal API requests: browsing, search, images, media streams.
- Playback reports: item id, position and pause state, so "Continue
  watching" stays in sync across your devices.

Media streams and images are fetched directly from your server; nothing is
proxied through any other host.

## Permissions

The app declares only `Internet` in its sailjail profile. It does not access
contacts, location, microphone, camera or the file system outside its own
data directory.