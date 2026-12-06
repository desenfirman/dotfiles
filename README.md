# dotfiles

Personal dotfiles, managed with [chezmoi](https://chezmoi.io).

## What this repo covers

| Area | Path |
| --- | --- |
| Shell (fish), OMF | `dot_config/private_fish/`, `dot_config/omf/` |
| Desktop (COSMIC, rofi, wofi) | `dot_config/cosmic/`, `dot_config/rofi/`, `dot_config/wofi/` |
| AI agent skills & personas | `dot_agents/`, `dot_claude/`, `dot_pi/`, `dot_omp/` |
| Shared MCP servers | `.chezmoidata/ai-mcp.json` (see below) |
| Shared agent instructions | `dot_config/ai/AGENTS.md`, `dot_config/ai/personal.md` |
| T3 Code preferences | `dot_t3/userdata/` |
| GitHub CLI for pull requests (per-machine login) | `dotfiles_setup/executable_setup_github_cli.sh` |
| Bootstrap & helper scripts | `dotfiles_setup/`, `dot_local/bin/` |

## Bootstrap a new machine

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply desenfirman
```

Or, if chezmoi is already installed:

```sh
chezmoi init --apply desenfirman
```

Individual areas can be applied without the full bootstrap:

```sh
chezmoi apply ~/.t3/userdata/settings.json
```

## T3 Code settings sync

T3 Code keeps its configuration in `~/.t3/userdata/`. This repo manages only the
files that are safe and meaningful to share between machines:

| Managed | Purpose |
| --- | --- |
| `settings.json` | Server settings: favourites, provider instances, compaction |
| `keybindings.json` | Keyboard shortcuts |
| `client-settings.json` | Client/device preferences (fonts, layout, diffs) |
| `themes/` | Custom colour themes |

Everything else in `~/.t3/userdata/` is machine-local and **deliberately not
tracked** — see `.chezmoiignore`. That includes `statev2.sqlite` (threads and
projects), `secrets/`, `clerk/`, `environment-id`, and the Electron profile in
`~/.config/t3code-v2`.

### Day-to-day flow

```sh
chezmoi update

# after changing a setting in the T3 Code UI
chezmoi re-add ~/.t3/userdata/settings.json
git commit -am "chore(t3): update settings"
git push
```

T3 Code rewrites the whole JSON file on every save, so `chezmoi status` showing
a modified T3 file after a UI change is expected — that is exactly the diff you
want to commit.

### Sharing T3 Code settings with a running environment

The repo is the durable source of truth. For a one-off push to already-linked
machines, T3 Code's Settings page also has a scope selector
*"Applying settings for … → All environments"*, which bulk-edits every connected
environment. That is a one-shot edit, not a continuous sync, and does not cover
keybindings or client settings — use the repo for those.

Remote *access* is separate from settings: `t3 up` (or Settings → Sharing &
access → T3 Connect) makes a machine reachable from other devices.

## MCP servers (one list, every agent)

MCP servers are defined **once** in `.chezmoidata/ai-mcp.json` and rendered into
each agent's native config. That file is the only place to add, remove or toggle
a server.

```jsonc
{
  "mcpServers": {
    "todoist": {
      "transport": "http",            // http | stdio
      "url": "https://ai.todoist.net/mcp",
      "auth": "oauth",                // oauth | bearer | none
      "enabled": true
    },
    "obsidian": {
      "transport": "stdio",
      "command": ["npx", "-y", "obsidian-mcp@2", "serve",
                  "--vault", "notes=$HOME/Documents/Obsidian/super-umbrella"],
      "auth": "none",
      "enabled": true
    }
  }
}
```

Fields, all optional except the transport's own:

| Field | Applies to | Meaning |
| --- | --- | --- |
| `transport` | all | `http` or `stdio` (default `http`) |
| `url` | http | server endpoint |
| `auth` | all | `oauth` (default), `bearer`, `none` |
| `bearerTokenEnvVar` | bearer | env var holding the token; never the token itself |
| `command` | stdio | argv array **including** the executable |
| `env` | stdio | env vars the child process needs (rendered per agent) |
| `enabled` | all | `false` keeps an entry documented but deploys nothing |

`~` and `$HOME` inside a `command` argument are expanded **per machine** at render
time, so a vault at a different absolute path on another laptop still works.
None of the three clients expand `$HOME` in a command argument themselves, which
is why the renderers do it.

The `obsidian` entry names `node` and the module by **absolute path** on purpose:
a GUI-launched agent (T3 Code desktop, Codex desktop) often runs with a `PATH`
that lacks `~/.local/bin`, so bare `npx` or `/usr/bin/env node` would fail there.
Absolute paths work with no `PATH` at all. This was verified by launching the
rendered command with a completely empty environment.

For `"auth": "bearer"`, the token comes from the environment, never this file.

| Agent | Target | Mechanism |
| --- | --- | --- |
| OpenCode | `~/.config/opencode/opencode.json` | `modify_` merge of `mcp.servers` |
| Claude Code | `~/.claude.json` | `modify_` merge of `mcpServers` |
| Codex | `~/.codex/config.toml` | `modify_` splice of a marked block |

Each merge is surgical: it rewrites only the MCP keys and leaves everything else
(provider blocks, plugins, projects, trust state) byte for byte. Renderers live in
`.chezmoihelpers/ai_mcp_*.py`; the `modify_` scripts only call them. Re-applying
is idempotent, so `chezmoi apply` after editing the JSON is always safe.

To retire a server, set `"enabled": false` (or delete its entry). OpenCode and
Codex regenerate their whole list from the registry; Claude Code removes only
names the registry still knows about, so deleting an entry outright also removes
it from `~/.claude.json` on the next apply.

### Setting up a new machine

`chezmoi apply` writes the configs, but a stdio server still needs its binary.
One script supplies everything the registry names:

```sh
./dotfiles_setup/executable_setup_ai_mcp.sh
```

It installs node (official tarball, latest LTS) into `~/.local/share/nodejs`,
symlinks `node`/`npm`/`npx` into `~/.local/bin`, then `npm install -g --prefix
~/.local obsidian-mcp@2`. Every step checks first, so re-running is a no-op.
`dotfiles_setup/executable_setup_dotfiles.sh` calls it automatically after
`chezmoi init --apply`, which is the fresh-machine path.

It deliberately does **not** create a vault. It reports the path the registry
expects and whether that vault is initialized. A vault needs the `.obsidian/`
marker; without it obsidian-mcp refuses with `VAULT_NOT_INITIALIZED`.

Two things to know:

- **`~/.npmrc` can poison a fresh machine.** A `prefix=` line with a literal
  `/home/<someone>/.local` moves the module somewhere the registry does not look.
  The script passes `--prefix` explicitly instead of trusting it.
- **Node version is pinned** by `NODE_VERSION` in the script (default 26.14.0,
  the latest LTS). Override it in the environment to move.

### Logins are per machine and per agent

The **server list** is portable; OAuth **tokens are not**. `todoist` and `pluang`
are remote OAuth servers whose login is per agent and per machine. `obsidian` is a
local process with no auth at all, so it needs nothing beyond the step above.

After `chezmoi apply` on a new machine, authenticate once per agent:

```sh
opencode mcp auth todoist    # and pluang
codex mcp login todoist
claude mcp login todoist
```

Credentials live in `~/.local/share/opencode/` (sqlite), `~/.codex/` and
`~/.claude/` and are excluded by `.chezmoiignore` — never commit them.

Obsidian Sync/Publish is **not** part of this list. The `ob` headless CLI handles
that separately; it is not an MCP server and cannot be one.

## GitHub CLI (`gh`) — pull requests in T3 Code

T3 Code has no GitHub token of its own. On every pull-request, check and review
read it shells out to `gh auth token`, so **the `gh` CLI and its login are the
whole integration**. A machine without them shows "No GitHub credential on the
server. Set GH_TOKEN, or install the GitHub CLI and run `gh auth login`."

`gh` is installed into `~/.local/share/gh/gh` (no root) and symlinked to
`~/.local/bin/gh`, which is already on the `PATH` the T3 Code server inherits:

```sh
./dotfiles_setup/executable_setup_github_cli.sh
```

The script is idempotent and only installs the binary. The **login is per machine
and is never synced** — `~/.config/gh/hosts.yml` holds the OAuth token, and it is
excluded by `.chezmoiignore`. Sign in once per machine:

```sh
gh auth login --hostname github.com --git-protocol ssh --web
```

`--git-protocol ssh` matches the keys under `~/.ssh` and the `git@github.com:`
remotes this repo uses. After that, T3 Code picks the token up on the next read;
no restart and no entry in `settings.json` is needed. Verify with:

```sh
gh auth status
gh auth token --hostname github.com >/dev/null && echo "T3 Code can read PRs"
```

Prefer `GH_TOKEN` instead? Export it in the environment the T3 Code server is
started from; T3 Code reads `GH_TOKEN`/`GITHUB_TOKEN` before falling back to `gh`.
Do not put it in this repo or in `settings.json`.

## Secrets

Nothing sensitive belongs in this repo. Scripts that need credentials read them
from the environment, for example:

```sh
export MYSQL_ROOT_PASSWORD=...
./dotfiles_setup/mysql_fingerspot_dev.sh
```

## Notes

- `private_` prefixes tell chezmoi to apply `0600` permissions locally. They are
  **not** encryption: file contents are stored as-is in git.
- `symlink_` files create symlinks, e.g. `~/.claude/skills -> ~/.agents/skills`.
