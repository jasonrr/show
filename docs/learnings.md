# Learnings

## own-repository (PR #2, 2026-12-21)

- `omp plugin marketplace add` and `omp plugin install` exit 1 when the plugin is already there; claude and pi exit 0 → ask `omp plugin list --json` before a second install.
- `install.sh` moves the old data folder only when the new one is absent → a step that makes the new folder after a failed move stops every later move.
- `show.mjs` puts `/opt/homebrew/bin` and `~/.local/bin` before the PATH it was given → a test that calls it needs `SHOW_PATH_FIRST`, or it can reach the real `hc`.
