# dotfiles

Personal dotfiles, managed with [chezmoi](https://chezmoi.io).

## What this repo covers

| Area | Path |
| --- | --- |
| Shell (fish), OMF | `dot_config/private_fish/`, `dot_config/omf/` |
| Desktop (COSMIC, rofi, wofi) | `dot_config/cosmic/`, `dot_config/rofi/`, `dot_config/wofi/` |
| AI agent skills & personas | `dot_agents/`, `dot_claude/`, `dot_pi/`, `dot_omp/` |
| Shared agent instructions | `dot_config/ai/AGENTS.md`, `dot_config/ai/personal.md` |
| T3 Code preferences | `dot_t3/userdata/` |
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
