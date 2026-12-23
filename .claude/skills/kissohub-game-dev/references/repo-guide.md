# KissoHub repository guide

Snapshot inspected from pauloryankeith/KissoHub on main on 2026-12-24. Line counts can change; re-open files before editing.

## Dispatch and shared code

- loader.lua fetches KissoHub/core.lua, compiles and executes it, reads KissoCore.GAMES[game.PlaceId], then fetches KissoHub/games/<module>.lua.
- KissoHub/core.lua contains the game registry, Rayfield Gen2 bootstrap with fallback, shared cyan/magenta theme, window/tag/notification/home-tab helpers, live refresh, and unsupported-game UI.
- The loader passes KissoCore as an argument to the selected module chunk. Current game modules mostly bootstrap their own Rayfield UI; verify the target module before attempting a shared-core migration.

## Game modules

| File | Lines | Main systems |
|---|---:|---|
| KissoHub/games/anime_monster_collector.lua | 701 | Home, Spirits, Chests, Misc; spirit name/level/HP readers; sorted instance discovery; chest cooldown filtering; selected-target teleport; auto-lock/teleport; chest-opening loop; walk-speed keeper, infinite zoom, anti-void, live stats. |
| KissoHub/games/karinderya.lua | 1,572 | Plot-owner resolution/cache; kitchen/sink/fridge/serve/dining discovery; ingredient catalog and stock; counter/kitchen/NPC/shop/notification remotes; replanning pathfinding and optional noclip; auto-assign, serve, wash, runaway response; prompt-duration watcher/restoration; auto-buy safeguards; notification console and dashboard. |
| KissoHub/games/my_coding_company.lua | 669 | Toggles state table; bounded remote resolver; office lookup fallbacks; software/app inventory extraction; PC collection/upgrade, auto-sell, coding/bubble completion, mining, fishing, meteor collection; preferences, graphics, settings, live stats. |
| KissoHub/games/ride_a_pet.lua | 1,486 | Egg/rarity catalog; plot and remote discovery; grid/row/random placement slots; occupied-position checks; blueprint markers; egg ESP/name labels; stall/plot teleports; auto farm/place/hatch; egg filters, hatch-luck upgrade, top-bar HUD, live stats. |
| KissoHub/games/solo_hunters.lua | 1,589 | Remote-service trees for healing, combat, dungeons, portals, merchants, drops, boss chests, shadow extraction; target cache; attack/skill loops; auto-potion/equip; dungeon start/retry and Demon Castle; chest/drop collection; merchant buying; ESP, graphics, movement, config. |
| KissoHub/games/survive_the_apocalypse.lua | 3,656 | Central State table and SetFeature UI synchronization; zombie/item caches; combat/healing drones and targeting; guard-base streaming; auto-shoot/melee/reload; loot/consumables; ESP; movement/visuals; live stats; custom quick-action overlay. |
| KissoHub/games/the_forge.lua | 3,747 | Config and tracked connections; mob/ore discovery and filters; rock health/mining targets; movement/fly/noclip and restoration; raid retry watcher; dynamic bag/pity stats; Rayfield wrapper helpers; forge minigame; combat, mining, selling, ore ESP, quick action, anti-AFK/player ESP. |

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

## Patterns observed in the modules

### Module shape and UI
Most files follow this order: header/version and service references; constants/state/remotes; instance-discovery helpers; movement/interaction/feature helpers; Rayfield window/tags/notifications/tabs/controls; background event/task handlers; live stats and startup notification.

Common UI components are CreateWindow, CreateTag, CreateTab, CreateSection, CreateDivider, CreateStat, CreateToggle, CreateButton, CreateSlider, CreateDropdown, CreateText, CreateConsole, and CreateGroup. Key casing varies between old files. Follow the target file's working style and the current Rayfield Gen2 API.

Anime Monster Collector and core.lua demonstrate Gen2 bootstrap with a fallback; several other modules bootstrap Gen2 directly. This is executor-dependent, not a standard Roblox Studio setup.

### State and toggles
- anime_monster_collector.lua and karinderya.lua use local flags/values.
- my_coding_company.lua groups feature state in Toggles.
- survive_the_apocalypse.lua uses State plus SetFeature to synchronize the internal value and Rayfield toggle references.
- the_forge.lua has broad config/state tables and AddToggle/AddSlider/AddDropdown/AddButton wrappers.

Keep callbacks and loops tied to the same state. Use unique persisted flag values. If an overlay controls the same feature, synchronize it centrally.

### Discovery and remotes
Prefer small helpers that isolate known game hierarchy paths. Examples: Karinderya's cached plot-owner lookup, My Coding Company's office-path fallback, Ride a Pet's plot/egg helpers, Anime Monster Collector's spirit/chest filtering, Survive the Apocalypse's enemy/item/drone caches, and The Forge's tracked rock/ore cache. Revalidate cached instances before use. Do not run unrestricted recursive scans every frame.

Remote references are normally resolved near module startup under ReplicatedStorage folders. Preserve the distinction between RemoteEvent:FireServer and RemoteFunction:InvokeServer. Use only remote names, parameter order, and payload shapes established in the target source or an authorized test. Add nil checks, rate limits, bounded retries, and failure handling.

Karinderya demonstrates prompt validity checks plus recording/restoring original HoldDuration. Restore all changed properties when a feature is disabled.

### Background work
Task loops commonly use task.spawn and a feature flag, with deliberate waits. For robust changes:
- Check the flag inside inner loops for prompt stopping.
- Add waits between repeated actions and remote calls.
- Bound work per tick and retries; Karinderya's auto-buy is capped and disables after consecutive failures.
- Use task deadlines for multi-step work.
- Replan when a path is blocked or progress stalls.
- Debounce duplicate event callbacks and expire stale entries.
- Disconnect event connections and clean up temporary objects.

The Forge demonstrates connection tracking. Prefer tracked connections for new RunService/input/event hooks. Avoid unmanaged infinite loops doing scans or repeated remotes.

### Movement, visuals, and stats
The modules contain distinct patterns: direct CFrame targeting; Karinderya's PathfindingService replanning; Solo Hunters/Survive target caches; The Forge movement state restoration and Heartbeat work; Ride a Pet grid/row/random placement and blueprint markers; Billboard/Highlight ESP caches. Preserve their differences unless a refactor is requested.

Several Home dashboards refresh every 0.5 seconds. Config is commonly stored in KissoHubFolder with game-specific filenames. Keep persisted keys stable or provide a migration. When changing Lighting, camera, movement, collision, prompts, or other shared properties, capture and restore original values.

### Runtime compatibility
Executor-only examples present in the repository include loadstring, game:HttpGet, setclipboard, fireproximityprompt, getsenv, getgc, and getupvalues. These are not standard Roblox Studio APIs. Mark runtime assumptions explicitly and do not introduce them into Studio-native code without an authorized requirement.

## Review checklist

- Identify the correct module; inspect loader.lua/core.lua too when integration or shared behavior changes.
- Trace helper → state → worker/event → UI callback → live stats and inspect all call sites.
- Verify paths, classes, attributes, remote types, and argument shapes; do not guess.
- Give each persisted control a unique flag and safe default.
- Guard missing instances, player respawn, missing character parts, and unavailable remotes.
- Ensure toggles stop work promptly; throttle and bound remote/prompt activity and retries.
- Debounce repeated events; disconnect connections and destroy temporary UI/ESP/markers.
- Restore original property values when disabling features.
- Synchronize overlay and main UI state.
- Inspect the full diff for unrelated edits, duplicate workers, stale variables, and hard-coded assumptions.
- Run available syntax/static checks and report exact checks.
- Distinguish static review from real Roblox runtime testing; do not claim in-game validation unless performed.
