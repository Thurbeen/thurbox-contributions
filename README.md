# thurbox-contributions

Your contributions across GitHub and GitLab in a thurbox column: today, this
week and the last 12 months, a daily heatmap of the year, and in the detailed
view streaks, the kinds of contribution, a row per forge and the last 7 days.
`v` cycles to a kinds view, with a spider graph of the mix of commits, pull
requests, reviews and issues, and to a simple view with only the totals and
the heatmap.

![Contributions in the Doom theme on mock data, one pane 60 columns wide, each step captioned: the detailed view with totals, a daily heatmap, the legend, streaks, the kinds of contribution, a row per forge and the last 7 days; v switches to the kinds view, a Braille spider graph of commits, pull requests, reviews, issues and comments over 12 months with a row per kind; p switches its period to today, then 7 days, then 30 days; v again shows the simple view with only the totals, heatmap and legend](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/demo.gif)

The demo uses invented data from the end-to-end test and
`scale = [1, 10, 50, 100, 200, 500]`.

## What it shows

Three views of the same numbers. The pane opens in the one `view` names in
the config, `detailed` by default, and `v` cycles detailed → kinds → simple.

The **detailed** view, from the top:

- **Today, Week, 12 mo**: the counts of every forge added up, on one line, or
  one line each in a narrow pane. The week starts on Monday.
- **The heatmap**: one cell per day for the last 12 months, Monday at the top,
  today drawn in reverse. Each level has its own glyph (`·` for none, then
  bars that grow to `█`) and its own tint of the theme's accent, so it reads
  without colour too. A narrow pane shows the most recent weeks and says how
  many.
- **The legend**: each glyph with the range of daily counts it stands for.
- **Streak and busiest day**: the current run of days with at least one
  contribution, the longest one, and the busiest day.
- **Kinds**: the 12 months split by kind, every forge added up: commits, pull
  requests, reviews, issues, comments, new repositories and private
  contributions. Kinds with no contribution are left out.
- **One row per forge**: each GitLab instance and GitHub account, with today,
  week, 12 months, and a 12-month trend when the pane is 58 columns or wider.
  `~` marks an account whose counts are an estimate (below).
- **Last 7 days**, as bars.
- **The key bar**: `v` and the view it goes to next, `p` and the next period
  (`today`, `7d`, `30d`, `12mo`) in the kinds view, `r` refresh, `f` and the
  next forge filter, and `F7` hide, as many as fit. Every view has it.
- **The status line**: when the counts were last updated, or a spinner while
  a refresh runs.

The **kinds** view keeps the totals (as `12 months`) and adds:

- **The period**, in the title above the graph: today, 7 days, 30 days or 12
  months, each ending today. `p` cycles them; `period` in the config picks the
  one it opens with, `12mo` by default.
- **A spider graph** of the mix over that period, drawn in Braille dots: one
  axis each for commits, pull requests (`PRs`), reviews and issues, and one
  for comments when there are any. The dotted frame is the busiest kind; each
  axis reaches out by the square root of its share of that, so small kinds
  stay visible.
- **One row per kind**: its count, its share of the period and a bar.
  Private contributions have no kind: GitHub counts them without saying what
  they were.

The **simple** view keeps the totals (as `12 months`), the heatmap, the legend
and the status line.

**The forge filter**: `f` cycles every forge, then each one on its own: each
GitLab instance by its name, and the GitHub host with all its accounts. Under a
filter, every view counts only that forge, the panel title reads
`Contributions · NAME` and the total row takes the forge's name. The filter
lasts until thurbox restarts; `f` past the last forge shows every forge again.
With one forge configured there is nothing to filter and `f` is not shown.

A forge whose last fetch failed gets a `!` line with the error; it keeps its
previous counts. When the pane is short, sections drop: in the detailed view
the last 7 days first, then the legend, the blank lines, the streak line, the
kinds, the heatmap and the forge table; in the kinds view the spider graph,
then the blank lines, then the rows per kind; in the simple view the legend,
the blank line, then the heatmap. The totals and the status line always stay,
and so does the key bar while the pane has a row for it.

What counts, and the kind each contribution gets:

| Forge | Source | Counted | Kinds |
| --- | --- | --- | --- |
| GitHub | `contributionsCollection.contributionCalendar` through `gh api graphql` | What GitHub's own profile counts: commits, pull requests, issues, reviews | The same call's 12-month totals: commits, pull requests opened, reviews, issues opened, new repositories, and private contributions GitHub does not break down. They add up to the calendar. The same call also asks for each of the last 30 days on its own (the last 2 on a light refresh), for the shorter periods |
| GitHub, `~` | `search/issues?q=author:<login>`, when the calendar is empty for the whole year | Issues and pull requests the account opened. The detailed view marks the account `~` and adds a note; the simple view does not mark it | Pull requests and issues |
| GitLab | `users/<id>/events` through `glab api`, paged | Pushes, comments, and merge requests, issues and work items opened, closed, merged or approved | A push is one commit, whatever it carries; an approval is a review; a merge request opened, merged or closed is a pull request; an issue or work item opened or closed is an issue; a comment is a comment |

Days are your local days: GitLab timestamps are converted to the machine's
time zone.

## Install

```sh
thurbox-cli mod install git+https://github.com/Thurbeen/thurbox-contributions
```

This clones the repository to `<interface dir>/thurbox-contributions/`,
including the helper `bin/contributions`.

The pane fills a column of its own, the `contrib` slot, so `layout.lua` needs
one entry. Back the file up, then add these lines inside the `columns` block,
after the `center` entry:

```lua
local contrib_slots = ctx.slots
local contrib_fills = type(contrib_slots) ~= "table" or contrib_slots.contrib == true
if panels.shown("contrib") and contrib_fills then
  columns[#columns + 1] = { slot = "contrib", pct = 34, min = 30, max = 59 }
end
```

The same lines are in `layout/column.snippet`. Then run
`thurbox-cli mod check`.

Requirements:

- thurbox 3.42.6 or later.
- `python3` 3.11 or later on PATH. The helper uses only its standard library.
- `gh`, logged in, for GitHub: `gh auth login`. Every account it is logged
  into counts, unless the config names some.
- `glab`, logged in to each GitLab instance you list: `glab auth login
  --hostname <host>`.

The pane declares one capability, `run`, to run the helper.

## Configure

The helper reads `~/.config/thurbox-contributions/config.toml`
(`$XDG_CONFIG_HOME/thurbox-contributions/config.toml`, or the path in
`$THURBOX_CONTRIBUTIONS_CONFIG`). Start from the example:

```sh
mkdir -p ~/.config/thurbox-contributions
cp <interface dir>/thurbox-contributions/config.example.toml ~/.config/thurbox-contributions/config.toml
```

```toml
# thurbox-contributions configuration.
# Copy to ~/.config/thurbox-contributions/config.toml ($XDG_CONFIG_HOME when set)
# and edit. Every key is optional: with no file, the pane counts every account
# gh is logged into on github.com, and no GitLab.

# Colour levels of the heatmap. "auto" spreads up to 6 levels on a log scale
# from 1 to your busiest day. Or list the lowest count of each level, starting
# at 1, at most 7 numbers: [1, 10, 50, 100, 200, 500] draws 1-9, 10-49, 50-99,
# 100-199, 200-499 and 500+.
scale = "auto"

# The view the pane opens with: "detailed" (totals, heatmap, legend, streaks,
# kinds, a row per forge and the last 7 days), "kinds" (totals, a spider graph
# and a row per kind of contribution) or "simple" (totals, heatmap and
# legend). `v` in the pane cycles them.
view = "detailed"

# The period the kinds view opens with: "today", "7d", "30d" or "12mo". `p` in
# the kinds view cycles them.
period = "12mo"

[github]
# The GitHub host gh is logged into.
host = "github.com"
# "all" counts every account gh is logged into on that host, or list logins:
# accounts = ["octocat"]. An empty list turns GitHub off.
accounts = "all"

# One table per GitLab instance glab is logged into. `name` labels it in error
# lines and the forge filter, defaults to the host, and must differ from the
# GitHub host while GitHub is on.
# [[gitlab]]
# name = "work"
# host = "gitlab.example.com"
```

With no file, the pane counts every `gh` account on github.com and no GitLab.
A config error shows as a `!` line in the pane.

## Keys

| Key | Does |
| --- | --- |
| `F7`, or the **Contrib** pill | Show or hide the column, and focus it |
| `r`, in the column | Refresh today's counts now |
| `v`, in the column | Cycle the detailed, kinds and simple views, until thurbox restarts |
| `p`, in the column | Cycle the kinds view's period: today, 7 days, 30 days, 12 months, until thurbox restarts. Only the kinds view shows it |
| `f`, in the column | Cycle the forge filter: every forge, then each one, until thurbox restarts |

All five are in the command palette (`Ctrl+P`): **Contributions: show or
hide**, **Contributions: refresh today's counts now**, **Contributions:
cycle the detailed, kinds and simple views**, **Contributions: cycle the
kinds period (today, 7 days, 30 days, 12 months)** and **Contributions: cycle
the forge filter (all, then each forge)**.

## Refresh and cache

The pane never waits on the network. Each time it draws, it asks the helper
for the cached numbers, which come back at once, and the helper starts a
refresh in the background when one is due:

| Refresh | When | Fetches |
| --- | --- | --- |
| Full | the year is 4 hours old, or there is no cache | GitHub: the last 12 months. GitLab: the last 12 months on the first fetch, then from its last sync less 2 days |
| Light | today is 15 minutes old | the last 2 days (GitLab from its last sync, less 2 days) |
| `r` | the last light refresh is 2 minutes old | the same as light |

The periods of the kinds view come from the cache: no period asks a forge
again. A GitHub account cached before the periods existed gets a full refresh
on its next light one, to fill in its last 30 days.

A refresh that fails for one forge keeps that forge's previous counts and
shows the error. The status line says when each was last updated, and shows a
spinner while a refresh runs. The cache is
`~/.cache/thurbox-contributions/cache.json`
(`$XDG_CACHE_HOME/thurbox-contributions/`).

From a shell:

```sh
bin/contributions show            # what the pane reads
bin/contributions show --forge work # the same, of one forge
bin/contributions refresh full    # fetch now, in the foreground
bin/contributions days 2026-03-09 # each forge's cached count for a day
```

## Develop

| Command | Proves |
| --- | --- |
| `tests/run.sh` | Config, GitLab and search paging, local-day bucketing, contribution kinds and their periods, merging refreshes, the colour scale, against recorded fixtures and a fake `gh`/`glab` |
| `tests/e2e/render.sh` | The three views, the `v` cycle, the `p` periods and the `f` forge filter in a real thurbox at 40, 60 and 80 columns, and the totals, key bar and status line in a 14-row terminal, under a throwaway HOME |
| `selene . && stylua --check .` | The Lua is sound and stays in the mod sandbox |
| `uvx ruff@0.17.6 check . && uvx ruff@0.17.6 format --check .` | The Python is clean |
| `tests/no-media.sh` | No picture or recording is committed: they ship as release assets |
| `demo/record.sh` | Records the release pictures and `demo.gif` with the Doom theme from one thurbox, the pane fixed at 60 columns: it types `v` and `p` to go detailed → kinds (12 months, today, 7 days, 30 days) → simple, crops each frame to the pane, captions it and joins them with a wipe. It tells tmux that the recorder shows true colour; without that, tmux cuts the theme to 256 colours and Doom comes out grey |

`prek install` runs the lint and unit checks before each commit.

### Pictures

| Before | After |
| --- | --- |
| ![thurbox without the column: no Contrib pill](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/before.png) | ![The detailed view at its default width](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/after.png) |
| | ![The kinds view, after v: the spider graph and a row per kind over 12 months](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/view-kinds.png) |
| | ![The kinds view after p twice: the same graph over 7 days](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/view-7d.png) |
| | ![The simple view: totals, heatmap and legend](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.4.0/view-simple.png) |

They are release assets, recorded by `demo/record.sh` from the end-to-end
fixtures. Nothing in them is real data.

## Licence

MIT. See `LICENSE`.
