# Security Policy

## Supported versions
Only the latest commit on `main` is supported.

## Reporting a vulnerability
Please **do not** open a public issue. Use GitHub's
[private vulnerability reporting](https://github.com/neohzhi/dusttrail/security/advisories/new).
Expect an initial response within 7 days.

Relevant areas: LAN multiplayer (`scripts/net.gd` - packet validation, server
discovery, remote input trust) and loading of save/settings files (`profile.gd`, `settings.gd`).
