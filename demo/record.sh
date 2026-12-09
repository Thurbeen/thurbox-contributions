#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$REPO/dist/media}" && cd "${1:-$REPO/dist/media}" && pwd)"
export THEME=doom COLS="${COLS:-170}" ROWS="${ROWS:-42}"
for tool in vhs ttyd ffmpeg tmux python3; do
  command -v "$tool" >/dev/null || {
    echo "missing: $tool" >&2
    exit 2
  }
done

shoot() {
  local name="$1" width="$2" show="$3" toggle="${4:-0}"
  env WIDTH="$width" SHOW="$show" TOGGLE="$toggle" NAME="$name" OUT="$OUT" bash -c '
    set -euo pipefail
    source "$0/tests/e2e/lib.sh"
    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    if [ "$SHOW" = 1 ]; then
      send F7
      wait_for "Today [0-9]" "the pane drew no totals" 150
    fi
    if [ "$TOGGLE" = 1 ]; then
      send v
      wait_for "12 months [0-9]" "v did not switch to the simple view"
    fi
    tmux -L "$SCREEN" set -g status off && tmux -L "$SCREEN" set -g window-size latest
    sleep 1
    tape="$ROOT/$NAME.tape"
    cat >"$tape" <<TAPE
Output "$ROOT/$NAME.gif"
Set Shell bash
Set FontSize 14
Set Width $((COLS * 9 + 20))
Set Height $((ROWS * 18 + 20))
Set Padding 10
Set WindowBar ""
Hide
Type "TMUX_TMPDIR=$TMUX_TMPDIR tmux -L $SCREEN attach -t tbx"
Enter
Sleep 3s
Show
Sleep 500ms
Screenshot "$OUT/$NAME.png"
TAPE
    vhs "$tape" >/dev/null
    log "wrote $OUT/$NAME.png"
  ' "$REPO"
}

shoot before "" 0
shoot after "" 1
shoot simple "" 1 1
shoot narrow 40 1
shoot wide 80 1

ffmpeg -loglevel error -y \
  -loop 1 -t 2.5 -i "$OUT/after.png" -loop 1 -t 2.5 -i "$OUT/simple.png" \
  -loop 1 -t 2.5 -i "$OUT/narrow.png" -loop 1 -t 2.5 -i "$OUT/wide.png" \
  -filter_complex "[0][1][2][3]concat=n=4:v=1:a=0,fps=2,scale=1100:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=64[p];[b][p]paletteuse=dither=none" \
  -loop 0 "$OUT/demo.gif"
echo "wrote $OUT"
