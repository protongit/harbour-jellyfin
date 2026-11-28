# Security Policy

## Supported versions

| Version | Supported |
| ------- | --------- |
| 0.2.x   | yes       |
| < 0.2   | no        |

## Reporting a vulnerability

Please report security issues privately via GitHub security advisories
("Report a vulnerability" on the repository's Security tab), or by e-mail to
the maintainer listed in the git history. Do not open public issues for
security problems.

We aim to acknowledge reports within 7 days and to ship a fix or mitigation
in the next release.

## Scope notes

- The app stores the Jellyfin access token in its private sandboxed data
  directory (`~/.local/share/org.hensip/harbour-jellyfin/settings.ini`).
  The token grants the same access as the user's session on the configured
  server; it is never sent anywhere else.
- All traffic goes to the user-configured Jellyfin server only. Use HTTPS
  servers whenever possible; plain HTTP is accepted for local networks but
  sends credentials in clear text.
- The app requests only the `Internet` sailjail permission.