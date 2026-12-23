---
name: kissohub-game-dev
description: Use when inspecting, debugging, extending, refactoring, documenting, or integrating KissoHub Roblox Lua/Luau game modules; especially Rayfield Gen2 UI, game-specific feature loops, target/loot/egg/drone/mining systems, remotes, loader dispatch, and the shared KissoHub core.
---

# KissoHub Game Development

Work from the repository's real implementation, not generic assumptions about Roblox games. This skill is based on the current KissoHub/games modules and the root loader/core.

## Start here

1. Read references/repo-guide.md to identify the relevant game module and the shared loader/core contract.
2. Read the target module before editing it. For loader, dispatch, or shared UI changes, also inspect loader.lua and KissoHub/core.lua.
3. Use the repository patterns in references/repo-guide.md for state, UI, instance discovery, remotes, task loops, and cleanup.
4. Apply the review checklist at the end of that reference before reporting completion.

## Required workflow

1. Scope the change. Identify the exact game module, user-visible feature, dependent state, UI controls, remote/instance dependencies, and whether the change belongs in a game module, core.lua, or loader.lua.
2. Trace before changing. Follow the current flow from discovery/helper → state → task or event handler → UI control → live stats. Inspect all call sites before changing a helper or shared state field.
3. Preserve the module's local style. The repository mixes camelCase, PascalCase, and different Rayfield key casing across older modules. Keep a focused change consistent with the target file; do not perform unrelated style migrations.
4. Discover instances defensively. Use the exact hierarchy already observed in the target game module. Guard optional folders, characters, humanoids, prompts, and remotes. Use bounded WaitForChild calls where the existing pattern does so. Never invent a remote name, argument order, attribute, or object path.
5. Keep state explicit. Most modules use local feature booleans; my_coding_company.lua and survive_the_apocalypse.lua use central state tables; the_forge.lua has broader state/config tables. Follow the target module's pattern. Keep each UI toggle and its backing state synchronized.
6. Control loops and events. A toggle must stop its work when switched off. Check the toggle inside long batches, choose deliberate wait intervals, bound retries, and throttle repeated remote or prompt actions. Disconnect event connections and restore modified values when a feature is disabled or the module is torn down.
7. Build UI consistently. Use the Rayfield Gen2 APIs and component shapes demonstrated by the target module. Group controls into meaningful tabs/sections, use unique persistent flag values, provide safe defaults, and reuse existing notification/stat helpers where appropriate. Keep labels and descriptions truthful about what the feature actually does.
8. Keep live status honest. Update session, feature, player, FPS, ping, counters, and other dashboard values from values the code actually reads. Do not report a successful action until the call succeeds or the game state confirms it.
9. Check integration. If a module is intended to load through loader.lua, verify its filename is registered in KissoHub/core.lua's GAMES table under the correct PlaceId. Do not assume a file in KissoHub/games is automatically supported.
10. Validate and report. Run available syntax/static checks. If no Roblox/Luau runtime or target game session is available, say that the result was statically reviewed but not runtime-tested. Summarize changed files, behavior, validation, and remaining uncertainty.

## Repository-specific conventions

- loader.lua fetches KissoHub/core.lua, checks KissoCore.GAMES[game.PlaceId], then fetches KissoHub/games/<module>.lua.
- KissoHub/core.lua contains the supported-game registry, shared cyan/magenta theme, Rayfield bootstrap, and helper builders such as BuildWindow, BuildTags, SafeNotify, QuickToast, BuildHomeTab, and StartLiveRefresh.
- Game modules commonly create their own Rayfield window and Home tab rather than consistently using the shared builders. Do not consolidate them unless explicitly requested.
- Common UI patterns include a Home dashboard, game-specific tabs, notification/toast helpers, toggles, sliders, dropdowns, server utilities, and a 0.5-second live-refresh loop.
- Preserve the KissoHub identity and existing visual language unless the user asks for a redesign.

## Runtime and safety boundary

The current repository contains executor-oriented code as well as ordinary Roblox client APIs. Do not silently present executor-only functions as Roblox Studio APIs. Examples that need runtime awareness include loadstring, game:HttpGet, setclipboard, fireproximityprompt, getsenv, getgc, and getupvalues.

For work in a Roblox experience the user owns or is authorized to test, prefer Studio-supported APIs and server-authoritative validation. Do not add features intended to bypass another game's anti-cheat, exploit hidden remotes, manipulate other players, or evade platform/game protections. Do not guess or brute-force remote names or payloads. Keep network activity bounded and explain any executor-only dependency clearly.

## Completion standard

A change is complete only when the implementation, UI state, stop/cleanup behavior, and loader integration (when applicable) agree. Do not claim that a script was tested in-game unless it actually was.
