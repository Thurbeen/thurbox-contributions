# contributions

The user's contributions across GitHub and GitLab, as a 12-month heatmap with
today's and this week's counts and the kinds of contribution, in a side column.

## What you see

A focusable pane in the `contrib` slot: a column right of the agent pane that
takes 34% of the screen, between 30 and 59 columns wide. The detailed view
shows the totals (today, this week, 12 months), the daily heatmap of the last
12 months with today marked, the legend with each level's range, the current
and best streak and the busiest day, the 12-month count of each kind
(commits, pull requests, reviews, issues, comments, new repositories,
private), a row per forge with a 12-month trend, and the last 7 days as bars.
The kinds view keeps the totals and shows a Braille spider graph of the kind
mix with a row per kind: count, share and bar, over today, 7 days, 30 days or
12 months, named in its title; `p` cycles the period and the config's
`period` picks the first. The simple view keeps the
totals, heatmap, legend and status line. A key bar above the status line names
`v` (and the view it goes to), `p` (and the next period, in the kinds view),
`r`, `f` (and the next forge filter) and `F7`. `f` cycles every forge, then
each one (a GitLab name or the GitHub host); the title then reads
`Contributions · NAME` and every count is that forge's. `v` cycles detailed → kinds →
simple; the config's `view` picks the one it opens with. A forge that failed
to fetch gets a `!` line. `F7` or the **Contrib** pill shows and hides the
column, which starts hidden.

## Interface

- Reads, through its helper `bin/contributions` (Python 3.11+, standard
  library only):
  - The config file `$THURBOX_CONTRIBUTIONS_CONFIG`, else
    `$XDG_CONFIG_HOME/thurbox-contributions/config.toml`
    (`~/.config/thurbox-contributions/config.toml`). Shape in
    `config.example.toml`. No file means every `gh` account on github.com and
    no GitLab.
  - GitHub, per account: `gh auth status --hostname <host>`, `gh auth token
    --user <login>`, then the GraphQL `contributionsCollection` calendar and
    the 12-month totals per kind, and the kinds of each of the last 30 days
    (2 on a light refresh), in one call. When
    the calendar is empty, a search for issues and pull requests the account
    opened, marked `~` in the detailed view.
  - GitLab, per `[[gitlab]]` entry: `glab api --hostname <host> user` and
    `users/<id>/events`, paged.
- Reads from thurbox: `thurbox.runs`, `thurbox.ui_dir`, `thurbox.taken_at_ms`,
  `thurbox.theme`. The layout lines read `ctx.slots`.
- Runs: `python3 -I <ui dir>/thurbox-contributions/bin/contributions show`,
  through the `run` capability. `show` prints the cache and starts a refresh
  in the background when one is due.
- Writes: `cache.json`, `refresh.lock` and `refresh.log` in
  `$XDG_CACHE_HOME/thurbox-contributions/` (`~/.cache/thurbox-contributions/`).
- Exposes: the `contrib` slot, filled by `layout/column.snippet`;
  `store["panels.contrib"]`; palette actions `contributions.toggle`,
  `contributions.refresh`, `contributions.view`, `contributions.period` and
  `contributions.forge`. No
  thurbox setting and no `user.*` event; the view and period it opens with are
  `view` and `period` in its own config file.
- Keys: `F7` (global) shows or hides the column. While it is focused, `r`
  refreshes today's counts, `v` cycles the detailed, kinds and simple
  views, `p` cycles the kinds period and `f` cycles the forge filter.

## Setup

1. Make sure `python3` 3.11 or later is on PATH.
2. Back up `layout.lua` in the interface directory.
3. Add the lines from `thurbox-contributions/layout/column.snippet` inside the
   `columns` block of `layout.lua`, after the `center` entry, indented to
   match it. They need `local panels = require("lib.panels")` and the layout
   function's `ctx`; the bundled `layout.lua` has both.
4. Ask the user which GitLab instances and GitHub accounts to count. Copy
   `thurbox-contributions/config.example.toml` to
   `~/.config/thurbox-contributions/config.toml` and fill it in with them.
   Each forge needs its CLI logged in: `gh auth login`, `glab auth login
   --hostname <host>`. Do not log in for them.
5. Run `thurbox-cli mod check`.

## Integration

None: this mod provides and accepts no topic.

## Watch out

- The first `show` fetches the whole year in the background: one GraphQL call
  per GitHub account, and the GitLab events of the year, 100 per call. Past
  20,000 GitLab events it stops and keeps the previous counts.
- After that: today's counts every 15 minutes and the whole year every 4 hours,
  only while the column is drawn. `r` asks for today's counts, at most every 2
  minutes.
- It runs `python3`, `gh` and `glab` on this machine. It asks `gh` for a token
  per account and passes it to `gh` only; it never prints one.
- `F7` is a global key. `thurbox-cli mod check` names a clash with another mod.

## Remove

1. Remove the lines you added to `layout.lua`, or restore its backup.
2. Delete `~/.cache/thurbox-contributions/` and
   `~/.config/thurbox-contributions/` if the user wants them gone.

## Done when

`thurbox-cli mod check` exits 0 and loads `contributions`. `F7` shows the
column right of the agent pane with the user's counts, or a `!` line naming
the forge that failed.
