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
  local name="$1" width="$2" show="$3" view="${4:-detailed}"
  env WIDTH="$width" SHOW="$show" VIEW_SHOT="$view" NAME="$name" OUT="$OUT" bash -c '
    set -euo pipefail
    source "$0/tests/e2e/lib.sh"
    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    if [ "$SHOW" = 1 ]; then
      send F7
      wait_for "Today [0-9]" "the pane drew no totals" 150
    fi
    if [ "$VIEW_SHOT" != detailed ]; then
      send v
      wait_for "Kinds · 12 months" "v did not switch to the kinds view"
    fi
    if [ "$VIEW_SHOT" = simple ]; then
      send v
      wait_for "less" "v did not switch to the simple view"
    fi
    tmux -L "$SCREEN" set -g status off && tmux -L "$SCREEN" set -g window-size latest
    tmux -L "$SCREEN" set -as terminal-features "*:RGB"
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
shoot kinds "" 1 kinds
shoot simple "" 1 simple
shoot narrow 40 1
shoot wide 80 1

HOLD=3.5
FADE=0.5
STEPS=(
  "narrow|Detailed view, column 40 wide"
  "after|Detailed view, default width"
  "wide|Detailed view, column 80 wide"
  "kinds|v switches to the kinds view: a spider graph of the mix"
  "simple|v again: the simple view"
)
inputs=()
filters=""
for i in "${!STEPS[@]}"; do
  inputs+=(-loop 1 -t "$HOLD" -i "$OUT/${STEPS[i]%%|*}.png")
  filters+="[$i]fps=8,scale=1100:-2:flags=lanczos,pad=iw:ih+40:0:40:color=0x1a080a,"
  filters+="drawtext=font=monospace:fontsize=22:fontcolor=0xffb86c:x=14:y=9:text='${STEPS[i]#*|}'[s$i];"
done
chain="[s0]"
for ((i = 1; i < ${#STEPS[@]}; i++)); do
  offset="$(python3 -c "print($i * ($HOLD - $FADE))")"
  filters+="${chain}[s$i]xfade=transition=wipeleft:duration=$FADE:offset=${offset}[x$i];"
  chain="[x$i]"
done
filters+="${chain}split[a][b];[a]palettegen=max_colors=128[p];[b][p]paletteuse=dither=none"
ffmpeg -loglevel error -y "${inputs[@]}" -filter_complex "$filters" -loop 0 "$OUT/demo.gif"
echo "wrote $OUT"
