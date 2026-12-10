#!/usr/bin/env bash
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$REPO/dist/media}" && cd "${1:-$REPO/dist/media}" && pwd)"
export THEME=doom COLS="${COLS:-150}" ROWS="${ROWS:-42}" PANE="${PANE:-60}"
for tool in vhs ttyd ffmpeg tmux python3; do
  command -v "$tool" >/dev/null || {
    echo "missing: $tool" >&2
    exit 2
  }
done

export CELL_W=9 CELL_H=18 PAD=10

env WIDTH="$PANE" OUT="$OUT" bash -c '
  set -euo pipefail
  source "$0/tests/e2e/lib.sh"
  start_thurbox
  wait_for "F1" "thurbox did not start" 150
  tmux -L "$SCREEN" set -g status off && tmux -L "$SCREEN" set -g window-size latest
  tmux -L "$SCREEN" set -as terminal-features "*:RGB"
  sleep 1
  tape() {
    cat <<TAPE
Output "$ROOT/$1.gif"
Set Shell bash
Set FontSize 14
Set Width $((COLS * CELL_W + 2 * PAD))
Set Height $((ROWS * CELL_H + 2 * PAD))
Set Padding $PAD
Set WindowBar ""
Hide
Type "TMUX_TMPDIR=$TMUX_TMPDIR tmux -L $SCREEN attach -t tbx"
Enter
Sleep 3s
Show
Sleep 500ms
TAPE
  }
  { tape before && echo "Screenshot \"$OUT/before.png\""; } >"$ROOT/before.tape"
  vhs "$ROOT/before.tape" >/dev/null
  send F7
  wait_for "Today [0-9]" "the pane drew no totals" 150
  sleep 2
  {
    tape views
    cat <<TAPE
Screenshot "$ROOT/1-detailed.png"
Type "v"
Sleep 1500ms
Screenshot "$ROOT/2-kinds.png"
Type "p"
Sleep 1500ms
Screenshot "$ROOT/3-today.png"
Type "p"
Sleep 1500ms
Screenshot "$ROOT/4-7d.png"
Type "p"
Sleep 1500ms
Screenshot "$ROOT/5-30d.png"
Type "p"
Sleep 1s
Type "v"
Sleep 1500ms
Screenshot "$ROOT/6-simple.png"
TAPE
  } >"$ROOT/views.tape"
  vhs "$ROOT/views.tape" >/dev/null
  cp "$ROOT/1-detailed.png" "$OUT/after.png"
  left="$(capture | python3 -c "
import sys
line = next(l for l in sys.stdin.read().split(\"\n\") if \"Contributions\" in l and \"━\" in l)
print(max(line.rfind(c, 0, line.index(\"Contributions\")) for c in \"┏╭┌\"))
")"
  cols="$(tmux -L "$SCREEN" display -p -t tbx "#{window_width}")"
  read -r x w h < <(python3 -c "
cell = ($COLS * $CELL_W) / $cols
print(int($PAD + $left * cell - 6), int($PANE * cell + 12), $ROWS * $CELL_H + 2 * $PAD)
")
  for shot in "$ROOT"/[0-9]-*.png; do
    ffmpeg -loglevel error -y -i "$shot" -vf "crop=$w:$h:$x:0" "$OUT/view-$(basename "$shot" | cut -d- -f2-)"
  done
  log "wrote the frames"
' "$REPO"

HOLD=3
FADE=0.4
STEPS=(
  "detailed|The detailed view"
  "kinds|v → the kinds view, 12 months"
  "today|p → today"
  "7d|p → 7 days"
  "30d|p → 30 days"
  "simple|v → the simple view"
)
inputs=()
filters=""
for i in "${!STEPS[@]}"; do
  inputs+=(-loop 1 -t "$HOLD" -i "$OUT/view-${STEPS[i]%%|*}.png")
  filters+="[$i]fps=8,pad=iw:ih+44:0:44:color=0x1a080a,"
  filters+="drawtext=font=monospace:fontsize=22:fontcolor=0xffb86c:x=14:y=10:text='${STEPS[i]#*|}'[s$i];"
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
