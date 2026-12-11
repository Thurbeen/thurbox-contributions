#!/usr/bin/env bash
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

render() {
  env WIDTH="$1" VIEW="$2" PERIOD="${3:-12mo}" bash -c '
    set -euo pipefail
    source "$0/lib.sh"

    frame() { pane; }
    has() { frame | grep -Eq -- "$1"; }
    heatmap=("less" "more" "▂ 1–9" "500\+" "Mo " "Su ")
    labels=("today" "7 days" "30 days" "12 months")
    case "$PERIOD" in today) at=0 ;; 7d) at=1 ;; 30d) at=2 ;; *) at=3 ;; esac
    kinds=("Kinds · ${labels[$at]}" "Commits +[0-9]" "Pull requests +[0-9]" "Reviews +[0-9]" "Comments +[0-9]")
    detailed=("v kinds view +r refresh" "12 mo [0-9]" "${heatmap[@]}" "Kinds Commits [0-9]" "PRs [0-9]" "Comments [0-9]" "Streak" "Busiest" "All forges" "Last 7 days"
      "gh octocat" "~gh hubot" "~ estimate")
    [ "$WIDTH" -ge 60 ] && detailed+=("12-mo trend")
    keys=("today" "7d" "30d" "12mo")
    spider=("v simple view +p ${keys[$(((at + 1) % 4))]} +r refresh" "12 months 5,651" "${kinds[@]}" "⣿" "PRs" "Issues")
    simple=("v detailed view +r refresh" "12 months 5,651" "${heatmap[@]}")
    not_detailed=("Kinds · " "⣿" "p ${keys[$(((at + 1) % 4))]} ")
    not_kinds=("Streak" "Mo " "less" "All forges" "Last 7 days" "[0-9] wk")
    not_simple=("Streak" "Kinds" "⣿" "All forges" "p ${keys[$(((at + 1) % 4))]} ")
    next_view() {
      case "$1" in detailed) echo kinds ;; kinds) echo simple ;; *) echo detailed ;; esac
    }
    expect() {
      local view="$1" wants misses part
      case "$view" in
        detailed) wants=("${detailed[@]}") misses=("${not_detailed[@]}") ;;
        kinds) wants=("${spider[@]}") misses=("${not_kinds[@]}") ;;
        simple) wants=("${simple[@]}") misses=("${not_simple[@]}") ;;
      esac
      for _ in $(seq 75); do
        ok=1
        for part in "${wants[@]}"; do has "$part" || { ok=0; break; }; done
        for part in "${misses[@]}"; do has "$part" && { ok=0; break; }; done
        [ "$ok" = 1 ] && break
        sleep 0.2
      done
      for part in "Today" "Week" "Updated" "${wants[@]}"; do
        has "$part" || die "no \"$part\" in the $view view at $WIDTH columns"
      done
      for part in "${misses[@]}"; do
        has "$part" && die "\"$part\" is drawn in the $view view at $WIDTH columns"
      done
      has "needs the run capability" && die "the pane cannot run its helper"
      has " ! " && die "the pane shows an error at $WIDTH columns"
      width="$(frame | head -1 | python3 -c "import sys; print(len(sys.stdin.readline().rstrip(\"\n\")))")"
      [ "$width" = "$WIDTH" ] || die "the pane is $width wide, not $WIDTH"
      if [ -n "${SHOTS:-}" ]; then mkdir -p "$SHOTS"; frame >"$SHOTS/$view-$WIDTH.txt"; fi
      log "PASS ($view view, $WIDTH columns)"
    }

    commits() { frame | grep -oE "Commits +[0-9,]+ " | head -1 | tr -dc 0-9; }
    periods() {
      local i want n
      declare -A got
      got["${labels[$at]}"]="$(commits)"
      for i in 1 2 3 4; do
        want="${labels[$(((at + i) % 4))]}"
        send p
        for _ in $(seq 75); do has "Kinds · $want\b" && break; sleep 0.2; done
        has "Kinds · $want\b" || die "p did not switch the kinds period to $want at $WIDTH columns"
        has "Commits +[0-9]" || die "no commits in the $want period at $WIDTH columns"
        has "⣿" || die "no spider graph in the $want period at $WIDTH columns"
        has "p ${keys[$(((at + i + 1) % 4))]} +r refresh" || die "the key bar does not name the period after $want and r"
        n="$(commits)"
        [ -n "$n" ] || die "no commit count in the $want period"
        got["$want"]="$n"
        if [ -n "${SHOTS:-}" ]; then frame >"$SHOTS/kinds-$want-$WIDTH.txt"; fi
      done
      [ "${got[today]}" -le "${got[7 days]}" ] && [ "${got[7 days]}" -le "${got[30 days]}" ] &&
        [ "${got[30 days]}" -le "${got[12 months]}" ] && [ "${got[today]}" -lt "${got[12 months]}" ] ||
        die "the commit counts do not follow the period: today ${got[today]}, 7 days ${got[7 days]}, 30 days ${got[30 days]}, 12 months ${got[12 months]}"
      log "PASS (kinds periods from ${labels[$at]}, $WIDTH columns: commits ${got[today]} / ${got[7 days]} / ${got[30 days]} / ${got[12 months]})"
    }

    year() { frame | grep -oE "12 mo [0-9,]+" | head -1 | sed "s/^12 mo //" | tr -dc 0-9; }
    filters() {
      local all name next n sum=0
      all="$(year)"
      for step in "work github.com" "github.com all" "all work"; do
        read -r name next <<<"$step"
        send f
        if [ "$name" = all ]; then
          for _ in $(seq 75); do has "Contributions [─━]" && break; sleep 0.2; done
          has "Contributions [─━]" || die "f did not go back to every forge at $WIDTH columns"
          has "All forges" || die "no All forges row after the filter at $WIDTH columns"
        else
          for _ in $(seq 75); do has "Contributions · $name\b" && break; sleep 0.2; done
          has "Contributions · $name\b" || die "f did not filter on $name at $WIDTH columns"
          has "All forges" && die "the All forges row is drawn under the $name filter"
          if [ -n "${SHOTS:-}" ]; then frame >"$SHOTS/forge-$name-$WIDTH.txt"; fi
        fi
        has "r refresh +f $next\b" || die "the key bar does not name f $next after $name at $WIDTH columns"
        n="$(year)"
        [ -n "$n" ] || die "no 12-month count under the $name filter"
        [ "$name" = all ] && { [ "$n" = "$all" ] || die "the total is $n, not $all, without a filter"; }
        [ "$name" = all ] || { [ "$n" -lt "$all" ] || die "the $name filter keeps the total of every forge"; sum=$((sum + n)); }
      done
      [ "$sum" = "$all" ] || die "the forges add up to $sum, not $all"
      log "PASS (forge filter, $WIDTH columns: work + github.com = $all)"
    }

    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    send F7
    wait_for "Contributions" "F7 did not show the pane"
    wait_for "Today [0-9]" "the pane drew no totals" 150
    sleep 1
    view="$VIEW"
    for _ in 1 2 3; do
      expect "$view"
      [ "$view" = kinds ] && periods
      [ "$view" = detailed ] && [ "$WIDTH" = 60 ] && filters
      send v
      view="$(next_view "$view")"
    done
    expect "$view"
  ' "$HERE"
}

short() {
  env WIDTH=40 ROWS=14 bash -c '
    set -euo pipefail
    source "$0/lib.sh"
    has() { pane | grep -Eq -- "$1"; }
    start_thurbox
    wait_for "F1" "thurbox did not start" 150
    sleep 1
    send F7
    wait_for "Today [0-9]" "the pane drew no totals" 150
    sleep 1
    for part in "12 mo [0-9]" "v kinds view" "Updated"; do
      has "$part" || die "no \"$part\" in a 14-row terminal"
    done
    log "PASS (detailed view, 14 rows)"
  ' "$HERE"
}

for width in ${WIDTHS:-40 60 80}; do render "$width" detailed; done
short
render 60 simple
render 60 kinds
render 60 kinds 7d
