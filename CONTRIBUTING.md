# Contributing

1. Fork and branch from `main` (`feat/...`, `fix/...`).
2. Install Godot 4.3 stable (not committed; see README). Open `project.godot`.
3. Follow GDScript style: `pip install gdtoolkit` then `gdlint scripts` and `gdformat scripts`.
4. Use [Conventional Commits](https://www.conventionalcommits.org) (`feat:`, `fix:`, `docs:`).
5. Open a PR; CI must pass and the PR needs review.

Rules: never commit engine binaries, `.godot/`, export presets, or secrets.
Large assets: keep `.glb`/audio optimised; files over 25 MB are rejected by CI.
The `art_src/` Python scripts generate models; regenerate `.glb` files rather than hand-editing.
