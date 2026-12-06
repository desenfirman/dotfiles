#!/bin/bash
#
# Provision the pieces a fresh machine needs for the shared MCP server list.
#
#   ~/.local/share/nodejs/bin/node           node, for every "transport": "stdio"
#   ~/.local/lib/node_modules/obsidian-mcp   the Obsidian vault MCP server
#
# Safe to re-run: every step checks before it installs. The registry itself is
# .chezmoidata/ai-mcp.json; the renderers in .chezmoihelpers/ deploy its entries
# into OpenCode, Claude Code and Codex. This script only supplies the binaries
# those entries name.
#
# Usage: ./dotfiles_setup/executable_setup_ai_mcp.sh
set -euo pipefail

NODE_VERSION="${NODE_VERSION:-26.14.0}"   # latest LTS at the time of writing
NODE_ROOT="$HOME/.local/share/nodejs"
NODE_BIN="$NODE_ROOT/bin/node"
OBSIDIAN_MCP_VERSION="${OBSIDIAN_MCP_VERSION:-2}"

info() { printf '\033[34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[32m  ok\033[0m %s\n' "$*"; }

# --- 1. node, from the official tarball, into ~/.local/share/nodejs ----------
if [ -x "$NODE_BIN" ]; then
  ok "node $("$NODE_BIN" --version) already at $NODE_ROOT"
else
  case "$(uname -m)" in
    x86_64|amd64) arch=x64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo "unsupported architecture: $(uname -m)" >&2; exit 1 ;;
  esac
  name="node-v${NODE_VERSION}-linux-${arch}"
  url="https://nodejs.org/dist/v${NODE_VERSION}/${name}.tar.xz"
  info "installing node v${NODE_VERSION} (${arch}) into ${NODE_ROOT}"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  curl -fsSL "$url" -o "$tmp/node.tar.xz"
  tar -xJf "$tmp/node.tar.xz" -C "$tmp"
  mkdir -p "$(dirname "$NODE_ROOT")"
  rm -rf "$NODE_ROOT"
  mv "$tmp/$name" "$NODE_ROOT"
  for bin in node npm npx; do
    ln -sfn "$NODE_ROOT/bin/$bin" "$HOME/.local/bin/$bin"
  done
  ok "node $("$NODE_BIN" --version) installed"
fi

# node is invoked by absolute path in the registry, but npm and npx still need it
# on PATH while this script runs.
export PATH="$NODE_ROOT/bin:$PATH"

# --- 2. the Obsidian vault MCP server ---------------------------------------
# The registry names an absolute module path, so install to an explicit prefix.
# Do not trust ~/.npmrc: a machine's prefix setting may point at another home.
MCP_PREFIX="$HOME/.local"
MCP_ENTRY="$MCP_PREFIX/lib/node_modules/obsidian-mcp/dist/main.js"
if [ -f "$MCP_ENTRY" ]; then
  ok "obsidian-mcp $(node "$MCP_ENTRY" --version 2>/dev/null) already installed"
else
  info "installing obsidian-mcp@${OBSIDIAN_MCP_VERSION} into $MCP_PREFIX"
  npm install -g --prefix "$MCP_PREFIX" "obsidian-mcp@${OBSIDIAN_MCP_VERSION}"
  ok "obsidian-mcp installed"
fi

if [ ! -f "$MCP_ENTRY" ]; then
  echo "obsidian-mcp did not land at $MCP_ENTRY" >&2
  echo "The registry entry for 'obsidian' names that path; fix one to match." >&2
  exit 1
fi

# --- 3. report, never create on the user's behalf ---------------------------
# The registry names a vault path per machine. Do not invent one: a wrong path
# creates an empty vault on first write. Print what is expected instead.
registry="$(dirname "$(readlink -f "$0")")/../.chezmoidata/ai-mcp.json"
vault="$(
  python3 - "$registry" <<'PY' 2>/dev/null || true
import json, sys
spec = json.load(open(sys.argv[1]))["mcpServers"].get("obsidian", {})
for arg in spec.get("command", []):
    if arg.startswith("notes="):
        print(arg[len("notes="):])
        break
PY
)"
vault="${vault//\$HOME/$HOME}"

info "expected vault: ${vault:-(not configured)}"
if [ -n "$vault" ] && [ -d "$vault/.obsidian" ]; then
  ok "vault exists and is initialized"
elif [ -n "$vault" ] && [ -d "$vault" ]; then
  echo "    the directory exists but has no .obsidian/ marker, so the server"
  echo "    refuses it with VAULT_NOT_INITIALIZED. Open it once in Obsidian, or"
  echo "    run:  mkdir -p \"$vault/.obsidian\""
elif [ -n "$vault" ] && [ -d "$(dirname "$vault")" ]; then
  echo "    parent exists but the vault does not. Create it before using the"
  echo "    obsidian MCP tools:  mkdir -p \"$vault/.obsidian\""
else
  echo "    neither the vault nor its parent exists on this machine. Set the real"
  echo "    path in .chezmoidata/ai-mcp.json, or create the directory above."
fi

info "next: chezmoi apply, then authenticate the per-machine servers"
echo "    opencode mcp auth todoist && opencode mcp auth pluang"
echo "    codex  mcp login todoist"
