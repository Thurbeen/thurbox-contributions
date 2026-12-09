# thurbox-contributions

Your contributions across GitHub and GitLab in a thurbox column: today, this
week and the last 12 months, a daily heatmap, streaks, and a row per forge
and account.

![Contributions: a column right of the agent pane, with totals, a daily heatmap with a glyph per level, the scale, streaks, a row per forge and the last 7 days](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.1.0/after.png)

```text
┏ ▸ Contributions ━━━━━━━━━━━━━━━━━━━━━┓
┃ Today 17  ·  Week 155  ·  12 mo 5,651┃
┃                                      ┃
┃     May  Jun Jul Aug  Sep Oct Nov Dec┃
┃Mo ▂▃·▂▂▃▂▃·▂▂▂▃▂▂▃▂·▂▃▂▂▂▂▂▂▂▂▂▃·▃▂▃▄┃
┃Tu ·▂▂··▂▃▂▂▄▃▂▂▂▃▂▃▂▂·▂▃▂·▂▂▂▂▂▂▃▄▃▂▄┃
┃We ▂▂▃▂▄▃▂▃·▂▃▂▃▂▂·▃▂▂▃▂·▂▂▂▃▂▃▂▂▃▂▂▄▃┃
┃Th ▂▂▂▂▂▂·▂▄▂▂▄▃▂▂▂▂·▂▂▂▆▂·▃▂▃·▂▃▃▂▃▂ ┃
┃Fr ▂▂▄▃▄▃▂▄▃▄·▂▄▄▃▂▂▂▂▂▂▂▃▃▄▂▃▃▇▃▂▄▃▂ ┃
┃Sa ▃▃▂▂▃▂▂·▂·▂·▃▂▃▂▃▄▂·▂·▂▃▂▃▃▂▃▃▃▃▂▂ ┃
┃Su ▂▂▂▂▃▂▂▂▄▃·▂▂▃▃▃··▄▂▃·▂▄▂▂·▂▃▂▃▂▂█ ┃
┃   less ·▂▃▄▆▇█ more    █ today       ┃
┃   ▂ 1–9  ▃ 10–49  ▄ 50–99  ▆ 100–199 ┃
┃   ▇ 200–499  █ 500+                  ┃
┃                                      ┃
┃ Streak 30 days · best 30             ┃
┃ Busiest Sun 06 Dec · 529             ┃
┃                                      ┃
┃ Forge            Today   Week   12 mo┃
┃ work                 2      5     941┃
┃ ~gh hubot            1      1      12┃
┃ gh octocat          14    149   4,698┃
┃ ──────────────────────────────────── ┃
┃ All forges          17    155   5,651┃
┃ ~ estimate: opened PRs/issues only   ┃
┃                                      ┃
┃ Last 7 days                          ┃
┃ Thu 03 Dec ■                       2 ┃
┃ Fri 04 Dec ■                       2 ┃
┃ Sat 05 Dec ■                       9 ┃
┃ Sun 06 Dec ■■■■■■■■■■■■■■■■■■■   529 ┃
┃ Mon 07 Dec ■■                     61 ┃
┃ Tue 08 Dec ■■■                    77 ┃
┃ Today      ■                      17 ┃
┃ Updated just now · 35 wk             ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
```

The picture shows the pane in the Doom theme. The text capture is the pane at 40 columns, with invented data from the
end-to-end test and `scale = [1, 10, 50, 100, 200, 500]`.

## What it shows

- **Today, Week, 12 mo**: the counts of every forge added up. The week starts
  on Monday.
- **The heatmap**: one cell per day for the last 12 months, Monday at the top,
  today drawn in reverse. Each level has its own glyph (`·` for none, then
  bars that grow to `█`) and its own tint of the theme's accent, so it reads without
  colour too. The line under it gives each glyph's range. A narrow pane shows
  the most recent weeks and says how many.
- **Streak and busiest day**: the current run of days with at least one
  contribution, the longest one, and the busiest day.
- **One row per forge**: each GitLab instance and GitHub account, with today,
  week, 12 months and a trend of the 12 months. `~` marks an account whose
  counts are an estimate (below). `!` marks a forge whose last fetch failed;
  it keeps its previous counts.
- **Last 7 days**, as bars.

Sections drop when the pane is short: first the last 7 days, then the legend,
then the spacing, then the streak line, then the heatmap. The totals and the
table always stay.

What counts:

| Forge | Source | Counted |
| --- | --- | --- |
| GitHub | `contributionsCollection.contributionCalendar` through `gh api graphql` | What GitHub's own profile counts: commits, pull requests, issues, reviews |
| GitHub, `~` | `search/issues?q=author:<login>`, when the calendar is empty for the whole year | Issues and pull requests the account opened |
| GitLab | `users/<id>/events` through `glab api`, paged | Pushes, comments, and merge requests, issues and work items opened, closed, merged or approved |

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

[github]
# The GitHub host gh is logged into.
host = "github.com"
# "all" counts every account gh is logged into on that host, or list logins:
# accounts = ["octocat"]. An empty list turns GitHub off.
accounts = "all"

# One table per GitLab instance glab is logged into. `name` is the label in the
# pane and defaults to the host.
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

Both are in the command palette (`Ctrl+P`) as **Contributions: show or hide**
and **Contributions: refresh today's counts now**.

## Refresh and cache

The pane never waits on the network. Each time it draws, it asks the helper
for the cached numbers, which come back at once, and the helper starts a
refresh in the background when one is due:

| Refresh | When | Fetches |
| --- | --- | --- |
| Full | the year is 4 hours old, or there is no cache | GitHub: the last 12 months. GitLab: the last 12 months on the first fetch, then from its last sync less 2 days |
| Light | today is 15 minutes old | the last 2 days (GitLab from its last sync, less 2 days) |
| `r` | the last light refresh is 2 minutes old | the same as light |

A refresh that fails for one forge keeps that forge's previous counts and
shows the error. The status line says when each was last updated, and shows a
spinner while a refresh runs. The cache is
`~/.cache/thurbox-contributions/cache.json`
(`$XDG_CACHE_HOME/thurbox-contributions/`).

From a shell:

```sh
bin/contributions show            # what the pane reads
bin/contributions refresh full    # fetch now, in the foreground
bin/contributions days 2026-03-09 # each forge's cached count for a day
```

## Develop

| Command | Proves |
| --- | --- |
| `tests/run.sh` | Config, GitLab and search paging, local-day bucketing, merging refreshes, the colour scale, against recorded fixtures and a fake `gh`/`glab` |
| `tests/e2e/render.sh` | The pane in a real thurbox at 40, 60 and 80 columns, under a throwaway HOME |
| `selene . && stylua --check .` | The Lua is sound and stays in the mod sandbox |
| `uvx ruff@0.17.6 check . && uvx ruff@0.17.6 format --check .` | The Python is clean |
| `tests/no-media.sh` | No picture or recording is committed: they ship as release assets |
| `demo/record.sh` | Records the release pictures and `demo.gif` with the Doom theme |

`prek install` runs the lint and unit checks before each commit.

### Pictures

| Before | After |
| --- | --- |
| ![thurbox without the column: no Contrib pill](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.1.0/before.png) | ![The column at its default width](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.1.0/after.png) |
| | ![The column at 40 columns: the most recent weeks and the scale on two lines](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.1.0/narrow.png) |
| | ![The column at 80 columns: the whole year, centred](https://github.com/Thurbeen/thurbox-contributions/releases/download/v0.1.0/wide.png) |

They are release assets, recorded by `demo/record.sh` from the end-to-end
fixtures. Nothing in them is real data.

## Licence

MIT. See `LICENSE`.
