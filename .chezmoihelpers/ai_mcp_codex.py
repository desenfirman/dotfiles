#!/usr/bin/env python3
"""Splice the shared MCP server list into ~/.codex/config.toml.

Only the block between the markers is owned by this script; everything else in
the file (plugins, projects, node_repl, app settings) is preserved byte for byte.

Source of truth: .chezmoidata/ai-mcp.json (see ai_mcp_registry.py)
"""
import sys
import tomllib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ai_mcp_registry import servers  # noqa: E402

BEGIN = "# >>> ai-mcp managed by chezmoi >>>"
END = "# <<< ai-mcp managed by chezmoi <<<"


def toml_str(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main() -> None:
    try:
        current = sys.stdin.read()
    except Exception:
        current = ""

    lines = [BEGIN]
    for name, spec in servers(sys.argv[1]):
        lines.append(f"[mcp_servers.{name}]")
        if spec.get("transport", "http") == "http":
            lines.append(f"url = {toml_str(spec['url'])}")
            if spec.get("bearerTokenEnvVar"):
                lines.append(
                    f"bearer_token_env_var = {toml_str(spec['bearerTokenEnvVar'])}"
                )
        else:  # stdio
            command = spec["command"]
            lines.append("command = " + toml_str(command[0]))
            lines.append("args = [" + ", ".join(toml_str(a) for a in command[1:]) + "]")
            if spec.get("env"):
                lines.append("")
                lines.append(f"[mcp_servers.{name}.env]")
                for key, value in sorted(spec["env"].items()):
                    lines.append(f"{key} = {toml_str(value)}")
        lines.append("")
    lines.append(END)
    block = "\n".join(lines)

    keep, inside = [], False
    for line in current.splitlines():
        if line.strip() == BEGIN:
            inside = True
            continue
        if line.strip() == END:
            inside = False
            continue
        if not inside:
            keep.append(line)

    if keep:
        out = "\n".join(keep).rstrip() + "\n\n" + block + "\n"
    else:
        out = block + "\n"

    tomllib.loads(out)  # validate: never write broken TOML
    sys.stdout.write(out)


if __name__ == "__main__":
    main()
