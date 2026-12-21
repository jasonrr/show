#!/usr/bin/env bash
# install.sh in scratch homes, with stand-ins for every command it calls. Nothing outside the scratch folder changes.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/show-install.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT
tmp="$(cd -P "$tmp" && pwd)"
for name in SHOW_DIR HERDR_APP_HOME ${!GIT_@}; do unset "$name"; done # GIT_DIR of a git hook would redirect the test repository
fail() { echo "FAIL $*" >&2; exit 1; }

# A checkout of its own, with a space in its path: links must not depend on where this test runs.
checkout="$tmp/a checkout"
mkdir -p "$checkout"
cp -R "$here/install.sh" "$here/herdr" "$here/openmausbot" "$here/show" "$checkout/"
forge="$tmp/forge"
mkdir -p "$forge/.claude-plugin" "$forge/herdr/mods/forge-show" "$forge/openmausbot/forge-show"
echo '{ "name": "forge" }' >"$forge/.claude-plugin/plugin.json"

# Stand-ins log each call. hc knows the terminals named in $HOME/terminals; fail-<command> makes a command fail.
bin="$tmp/bin"; bare="$tmp/bare"
mkdir "$bin" "$bare"
for cmd in claude omp pi herdr-app hc; do
  cat >"$bin/$cmd" <<'EOF'
#!/bin/bash
cmd="${0##*/}"
echo "$cmd $*" >>"$HOME/log"
if [ "$cmd $1" = "hc kill" ]; then grep -qx "$2" "$HOME/terminals" 2>/dev/null; exit; fi
if [ "$cmd $1" = "hc get" ]; then echo '{"error":{"kind":"not_found"}}' >&2; exit 1; fi
if [ "$cmd $2 $3" = "omp list --json" ]; then cat "$HOME/omp-list" 2>/dev/null; exit 0; fi
[ ! -e "$HOME/fail-$cmd" ]
EOF
  chmod +x "$bin/$cmd"
done
ln -s "$(command -v node)" "$bin/node"
ln -s "$(command -v node)" "$bare/node"

new_home() { HOME="$tmp/$1"; export HOME; mkdir -p "$HOME"; : >"$HOME/log"; }
# show.mjs puts the folders it knows before PATH; SHOW_PATH_FIRST keeps the stand-ins first.
install() { out="$(PATH="${path:-$bin}:/usr/bin:/bin" SHOW_PATH_FIRST="$bin" /bin/bash "$checkout/install.sh" "$@" 2>&1)" || { status=$?; return "$status"; }; }
logged() { grep -Fqx -- "$1" "$HOME/log" || fail "$name: not called: $1
$(cat "$HOME/log")"; }
not_logged() { ! grep -Fq -- "$1" "$HOME/log" || fail "$name: called: $1"; }
linked() { [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ] || fail "$name: $1 does not link to $2: $out"; }
said() { [[ "$out" = *"$1"* ]] || fail "$name: no '$1' in: $out"; }

name='fresh install'
new_home "my home"
install || fail "$name: $out"
logged 'claude plugin marketplace add jasonrr/show'
logged 'claude plugin install show@show'
logged 'omp plugin marketplace add jasonrr/show'
logged 'omp plugin install show@show'
logged 'pi install git:github.com/jasonrr/show'
linked "$HOME/.config/herdr-app/mods/show" "$checkout/herdr/mods/show"
[ -f "$HOME/.config/herdr-app/mods/show/main.js" ] || fail "$name: the mod link is broken"
[ ! -e "$HOME/.claude/skills" ] || fail "$name: linked the bot skill unasked"
[ ! -e "$HOME/.cache/show" ] || fail "$name: made the data folder unasked"
not_logged 'hc run'
echo "ok $name"

name='run again'
printf '{"marketplace": [{"id": "show@show"}]}' >"$HOME/omp-list"
: >"$HOME/log"
install || fail "$name: $out"
said 'already linked'
not_logged 'omp plugin install'
not_logged 'omp plugin marketplace add'
[ "$(ls -A "$HOME/.config/herdr-app/mods")" = show ] || fail "$name: left something beside the mod"
echo "ok $name"

name='no agents, no Herdr'
new_home bare-home
path="$bare" install || fail "$name: $out"
[ ! -s "$HOME/log" ] || fail "$name: $(cat "$HOME/log")"
said 'Herdr desktop app is not installed'
[ ! -e "$HOME/.config" ] || fail "$name: made $HOME/.config"
echo "ok $name"

name='a failed plugin install'
new_home failing
touch "$HOME/fail-claude"
status=0; install || true
[ "$status" = 1 ] || fail "$name: exit $status"
said 'failed: claude plugin install show@show'
logged 'pi install git:github.com/jasonrr/show'
linked "$HOME/.config/herdr-app/mods/show" "$checkout/herdr/mods/show"
echo "ok $name"

name='--watch'
new_home watching
install --watch || fail "$name: $out"
[ -f "$HOME/.cache/show/watch-on" ] || fail "$name: no watch-on"
said 'show watcher started'
grep -Fq "hc run --bg --json --no-notify --rm --outlive-parent --name show-watch node $checkout/show/show.mjs watch " "$HOME/log" || fail "$name: $(cat "$HOME/log")"
echo "ok $name"

name='--openmausbot'
new_home bot
mkdir -p "$HOME/.claude/skills/show"
echo mine >"$HOME/.claude/skills/show/keep.txt"
install --openmausbot || fail "$name: $out"
linked "$HOME/.claude/skills/show" "$checkout/openmausbot/show"
[ "$(ls -A "$HOME/.claude/skills")" = show ] || fail "$name: a backup in skills/ loads as a second skill"
[ "$(cat "$HOME"/.claude/show-skill.bak-*/keep.txt)" = mine ] || fail "$name: the real folder was lost"
echo "ok $name"

name='move from forge'
new_home moving
app="$HOME/.config/herdr-app"
mkdir -p "$app/mods" "$HOME/.claude/skills" "$HOME/.cache/forge/show"
ln -s "$forge/herdr/mods/forge-show" "$app/mods/forge-show"
ln -s "$forge/openmausbot/forge-show" "$HOME/.claude/skills/forge-show"
echo kept >"$HOME/.cache/forge/show/t1-x.json"
touch "$HOME/.cache/forge/show/watch-on"
echo forge-show-watch >"$HOME/terminals"
rmdir "$forge/herdr/mods/forge-show" # forge deletes its copy: the old link dangles
install || fail "$name: $out"
[ "$(ls -A "$app/mods")" = show ] || fail "$name: mods: $(ls -A "$app/mods")"
[ "$(ls -A "$HOME/.claude/skills")" = show ] || fail "$name: skills: $(ls -A "$HOME/.claude/skills")"
[ "$(cat "$HOME/.cache/show/t1-x.json")" = kept ] && [ ! -e "$HOME/.cache/forge/show" ] || fail "$name: data folder"
logged 'hc kill forge-show-watch'
said 'stopped the old watcher'
said 'show watcher started' # it was on, so the new one takes over
: >"$HOME/terminals"
install || fail "$name again: $out"
[[ "$out" != *'old watcher'* ]] || fail "$name again: $out"
echo "ok $name"

name='move from forge with both data folders'
new_home both
mkdir -p "$HOME/.cache/forge/show" "$HOME/.cache/show"
touch "$HOME/.cache/forge/show/watch-on"
echo forge-show-watch >"$HOME/terminals"
install || fail "$name: $out"
[ -f "$HOME/.cache/show/watch-on" ] && [ -d "$HOME/.cache/forge/show" ] || fail "$name: the watcher that was on is lost: $out"
said 'show watcher started'
echo "ok $name"

name='what is not a forge link stays'
new_home foreign
app="$HOME/.config/herdr-app"
mkdir -p "$app/mods" "$HOME/.claude/skills/forge-show" "$HOME/.cache/forge/show" "$HOME/.cache/show" "$tmp/other/herdr/mods/forge-show"
ln -s "$tmp/other/herdr/mods/forge-show" "$app/mods/forge-show"
echo mine >"$HOME/.claude/skills/forge-show/keep.txt"
touch "$HOME/.cache/forge/show/watch-on"
install || fail "$name: $out"
linked "$app/mods/forge-show" "$tmp/other/herdr/mods/forge-show"
[ "$(cat "$HOME/.claude/skills/forge-show/keep.txt")" = mine ] || fail "$name: the real folder changed"
[ ! -e "$HOME/.claude/skills/show" ] || fail "$name: linked the bot skill unasked"
[ -f "$HOME/.cache/forge/show/watch-on" ] && [ ! -e "$HOME/.cache/show/watch-on" ] || fail "$name: a data folder changed"
said 'left alone'
said 'run install.sh --watch'
echo "ok $name"

name='a data folder that cannot move'
new_home stuck
mkdir -p "$HOME/.cache/forge/show"
touch "$HOME/.cache/forge/show/watch-on"
echo forge-show-watch >"$HOME/terminals"
chmod 555 "$HOME/.cache/forge"
if [ -w "$HOME/.cache/forge" ]; then echo "skip $name: this user can write anywhere"; else
  status=0; install || true
  chmod 755 "$HOME/.cache/forge"
  [ "$status" = 1 ] && [ -d "$HOME/.cache/forge/show" ] || fail "$name: exit $status: $out"
  said 'could not move'
  logged 'claude plugin install show@show'
  [ ! -e "$HOME/.cache/show" ] || fail "$name: made a new folder, so no later run would move the old one"
  : >"$HOME/terminals"
  install || fail "$name again: $out"
  [ -f "$HOME/.cache/show/watch-on" ] && [ ! -e "$HOME/.cache/forge/show" ] || fail "$name again: not moved: $out"
  said 'show watcher started'
  echo "ok $name"
fi

name='a linked worktree'
new_home worktree-home
repo="$tmp/repo"
cp -R "$checkout" "$repo"
git -C "$repo" init -q
git -C "$repo" add .
git -C "$repo" -c user.name=test -c user.email=test@example.com commit -qm initial
git -C "$repo" worktree add -q -b test "$tmp/worktree"
main="$checkout"; checkout="$tmp/worktree"
install --openmausbot || fail "$name: $out"
checkout="$main"
linked "$HOME/.config/herdr-app/mods/show" "$repo/herdr/mods/show"
linked "$HOME/.claude/skills/show" "$repo/openmausbot/show"
echo "ok $name"

name='an unknown option'
new_home usage
status=0; install --into x || true
[ "$status" = 2 ] && [ ! -s "$HOME/log" ] || fail "$name: exit $status"
echo "ok $name"
