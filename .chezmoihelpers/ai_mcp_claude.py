#!/usr/bin/env python3
"""Merge the shared MCP server list into ~/.claude.json (user scope).

Reads the current file on stdin and writes the merged file on stdout. Only the
`mcpServers` entries for names in the registry are touched; every other key
(projects, trust state, onboarding flags) and every hand-added server survives.
Names once managed but now disabled or deleted are removed again.

Source of truth: .chezmoidata/ai-mcp.json (see ai_mcp_registry.py)
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_mcp_registry import load, servers  # noqa: E402


def main() -> None:
    try:
        current = json.load(sys.stdin)
        if not isinstance(current, dict):
            current = {}
    except Exception:
        current = {}

    # Every name the registry knows about, so retired servers get removed.
    known = set(load(sys.argv[1]).get("mcpServers", {}))
    existing = current.setdefault("mcpServers", {})
    for name in known - {n for n, _ in servers(sys.argv[1])}:
        existing.pop(name, None)

    for name, spec in servers(sys.argv[1]):
        if spec.get("transport", "http") == "http":
            entry = {"type": "http", "url": spec["url"]}
            if spec.get("auth") == "bearer":
                entry["headers"] = {
                    "Authorization": "Bearer ${%s}" % spec["bearerTokenEnvVar"]
                }
        else:  # stdio
            command = spec["command"]
            entry = {"type": "stdio", "command": command[0], "args": command[1:]}
            if spec.get("env"):
                entry["env"] = spec["env"]
        existing[name] = entry

    json.dump(current, sys.stdout, indent=2, sort_keys=True)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
