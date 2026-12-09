#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() {
  printf '\033[1;31mFAIL:\033[0m %s\n' "$*" >&2
  if [ -n "${SCREEN:-}" ]; then
    printf '%s\n' '--- last frame ---' >&2
    capture >&2 || true
  fi
  exit 1
}

bin() {
  local dir="$1" name="$2"
  if [ -n "$dir" ]; then echo "$dir/$name"; else command -v "$name"; fi
}

THURBOX="$(bin "${THURBOX_BIN:-}" thurbox)" || die "thurbox not found"
THURBOX_CLI="$(bin "${THURBOX_BIN:-}" thurbox-cli)" || die "thurbox-cli not found"
FLEET="$(bin "${FLEET_BIN:-}" fleet)" || die "fleet not found"
RUNTIME_MUX="$(bin "${FLEET_BIN:-}" runtime-mux)" || die "runtime-mux not found"
for tool in tmux python3 git; do command -v "$tool" >/dev/null || die "$tool not found"; done

ROOT="$(mktemp -d "${TMPDIR:-/tmp}/contributions-e2e.XXXXXX")"
export HOME="$ROOT/home" XDG_CONFIG_HOME="$ROOT/home/.config" XDG_DATA_HOME="$ROOT/home/.local/share"
export XDG_STATE_HOME="$ROOT/home/.local/state" XDG_CACHE_HOME="$ROOT/home/.cache"
export TMUX_TMPDIR="$ROOT/tmux" THURBOX_SOCKET="contributions-e2e"
unset THURBOX_CONFIG_DIR THURBOX_DATA_DIR THURBOX_UI_DIR FLEET_CONFIG TMUX THURBOX_CONTRIBUTIONS_CONFIG
unset FLEET_SIGNAL_FILE FLEET_EVENT_FILE FLEET_HARNESS FLEET_HARNESS_DIR FLEET_ASSET_DIR
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME" "$TMUX_TMPDIR"

FAKES="$ROOT/fakes"
export FAKE_FORGE="$ROOT/forge"
mkdir -p "$FAKES"
ln -s "$HERE/tests/fakes/forge" "$FAKES/gh"
ln -s "$HERE/tests/fakes/forge" "$FAKES/glab"
ln -s "$FLEET" "$FAKES/fleet"
ln -s "$RUNTIME_MUX" "$FAKES/runtime-mux"
TOOLS="$ROOT/tools"
mkdir -p "$TOOLS"
IFS=: read -ra DIRS <<<"$PATH"
for dir in "${DIRS[@]}"; do
  for tool in "$dir"/*; do
    name="${tool##*/}"
    case "$name" in gh | glab) continue ;; esac
    [ -x "$tool" ] && [ ! -e "$TOOLS/$name" ] && ln -s "$tool" "$TOOLS/$name"
  done
done
export PATH="$FAKES:$TOOLS"
python3 "$HERE/tests/e2e/mock.py" "$FAKE_FORGE" "$XDG_CONFIG_HOME/thurbox-contributions/config.toml"
SCREEN=""

stop_all() {
  [ -n "${UP_PID:-}" ] && kill "$UP_PID" >/dev/null 2>&1 || true
  [ -n "$SCREEN" ] && tmux -L "$SCREEN" kill-server >/dev/null 2>&1 || true
  tmux -L "$THURBOX_SOCKET" kill-server >/dev/null 2>&1 || true
  for sock in "$TMUX_TMPDIR"/tmux-*/*; do
    [ -S "$sock" ] && tmux -S "$sock" kill-server >/dev/null 2>&1 || true
  done
  [ -n "${UP_PID:-}" ] && wait "$UP_PID" 2>/dev/null || true
  if [ -n "${KEEP:-}" ]; then echo "sandbox kept at $ROOT"; else rm -rf "$ROOT"; fi
}
trap stop_all EXIT INT TERM

capture() { tmux -L "$SCREEN" capture-pane -p -t tbx; }
shot() {
  [ -n "${SHOTS:-}" ] || return 0
  mkdir -p "$SHOTS"
  tmux -L "$SCREEN" capture-pane -e -p -t tbx >"$SHOTS/$1.ans"
}
send() { tmux -L "$SCREEN" send-keys -t tbx "$@"; }
wait_for() {
  local pattern="$1" what="$2" tries="${3:-75}"
  for _ in $(seq "$tries"); do
    if capture | grep -Eq -- "$pattern"; then return 0; fi
    sleep 0.2
  done
  die "$what"
}
never() { if capture | grep -Eq -- "$1"; then die "$2"; fi; }

pane() {
  capture | python3 -c '
import sys
lines = sys.stdin.read().split("\n")
top = next((i for i, l in enumerate(lines) if "Contributions" in l), None)
if top is None:
    sys.exit("no Contributions pane")
line = lines[top]
left = max(line.rfind(c, 0, line.index("Contributions")) for c in "┏╭┌")
right = min(i for i in (line.find(c, line.index("Contributions")) for c in "┓╮┐") if i >= 0)
for row in lines[top:]:
    print(row[left : right + 1].rstrip())
    if row[left : left + 1] in "┗╰└" and row[left : left + 1].strip():
        break
'
}

add_column() {
  python3 - "$1" "$HERE/layout/column.snippet" "${2:-}" <<'PY'
import sys
path, snippet, width = sys.argv[1:]
text = open(path).read()
anchor = '    children[#children + 1] = { axis = "horizontal", children = columns }'
if anchor not in text:
    sys.exit("no columns row in " + path)
lines = open(snippet).read()
if width:
    lines = lines.replace("pct = 34, min = 30, max = 59", f"pct = 100, min = {width}, max = {width}")
block = "".join("    " + line if line.strip() else line for line in lines.splitlines(True))
open(path, "w").write(text.replace(anchor, block + anchor, 1))
PY
}

start_thurbox() {
  "$FLEET" init >/dev/null
  export FLEET_CONFIG="$XDG_CONFIG_HOME/fleet/config.toml"
  "$FLEET" up >"$ROOT/up.log" 2>&1 &
  UP_PID=$!
  UI_DIR="$("$THURBOX_CLI" mod dir --text | sed -n 1p)"
  case "$UI_DIR" in "$ROOT"/*) ;; *) die "interface '$UI_DIR' is outside the sandbox" ;; esac
  "$THURBOX_CLI" mod new seed >/dev/null
  rm -f "$UI_DIR"/mods/*_seed.lua
  if [ -n "${INSTALL_SRC:-}" ]; then
    "$THURBOX_CLI" mod install --text "$INSTALL_SRC" >"$ROOT/install.txt" 2>&1 ||
      die "mod install failed: $(cat "$ROOT/install.txt")"
  else
    ln -sfn "$HERE" "$UI_DIR/thurbox-contributions"
    printf '\n[[mod]]\nsrc = "git+file://%s"\nfile = "thurbox-contributions/plugins/85_contributions.lua"\n' \
      "$HERE" >>"$UI_DIR/mods.toml"
  fi
  add_column "$UI_DIR/layout.lua" "${WIDTH:-}"
  "$THURBOX_CLI" mod check --text >"$ROOT/check.txt" 2>&1 || die "mod check failed: $(cat "$ROOT/check.txt")"
  grep -q 'contributions' "$ROOT/check.txt" || die "mod check did not load the pane: $(cat "$ROOT/check.txt")"
  python3 -I "$UI_DIR/thurbox-contributions/bin/contributions" refresh full ||
    die "the helper could not refresh from the fake forges"
  if [ -n "${THEME:-}" ]; then
    mkdir -p "$XDG_CONFIG_HOME/thurbox"
    printf '{"theme": "%s"}\n' "$THEME" >"$XDG_CONFIG_HOME/thurbox/interface.json"
  fi
  SCREEN="contributions-pane"
  tmux -L "$SCREEN" new-session -d -s tbx -x "${COLS:-200}" -y "${ROWS:-50}" \
    "env -u DISPLAY -u WAYLAND_DISPLAY PATH='$PATH' FLEET_CONFIG='$FLEET_CONFIG' FAKE_FORGE='$FAKE_FORGE' '$THURBOX'"
}
