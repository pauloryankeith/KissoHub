# Single-instance lifecycle for KissoHub scripts

This guide captures the replacement/cleanup behavior in the user's recent KissoForest v1.2.0 and KissoESP v1.0.0 uploads, plus The Forge's re-execution cleanup. It is a required design standard for new standalone scripts and any long-running tool expected to be safely re-executed.

## Goal

Executing the same script again should replace the previous run rather than stack a second UI, scan loop, RenderStepped connection, input listener, ESP entry, or worker beside it.

Replacement is a lifecycle contract, not just a GUI duplicate check.

## What the reference scripts do

### KissoForest and KissoESP

Both standalone uploads use:

1. A module-specific key in `getgenv()` with `_G` fallback.
2. A startup check that calls the previous instance's `Destroy()` under `pcall`.
3. A unique key for that script (`__KISSO_FOREST_INSTANCE__` or `__KISSO_ESP_INSTANCE__`).
4. An `Alive` flag and central `Connect(signal, fn)` helper that records connections.
5. Background loops that stop when `Alive` becomes false.
6. A cleanup routine that disconnects listeners, removes tracked visuals, destroys owned GUI/world folders, and clears the registry only when the cleanup token still belongs to that run.
7. A fallback sweep that deletes only the script's own named UI/world roots if the global registry is unavailable.

KissoForest also unbinds its named RenderStep binding and restores its modified environment/player settings before removing its UI.

### The Forge

The Forge uses `genv.KissoHubCleanup` to run the previous cleanup before initializing the new copy. It tracks general and rock connections, stops its workers through `Alive=false`, clears its sub-systems, restores movement, removes temporary objects/ESP/quick UI, and unloads Rayfield.

Treat its generic global cleanup name as an existing implementation detail. New standalone scripts should use unique namespaced keys so one feature cannot accidentally tear down an unrelated script.

### Survive the Apocalypse: important distinction

The inspected Survive the Apocalypse module has `OnScreenUI = OnScreenUI or {}` and its quick-action builder returns early when `OnScreenUI.Gui` is already parented. That is useful to avoid a duplicate overlay, but it does not constitute a full script-level replacement system. Do not assume it stops every loop and disconnects every event listener on re-execution. Preserve its strong state/UI patterns while adding a complete lifecycle when that module is next intentionally refactored.

## Choose a single lifecycle owner

First classify the entrypoint:

- **Standalone script:** the script owns one namespaced global instance record and exposes one idempotent `Destroy`/ `Unload` function.
- **Loader-managed game module:** the loader/core should own replacement of the active game module. The module should expose or register its cleanup routine with that manager. Avoid adding several competing singleton globals at both loader and module level.
- **Nested feature worker:** it should be owned by the module (or feature controller), use a feature flag/token, and be stopped by the module's cleanup. Do not create a second top-level singleton for every sub-feature.

## Recommended standalone structure

Adapt names and runtime assumptions to the target. `getgenv` is executor-specific and is not a Roblox Studio API.

```lua
local ENV = (type(getgenv) == "function" and getgenv()) or _G
local INSTANCE_KEY = "__KISSO_MY_SCRIPT_INSTANCE__"
local VERSION = "1.0.0"

local previous = ENV[INSTANCE_KEY]
if type(previous) == "table" and type(previous.Destroy) == "function" then
    pcall(previous.Destroy)
end
ENV[INSTANCE_KEY] = nil

local InstanceToken = {}
local Alive = true
local Connections = {}
local OwnedObjects = {}

local function IsCurrent()
    local current = ENV[INSTANCE_KEY]
    return Alive
        and type(current) == "table"
        and current.Token == InstanceToken
end

local function Connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(Connections, connection)
    return connection
end

local function Unload()
    if not Alive then return end
    Alive = false -- invalidate loops/callbacks before destroying their resources

    -- First turn off feature state and invalidate nested worker tokens.
    -- Restore every player/world property this script changed.
    -- Disconnect standalone subsystem connections not held in Connections.

    for _, connection in ipairs(Connections) do
        pcall(function() connection:Disconnect() end)
    end
    table.clear(Connections)

    -- Destroy per-instance ESP entries, temporary parts, owned folders and UI.
    -- Unbind named RunService:BindToRenderStep bindings.
    -- Cancel owned tweens/tasks where the runtime supports cancellation.

    local current = ENV[INSTANCE_KEY]
    if type(current) == "table" and current.Token == InstanceToken then
        ENV[INSTANCE_KEY] = nil
    end
end

ENV[INSTANCE_KEY] = {
    Destroy = Unload,
    Token = InstanceToken,
    Version = VERSION,
}
```

The example is a structure, not a complete drop-in script. Add all owned cleanup operations before publishing it as complete. If a callback may run after replacement, have it verify `IsCurrent()` (or an equivalent generation token) before mutating state.

## Required cleanup order

1. **Invalidate first:** set `Alive=false`; turn off feature flags and invalidate worker-generation tokens. This prevents new loop iterations from doing work during teardown.
2. **Stop recurring work:** ensure every loop checks lifecycle ownership and its feature flag. Cancel stored task threads/tweens when appropriate and supported. Never rely on destroying a ScreenGui to stop Lua tasks.
3. **Disconnect all hooks:** RunService, input, ancestry, lighting, remote events, player events, and submodule-specific connections. Use a tracking helper; also track connections held by nested systems.
4. **Restore changed state:** restore original WalkSpeed, JumpPower/JumpHeight, camera distance, Lighting, fog, texture/material, collision, prompt HoldDuration, and other values. Store originals before the first change; do not guess defaults.
5. **Remove tracked output:** disconnect per-object ancestry listeners and destroy each BillboardGui, SelectionBox, Highlight, tracer, marker, platform, or other created instance. Remove entries from tracking tables.
6. **Remove owned roots:** destroy only this script's ScreenGui, world folder, and temporary objects. A fallback name sweep should target exact script-owned names only.
7. **Close framework UI:** call its documented unload/destroy method if the script owns that UI.
8. **Release the registry safely:** clear the global instance record only if its token still matches this run. An older unload must never erase a newer instance record.

Make cleanup idempotent. Calling `Unload()` twice should be harmless. Do not leave a global cleanup function pointing at a dead closure after successful teardown.

## Connection and loop rules

- Route new long-lived `:Connect()` calls through a tracking helper, unless a subsystem explicitly owns and disconnects its own connection.
- Track separate connection groups (e.g. base connections, rock watchers, raid watcher) and clean up every group.
- Use `while IsCurrent() do` or `while Alive and FeatureEnabled do`; do not use unmanaged `while true do` loops for script-owned work.
- Check cancellation inside inner loops, not only at the outer loop boundary.
- Use deliberate wait intervals, bounded batches, throttled warnings, and failure backoff.
- Debounce repeated events and invalidate stale callbacks using generation tokens.
- For dynamically spawned object visuals, store an entry per source Instance and remove all owned visuals as soon as it leaves the data model.
- Avoid unrestricted recursive scans every frame. Prefer watched containers, dirty flags, queued scans, and bounded periodic refresh.

## Re-execution validation checklist

When a real target runtime is available:

1. Execute the script once; record its UI roots, active workers, and connection-owned behaviors.
2. Execute it again without manually unloading the first run.
3. Confirm the previous UI/world roots are gone and exactly one new UI is visible.
4. Confirm old scans, loops, input handlers, render callbacks, and event listeners no longer act.
5. Confirm the new instance remains functional and its registry token is current.
6. Invoke the new Unload twice; confirm it is harmless and leaves no owned UI/visuals/connections behind.
7. Re-execute after unload and confirm a fresh instance starts cleanly.
8. Confirm modified player/world properties are restored on disable and unload.

If no Roblox/executor runtime is available, perform static tracing and clearly report that real re-execution was not tested.
