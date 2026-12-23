# KissoHub Game Dev Agent Skill

A portable Agent Skill for inspecting, maintaining, and extending the Roblox Lua/Luau modules in pauloryankeith/KissoHub.

## Project-local installation

This repository mirrors the skill into both project discovery paths:
- .agents/skills/kissohub-game-dev/ — Codex and Google Antigravity.
- .claude/skills/kissohub-game-dev/ — Claude Code.

Open the KissoHub repository root after pulling the commit. The project-local copies are already placed.

## Global installation on Windows

Copy the whole kissohub-game-dev skill folder to one of these locations:

| Agent | Global folder |
|---|---|
| Claude Code | %USERPROFILE%\.claude\skills\kissohub-game-dev\ |
| Codex | %USERPROFILE%\.agents\skills\kissohub-game-dev\ |
| Google Antigravity | %USERPROFILE%\.gemini\config\skills\kissohub-game-dev\ |

PowerShell example for Claude Code (change the destination for Codex or Antigravity):

    New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
    Copy-Item -Recurse .\kissohub-game-dev "$env:USERPROFILE\.claude\skills\kissohub-game-dev"

Antigravity also discovers workspace skills from .agents/skills/. Codex uses .agents/skills/ for project skills and ~/.agents/skills/ for user skills.

## Claude.ai

Claude.ai is a separate installation surface from Claude Code. Where custom Skill uploads are available, upload the ZIP through the product's Skills/Features settings. Installing into .claude/skills/ configures Claude Code, not a Claude.ai workspace.

## Example prompts

- Use kissohub-game-dev to inspect the Ride a Pet egg placement loop and fix the placement issue.
- Use kissohub-game-dev to add a game module and verify loader registration.
- Use kissohub-game-dev to review a feature for task cleanup, remote pacing, and UI state bugs.

The skill includes SKILL.md, references/repo-guide.md, and optional Codex UI metadata.
