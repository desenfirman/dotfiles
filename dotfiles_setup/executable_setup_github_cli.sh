#!/bin/bash
#
# Install the GitHub CLI (`gh`) into ~/.local/share/gh, no root needed.
#
# T3 Code asks `gh` for a GitHub token (`gh auth token`), so pull requests,
# checks and reviews work in the app once this is installed and signed in.
# The login itself is per-machine and never lives in this repo.
#
# Safe to re-run: it skips the download when the target version is installed.
#
# Usage: ./dotfiles_setup/executable_setup_github_cli.sh
set -euo pipefail

GH_VERSION="${GH_VERSION:-2.106.1}"
GH_ROOT="$HOME/.local/share/gh"
GH_BIN="$GH_ROOT/gh"

info() { printf '\033[34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[32m  ok\033[0m %s\n' "$*"; }

installed_version() {
  "$GH_BIN" --version 2>/dev/null | awk 'NR==1 {print $3}'
}

if [ -x "$GH_BIN" ] && [ "$(installed_version)" = "$GH_VERSION" ]; then
  ok "gh $GH_VERSION already at $GH_ROOT"
else
  case "$(uname -m)" in
    x86_64|amd64) arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
  esac
  name="gh_${GH_VERSION}_linux_${arch}"
  url="https://github.com/cli/cli/releases/download/v${GH_VERSION}/${name}.tar.gz"
  info "installing gh ${GH_VERSION} (${arch}) into ${GH_ROOT}"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL "$url" -o "$tmp/gh.tar.gz"
  tar -xzf "$tmp/gh.tar.gz" -C "$tmp"
  mkdir -p "$GH_ROOT"
  install -m 0755 "$tmp/${name}/bin/gh" "$GH_BIN"
  ok "gh ${GH_VERSION} installed"
fi

# ~/.local/bin is already on PATH in this repo's shell config.
mkdir -p "$HOME/.local/bin"
ln -sfn "$GH_BIN" "$HOME/.local/bin/gh"

# --- report, never sign in on the user's behalf -----------------------------
# The token is a per-machine credential: it must be created interactively and
# must never be copied between machines or committed to this repo.
host="github.com"
if gh auth token --hostname "$host" >/dev/null 2>&1; then
  ok "already signed in to $host ($(gh api user --jq .login 2>/dev/null || echo "unknown account"))"
else
  info "not signed in to $host yet"
  echo "    run:  gh auth login --hostname $host --git-protocol ssh --web"
  echo "    T3 Code picks the token up automatically; no restart needed."
fi
