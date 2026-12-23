# KissoHub repository and recent-work guide

Snapshot inspected from the KissoHub repository on main on 2026-12-24, plus the recent standalone reference files KissoForest v1.2.0 and KissoESP v1.0.0. Line counts and source behavior can change; re-open files before editing. The two standalone reference files were uploaded in conversation and are not currently part of the repository tree.

## Preferred recent-work exemplars

| Source | Best use as a reference | Lifecycle status |
|---|---|---|
| `KissoHub/games/the_forge.lua` v1.9.17 | Complex gameplay module, broad state/config, tracked connections, movement cleanup, mining/combat/forge systems, feature managers. | Has a top-level re-execution guard using `genv.KissoHubCleanup`; cleanup marks `Alive=false`, disconnects tracked connections, restores/clears owned systems, and unloads the window. |
| `KissoHub/games/survive_the_apocalypse.lua` v1.11.4 | Broad `State` table, `SetFeature` synchronization, target/item/drone caches, combat and utility tabs, custom quick-action overlay. | Has an overlay-only duplicate-creation guard (`OnScreenUI.Gui`); the inspected source does not show a full script-level instance registry and teardown. Do not assume all workers/connections are replaced on re-execution. |
| Reference script `KissoForest (1).lua` v1.2.0 | Category-driven ESP, event-assisted scanning, special NPC discovery, navigator, quick-panel behavior, restorable environment/movement settings. Its hand-built UI is legacy only. | Strong namespaced replacement guard and comprehensive unload. |
| Reference script `KissoESP.lua` v1.0.0 | ESP architecture, object tracking, filters, labels/boxes/highlights/tracers, per-instance removal, and configuration. Its hand-built UI is legacy only. | Strong namespaced replacement guard and comprehensive unload. |

Use the reference suited to the feature. The recent files are not interchangeable and should not be copied wholesale into unrelated modules.

## Dispatch and shared code

- loader.lua fetches KissoHub/core.lua, compiles and executes it, reads KissoCore.GAMES[game.PlaceId], then fetches KissoHub/games/<module>.lua.
- KissoHub/core.lua contains the game registry, Rayfield Gen2 bootstrap with fallback, shared cyan/magenta theme, window/tag/notification/home-tab helpers, live refresh, and unsupported-game UI.
- The loader passes KissoCore as an argument to the selected module chunk. Current game modules mostly bootstrap their own Rayfield UI; verify the target module before attempting a shared-core migration.
- Decide whether a script is standalone or loader-managed before adding a singleton. One lifecycle owner should replace the prior run; do not stack independent guards that fight each other.

## Game modules

| File | Lines | Main systems |
|---|---:|---|
| KissoHub/games/anime_monster_collector.lua | 701 | Home, Spirits, Chests, Misc; spirit name/level/HP readers; sorted instance discovery; chest cooldown filtering; selected-target teleport; auto-lock/teleport; chest-opening loop; walk-speed keeper, infinite zoom, anti-void, live stats. |
| KissoHub/games/karinderya.lua | 1,572 | Plot-owner resolution/cache; kitchen/sink/fridge/serve/dining discovery; ingredient catalog and stock; counter/kitchen/NPC/shop/notification remotes; replanning pathfinding and optional noclip; auto-assign, serve, wash, runaway response; prompt-duration watcher/restoration; auto-buy safeguards; notification console and dashboard. |
| KissoHub/games/my_coding_company.lua | 669 | Toggles state table; bounded remote resolver; office lookup fallbacks; software/app inventory extraction; PC collection/upgrade, auto-sell, coding/bubble completion, mining, fishing, meteor collection; preferences, graphics, settings, live stats. |
| KissoHub/games/ride_a_pet.lua | 1,486 | Egg/rarity catalog; plot and remote discovery; grid/row/random placement slots; occupied-position checks; blueprint markers; egg ESP/name labels; stall/plot teleports; auto farm/place/hatch; egg filters, hatch-luck upgrade, top-bar HUD, live stats. |
| KissoHub/games/solo_hunters.lua | 1,589 | Remote-service trees for healing, combat, dungeons, portals, merchants, drops, boss chests, shadow extraction; target cache; attack/skill loops; auto-potion/equip; dungeon start/retry and Demon Castle; chest/drop collection; merchant buying; ESP, graphics, movement, config. |
| KissoHub/games/survive_the_apocalypse.lua | 3,656 | Central State table and SetFeature UI synchronization; zombie/item caches; combat/healing drones and targeting; guard-base streaming; auto-shoot/melee/reload; loot/consumables; ESP; movement/visuals; live stats; custom quick-action overlay. |
| KissoHub/games/the_forge.lua | 3,747 | Config and tracked connections; mob/ore discovery and filters; rock health/mining targets; movement/fly/noclip and restoration; raid retry watcher; dynamic bag/pity stats; Rayfield wrapper helpers; forge minigame; combat, mining, selling, ore ESP, quick action, anti-AFK. |

## Current GAMES registry in KissoHub/core.lua

| PlaceId | Module |
|---:|---|
| 136599248168660 | solo_hunters |
| 109141895577255 | my_coding_company |
| 124216119978534 | ride_a_pet |
| 95517353097886 | anime_monster_collector |
| 116497287371701 | karinderya |
| 90148635862803 | survive_the_apocalypse |
| 116139828947259 | survive_the_apocalypse |

Important: the_forge.lua exists in the games directory but no the_forge entry appears in the inspected GAMES table. Confirm the intended PlaceId and whether it should be loader-managed before adding it. Never guess a PlaceId.

## Lifecycle: single-instance replacement and cleanup

See references/single-instance-lifecycle.md for the full procedure and starter structure.

- KissoForest and KissoESP use `ENV = (getgenv and getgenv()) or _G`, a unique module-specific `INSTANCE_KEY`, call the previous record's `Destroy()` under `pcall`, clear the old record, then later register `{ Destroy = Unload, Token = Unload, Version = VERSION }`.
- Both keep an `Alive` flag and a central `Connections` list through a `Connect(signal, fn)` wrapper. Their loops check `Alive`; unload sets it false, disconnects connections, removes every tracked object's label/box/highlight/tracer, destroys owned UI/world folders, and clears the registry only if its token still belongs to that instance.
- KissoForest additionally unbinds its named RenderStep callback and calls `RestoreMisc(true)` to restore movement, fullbright, fog, and texture changes. Its fallback root sweep removes only its own named UI/world containers if the global registry was lost.
- KissoESP follows the same guard/connection/object cleanup pattern, with its own key and named GUI/world folders.
- The Forge calls `genv.KissoHubCleanup` before setup. Its cleanup sets `Alive=false`, disconnects `Conns` and `rockConns`, disconnects the raid watcher, stops attack/mining/reroll state, restores movement, clears ore/player ESP, removes its temporary platform and quick UI, stops its nested forge worker, and unloads the Rayfield window.
- The Forge's generic `KissoHubCleanup` name is an existing convention in that file, not an ideal universal key. New standalone scripts should use unique namespaced keys. Do not let unrelated modules overwrite one another's cleanup entry.
- Survive the Apocalypse initializes `OnScreenUI = OnScreenUI or {}` and `CreateQuickActionMenu()` returns when `OnScreenUI.Gui` already exists. This prevents creating a second quick-action GUI, but is only an overlay guard; the inspected module does not publish a full `Destroy` registry or set a global lifecycle flag to stop all workers. Its state/UI design is useful, but it is not a complete replacement-lifecycle exemplar.

## Patterns observed in the modules

### Module shape and UI
Most files follow this order: header/version and service references; constants/state/remotes; instance-discovery helpers; movement/interaction/feature helpers; Rayfield window/tags/notifications/tabs/controls; background event/task handlers; live stats and startup notification.

Common Rayfield components are CreateWindow, CreateTag, CreateTab, CreateSection, CreateDivider, CreateStat, CreateToggle, CreateButton, CreateSlider, CreateDropdown, CreateText, CreateConsole, and CreateGroup. Key casing varies between old files. Follow the target file's working style and the current Rayfield Gen2 API.

KissoForest and KissoESP contain hand-built interfaces made from Roblox instances and helpers such as New, Corner, Stroke, and Tween. Treat those interfaces as legacy examples only: they explain existing scripts, but must not be copied or extended for new UI. All new KissoHub UI must use Rayfield Gen2. Preserve an existing custom interface during unrelated maintenance, and migrate it only when explicitly requested. Their owned ScreenGui/world roots and cleanup behavior remain useful lifecycle references.

Anime Monster Collector and core.lua demonstrate the preferred Rayfield Gen2 bootstrap with a fallback; several other modules bootstrap Gen2 directly. Use the current Gen2 bootstrap pattern for new UI, and do not silently replace it with a custom interface or older UI API if it fails. This bootstrap is executor-dependent, not a standard Roblox Studio setup.

### State and toggles
- anime_monster_collector.lua and karinderya.lua use local flags/values.
- my_coding_company.lua groups feature state in Toggles.
- survive_the_apocalypse.lua uses State plus SetFeature to synchronize the internal value and Rayfield toggle references; its quick-action overlay mirrors the same feature state.
- the_forge.lua has broad state/config tables and AddToggle/AddSlider/AddDropdown/AddButton wrappers.
- KissoForest/KissoESP use defaults/config tables, deep-copy/merge/sanitize persisted values, and category-specific settings. Forest explicitly forces automation defaults off on startup so saved config does not start farming unexpectedly.

Keep callbacks and loops tied to the same state. Use unique persisted flag values. If an overlay controls the same feature, synchronize it centrally.

### Discovery, ESP, and remotes
Prefer small helpers that isolate known game hierarchy paths. Examples: Karinderya's cached plot-owner lookup, My Coding Company's office-path fallback, Ride a Pet's plot/egg helpers, Anime Monster Collector's spirit/chest filtering, Survive the Apocalypse's enemy/item/drone caches, The Forge's tracked rock/ore cache, and KissoForest/KissoESP's category path resolvers.

KissoForest/KissoESP maintain a `Tracked[Instance]` entry per object. They resolve a BasePart from a Model/Part, read display name/health, build only needed labels/adornments, react to ChildAdded/ChildRemoved through watched-container events, queue scans to avoid duplicate scan work, and remove stale entries. Each entry owns its ancestry connection and visuals; deleting or streaming out the source instance removes its visuals immediately. KissoForest adds special NPC search, cached deep-name matching, spawn/proximity notifications, navigator targets, and farming navigation.

Do not run unrestricted recursive scans every frame. Prefer cached discovery plus event invalidation, bounded periodic refresh, stale-reference validation, and per-instance cleanup.

Remote references are normally resolved near module startup under ReplicatedStorage folders. Preserve the distinction between RemoteEvent:FireServer and RemoteFunction:InvokeServer. Use only remote names, parameter order, and payload shapes established in the target source or an authorized test. Add nil checks, rate limits, bounded retries, and failure handling.

Karinderya demonstrates prompt validity checks plus recording/restoring original HoldDuration. Restore all changed properties when a feature is disabled.

### Background work
Task loops commonly use task.spawn and a feature flag, with deliberate waits. For robust changes:
- Check lifecycle ownership and the feature flag inside inner loops for prompt stopping.
- Add waits between repeated actions and remote calls.
- Bound work per tick and retries; Karinderya's auto-buy is capped and disables after consecutive failures.
- Use task deadlines for multi-step work.
- Replan when a path is blocked or progress stalls.
- Debounce duplicate event callbacks and expire stale entries.
- Track and disconnect RunService, input, ancestry, and remote-event connections.
- Cancel or invalidate nested workers and restore temporary state when disabling/unloading.
- Avoid unmanaged infinite loops or stale callbacks that keep operating after replacement.

### Movement, visuals, and stats
The modules contain distinct patterns: direct CFrame targeting; Karinderya's PathfindingService replanning; Solo Hunters/Survive target caches; The Forge movement state restoration and Heartbeat work; Ride a Pet grid/row/random placement and blueprint markers; Billboard/Highlight ESP caches. Preserve their differences unless a refactor is requested.

Several Home dashboards refresh every 0.5 seconds. Config is commonly stored in KissoHubFolder with game-specific filenames. Keep persisted keys stable or provide a migration. When changing Lighting, camera, movement, collision, prompts, or other shared properties, capture and restore original values.

### Runtime compatibility
Executor-only examples present in the sources include getgenv, loadstring, game:HttpGet, setclipboard, fireproximityprompt, getsenv, getgc, getupvalues, and gethui. These are not standard Roblox Studio APIs. Mark runtime assumptions explicitly and do not introduce them into Studio-native code without an authorized requirement.

## Review checklist

- Identify the correct module and execution entrypoint; inspect loader.lua/core.lua too when integration or shared behavior changes.
- Decide one owner for replacement and cleanup; do not add conflicting global guards.
- For re-execution, verify the prior UI disappears, prior loops stop, prior connections/hooks disconnect, and the new instance is the only active instance.
- Make Unload/Destroy idempotent; verify unloading twice is safe and an older instance cannot clear a newer registry token.
- Restore original movement, Lighting, camera, prompt, collision, texture, and other changed properties.
- Trace helper → state → worker/event → UI callback → live stats and inspect all call sites.
- Verify paths, classes, attributes, remote types, and argument shapes; do not guess.
- Give each persisted control a unique flag and safe default.
- Guard missing instances, player respawn, missing character parts, and unavailable remotes.
- Ensure toggles stop work promptly; throttle and bound remote/prompt activity and retries.
- Debounce repeated events; destroy temporary UI/ESP/markers and owned runtime objects.
- Synchronize overlay and main UI state.
- Inspect the full diff for unrelated edits, duplicate workers, stale variables, and hard-coded assumptions.
- Run available syntax/static checks and report exact checks.
- Distinguish static review from real Roblox runtime testing; do not claim in-game validation unless performed.
