#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

render() {
  env WIDTH="$1" bash -c '
    set -euo pipefail
    source "$0/lib.sh"
    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    send F7
    wait_for "Contributions" "F7 did not show the pane"
    wait_for "12 months" "the pane drew no totals" 150
    sleep 1
    frame="$(pane)"
    printf "%s\n" "$frame"
    width="$(printf "%s\n" "$frame" | head -1 | python3 -c "import sys; print(len(sys.stdin.readline().rstrip(\"\n\")))")"
    [ "$width" = "$WIDTH" ] || die "the pane is $width wide, not $WIDTH"
    for want in "Today" "Week" "12 months 5,651" "less" "more" "Updated" "▂ 1–9" "500\+" "Mo " "Su "; do
      printf "%s\n" "$frame" | grep -Eq -- "$want" || die "no \"$want\" at $WIDTH columns"
    done
    printf "%s\n" "$frame" | grep -q "needs the run capability" && die "the pane cannot run its helper"
    for gone in "Streak" "Busiest" "All forges" "Last 7 days" "gh octocat" "12-mo trend"; do
      printf "%s\n" "$frame" | grep -q -- "$gone" && die "\"$gone\" is still drawn at $WIDTH columns"
    done
    printf "%s\n" "$frame" | grep -q " ! " && die "the pane shows an error at $WIDTH columns"
    if [ -n "${SHOTS:-}" ]; then mkdir -p "$SHOTS"; printf "%s\n" "$frame" >"$SHOTS/width-$WIDTH.txt"; fi
    shot "screen-$WIDTH"
    log "PASS ($WIDTH columns)"
  ' "$HERE"
}

for width in ${WIDTHS:-40 60 80}; do render "$width"; done
