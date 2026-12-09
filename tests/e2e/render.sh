#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

render() {
  env WIDTH="$1" VIEW="$2" bash -c '
    set -euo pipefail
    source "$0/lib.sh"

    frame() { pane; }
    has() { frame | grep -Eq -- "$1"; }
    expect() {
      local view="$1" label
      if [ "$view" = detailed ]; then label="12 mo [0-9]"; else label="12 months 5,651"; fi
      for _ in $(seq 75); do has "$label" && break; sleep 0.2; done
      for want in "Today" "Week" "$label" "less" "more" "Updated" "▂ 1–9" "500\+" "Mo " "Su "; do
        has "$want" || die "no \"$want\" in the $view view at $WIDTH columns"
      done
      local detailed=("Streak" "Busiest" "All forges" "Last 7 days" "gh octocat" "~gh hubot" "~ estimate")
      [ "$WIDTH" -ge 60 ] && detailed+=("12-mo trend")
      for part in "${detailed[@]}"; do
        if [ "$view" = detailed ]; then
          has "$part" || die "no \"$part\" in the detailed view at $WIDTH columns"
        else
          has "$part" && die "\"$part\" is drawn in the simple view at $WIDTH columns"
        fi
      done
      has "needs the run capability" && die "the pane cannot run its helper"
      has " ! " && die "the pane shows an error at $WIDTH columns"
      width="$(frame | head -1 | python3 -c "import sys; print(len(sys.stdin.readline().rstrip(\"\n\")))")"
      [ "$width" = "$WIDTH" ] || die "the pane is $width wide, not $WIDTH"
      if [ -n "${SHOTS:-}" ]; then mkdir -p "$SHOTS"; frame >"$SHOTS/$view-$WIDTH.txt"; fi
      log "PASS ($view view, $WIDTH columns)"
    }

    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    send F7
    wait_for "Contributions" "F7 did not show the pane"
    wait_for "Today [0-9]" "the pane drew no totals" 150
    sleep 1
    other=simple
    [ "$VIEW" = simple ] && other=detailed
    expect "$VIEW"
    send v
    expect "$other"
    send v
    expect "$VIEW"
  ' "$HERE"
}

for width in ${WIDTHS:-40 60 80}; do render "$width" detailed; done
render 60 simple
