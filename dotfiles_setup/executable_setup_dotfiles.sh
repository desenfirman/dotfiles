#!/bin/bash

github_username=desenfirman

echo "Downloading OMF"
curl https://raw.githubusercontent.com/oh-my-fish/oh-my-fish/master/bin/install > install_omf && fish install --noninteractive && rm install_omf

echo "Applying fish config using chezmoi"
chezmoi init --apply $github_username

# Shared MCP server list: node + the stdio servers it names. Runs after the
# first apply so .chezmoidata/ai-mcp.json is already checked out. Without this,
# the obsidian entry fails to launch on a fresh machine.
echo "Provisioning MCP server dependencies"
"${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi/dotfiles_setup/executable_setup_ai_mcp.sh"

# GitHub CLI: T3 Code shells out to `gh auth token` for pull requests, checks and
# reviews. This only installs the binary; the login is per machine and is left to
# the user (gh auth login), never synced from this repo.
echo "Provisioning GitHub CLI"
"${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi/dotfiles_setup/executable_setup_github_cli.sh"

echo "Change sh to fish"
chsh -s $(which fish)

curl -fLo "${XDG_DATA_HOME:-$HOME/.local/share}"/nvim/site/autoload/plug.vim --create-dirs \
       https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
