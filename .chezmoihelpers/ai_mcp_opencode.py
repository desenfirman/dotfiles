#!/usr/bin/env python3
"""Merge the shared MCP server list into OpenCode's config (~/.config/opencode/opencode.json).

Reads the current config on stdin and writes the merged config on stdout.
Only the `mcp.servers` map is owned by this script; every other key (the
provider block with its API key, models, anything hand-edited) is preserved.

Source of truth: .chezmoidata/ai-mcp.json (see ai_mcp_registry.py)
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_mcp_registry import servers  # noqa: E402


def main() -> None:
    try:
        config = json.load(sys.stdin)
        if not isinstance(config, dict):
            config = {}
    except Exception:
        config = {}

    rendered = {}
    for name, spec in servers(sys.argv[1]):
        auth = spec.get("auth", "oauth")
        if spec.get("transport", "http") == "http":
            entry = {"type": "remote", "url": spec["url"]}
            if auth == "bearer":
                entry["headers"] = {
                    "Authorization": "Bearer {env:%s}" % spec["bearerTokenEnvVar"]
                }
            elif auth != "oauth":
                entry["oauth"] = False
        else:  # stdio
            entry = {"type": "local", "command": spec["command"]}
            if spec.get("env"):
                entry["environment"] = spec["env"]
        rendered[name] = entry

    config.setdefault("mcp", {})["servers"] = rendered
    json.dump(config, sys.stdout, indent=2)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
