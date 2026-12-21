#!/usr/bin/env bash
# Installs the show tool from this checkout, wherever it is. Safe to run again.
#   (always)       the plugin for each of claude, omp and pi on the PATH, and the Herdr mod when the Herdr app is here
#   --watch        also show pages from other machines in local windows: for the machine you sit at
#   --openmausbot  also link the OpenMausBot skill into ~/.claude/skills/show
# Each run also moves an install that came from jasonrr/forge. It never deletes a real file or folder.
set -euo pipefail
usage() { echo "usage: install.sh [--watch] [--openmausbot]" >&2; exit 2; }
watch= bot= failed=
while [ $# -gt 0 ]; do
  case "$1" in
    --watch) watch=1 ;;
    --openmausbot) bot=1 ;;
    *) usage ;;
  esac
  shift
done
say() { echo "install: $*"; }
have() { command -v "$1" >/dev/null 2>&1; }

root="$(cd "$(dirname "$0")" && pwd)"
# A linked worktree can be deleted later, so links point at the main checkout when it has the same file.
stable="$root"
if common="$(for name in ${!GIT_@}; do unset "$name"; done; git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
  stable="${common%/.git}"
fi
from() { if [ -f "$stable/$1/$2" ]; then echo "$stable/$1"; else echo "$root/$1"; fi; } # <folder> <a file in it>

link() { # <source> <link path> <where a real folder of that name goes>: outside the loaded folder, or it loads twice
  [ -d "$1" ] || { failed=1; echo "install: $1 is missing; $2 not linked" >&2; return 0; }
  if [ -L "$2" ]; then
    if [ "$(readlink "$2")" = "$1" ]; then say "$2 already linked"; return 0; fi
    say "replacing the link $2 -> $(readlink "$2")"
    rm "$2"
  elif [ -e "$2" ]; then
    local kept="$3.bak-$(date +%Y%m%d%H%M%S)-$$"
    mv "$2" "$kept"
    say "moved $2 to $kept"
  fi
  mkdir -p "$(dirname "$2")"
  ln -s "$1" "$2"
  say "$2 -> $1"
}

# Removes the old link $1 when it points at $2 in a forge checkout; anything else there is left alone.
drop_forge_link() {
  local target
  if [ -L "$1" ]; then
    target="$(readlink "$1")"
    [[ "$target" = /* ]] || target="$(dirname "$1")/$target"
    target="${target%/}"
    if [[ "$target" = */"$2" ]] && grep -Eq '"name": *"forge"' "${target%"/$2"}/.claude-plugin/plugin.json" 2>/dev/null; then
      rm "$1"
      say "removed the old link $1"
      return 0
    fi
  fi
  if [ -L "$1" ] || [ -e "$1" ]; then say "$1 is not a link into a forge checkout that is still there; left alone"; fi
  return 1
}

app="${HERDR_APP_HOME:-$HOME/.config/herdr-app}"
data="${SHOW_DIR:-$HOME/.cache/show}"

# Move an install that came from forge.
drop_forge_link "$app/mods/forge-show" herdr/mods/forge-show || true
if drop_forge_link "$HOME/.claude/skills/forge-show" openmausbot/forge-show; then bot=1; fi # the skill was in use: link the new one
old="$HOME/.cache/forge/show"
if have hc && hc kill forge-show-watch >/dev/null 2>&1; then
  say "stopped the old watcher forge-show-watch"
  if [ -f "$old/watch-on" ]; then watch=1; fi # it was on and running: the new one takes over
fi
if [ -d "$old" ]; then
  if [ -e "$data" ] || [ -L "$data" ]; then
    say "$data exists, so $old stays where it is"
    if [ -f "$old/watch-on" ] && [ -z "$watch" ] && [ ! -f "$data/watch-on" ]; then say "the old watcher was on; run install.sh --watch to turn the new one on"; fi
  else
    mkdir -p "$(dirname "$data")"
    if mv "$old" "$data"; then
      say "moved $old to $data"
    else
      failed=1 watch= # no new folder now, or the next run would not move the old one
      echo "install: could not move $old; it stays where it is. Fix that, then run install.sh again" >&2
    fi
  fi
fi

try() { say "$*"; "$@" </dev/null || { failed=1; echo "install: failed: $*" >&2; }; }
if have claude; then
  claude plugin marketplace add jasonrr/show </dev/null || true # may fail when it is already there; the install reports a real problem
  try claude plugin install show@show
fi
if have omp; then
  listed="$(omp plugin list --json 2>/dev/null </dev/null || true)"
  if [[ "$listed" = *'"show@show"'* ]]; then # omp refuses to add or install twice
    say "omp already has show@show"
  else
    omp plugin marketplace add jasonrr/show </dev/null || true
    try omp plugin install show@show
  fi
fi
if have pi; then try pi install git:github.com/jasonrr/show; fi

if have herdr-app || [ -d "$app" ]; then
  link "$(from herdr/mods/show main.js)" "$app/mods/show" "$app/show-mod"
else
  say "the Herdr desktop app is not installed; its mod is skipped"
fi
if [ -n "$bot" ]; then link "$(from openmausbot/show SKILL.md)" "$HOME/.claude/skills/show" "$HOME/.claude/show-skill"; fi

# To turn the watcher off: rm ~/.cache/show/watch-on; hc kill show-watch
if [ -n "$watch" ]; then mkdir -p "$data"; touch "$data/watch-on"; fi
if [ -f "$data/watch-on" ]; then # also without --watch: the old watcher was stopped above
  if have node; then
    say "show watcher $(node "$(from show show.mjs)/show.mjs" watch --ensure || echo 'not started; the next session start tries again')"
  else
    say "node not found; the show watcher starts at the next session start"
  fi
fi
[ -z "$failed" ] || exit 1
