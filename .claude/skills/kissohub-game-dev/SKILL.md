---
name: kissohub-game-dev
description: Use when inspecting, debugging, extending, refactoring, documenting, or integrating KissoHub Roblox Lua/Luau modules and standalone tools. Prioritizes The Forge, Survive the Apocalypse, KissoForest, and KissoESP patterns; especially single-instance replacement, cleanup, Rayfield Gen2 UI, ESP tracking, state synchronization, game systems, remotes, and loader integration.
---

# KissoHub Game Development

Work from KissoHub's real implementation, not generic assumptions about Roblox games. The current preferred examples are The Forge, Survive the Apocalypse, and the user-provided standalone KissoForest and KissoESP scripts. Read `references/repo-guide.md` and `references/single-instance-lifecycle.md` before designing a new long-running or re-executable script.

## Mandatory UI framework

- **Rayfield Gen2 is required for all new KissoHub scripts and modules.** Build every new window, tab, section, control, notification, and dashboard element with the repository's current Rayfield Gen2 API and established patterns.
- Do not build a bespoke Roblox-instance UI, a custom ScreenGui framework, or use an older Rayfield API for new work. Do not silently switch to a custom UI if the Gen2 bootstrap fails; inspect the existing Gen2 bootstrap/fallback used by `KissoHub/core.lua` or the target modules, and report a genuine dependency blocker.
- When modifying an existing module, preserve its current UI during non-UI changes. When adding UI to a legacy module, use Rayfield Gen2 for the new controls without performing an unrequested full UI migration. Migrate an existing custom or older UI only when explicitly requested.
- KissoForest and KissoESP remain useful references for ESP tracking, discovery, configuration, lifecycle, and cleanup. Their hand-built UI is legacy reference material, not a pattern for new UI.

## Start here

1. Read references/repo-guide.md to identify the relevant game module and shared loader/core contract.
2. Read references/single-instance-lifecycle.md when creating or modifying a standalone script, persistent UI, ESP, event hooks, RunService connections, or background workers.
3. Read the target module before editing it. For loader, dispatch, or shared UI changes, also inspect loader.lua and KissoHub/core.lua.
4. Use the recent-work exemplars and repository patterns for state, UI, instance discovery, remotes, task loops, cleanup, and visual tracking.
5. Apply the review checklist in the references before reporting completion.

## Required workflow

1. Scope the change. Identify the exact game module, user-visible feature, dependent state, UI controls, remote/instance dependencies, execution entrypoint, and whether the change belongs in a game module, core.lua, or loader.lua.
2. Trace before changing. Follow the current flow from discovery/helper → state → task or event handler → UI control → live stats. Inspect all call sites before changing a helper or shared state field.
3. Choose lifecycle ownership before creating work that survives the current call stack. For a standalone script, use one unique instance registry and a complete idempotent Destroy/Unload routine. For loader-managed modules, coordinate replacement through one loader/core owner rather than adding colliding global guards to every module. Follow references/single-instance-lifecycle.md.
4. Preserve the module's local style. The repository mixes camelCase, PascalCase, and different Rayfield key casing. Keep code changes consistent with the target file, but follow the mandatory Rayfield Gen2 UI rule for all new UI. Do not perform unrelated style migrations.
5. Discover instances defensively. Use the exact hierarchy already observed in the target game module. Guard optional folders, characters, humanoids, prompts, and remotes. Use bounded WaitForChild calls where the existing pattern does so. Never invent a remote name, argument order, attribute, or object path.
6. Keep state explicit. Older modules use local flags; my_coding_company.lua groups feature state in Toggles; survive_the_apocalypse.lua uses State plus SetFeature; the_forge.lua uses broader State/config tables. Follow the target module's pattern. Keep each UI control and its backing state synchronized.
7. Control loops and events. A toggle must stop its work when switched off. Check ownership and feature state inside long batches, choose deliberate wait intervals, bound retries, and throttle repeated remote or prompt actions. Track every long-lived connection and clean up owned resources. Restore modified values when a feature is disabled or the module is torn down.
8. Build UI with Rayfield Gen2. Use the current Gen2 API and the repository's established bootstrap/wrapper patterns for every new window, tab, section, toggle, button, slider, dropdown, notification, and dashboard element. Do not create custom ScreenGui/UI frameworks or fall back to older UI APIs for new work. Use unique persistent flag values, safe defaults, and truthful labels. Preserve an existing legacy UI unless a migration is explicitly requested.
9. Keep live status honest. Update session, feature, player, FPS, ping, counters, and other dashboard values from values the code actually reads. Do not report a successful action until the call succeeds or the game state confirms it.
10. Check integration. If a module is intended to load through loader.lua, verify its filename is registered in KissoHub/core.lua's GAMES table under the correct PlaceId. Do not assume a file in KissoHub/games is automatically supported.
11. Validate and report. Run available syntax/static checks. If no Roblox/Luau runtime or target game session is available, say that the result was statically reviewed but not runtime-tested. Summarize changed files, behavior, validation, and remaining uncertainty.

## Recent-work priorities

- **The Forge** is a primary reference for a complex gameplay module, state/config handling, tracked connections, combat/mining/forge systems, movement restoration, and a top-level re-execution cleanup routine.
- **KissoForest v1.2.0** and **KissoESP v1.0.0** are user-provided standalone reference scripts. They are the clearest examples of namespaced single-instance replacement, tracked connection lifecycles, category-driven ESP, per-instance visual cleanup, owned GUI/world roots, and explicit unload routines. Their source files were provided in conversation and are not part of the repository checkout unless separately added.
- **Survive the Apocalypse v1.11.4** is a primary reference for a broad State table, SetFeature synchronization between UI and state, target/item/drone caches, feature-rich tabs, and a custom quick-action overlay. Its overlay creation guard is not equivalent to a complete script-level replacement/cleanup guard; do not treat it as the lifecycle exemplar.
- Keep the examples distinct. Borrow the pattern that solves the current problem; do not blindly copy a subsystem from another game.

## Repository-specific conventions

- loader.lua fetches KissoHub/core.lua, checks KissoCore.GAMES[game.PlaceId], then fetches KissoHub/games/<module>.lua.
- KissoHub/core.lua contains the supported-game registry, shared cyan/magenta theme, Rayfield bootstrap, and helper builders such as BuildWindow, BuildTags, SafeNotify, QuickToast, BuildHomeTab, and StartLiveRefresh.
- Game modules commonly create their own Rayfield window and Home tab rather than consistently using the shared builders. Do not consolidate them unless explicitly requested.
- Common UI patterns include a Home dashboard, game-specific tabs, notification/toast helpers, toggles, sliders, dropdowns, server utilities, and a 0.5-second live-refresh loop.
- Preserve the KissoHub identity and existing visual language unless the user asks for a redesign.

## Runtime and safety boundary

The current sources contain executor-oriented code as well as ordinary Roblox client APIs. Do not silently present executor-only functions as Roblox Studio APIs. Examples that need runtime awareness include getgenv, loadstring, game:HttpGet, setclipboard, fireproximityprompt, getsenv, getgc, getupvalues, and executor GUI roots such as gethui/CoreGui access.

For work in a Roblox experience the user owns or is authorized to test, prefer Studio-supported APIs and server-authoritative validation. Do not add features intended to bypass another game's anti-cheat, exploit hidden remotes, manipulate other players, or evade platform/game protections. Do not guess or brute-force remote names or payloads. Keep network activity bounded and explain any executor-only dependency clearly.

## Completion standard

A change is complete only when implementation, UI state, lifecycle replacement/cleanup, stop behavior, resource restoration, and loader integration (when applicable) agree. Do not claim that a script was tested in-game unless it actually was.
