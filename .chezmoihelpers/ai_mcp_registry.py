#!/usr/bin/env python3
"""Load the shared MCP registry from .chezmoidata/ai-mcp.json.

Every renderer uses this so the three agents can never drift apart.

Tilde and $HOME in stdio command arguments are expanded at render time, which is
what makes a machine-specific absolute path (an Obsidian vault, say) portable:
the registry stores "~/Documents/Vault" and each machine resolves its own $HOME.
"""
import json
import os
import sys
from pathlib import Path

REGISTRY = Path(".chezmoidata") / "ai-mcp.json"


def expand(value):
    """Expand ~ and $HOME inside a single stdio argument.

    The registry stores machine-specific absolute paths portably as
    "notes=$HOME/Documents/Vault"; each machine resolves its own home here,
    because none of the three clients expand $HOME themselves in a command arg.
    """
    if not isinstance(value, str):
        return value
    home = os.path.expanduser("~")
    value = value.replace("${HOME}", home).replace("$HOME", home)
    if value == "~" or value.startswith("~/"):
        value = os.path.expanduser(value)
    return value


def load(source_dir):
    """Return the registry dict, with stdio commands expanded."""
    data = json.loads((Path(source_dir) / REGISTRY).read_text())
    for spec in data.get("mcpServers", {}).values():
        if "command" in spec:
            spec["command"] = [expand(a) for a in spec["command"]]
    return data


def servers(source_dir):
    """Yield (name, spec) for enabled servers, sorted by name."""
    data = load(source_dir)
    for name, spec in sorted(data.get("mcpServers", {}).items()):
        if spec.get("enabled", True):
            yield name, spec


def main():
    # `python3 ai_mcp_registry.py <source-dir>` prints the expanded registry,
    # which is handy for debugging a renderer without applying anything.
    json.dump(load(sys.argv[1]), sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
