# Agent rules

thurbox-contributions is a thurbox interface pane (Lua) and a helper
(`bin/contributions`, Python 3.11+ standard library). Read README.md first.

- For an issue, first write a test that reproduces it, and see it fail for the
  intended reason. New behaviour starts with a failing test.
- Never give estimates of time, effort or completion.
- Keep it simple. Write no comments in code.
- Check versions in registries and release pages; never guess one.

## Boundaries

- The pane does no I/O of its own. It runs the helper through `run` and draws
  its tab-separated answer.
- The helper reads `gh` and `glab` (auth status, the GitHub contribution
  calendar or issue search, GitLab user events) and the user's config file. It
  writes only under `$XDG_CACHE_HOME/thurbox-contributions/`. It never prints
  a token.
- Nothing personal in the repository: no usernames, hosts of private forges,
  tokens, local paths or cached data. Everything user-specific lives in the
  user's config file; `config.example.toml` shows its shape.
- Tests use recorded fixtures with invented data and a fake `gh`/`glab`
  (`tests/fakes/forge`); the e2e PATH holds no real `gh` or `glab`.
- No picture or recording is committed. Demo media are release assets made by
  `demo/record.sh` with the Doom theme. `tests/no-media.sh` fails on a
  committed one.

## Tests

| Command | Proves |
| --- | --- |
| `tests/no-media.sh` | No media file is committed |
| `selene . && stylua --check .` | The Lua is sound and stays in the sandbox |
| `uvx ruff@0.17.6 check . && uvx ruff@0.17.6 format --check .` | The Python is clean |
| `tests/run.sh` | The helper's config, paging, day bucketing, merge and scale against fixtures |
| `tests/e2e/render.sh` | The pane in a real thurbox at 40, 60 and 80 columns |

`prek install` runs the same checks before each commit.

## Publishing

Publishing uses the `publish` skill and `.publish.yaml`. Squash merge only,
with a conventional PR title.
