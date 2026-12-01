-- =================================================================
--   KissoHub — The Forge Module v1.9.9 (shared Rayfield Gen2 core)
-- =================================================================
local KissoCore = ...
if type(KissoCore) ~= "table" or not KissoCore.Rayfield or type(KissoCore.BuildWindow) ~= "function" then
    warn("[KissoHub] The Forge module requires the KissoHub core.")
    return
end

-- =================================================================
--   Original The Forge script: v1.9.9 (feature logic preserved)
--   v1.9.9: "Social distancing" (Misc tab) replaces Auto Escape on Low HP: at low HP it
--           flees any direction from nearby mobs, then resumes Auto Attack when healed
--   v1.9.8: Eclipse Boss uses an up + diagonal position with its own Angle / Distance sliders
--   v1.9.7: Auto Sell tab (Greedy Cey: ForceDialogue + RunCommand "SellConfirm")
--   v1.9.6: Raid Auto Retry uses RaidService.RF.Vote:InvokeServer("Retry");
--           Max Retry Attempts now actually used
--   v1.9.5: "Behind" position mode (always stays at the enemy's back);
--           Eclipse Boss is hardcoded to use Behind
--   v1.9.4: Auto Dodge Boss Skills (Moon / Sun / Eclipse Boss, reads their
--           playing animations) + Auto Break Boss Shield (pickaxe the
--           BossShieldPumpkins while the boss's ShieldActive is on)
--   v1.9.3: Follow Teammate (follows a selected player while Auto Attack
--           has no mob to fight; works with Fly, Tween and Pathfinding)
--   v1.9.2: Auto Attack / Auto Mine swing fixed (remote gets tool NAME,
--           tool is equipped from backpack, tool:Activate() always runs,
--           v1.7.4 attack reach restored)
-- =================================================================

local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local UserInputService   = game:GetService("UserInputService")
local Workspace          = game:GetService("Workspace")
local TweenService       = game:GetService("TweenService")
local HttpService        = game:GetService("HttpService")
local PathfindingService = game:GetService("PathfindingService")

local LocalPlayer = Players.LocalPlayer

-- Re-execution guard: tear down any previous instance first
local genv = (getgenv and getgenv()) or _G
if genv.KissoHubCleanup then
    pcall(genv.KissoHubCleanup)
    genv.KissoHubCleanup = nil
end
local Alive = true
local Conns = {}
local function Track(c)
    table.insert(Conns, c)
    return c
end

-- Use the single Rayfield instance loaded by KissoHub core.
local Rayfield = KissoCore.Rayfield
local Window = nil
if not Rayfield then
    Alive = false
    warn("[KissoHub] Shared Rayfield instance is unavailable.")
    return
end

local ToolActivated
task.spawn(function()
    pcall(function()
        ToolActivated = ReplicatedStorage:WaitForChild("Shared")
            :WaitForChild("Packages"):WaitForChild("Knit")
            :WaitForChild("Services"):WaitForChild("ToolService")
            :WaitForChild("RF"):WaitForChild("ToolActivated")
    end)
end)

-- Forward declarations (kept local so nothing leaks into the global env)
local QuickBtn, QuickGui = nil, nil
local SetEscapeMode, UpdateQuickBtn, CreateQuickButton, ClearOreBillboards

-- =================================================================
-- CONFIG
-- =================================================================
local HardcodedRocks = {
    "Pebble", "Rock", "Boulder", "Lucky Block",
    "Basalt Rock", "Basalt Core", "Basalt Vein", "Earth Crystal", "Cyan Crystal",
    "Crimson Crystal", "Violet Crystal", "Light Crystal", "Volcanic Rock",
    "Icy Pebble", "Icy Rock", "Icy Boulder", "Small Ice Crystal", "Medium Ice Crystal",
    "Large Ice Crystal", "Iceberg", "Small Red Crystal", "Corruption Crystal",
    "Floating Crystal", "Medium Red Crystal", "Large Red Crystal", "Heart Of The Island",
    "Bamboo Pebble", "Bamboo Rock", "Bamboo Boulder", "Hana Pebble", "Glowy Rock",
    "Blossom Boulder", "Spirit Rock", "Soul Boulder", "Sakura Crystal", "Thunder Core",
    "Eclipse Rock", "Moon Stone",
}
table.sort(HardcodedRocks)

local ConfigFolder = "KissoHub"
local ConfigFile   = ConfigFolder .. "/TheForgeConfig.json"
local POSITION_MODES   = {"Above", "Below", "Orbit", "Diagonal", "Behind"}
local ATTACK_MOVEMENTS = {"Fly (Classic)", "Tween", "Pathfinding"}

local State = {
    AutoAttack = false, TargetMobsArray = {}, TargetMobs = {},
    AttackRange = 100, NearbyAttack = false, NearbyRange = 100,
    AttackMovement = "Fly (Classic)", ConfigVersion = 4,
    PositionMode = "Above", Distance = 10, FlySpeed = 50,
    AboveOffset = 3.5, BelowOffset = 2.0, OrbitSpeed = 1.5,
    AntiVoid = true, AntiVoidY = -50,
    DiagonalAngle = 35, DiagonalRotSpeed = 1.0,
    EclipseAngle = 40, EclipseDistance = 15,
    EscapeHeight = 60, ShowQuickButton = true,
    SocialDistancing = false, SocialRange = 40, SocialTriggerHP = 35, SocialResumeHP = 80,
    AutoMine = false, AutoEquipPickaxe = true, AutoHitCritical = false,
    MiningStandoff = 6, MiningMovement = "Tween", MiningFloat = true, MiningFloatHeight = 0, FloatMethod = "Anchor", MineRange = 500, SwingSpeed = 0.15, RockStopHP = 0,
    OreFilterRocksArray = {}, OreFilterRocks = {},
    SkipFilterRocksArray = {}, SkipFilterRocks = {},
    RockFilterArray = {}, RockFilter = {},
    SkipRock = false, SkipRockOreArray = {}, SkipRockOreMap = {},
    OreESP = false, OreESPColor = Color3.fromRGB(255, 200, 80),
    AutoRetry = false, AutoRetryOnlyOnWin = false, AutoRetryDelay = 1.5, AutoRetryMaxAttempts = 3,
    AutoSell = false, SellMode = "Sell Selected", SellOresArray = {}, SellKeep = 0,
    SellInterval = 120, SellGoToMerchant = true,
    FollowTeammate = false, FollowPlayerName = "", FollowDistance = 8,
    AutoDodgeBoss = false, DodgeCombos = false, DodgeRange = 120, AutoBreakShield = false,
}

local _savePending = false
local function SaveConfig()
    if _savePending then return end
    _savePending = true
    task.delay(0.5, function()
        _savePending = false
        if not isfolder(ConfigFolder) then makefolder(ConfigFolder) end
        -- JSONEncode can't serialize Color3 (or other Roblox datatypes); strip them
        local copy = {}
        for k, v in pairs(State) do
            local t = typeof(v)
            if t ~= "Color3" and t ~= "Vector3" and t ~= "Instance" then
                copy[k] = v
            end
        end
        pcall(function() writefile(ConfigFile, HttpService:JSONEncode(copy)) end)
    end)
end

local function LoadConfig()
    if isfile(ConfigFile) then
        pcall(function()
            local data = HttpService:JSONDecode(readfile(ConfigFile))
            for k, v in pairs(data) do
                if k ~= "OreESPColor" then State[k] = v end
            end
            State.PitchedLook = nil
            State.CameraNoclip = nil
            State.DynamicInterval = nil
            State.AutoEscapeLowHP = nil   -- removed in v1.9.9 (replaced by Social distancing)
            State.LowHPThreshold = nil
            State.LowHPResume = nil
            if not table.find(POSITION_MODES, State.PositionMode) then State.PositionMode = "Above" end
            if (tonumber(data.ConfigVersion) or 0) < 3 and State.AttackMovement == "Tween" then State.AttackMovement = "Fly (Classic)" end
            State.ConfigVersion = 4
            if not table.find(ATTACK_MOVEMENTS, State.AttackMovement) then State.AttackMovement = "Fly (Classic)" end
            State.SkipRock = State.SkipRock or false
            State.SkipRockOreArray = State.SkipRockOreArray or {}
            State.OreFilterRocksArray = State.OreFilterRocksArray or {}
            State.OreFilterRocks = {}
            for _, n in ipairs(State.OreFilterRocksArray) do State.OreFilterRocks[n] = true end
            State.SkipFilterRocksArray = State.SkipFilterRocksArray or {}
            State.SkipFilterRocks = {}
            for _, n in ipairs(State.SkipFilterRocksArray) do State.SkipFilterRocks[n] = true end
            State.SkipRockOreMap = State.SkipRockOreMap or {}
            State.OreESP = State.OreESP or false
            if State.FloatMethod ~= "Anchor" and State.FloatMethod ~= "Platform" then State.FloatMethod = "Anchor" end
            if State.TargetMobsArray then
                table.clear(State.TargetMobs)
                for _, n in ipairs(State.TargetMobsArray) do State.TargetMobs[n] = true end
            end
            if State.RockFilterArray then
                table.clear(State.RockFilter)
                for _, n in ipairs(State.RockFilterArray) do State.RockFilter[n] = true end
            end
            if State.SkipRockOreArray then
                table.clear(State.SkipRockOreMap)
                for _, n in ipairs(State.SkipRockOreArray) do State.SkipRockOreMap[n] = true end
            end
        end)
    end
end
LoadConfig()

-- =================================================================
-- HELPERS
-- =================================================================
local NoclipConnection = nil
local NoclipCache = setmetatable({}, { __mode = "k" })

local orbitAngle = 0
local lastFlatLook = Vector3.new(0, 0, -1)
local RESPAWN_HOLD_SECONDS = 5
local respawnHoldUntil = 0
local diagonalAzimuth = 0
local diagonalDirection = 1
local diagonalFlipAt = 0
local ESCAPE_KEY = Enum.KeyCode.X
local EscapeMode = false
local DodgeActive = false   -- true while a boss skill is being dodged (separate from manual escape)
local DodgeSkill = nil
local ShieldPumpkin = nil  -- BossShieldPumpkin currently being broken
local MineHoldRock, MineHoldCF = nil, nil  -- float-mining hover spot
local MinePlatform = nil                   -- invisible part used by Float Method = "Platform"
local Sell = { Busy = false, Replica = nil, LastScan = 0, LastSell = 0 }  -- Auto Sell (fields filled later)
local Social = { Active = false, Goal = nil }   -- Social distancing (fields filled later)
local function IsEscaping() return EscapeMode or DodgeActive or Social.Active end
local escapeAnchor = nil
local lastSafePosition = Vector3.new(0, 50, 0)
local voidRecoveryUntil = 0
local MoveState = "none"
local ActiveTween = nil
local Gliding = false
local LockedTarget = nil
local TweenTarget = nil
local FollowChar = nil   -- teammate character to trail when there is no mob
local holdCF = nil
local alignPos = nil
local alignOri = nil
local attach0 = nil
local TargetBlacklist = setmetatable({}, { __mode = "k" })
local walkWaypoints = nil
local walkIndex = 1
local walkGoalPos = nil
local walkLastCompute = 0
local walkStuckSince = nil
local walkWarnAt = 0

-- Blacklist tuning
local BLACKLIST_NO_DAMAGE   = 8   -- in range but target health not dropping
local BLACKLIST_NO_PROGRESS = 8   -- out of range and not getting closer
local BLACKLIST_SECONDS     = 15
local lockMob, lockHP, lockHPAt, lockBest, lockBestAt = nil, 0, 0, math.huge, 0

local function GetBaseMobName(name)
    return (string.gsub(name, "%d+$", ""))
end

local function IsBlacklisted(mob)
    local expiry = TargetBlacklist[mob]
    if not expiry then return false end
    if os.clock() >= expiry then TargetBlacklist[mob] = nil; return false end
    return true
end

-- Rock cache (avoids GetDescendants() on every tick)
local RocksFolder = nil
local RockModels, RockParts = {}, {}
local rockConns = {}
local OreCache = setmetatable({}, { __mode = "k" })

local function TrackRockInstance(d)
    if d:IsA("Model") then
        RockModels[d] = true
    elseif d:IsA("BasePart") then
        RockParts[d] = true
    end
end

local function UntrackRockInstance(d)
    RockModels[d] = nil
    RockParts[d] = nil
    OreCache[d] = nil
end

local function AttachRocksFolder(folder)
    for _, c in ipairs(rockConns) do pcall(function() c:Disconnect() end) end
    table.clear(rockConns)
    table.clear(RockModels)
    table.clear(RockParts)
    RocksFolder = folder
    if not folder then return end
    for _, d in ipairs(folder:GetDescendants()) do TrackRockInstance(d) end
    table.insert(rockConns, folder.DescendantAdded:Connect(TrackRockInstance))
    table.insert(rockConns, folder.DescendantRemoving:Connect(UntrackRockInstance))
end

AttachRocksFolder(Workspace:FindFirstChild("Rocks"))
task.spawn(function()
    while Alive do
        task.wait(2)
        local f = Workspace:FindFirstChild("Rocks")
        if f ~= RocksFolder then pcall(AttachRocksFolder, f) end
    end
end)

local function ComputeRockOre(rock)
    for _, attr in ipairs({"Ore", "OreType", "Type"}) do
        local v = rock:GetAttribute(attr)
        if type(v) == "string" and v ~= "" then return v end
    end
    for _, child in ipairs(rock:GetDescendants()) do
        if child.Name == "Ore" or child:GetAttribute("Ore") ~= nil then
            for _, attr in ipairs({"Ore", "OreType", "Type"}) do
                local v = child:GetAttribute(attr)
                if type(v) == "string" and v ~= "" then return v end
            end
            local mat = child:GetAttribute("Material")
            if type(mat) == "string" and mat ~= "" then return mat end
        end
    end
    return nil
end

-- Rock bookkeeping (weak keys so dead rocks drop out on their own)
local function weak() return setmetatable({}, { __mode = "k" }) end
local RK = {
    LastHP = weak(),       -- health seen on the last scan
    Skipped = weak(),      -- skipped by the ore filter
    RecoveredAt = weak(),  -- when a skipped rock healed back up
    SkipUntil = weak(),    -- temp skip: no damage landing
}

-- Called on every scan: a rock whose health went UP has recovered, so its old ore is stale
-- (that cached ore is what kept recovered rocks skipped forever and stopped auto mine)
local function NoteRockHealth(rock, health)
    if health == nil then return end
    local last = RK.LastHP[rock]
    if last and health > last + 1 then
        OreCache[rock] = nil
        if RK.Skipped[rock] then
            RK.Skipped[rock] = nil
            RK.RecoveredAt[rock] = os.clock()
        end
        RK.SkipUntil[rock] = nil
    end
    RK.LastHP[rock] = health
end

local function GetRockOre(rock)
    if not rock or not rock.Parent then return nil end
    local cached = OreCache[rock]
    if cached then return cached end
    local ore = ComputeRockOre(rock)
    if ore then OreCache[rock] = ore end
    return ore
end

-- Every ore revealed on the rock so far (rocks show ores one by one as they lose HP).
-- Read live, not cached, because new ores keep appearing while you mine.
local function GetRockOres(rock)
    local found = {}
    for _, attr in ipairs({"Ore", "OreType", "Type"}) do
        local v = rock:GetAttribute(attr)
        if type(v) == "string" and v ~= "" then found[v] = true end
    end
    for _, child in ipairs(rock:GetDescendants()) do
        if child.Name == "Ore" or child:GetAttribute("Ore") ~= nil then
            local v = child:GetAttribute("Ore") or child:GetAttribute("OreType") or child:GetAttribute("Type")
                or child:GetAttribute("Material")
            if type(v) == "string" and v ~= "" then found[v] = true end
        end
    end
    return found
end

-- Ore filter applies to this rock? Needs Skip Rock on + ores picked. "Ore Filter Rock" limits it
-- to the chosen rock types (empty = every rock); other rocks are just mined normally.
local function OreFilterOn(rock)
    if not (State.SkipRock and next(State.SkipRockOreMap) ~= nil) then return false end
    if next(State.OreFilterRocks) == nil then return true end
    return rock ~= nil and State.OreFilterRocks[GetBaseMobName(rock.Name)] == true
end

-- any revealed ore on the Only Mine list?
local function HasWantedOre(rock)
    for ore in pairs(GetRockOres(rock)) do
        if State.SkipRockOreMap[ore] then return true end
    end
    return false
end

local function RockHPPercent(rock)
    local hp, maxHp = rock:GetAttribute("Health"), rock:GetAttribute("MaxHealth")
    if type(hp) ~= "number" or type(maxHp) ~= "number" or maxHp <= 0 then return nil end
    return hp / maxHp * 100
end

-- true = rock is at/below the Stop at HP % slider (0 = off). A rock with a wanted ore
-- (Skip Rock on) is mined to the end. Marked skipped so it jumps the queue once recovered.
local function RockBelowStop(rock)
    local stop = tonumber(State.RockStopHP) or 0
    if stop <= 0 then return false end
    -- "Rock Skip Filter": only the chosen rock types stop at the HP % (empty = all rocks)
    if next(State.SkipFilterRocks) ~= nil and not State.SkipFilterRocks[GetBaseMobName(rock.Name)] then
        return false
    end
    local pct = RockHPPercent(rock)
    if not pct or pct > stop then return false end
    if OreFilterOn(rock) and HasWantedOre(rock) then return false end
    RK.Skipped[rock] = true
    return true
end

-- Ore filter decision.
--  * Stop at HP % set: decide only once the rock reaches that %, looking at ALL ores
--    revealed by then (it used to skip the moment the first unwanted ore appeared).
--  * Slider off (0): skip once ores have appeared and none of them is wanted.
local function OreUnwanted(rock)
    if not OreFilterOn(rock) then return false end
    local stop = tonumber(State.RockStopHP) or 0
    if stop > 0 then
        local pct = RockHPPercent(rock)
        if pct and pct > stop then return false end   -- not at the check point yet: keep mining
    end
    local ores = GetRockOres(rock)
    if next(ores) == nil then return false end        -- nothing revealed yet
    for ore in pairs(ores) do
        if State.SkipRockOreMap[ore] then return false end
    end
    RK.Skipped[rock] = true
    return true
end

local HardcodedOres = {
    "Aetherit", "Aidaite", "Aite", "Amethyst", "Ancienite", "Aqujade", "Arcane Crystal",
    "Aurelia-no-Ki", "Azuryxite", "Bamboo", "Bananite", "Blue Crystal", "Blue Gem Quill",
    "Cardboardite", "Ceyite", "Cobalt", "Coinite", "Copper", "Crimson Crystal", "Crimsonite",
    "Cryptex", "Cuprite", "Cursed Orb", "Cyanite Jade", "Darkryte", "Demonite", "Desert Lapis",
    "Diamond", "Dorabell", "Dunewhirl Fossil", "Duquack", "Duranite", "Dustshard", "Earthite",
    "Emerald", "Etherealite", "Evil Eye", "Ewalkerite", "Eye Ore", "Fichilliugeromoriteite",
    "Fichillium", "Fierce Jade", "Fireatacckite", "Fireite", "Frogite", "Frost Fossil", "Fruite",
    "Galestor", "Gargantuan", "Gold", "Graphite", "Green Crystal", "Gulabite",
    "Heart Of The Island", "Heat Steel", "Heavenite", "Heavenly Orb", "Holy Iris", "Iceite",
    "Invertite", "Iron", "Kitsunite", "Kyomutite", "Kyubite", "Lapis Lazuli", "Larimar",
    "Lgarite", "Lightite", "Lucky Cat", "Magenta Crystal", "Magit", "Magmaite", "Malachite",
    "Marblite", "Melonite", "Merfarukite", "Meteorite", "Mistvein", "Moltenfrost", "Moon Stone",
    "Mosasaursit", "Mushroomite", "Mythril", "Neurotite", "North Star", "Obsidian", "Onite",
    "Onyx", "Orange Crystal", "Platinum", "Poopite", "Pumice", "Quartz", "Rainbow Crystal",
    "Rivalite", "Rock Seed", "Roosite", "Root Spire", "Ruby", "Ruined Mask", "Ryuseki",
    "Sakuranite", "Sanctis", "Sand Stone", "Sapphire", "Scheelite", "Sealed Curse", "Seedheart",
    "Shikanite", "Silver", "Snowite", "Stolen Heart", "Stone", "Sulfur", "Sun Stone", "Suryafal",
    "Takiseki", "Tide Carve", "Tiger's Eye", "Tin", "Titanium", "Topaz", "Tungsten", "Umutite",
    "Uranium", "Velchire", "Viridite", "Voidfractal", "Voidstar", "Volcanic Rock", "Water Stone",
    "Wraith", "Zenstone",
}

local function GetKnownOres()
    local names, seen = {}, {}
    local function add(n)
        if type(n) == "string" and n ~= "" and not seen[n] then
            seen[n] = true
            table.insert(names, n)
        end
    end
    pcall(function()
        local Shared = ReplicatedStorage:FindFirstChild("Shared")
        local Data = Shared and Shared:FindFirstChild("Data")
        local Ore = Data and Data:FindFirstChild("Ore")
        if not Ore then return end
        local OreTable = Ore
        if Ore:IsA("ModuleScript") then
            local ok, res = pcall(require, Ore)
            if ok then OreTable = res end
        end
        if type(OreTable) ~= "table" then return end
        local function walk(tbl, depth)
            if type(tbl) ~= "table" or depth > 5 then return end
            for k, v in pairs(tbl) do
                if type(v) == "table" then
                    if v.Color or v.Rarity or v.Tier or v.Name or v.SellPrice or v.Value or v.Health or v.BaseHealth or v.Weight or v.Damage then
                        local nm = v.Name
                        if type(nm) ~= "string" or nm == "" then
                            if type(k) == "string" then nm = k end
                        end
                        add(nm)
                    else
                        walk(v, depth + 1)
                    end
                end
            end
        end
        walk(OreTable, 0)
    end)
    local rocksFolder = Workspace:FindFirstChild("Rocks")
    if rocksFolder then
        for _, desc in ipairs(rocksFolder:GetDescendants()) do
            local ore = desc:GetAttribute("Ore")
            if type(ore) == "string" and ore ~= "" then add(ore) end
        end
    end
    for _, n in ipairs(HardcodedOres) do add(n) end
    table.sort(names)
    return names
end

local HARD_CODED_MOBS = {
    "Zombie","Elite Zombie","Delver Zombie","Brute Zombie",
    "Bomber","Skeleton Rogue","Axe Skeleton","Deathaxe Skeleton",
    "Elite Rogue Skeleton","Elite Deathaxe Skeleton","Blight Pyromancer",
    "Reaper","Skeleton King","Slime","Blazing Slime",
    "Crystal Spider","Diamond Spider","Prismarine Spider",
    "Common Orc","Elite Orc","Yeti","Crystal Golem","Cthulhu","Skeleton Pirate","Golem",
    "Mini Demonic Spider","Demonic Spider","Demonic Queen Spider",
    "Mountain Ape","Savage Ape","Samurai Ape","Monk Panda",
    "Brute Oni","Frostburn Oni","Warlord Oni","Hellflame Oni",
    "Pale Oni","Spirit Golem","Hellbringer","Asura's Incarnate",
    "Abyssal Watcher","Crystal Centipede","Galaxite Behemoth",
    "Abyss Juggernaut","Abyss Mage",
    "Eclipse Boss","Moon Boss","Sun Boss",
}

local function BuildMobOptions()
    local names, seen = {}, {}
    local function add(n)
        if type(n) == "string" and n ~= "" and not seen[n] then
            seen[n] = true
            table.insert(names, n)
        end
    end
    for _, n in ipairs(HARD_CODED_MOBS) do add(n) end
    pcall(function()
        local Shared = ReplicatedStorage:FindFirstChild("Shared")
        local Data = Shared and Shared:FindFirstChild("Data")
        if not Data then return end
        for _, modName in ipairs({"Mobs", "Enemies", "MobData", "Monsters"}) do
            local mod = Data:FindFirstChild(modName)
            if mod and mod:IsA("ModuleScript") then
                local ok, res = pcall(require, mod)
                if ok and type(res) == "table" then
                    for key, entry in pairs(res) do
                        if type(entry) == "table" then
                            if type(entry.Name) == "string" then add(entry.Name) end
                            if type(entry.ShortName) == "string" then add(entry.ShortName) end
                            if type(key) == "string" then add(key) end
                        end
                    end
                end
            end
        end
    end)
    pcall(function()
        local living = Workspace:FindFirstChild("Living")
        if living then
            for _, m in ipairs(living:GetChildren()) do
                if m:IsA("Model") and m:GetAttribute("IsNpc") == true then
                    add(GetBaseMobName(m.Name))
                end
            end
        end
    end)
    table.sort(names)
    return names
end

local function GetChar()
    local char = LocalPlayer.Character
    return char,
        char and char:FindFirstChild("HumanoidRootPart"),
        char and char:FindFirstChildOfClass("Humanoid")
end

local function SetNoclip(state)
    if state then
        if not NoclipConnection then
            NoclipConnection = RunService.Stepped:Connect(function()
                local char = LocalPlayer.Character
                if not char then return end
                for _, part in ipairs(char:GetDescendants()) do
                    if part:IsA("BasePart") then
                        if not NoclipCache[part] then
                            NoclipCache[part] = {part.CanCollide, part.CanTouch, part.CanQuery}
                        end
                        part.CanCollide = false
                        part.CanTouch = false
                        part.CanQuery = false
                    end
                end
            end)
        end
    else
        if NoclipConnection then NoclipConnection:Disconnect(); NoclipConnection = nil end
        for part, orig in pairs(NoclipCache) do
            if part.Parent then
                part.CanCollide = orig[1]
                part.CanTouch = orig[2]
                part.CanQuery = orig[3]
            end
        end
        table.clear(NoclipCache)
    end
end

local function DisableRagdoll()
    local _, _, hum = GetChar()
    if hum then
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
            hum:SetStateEnabled(Enum.HumanoidStateType.PlatformStanding, false)
        end)
    end
end

local function CancelActiveTween()
    if ActiveTween then
        pcall(function() ActiveTween:Cancel() end)
        ActiveTween = nil
    end
end

local function StopWalking()
    walkWaypoints = nil
    walkIndex = 1
    walkGoalPos = nil
    walkLastCompute = 0
    walkStuckSince = nil
end

local function RestoreMovementState()
    local wasWalking = (MoveState == "walk")
    CancelActiveTween()
    StopWalking()
    SetNoclip(false)
    MoveState = "none"
    TweenTarget = nil
    holdCF = nil
    if alignPos then pcall(function() alignPos:Destroy() end); alignPos = nil end
    if alignOri then pcall(function() alignOri:Destroy() end); alignOri = nil end
    if attach0 then pcall(function() attach0:Destroy() end); attach0 = nil end
    local _, hrp, hum = GetChar()
    if hrp then
        hrp.Anchored = false
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end
    if hum then
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
            hum:SetStateEnabled(Enum.HumanoidStateType.PlatformStanding, true)
        end)
        hum.PlatformStand = false
        if wasWalking and hrp then
            pcall(function() hum:MoveTo(hrp.Position) end)
        end
        if hum.Health > 0 then
            pcall(function()
                local s = hum:GetState()
                if s == Enum.HumanoidStateType.PlatformStanding
                    or s == Enum.HumanoidStateType.Physics
                    or s == Enum.HumanoidStateType.Ragdoll
                    or s == Enum.HumanoidStateType.FallingDown then
                    hum:ChangeState(Enum.HumanoidStateType.Running)
                end
            end)
        end
    end
end

local function SetupFly(hrp)
    if alignPos then pcall(function() alignPos:Destroy() end) end
    if alignOri then pcall(function() alignOri:Destroy() end) end
    if attach0 then pcall(function() attach0:Destroy() end) end
    attach0 = Instance.new("Attachment", hrp)
    alignPos = Instance.new("AlignPosition", hrp)
    alignPos.Attachment0 = attach0
    alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
    alignPos.MaxForce = math.huge
    alignPos.Responsiveness = 50
    alignPos.Position = hrp.Position
    alignPos.MaxVelocity = State.FlySpeed * 2
    alignOri = Instance.new("AlignOrientation", hrp)
    alignOri.Attachment0 = attach0
    alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
    alignOri.MaxTorque = math.huge
    alignOri.Responsiveness = 50
    alignOri.CFrame = hrp.CFrame
end

local function EnsureMoveState(desired)
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    if desired == "tween" then
        if MoveState ~= "tween" then RestoreMovementState(); MoveState = "tween" end
        SetNoclip(true); DisableRagdoll()
        if hrp.Anchored then hrp.Anchored = false end
        if not hum.PlatformStand then hum.PlatformStand = true end
    elseif desired == "fly" then
        if MoveState ~= "fly" then RestoreMovementState(); MoveState = "fly" end
        SetNoclip(true); DisableRagdoll()
        if hrp.Anchored then hrp.Anchored = false end
        if not (alignPos and alignPos.Parent and alignOri and alignOri.Parent) then SetupFly(hrp) end
        if not hum.PlatformStand then hum.PlatformStand = true end
    elseif desired == "walk" then
        if MoveState ~= "walk" then RestoreMovementState(); MoveState = "walk" end
        if hrp.Anchored then hrp.Anchored = false end
        if hum.PlatformStand then hum.PlatformStand = false end
    else
        if MoveState ~= "none" then RestoreMovementState() end
    end
end

local function BuildLookCFrame(fromPos, lookAtPos, hrp)
    local toMob = lookAtPos - fromPos
    if toMob.Magnitude <= 0.1 then
        return CFrame.new(fromPos) * (hrp.CFrame - hrp.CFrame.Position)
    end
    local lookVec = toMob.Unit
    local horiz = Vector3.new(lookVec.X, 0, lookVec.Z)
    if horiz.Magnitude < 0.5 then
        return CFrame.lookAt(fromPos, lookAtPos, lastFlatLook)
    end
    lastFlatLook = horiz.Unit
    return CFrame.lookAt(fromPos, lookAtPos)
end

-- Spot State.Distance studs straight behind the mob, at its height. Uses the root part's
-- facing (flattened) and is recomputed every frame, so it follows every turn.
local function BehindPos(mob, dist)
    local root = mob:FindFirstChild("HumanoidRootPart") or mob.PrimaryPart
    local cf = root and root.CFrame or mob:GetPivot()
    local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
    return cf.Position - look.Unit * (dist or State.Distance)
end

-- Eclipse Boss spot: EclipseDistance studs away, EclipseAngle degrees ABOVE the horizontal,
-- on the boss's back side. Recomputed every frame, so it follows every turn.
-- Angle 0 = straight behind, 90 = straight above.
local function EclipseDiagPos(mob)
    local theta = math.rad(math.clamp(State.EclipseAngle, 0, 89))
    local d = State.EclipseDistance
    local flat = BehindPos(mob, math.cos(theta) * d)
    return flat + Vector3.new(0, math.sin(theta) * d, 0)
end

-- Hardcoded: Eclipse Boss always uses "EclipseDiag" (up + diagonal), whatever Position Mode is set to
local function IsEclipseBoss(mob)
    if not mob or not mob:IsA("Model") then return false end
    if GetBaseMobName(mob.Name) == "Eclipse Boss" or mob.Name == "Eclipse Sovereign" then return true end
    local dn = mob:GetAttribute("DisplayName")
    return dn == "Eclipse Sovereign" or dn == "Eclipse Boss"
end

local function EffectiveMode(mob)
    if IsEclipseBoss(mob) then return "EclipseDiag" end
    return State.PositionMode
end

local lastFrameWarn = 0
local function HoldInPlace(hrp)
    holdCF = holdCF or hrp.CFrame
    hrp.CFrame = holdCF
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
end

local function UpdateMaxVelocity(distToTarget)
    if not alignPos then return end
    local chaseSpeed = State.FlySpeed * 2
    if IsEscaping() or not distToTarget or distToTarget > State.Distance * 3 then
        alignPos.MaxVelocity = chaseSpeed
        return
    end
    local mode = State.PositionMode
    if mode == "Orbit" then
        alignPos.MaxVelocity = math.max(chaseSpeed, State.Distance * State.OrbitSpeed * 2)
    elseif mode == "Diagonal" then
        alignPos.MaxVelocity = math.max(chaseSpeed, State.Distance * math.cos(math.rad(State.DiagonalAngle)) * State.DiagonalRotSpeed * 2)
    else
        alignPos.MaxVelocity = chaseSpeed
    end
end

local function MoverFrame(dt)
    if not IsEscaping() then escapeAnchor = nil end
    if Sell.Busy then return end   -- selling trip owns the character
    if (MoveState ~= "tween" and MoveState ~= "fly") or Gliding or not State.AutoAttack then return end
    local _, hrp = GetChar()
    if not hrp then return end
    dt = math.min(dt, 0.1)
    -- Social distancing: flee toward Social.Goal (any direction), or hold still when no mob is close
    if Social.Active then
        holdCF = nil
        local goal = Social.Goal or hrp.Position
        if MoveState == "fly" then
            if alignPos and alignPos.Parent and alignOri and alignOri.Parent then
                alignPos.MaxVelocity = State.FlySpeed * 2
                alignPos.Responsiveness = 50
                alignPos.Position = goal
                alignOri.CFrame = hrp.CFrame
            end
        else
            local cur = hrp.Position
            local delta = goal - cur
            local step = State.FlySpeed * 2 * dt
            local newPos = goal
            if delta.Magnitude > step then newPos = cur + delta.Unit * step end
            hrp.CFrame = CFrame.new(newPos) * (hrp.CFrame - hrp.CFrame.Position)
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        return
    end
    local mob = TweenTarget
    -- Follow Teammate: no mob and not escaping -> trail behind the selected player
    if not IsEscaping() and os.clock() >= voidRecoveryUntil and (not mob or not mob.Parent) and FollowChar then
        local theirRoot = FollowChar.Parent and FollowChar:FindFirstChild("HumanoidRootPart")
        if theirRoot then
            holdCF = nil
            local theirPos = theirRoot.Position
            local goal = (theirRoot.CFrame * CFrame.new(0, 0, State.FollowDistance)).Position  -- +Z = behind them
            if MoveState == "fly" then
                if alignPos and alignPos.Parent and alignOri and alignOri.Parent then
                    UpdateMaxVelocity(nil)
                    alignPos.Position = goal
                    alignOri.CFrame = BuildLookCFrame(goal, theirPos, hrp)
                end
            else
                local cur = hrp.Position
                local delta = goal - cur
                local step = State.FlySpeed * 2 * dt
                local newPos = goal
                if delta.Magnitude > step then newPos = cur + delta.Unit * step end
                hrp.CFrame = BuildLookCFrame(newPos, theirPos, hrp)
                hrp.AssemblyLinearVelocity = Vector3.zero
                hrp.AssemblyAngularVelocity = Vector3.zero
            end
            return
        end
    end
    -- Float mining while Auto Attack is on (no mob): hold the hover spot facing the rock
    if not IsEscaping() and os.clock() >= voidRecoveryUntil and (not mob or not mob.Parent)
        and State.AutoMine and MineHoldCF then
        holdCF = nil
        if MoveState == "fly" then
            if alignPos and alignPos.Parent and alignOri and alignOri.Parent then
                UpdateMaxVelocity(nil)
                alignPos.Position = MineHoldCF.Position
                alignOri.CFrame = MineHoldCF
            end
        else
            hrp.CFrame = MineHoldCF
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        end
        return
    end
    if os.clock() < voidRecoveryUntil or not mob or not mob.Parent then
        -- Escape with no target: still climb to (and hold) the escape height
        local holdPos = nil
        if IsEscaping() and os.clock() >= voidRecoveryUntil then
            escapeAnchor = escapeAnchor or (hrp.Position + Vector3.new(0, State.EscapeHeight, 0))
            holdPos = escapeAnchor
        end
        if MoveState == "fly" then
            if alignPos and alignOri then
                UpdateMaxVelocity(nil)
                alignPos.Position = holdPos or hrp.Position
                alignOri.CFrame = hrp.CFrame
            end
        elseif holdPos then
            holdCF = nil
            local cur = hrp.Position
            local delta = holdPos - cur
            local step = State.FlySpeed * 2 * dt
            local newPos = holdPos
            if delta.Magnitude > step then newPos = cur + delta.Unit * step end
            hrp.CFrame = CFrame.new(newPos) * (hrp.CFrame - hrp.CFrame.Position)
            hrp.AssemblyLinearVelocity = Vector3.zero
            hrp.AssemblyAngularVelocity = Vector3.zero
        else
            HoldInPlace(hrp)
        end
        return
    end
    holdCF = nil
    local mobPos = mob:GetPivot().Position
    local mode = EffectiveMode(mob)
    local finalPos = mobPos
    if IsEscaping() then
        finalPos = mobPos + Vector3.new(0, State.EscapeHeight, 0)
        escapeAnchor = finalPos
    elseif mob == ShieldPumpkin then
        -- shield pumpkin: hover just above it so the pickaxe reaches (ignores Position Mode)
        local ext = mob:GetExtentsSize()
        finalPos = mobPos + Vector3.new(0, ext.Y / 2 + 2.5, 0)
        mode = "Above"
    elseif mode == "Above" then
        finalPos = mobPos + Vector3.new(0, State.AboveOffset, 0)
    elseif mode == "Below" then
        finalPos = mobPos - Vector3.new(0, State.BelowOffset, 0)
    elseif mode == "Orbit" then
        orbitAngle = orbitAngle + dt * State.OrbitSpeed
        finalPos = mobPos + Vector3.new(math.cos(orbitAngle) * State.Distance, 0, math.sin(orbitAngle) * State.Distance)
    elseif mode == "Diagonal" then
        if os.clock() >= diagonalFlipAt then
            diagonalDirection = -diagonalDirection
            diagonalFlipAt = os.clock() + math.random(4, 8)
        end
        diagonalAzimuth = diagonalAzimuth + dt * State.DiagonalRotSpeed * diagonalDirection
        local theta = math.rad(State.DiagonalAngle)
        local hRad = math.cos(theta) * State.Distance
        local vOff = math.sin(theta) * State.Distance
        finalPos = mobPos + Vector3.new(math.cos(diagonalAzimuth) * hRad, vOff, math.sin(diagonalAzimuth) * hRad)
    elseif mode == "Behind" then
        finalPos = BehindPos(mob)
    elseif mode == "EclipseDiag" then
        finalPos = EclipseDiagPos(mob)
    end
    -- Behind / Eclipse diagonal + close: no speed cap, so a spinning mob can't swing its front onto us
    local snapDist = (mode == "EclipseDiag") and State.EclipseDistance or State.Distance
    local behindSnap = (mode == "Behind" or mode == "EclipseDiag") and not IsEscaping() and (mobPos - hrp.Position).Magnitude <= snapDist * 3
    if MoveState == "fly" then
        if not (alignPos and alignPos.Parent and alignOri and alignOri.Parent) then return end
        alignPos.Position = finalPos
        alignOri.CFrame = BuildLookCFrame(finalPos, mobPos, hrp)
        UpdateMaxVelocity((mobPos - hrp.Position).Magnitude)
        alignPos.Responsiveness = behindSnap and 200 or 50
        if behindSnap then alignPos.MaxVelocity = math.huge end
        return
    end
    if behindSnap then
        hrp.CFrame = BuildLookCFrame(finalPos, mobPos, hrp)
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
        return
    end
    local speed = State.FlySpeed * 2
    if not IsEscaping() and (mode == "Orbit" or mode == "Diagonal") and (mobPos - hrp.Position).Magnitude <= State.Distance * 3 then
        local radius = State.Distance
        local rate = State.OrbitSpeed
        if mode == "Diagonal" then
            radius = State.Distance * math.cos(math.rad(State.DiagonalAngle))
            rate = State.DiagonalRotSpeed
        end
        speed = math.max(speed, radius * rate * 2)
    end
    local cur = hrp.Position
    local delta = finalPos - cur
    local dist = delta.Magnitude
    local step = speed * dt
    local newPos = cur
    if dist <= step then newPos = finalPos else newPos = cur + delta.Unit * step end
    hrp.CFrame = BuildLookCFrame(newPos, mobPos, hrp)
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
end

Track(RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(MoverFrame, dt)
    if not ok and os.clock() - lastFrameWarn > 2 then
        lastFrameWarn = os.clock()
        warn("[KissoHub] MoverFrame error: " .. tostring(err))
    end
end))

local function GroundPoint(pos, ignore)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    local r = Workspace:Raycast(pos + Vector3.new(0, 2, 0), Vector3.new(0, -80, 0), params)
    if r then return r.Position else return pos end
end

local function WalkToward(hum, hrp, mobPos, mob, stopDist)
    local myPos = hrp.Position
    local flatDist = Vector3.new(mobPos.X - myPos.X, 0, mobPos.Z - myPos.Z).Magnitude
    if hum.WalkSpeed < 1 and os.clock() - walkWarnAt > 3 then
        walkWarnAt = os.clock()
        warn("[KissoHub] Pathfinding: WalkSpeed is " .. tostring(hum.WalkSpeed))
    end
    if flatDist <= (stopDist or State.Distance) and math.abs(mobPos.Y - myPos.Y) < 12 then
        walkWaypoints = nil
        walkStuckSince = nil
        hum:MoveTo(myPos)
        if flatDist > 0.5 then
            hrp.CFrame = CFrame.lookAt(myPos, Vector3.new(mobPos.X, myPos.Y, mobPos.Z))
        end
        return
    end
    local v = hrp.AssemblyLinearVelocity
    if Vector3.new(v.X, 0, v.Z).Magnitude < 1 then
        walkStuckSince = walkStuckSince or os.clock()
        if os.clock() - walkStuckSince > 1.2 then
            hum.Jump = true
            walkLastCompute = 0
            walkStuckSince = nil
        end
    else
        walkStuckSince = nil
    end
    local now = os.clock()
    local stale = (now - walkLastCompute > 0.75)
        or (walkGoalPos ~= nil and (mobPos - walkGoalPos).Magnitude > 6)
    if stale then
        walkLastCompute = now
        walkGoalPos = mobPos
        local goal = GroundPoint(mobPos, {hrp.Parent, mob})
        local path = PathfindingService:CreatePath({AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4})
        local okPath = pcall(function() path:ComputeAsync(myPos, goal) end)
        if not State.AutoAttack or not hrp.Parent or MoveState ~= "walk" then return end
        myPos = hrp.Position
        if okPath and path.Status == Enum.PathStatus.Success then
            walkWaypoints = path:GetWaypoints()
            walkIndex = math.min(2, #walkWaypoints)
        else
            walkWaypoints = nil
        end
    end
    if not walkWaypoints then
        hum:MoveTo(mobPos)
        return
    end
    while walkWaypoints[walkIndex] do
        local p = walkWaypoints[walkIndex].Position
        if Vector3.new(p.X - myPos.X, 0, p.Z - myPos.Z).Magnitude < 3 then
            walkIndex = walkIndex + 1
        else
            break
        end
    end
    local wp = walkWaypoints[walkIndex]
    if wp then
        if wp.Action == Enum.PathWaypointAction.Jump then hum.Jump = true end
        hum:MoveTo(wp.Position)
    else
        hum:MoveTo(mobPos)
    end
end

-- Scans workspace.Rocks live every call (like v1.7.4). The DescendantAdded cache missed
-- rocks that stream in / respawn, so the scan found nothing and the glide never started.
local function GetNearestRock()
    local _, hrp = GetChar()
    local folder = Workspace:FindFirstChild("Rocks")
    if not hrp or not folder then return nil end
    -- priority: rocks that just recovered after being skipped, then nearest
    local bestRock, bestScore = nil, math.huge
    local hasFilter = next(State.RockFilter) ~= nil
    local now = os.clock()
    for _, obj in ipairs(folder:GetDescendants()) do
        if obj:IsA("Model") then
            -- Rocks/<Area>/SpawnLocation/<Rock Model> with a direct Hitbox child.
            -- The stage models inside ("100", "80", ...) have no Hitbox, so they're skipped.
            -- Health / IsInitiated are only used when present (raid rocks may not set them).
            local health = obj:GetAttribute("Health")
            local isInitiated = obj:GetAttribute("IsInitiated")
            local hitbox = obj:FindFirstChild("Hitbox")
            if hitbox and hitbox:IsA("BasePart") then
                NoteRockHealth(obj, health)   -- track every rock, even skipped ones, to catch recovery
            end
            if hitbox and hitbox:IsA("BasePart") and (health == nil or health > 0) and isInitiated ~= false
                and not (RK.SkipUntil[obj] and now < RK.SkipUntil[obj]) then
                local cleanName = GetBaseMobName(obj.Name)
                -- unknown ore = mine it; known unwanted ore = skip until the rock recovers
                local isSelected = (not hasFilter or State.RockFilter[cleanName]) and not OreUnwanted(obj) and not RockBelowStop(obj)
                if isSelected then
                    local dist = (hitbox.Position - hrp.Position).Magnitude
                    if dist <= State.MineRange then
                        local score = dist
                        local rec = RK.RecoveredAt[obj]
                        if rec and now - rec < 120 then score = score - 100000 end   -- recovered rocks first
                        if score < bestScore then bestRock, bestScore = obj, score end
                    end
                end
            end
        end
    end
    return bestRock
end

local function GetTarget()
    local _, hrp = GetChar()
    if not hrp then return nil end
    local living = Workspace:FindFirstChild("Living")
    if not living then return nil end
    local maxRange = State.NearbyAttack and State.NearbyRange or State.AttackRange
    local bestMob, bestDist = nil, maxRange
    for _, mob in ipairs(living:GetChildren()) do
        pcall(function()
            if mob:IsA("Model") and mob:GetAttribute("IsNpc") == true then
                local baseName = GetBaseMobName(mob.Name)
                local isSelected = ((next(State.TargetMobs) == nil) or State.TargetMobs[baseName]) and not IsBlacklisted(mob)
                if isSelected then
                    local hum = mob:FindFirstChildOfClass("Humanoid")
                    if hum and hum.Health > 0 and mob.Parent ~= nil then
                        local dist = (mob:GetPivot().Position - hrp.Position).Magnitude
                        if dist <= bestDist then
                            bestMob = mob
                            bestDist = dist
                        end
                    end
                end
            end
        end)
    end
    return bestMob
end

local function IsTargetValid(mob, hrp)
    if not mob or not mob.Parent then return false end
    if IsBlacklisted(mob) then return false end
    if mob:GetAttribute("IsNpc") ~= true then return false end
    if not ((next(State.TargetMobs) == nil) or State.TargetMobs[GetBaseMobName(mob.Name)]) then return false end
    local hum = mob:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 then return false end
    local maxRange = State.NearbyAttack and State.NearbyRange or State.AttackRange
    if (mob:GetPivot().Position - hrp.Position).Magnitude > maxRange then return false end
    return true
end

-- ---------- Float Method: Platform ----------
-- An invisible anchored part under your feet, so the character stands on it normally
-- (not anchored, not PlatformStand). Only used while Auto Attack is off.
local function RemovePlatform()
    if MinePlatform then pcall(function() MinePlatform:Destroy() end); MinePlatform = nil end
    local _, _, hum = GetChar()
    if hum then hum.AutoRotate = true end
end

local function PlacePlatform(holdCF, hum, hrp)
    if not MinePlatform or not MinePlatform.Parent then
        MinePlatform = Instance.new("Part")
        MinePlatform.Name = "KissoHub_MinePlatform"
        MinePlatform.Size = Vector3.new(6, 1, 6)
        MinePlatform.Anchored = true
        MinePlatform.CanCollide = true
        MinePlatform.CanTouch = false
        MinePlatform.CanQuery = false
        MinePlatform.Transparency = 1
        MinePlatform.Parent = Workspace
    end
    -- standing height: R6 = legs (2) + half root (1); R15 = HipHeight + half root
    local stand = (hum.RigType == Enum.HumanoidRigType.R6) and 3 or (hum.HipHeight + hrp.Size.Y / 2)
    MinePlatform.CFrame = CFrame.new(holdCF.Position - Vector3.new(0, stand + MinePlatform.Size.Y / 2, 0))
end

-- Pins you at MineHoldCF with the chosen Float Method (Auto Attack off only;
-- with Auto Attack on, the fly mover holds the spot instead)
local function ApplyFloatHold()
    if not State.MiningFloat or not MineHoldCF or State.AutoAttack then return end
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    if State.FloatMethod == "Platform" then
        SetNoclip(false)                       -- noclip would let you fall through the platform
        if hrp.Anchored then hrp.Anchored = false end
        if hum.PlatformStand then hum.PlatformStand = false end
        hum.AutoRotate = false                 -- keep facing the rock
        PlacePlatform(MineHoldCF, hum, hrp)
        if (hrp.Position - MineHoldCF.Position).Magnitude > 1.5 then
            hrp.CFrame = MineHoldCF
            hrp.AssemblyLinearVelocity = Vector3.zero
        else
            hrp.CFrame = CFrame.new(hrp.Position) * MineHoldCF.Rotation   -- re-face only, no jitter
        end
    else
        if MinePlatform then RemovePlatform() end
        SetNoclip(true)
        hrp.Anchored = true
        hrp.CFrame = MineHoldCF
    end
end

-- Hover spot for a rock: MiningStandoff out from the target part, at its height
-- (+ Float Height), facing it. Float off = old behaviour (stand on the ground).
-- RockCritical = a thin flat part (about 2 x 0.07 x 2) stuck on the rock's surface. Its thin
-- axis (UpVector) is the surface normal. Returns position + outward normal. Falls back to
-- Vector3 / CFrame attributes with "crit" in the name on the rock or the part.
local function GetRockCritical(rock)
    local hitbox = rock:FindFirstChild("Hitbox")
    local center = (hitbox and hitbox.Position) or rock:GetPivot().Position
    local part = rock:FindFirstChild("RockCritical") or rock:FindFirstChild("RockCritical", true)
    local pos, normal
    if part and part:IsA("BasePart") then
        pos = part.Position
        -- the thin axis is the normal, whichever of X/Y/Z it is
        local sz = part.Size
        if sz.Y <= sz.X and sz.Y <= sz.Z then normal = part.CFrame.UpVector
        elseif sz.X <= sz.Z then normal = part.CFrame.RightVector
        else normal = part.CFrame.LookVector end
    end
    if not pos then
        for _, inst in ipairs({part, rock}) do
            if inst then
                for k, v in pairs(inst:GetAttributes()) do
                    if k:lower():find("crit") then
                        if typeof(v) == "Vector3" then pos = v
                        elseif typeof(v) == "CFrame" then pos, normal = v.Position, v.UpVector end
                    end
                end
            end
            if pos then break end
        end
    end
    if not pos then return nil end
    if not normal or normal.Magnitude < 0.5 then
        normal = (pos - center).Magnitude > 0.1 and (pos - center).Unit or Vector3.new(0, 1, 0)
    end
    if (pos - center):Dot(normal) < 0 then normal = -normal end   -- point it out of the rock
    return pos, normal, part
end

-- Stand off the critical spot along its surface normal, looking right at it
local function CriticalHoldCFrame(rock)
    local critPos, normal = GetRockCritical(rock)
    if not critPos then return nil end
    local char = LocalPlayer.Character
    local level = (not State.MiningFloat) or State.FloatMethod == "Platform"
    if level then
        -- standing (ground / platform): use the sideways part of the normal so we stay upright
        local flat = Vector3.new(normal.X, 0, normal.Z)
        if flat.Magnitude < 0.2 then flat = Vector3.new(1, 0, 0) end   -- critical on top: just stand beside it
        flat = flat.Unit
        local xz = critPos + flat * State.MiningStandoff
        local y
        if State.MiningFloat then
            y = critPos.Y + State.MiningFloatHeight
        else
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = {char}
            local ray = Workspace:Raycast(Vector3.new(xz.X, critPos.Y + 30, xz.Z), Vector3.new(0, -100, 0), params)
            y = (ray and ray.Position.Y or critPos.Y) + 3
        end
        local pos = Vector3.new(xz.X, y, xz.Z)
        return CFrame.lookAt(pos, Vector3.new(critPos.X, y, critPos.Z))
    end
    -- anchored float: sit right out from the face and aim straight at it (pitch allowed)
    local pos = critPos + normal * State.MiningStandoff + Vector3.new(0, State.MiningFloatHeight, 0)
    return CFrame.lookAt(pos, critPos)
end

local function RockHoldCFrame(rock, fromPos)
    if State.AutoHitCritical then
        local cf = CriticalHoldCFrame(rock)
        if cf then return cf end
    end
    local targetPart = rock:FindFirstChild("Hitbox")
    if not targetPart then return nil end
    local char = LocalPlayer.Character
    local rockPos = targetPart.Position
    local flatDelta = Vector3.new(rockPos.X - fromPos.X, 0, rockPos.Z - fromPos.Z)
    if flatDelta.Magnitude < 0.1 then flatDelta = Vector3.new(1, 0, 0) end
    local flatDir = flatDelta.Unit
    local standXZ = Vector3.new(rockPos.X - flatDir.X * State.MiningStandoff, 0, rockPos.Z - flatDir.Z * State.MiningStandoff)
    local y
    if State.MiningFloat then
        y = rockPos.Y + State.MiningFloatHeight
    else
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = {char}
        local ray = Workspace:Raycast(Vector3.new(standXZ.X, rockPos.Y + 30, standXZ.Z), Vector3.new(0, -100, 0), params)
        y = (ray and ray.Position.Y or rockPos.Y) + 3
    end
    local pos = Vector3.new(standXZ.X, y, standXZ.Z)
    return CFrame.lookAt(pos, Vector3.new(rockPos.X, y, rockPos.Z))   -- level look straight at the rock
end

local function GlideInner(rock)
    SetNoclip(true)
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    local targetCFrame = RockHoldCFrame(rock, hrp.Position)
    if not targetCFrame then return end
    MineHoldRock, MineHoldCF = rock, targetCFrame
    if State.MiningMovement == "Teleport" then
        hrp.Anchored = true
        hrp.CFrame = targetCFrame
        return
    end
    local dist = (hrp.Position - targetCFrame.Position).Magnitude
    hrp.Anchored = true
    if dist < 2 then
        hrp.CFrame = targetCFrame
        return
    end
    local duration = dist / 80
    CancelActiveTween()
    local tween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetCFrame})
    ActiveTween = tween
    tween:Play()
    local startTime = tick()
    while tick() - startTime < duration + 0.5 do
        if tween.PlaybackState == Enum.PlaybackState.Completed then break end
        if not hrp.Parent or hum.Health <= 0 then break end
        if not State.AutoMine or EscapeMode or Social.Active or not rock.Parent then break end
        if State.AutoAttack and (LockedTarget or ShieldPumpkin) then break end   -- a mob showed up: let combat take over
        local rh = rock:GetAttribute("Health")
        if rh ~= nil and rh <= 0 then break end   -- missing Health attr no longer cancels the glide
        task.wait(0.05)
    end
    pcall(function() tween:Cancel() end)
    if ActiveTween == tween then ActiveTween = nil end
end

local function GlideToRock(rock)
    Gliding = true
    local ok, err = pcall(GlideInner, rock)
    Gliding = false
    -- Float: stay anchored at the hover spot instead of releasing (that release was the ground drop)
    if not ok or not State.MiningFloat then
        RestoreMovementState()
    else
        ApplyFloatHold()   -- Anchor: stay anchored / Platform: unanchor onto the platform
    end
    if not ok then warn("[KissoHub] GlideToRock error: " .. tostring(err)) end
end

local function EnsureMiningCleanup()
    MineHoldRock, MineHoldCF = nil, nil
    if MinePlatform then RemovePlatform() end
    if State.AutoAttack or Gliding then return end
    if MoveState ~= "none" or NoclipConnection then RestoreMovementState() end
    local _, hrp = GetChar()
    if hrp and hrp.Anchored and not State.AutoAttack then hrp.Anchored = false end
end

local function UpdateSafePosition()
    if not State.AntiVoid then return end
    local char, hrp = GetChar()
    if not hrp then return end
    if os.clock() < voidRecoveryUntil then return end
    local pos = hrp.Position
    if pos.Y < State.AntiVoidY + 30 then return end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {char}
    local result = Workspace:Raycast(pos, Vector3.new(0, -100, 0), params)
    if result and result.Instance then lastSafePosition = pos end
end

local function AntiVoidCheck()
    if not State.AntiVoid then return end
    if os.clock() < voidRecoveryUntil then return end
    local _, hrp = GetChar()
    if not hrp or hrp.Position.Y >= State.AntiVoidY then return end
    voidRecoveryUntil = os.clock() + 1
    local target = lastSafePosition + Vector3.new(0, 5, 0)
    hrp.AssemblyLinearVelocity = Vector3.zero
    hrp.AssemblyAngularVelocity = Vector3.zero
    hrp.CFrame = CFrame.new(target)
    if alignPos then alignPos.Position = target end
    holdCF = nil
end

-- =================================================================
-- RAIDS
-- =================================================================
-- Retry = RaidService.RF.Vote:InvokeServer("Retry")   (captured from the game's own call)
-- End   = RaidService.RE.RaidEnded (summary table with RaidWon), name search as fallback
local function RaidServiceFolder()
    local ok, f = pcall(function()
        return ReplicatedStorage:FindFirstChild("Shared"):FindFirstChild("Packages")
            :FindFirstChild("Knit"):FindFirstChild("Services"):FindFirstChild("RaidService")
    end)
    return ok and f or nil
end

local function GetVoteRemote()
    local svc = RaidServiceFolder()
    local rf = svc and svc:FindFirstChild("RF")
    local v = rf and rf:FindFirstChild("Vote")
    return (v and v:IsA("RemoteFunction")) and v or nil
end

local function GetRaidEndedRemote()
    local svc = RaidServiceFolder()
    local re = svc and svc:FindFirstChild("RE")
    local r = re and re:FindFirstChild("RaidEnded")
    if r and r:IsA("RemoteEvent") then return r end
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if obj.Name == "RaidEnded" and obj:IsA("RemoteEvent") then return obj end
    end
    return nil
end

-- Votes Retry, re-trying up to Max Retry Attempts (2s, 4s, 8s... apart) if the server says no
local retryBusy = false
local function VoteRetry()
    if retryBusy then return end
    local vote = GetVoteRemote()
    if not vote then warn("[KissoHub] RaidService.RF.Vote not found"); return end
    retryBusy = true
    task.spawn(function()
        local maxAttempts = math.max(1, math.floor(tonumber(State.AutoRetryMaxAttempts) or 3))
        for attempt = 1, maxAttempts do
            local ok, res = pcall(function() return vote:InvokeServer("Retry") end)
            if ok and res ~= false then break end            -- accepted (or no reply value)
            if attempt < maxAttempts then task.wait(2 ^ attempt) end
        end
        retryBusy = false
    end)
end

local raidConn = nil
local function StartRaidWatcher()
    if raidConn then raidConn:Disconnect(); raidConn = nil end
    if not State.AutoRetry then return end
    local ended = GetRaidEndedRemote()
    if not ended then return end                              -- retried every 10s by the startup loop
    raidConn = ended.OnClientEvent:Connect(function(...)
        if not State.AutoRetry then return end
        -- won: summary.RaidWon, or the first boolean argument
        local won = false
        for _, v in ipairs({...}) do
            if type(v) == "table" and v.RaidWon ~= nil then won = v.RaidWon == true; break end
            if type(v) == "boolean" then won = v; break end
        end
        if State.AutoRetryOnlyOnWin and not won then return end
        task.delay(State.AutoRetryDelay, function()
            if State.AutoRetry then VoteRetry() end
        end)
    end)
end

local function ForceRetry()
    VoteRetry()
end

-- =================================================================
-- UI (Rayfield Gen2)
-- =================================================================
local ACCENT = Color3.fromRGB(0, 200, 255)

local function new(class, props)
    local inst = Instance.new(class)
    for k, v in pairs(props or {}) do
        if k ~= "Parent" then inst[k] = v end
    end
    if props and props.Parent then inst.Parent = props.Parent end
    return inst
end

local function corner(inst, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius or 4)
    c.Parent = inst
    return c
end

local function stroke(inst, color, thick)
    local s = Instance.new("UIStroke")
    s.Color = color or ACCENT
    s.Thickness = thick or 1
    s.Parent = inst
    return s
end

-- Remove leftovers from older versions that didn't clean up
do
    local pg = LocalPlayer:WaitForChild("PlayerGui")
    for _, n in ipairs({"KissoHub_QuickBtn", "KissoHub_OreESP", "KissoHubQuickButton"}) do
        local old = pg:FindFirstChild(n)
        if old then pcall(function() old:Destroy() end) end
    end
    pcall(function()
        local old = game:GetService("CoreGui"):FindFirstChild("KissoHub")
        if old then old:Destroy() end
    end)
end

-- Gen2 helpers. forgetState = true on everything: KissoHub keeps its own
-- config file (State), so Rayfield must not save/restore values on top of it.
local function asList(v)
    if type(v) == "table" then return v end
    if type(v) == "string" then return {v} end
    return {}
end

-- Gen2's Refresh() drops selections that aren't in the new option list, so always
-- merge the saved selection back in (ore/mob lists may not contain it yet).
local function MergeOptions(list, selected)
    local out, seen = {}, {}
    for _, o in ipairs(list) do
        if not seen[o] then seen[o] = true; table.insert(out, o) end
    end
    for _, o in ipairs(selected or {}) do
        if not seen[o] then seen[o] = true; table.insert(out, o) end
    end
    return out
end

local function AddToggle(tab, name, value, cb, description)
    return tab:CreateToggle({
        name = name,
        description = description,
        value = value and true or false,
        forgetState = true,
        callback = function(v) cb(v) end,
    })
end

local function AddSlider(tab, name, min, max, value, cb, suffix, step)
    value = math.clamp(tonumber(value) or min, min, max)
    return tab:CreateSlider({
        name = name,
        range = {min, max},
        increment = step or 1,
        value = value,
        suffix = suffix,
        forgetState = true,
        callback = function(v) cb(v) end,
    })
end

-- cb always receives a list of strings (single mode gives a list of one)
local function AddDropdown(tab, name, options, value, multi, cb)
    local initial
    if multi then
        initial = table.clone(asList(value))
    elseif type(value) == "string" then
        initial = value
    end
    return tab:CreateDropdown({
        name = name,
        options = options,
        value = initial,
        multiSelect = multi,
        placeholder = "None",
        forgetState = true,
        callback = function(sel) cb(asList(sel)) end,
    })
end

local function AddButton(tab, name, cb, description)
    return tab:CreateButton({
        name = name,
        description = description,
        callback = cb,
    })
end

-- =================================================================
-- TABS
-- =================================================================
local UI = {}

-- Shared window, theme, tags, and home dashboard from KissoHub core.
Window = KissoCore.BuildWindow("v1.9.9  |  The Forge", "TheForgePrefs")
local _, _, SetActivity = KissoCore.BuildTags(Window)
local HomeTab, StatsHandles = KissoCore.BuildHomeTab(Window, "The Forge")
-- Keep dashboard refresh scoped to this module instance so cleanup stops it.
task.spawn(function()
    while Alive do
        task.wait(0.5)
        if not Alive then break end
        pcall(function()
            local active = 0
            if State.AutoAttack then active += 1 end
            if State.AutoMine then active += 1 end
            if State.AutoSell then active += 1 end
            if State.AutoRetry then active += 1 end
            if State.OreESP then active += 1 end
            if State.SocialDistancing then active += 1 end
            if State.AutoDodgeBoss then active += 1 end
            if State.AutoBreakShield then active += 1 end
            StatsHandles.Session:Set(math.floor((os.time() - KissoCore.SessionStartTime) / 60))
            StatsHandles.Features:Set(active)
            StatsHandles.Fps:Set(math.floor(Workspace:GetRealPhysicsFPS() or 60))
            StatsHandles.Players:Set(#Players:GetPlayers())
            SetActivity(active > 0, active > 0 and (tostring(active) .. " ACTIVE") or nil)
        end)
    end
end)

-- ---------------- Auto Attack ----------------
local CombatTab = Window:CreateTab({ name = "Auto Attack" })
CombatTab:CreateSection({ name = "Target Settings" })

UI.AutoAttackToggle = AddToggle(CombatTab, "Enable Auto Attack", State.AutoAttack, function(v)
    State.AutoAttack = v
    if not v then
        SetEscapeMode(false)
        LockedTarget = nil
        if not Gliding then RestoreMovementState() end
    end
    UpdateQuickBtn()
    SaveConfig()
end)

local mobDD = AddDropdown(CombatTab, "Target Mobs",
    MergeOptions(BuildMobOptions(), State.TargetMobsArray),
    State.TargetMobsArray, true, function(sel)
        State.TargetMobsArray = sel
        table.clear(State.TargetMobs)
        for _, n in ipairs(sel) do State.TargetMobs[n] = true end
        SaveConfig()
    end)
AddButton(CombatTab, "Refresh Mob List", function()
    local newList = MergeOptions(BuildMobOptions(), State.TargetMobsArray)
    mobDD:Refresh(newList)
    KissoCore.SafeNotify(Window, "Mob list", ("Refreshed: %d mobs."):format(#newList), 3)
end)
AddSlider(CombatTab, "Auto Attack Range", 10, 15000, State.AttackRange, function(v)
    State.AttackRange = v
    SaveConfig()
end, " studs", 1)

CombatTab:CreateDivider({ text = "nearby" })
AddToggle(CombatTab, "Auto Attack Nearby", State.NearbyAttack, function(v)
    State.NearbyAttack = v
    SaveConfig()
end, "Use the Nearby Range below instead of Auto Attack Range.")
AddSlider(CombatTab, "Nearby Range", 10, 15000, State.NearbyRange, function(v)
    State.NearbyRange = v
    SaveConfig()
end, " studs", 1)

CombatTab:CreateDivider({ text = "movement" })
AddDropdown(CombatTab, "Movement Method", ATTACK_MOVEMENTS, State.AttackMovement, false, function(o)
    State.AttackMovement = o[1] or "Fly (Classic)"
    SaveConfig()
end)
AddDropdown(CombatTab, "Position Mode", POSITION_MODES, State.PositionMode, false, function(o)
    State.PositionMode = o[1] or "Above"
    if State.PositionMode == "Orbit" then
        orbitAngle = 0
    elseif State.PositionMode == "Diagonal" then
        diagonalAzimuth = math.random() * math.pi * 2
        diagonalDirection = math.random() < 0.5 and 1 or -1
        diagonalFlipAt = os.clock() + math.random(4, 8)
    end
    SaveConfig()
end)
AddSlider(CombatTab, "Above Offset", 0, 30, State.AboveOffset, function(v)
    State.AboveOffset = v
    SaveConfig()
end, " studs", 0.5)
AddSlider(CombatTab, "Below Offset", 0, 30, State.BelowOffset, function(v)
    State.BelowOffset = v
    SaveConfig()
end, " studs", 0.5)
AddSlider(CombatTab, "Distance", 5, 100, State.Distance, function(v)
    State.Distance = v
    SaveConfig()
end, " studs", 1)
AddSlider(CombatTab, "Fly Speed", 10, 500, State.FlySpeed, function(v)
    State.FlySpeed = v
    SaveConfig()
end, " s/s", 1)
AddSlider(CombatTab, "Orbit Speed", 0.1, 10, State.OrbitSpeed, function(v)
    State.OrbitSpeed = v
    SaveConfig()
end, nil, 0.1)
AddSlider(CombatTab, "Diagonal Angle", 5, 85, State.DiagonalAngle, function(v)
    State.DiagonalAngle = v
    SaveConfig()
end, " deg", 1)
AddSlider(CombatTab, "Diagonal Rot Speed", 0, 20, State.DiagonalRotSpeed, function(v)
    State.DiagonalRotSpeed = v
    SaveConfig()
end, nil, 0.1)

CombatTab:CreateSection({ name = "Eclipse Boss" })
AddSlider(CombatTab, "Eclipse Angle", 5, 85, State.EclipseAngle, function(v)
    State.EclipseAngle = v
    SaveConfig()
end, " deg", 1)
AddSlider(CombatTab, "Eclipse Distance", 5, 100, State.EclipseDistance, function(v)
    State.EclipseDistance = v
    SaveConfig()
end, " studs", 1)

CombatTab:CreateSection({ name = "Follow Teammate" })
local function GetTeammateNames()
    local names = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then table.insert(names, p.Name) end
    end
    table.sort(names)
    return names
end
local function SavedFollowList()
    if State.FollowPlayerName ~= "" then return {State.FollowPlayerName} end
    return {}
end
AddToggle(CombatTab, "Follow Teammate", State.FollowTeammate, function(v)
    State.FollowTeammate = v
    SaveConfig()
end, "While Auto Attack is on and no mob is in range, follow the selected player.")
local followDD = AddDropdown(CombatTab, "Teammate",
    MergeOptions(GetTeammateNames(), SavedFollowList()),
    State.FollowPlayerName ~= "" and State.FollowPlayerName or nil, false, function(o)
        State.FollowPlayerName = o[1] or ""
        SaveConfig()
    end)
local function RefreshTeammates()
    pcall(function() followDD:Refresh(MergeOptions(GetTeammateNames(), SavedFollowList())) end)
end
AddButton(CombatTab, "Refresh Player List", function()
    RefreshTeammates()
    KissoCore.SafeNotify(Window, "Players", ("Refreshed: %d players."):format(#GetTeammateNames()), 3)
end)
AddSlider(CombatTab, "Follow Distance", 3, 50, State.FollowDistance, function(v)
    State.FollowDistance = v
    SaveConfig()
end, " studs", 1)
-- keep the list current as people join / leave
Track(Players.PlayerAdded:Connect(function() task.delay(1, RefreshTeammates) end))
Track(Players.PlayerRemoving:Connect(function() task.delay(0.5, RefreshTeammates) end))

CombatTab:CreateSection({ name = "Boss" })
AddToggle(CombatTab, "Auto Dodge Boss Skills", State.AutoDodgeBoss, function(v)
    State.AutoDodgeBoss = v
    if not v then DodgeActive = false; DodgeSkill = nil end
    SaveConfig()
end, "Moon / Sun / Eclipse Boss: rise to Escape Height while a skill animation plays, then come back.")
AddToggle(CombatTab, "Dodge Combo Attacks", State.DodgeCombos, function(v)
    State.DodgeCombos = v
    SaveConfig()
end, "Also dodge normal Attack1-4 swings (safer, but you hit less).")
AddSlider(CombatTab, "Dodge Range", 20, 300, State.DodgeRange, function(v)
    State.DodgeRange = v
    SaveConfig()
end, " studs", 1)
AddToggle(CombatTab, "Auto Break Boss Shield", State.AutoBreakShield, function(v)
    State.AutoBreakShield = v
    if not v then ShieldPumpkin = nil end
    SaveConfig()
end, "While a boss's shield is up, pickaxe its pumpkins, then go back to the boss.")
AddButton(CombatTab, "Print Live Boss Animations", function()
    -- prints each boss in workspace.Living, its Animation objects, and what it is playing right now
    local living = Workspace:FindFirstChild("Living")
    if not living then print("[KissoHub] workspace.Living not found"); return end
    for _, m in ipairs(living:GetChildren()) do
        local n = m.Name:lower()
        if m:IsA("Model") and (n:find("boss") or n:find("selun") or n:find("aurel") or n:find("eclipse")) then
            print(("-- %s  ShieldActive=%s"):format(m:GetFullName(), tostring(m:GetAttribute("ShieldActive"))))
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("Animation") then print("   anim", d:GetFullName(), d.AnimationId) end
            end
            local animator = m:FindFirstChildWhichIsA("Animator", true)
            for _, t in ipairs(animator and animator:GetPlayingAnimationTracks() or {}) do
                print("   playing", t.Name, t.Animation and t.Animation.AnimationId or "?")
            end
        end
    end
end, "Debug: prints to the console (F9).")

CombatTab:CreateSection({ name = "Escape" })
UI.EscapeToggle = AddToggle(CombatTab, "Escape Mode", EscapeMode, function(v)
    SetEscapeMode(v)
end, "Rise above the target. Hotkey: X while Auto Attack is on.")
AddSlider(CombatTab, "Escape Height", 10, 300, State.EscapeHeight, function(v)
    State.EscapeHeight = v
    SaveConfig()
end, " studs", 1)
AddToggle(CombatTab, "Show Quick Button", State.ShowQuickButton, function(v)
    State.ShowQuickButton = v
    if v then
        CreateQuickButton()
    else
        if QuickGui then QuickGui:Destroy(); QuickGui = nil; QuickBtn = nil end
    end
    SaveConfig()
end)

-- ---------------- Auto Mining ----------------
local MiningTab = Window:CreateTab({ name = "Auto Mining" })
MiningTab:CreateSection({ name = "Mining Settings" })
AddToggle(MiningTab, "Enable Auto Mine", State.AutoMine, function(v)
    State.AutoMine = v
    if not v then EnsureMiningCleanup() end
    SaveConfig()
end, "With Auto Attack on, mines only when there's no mob to fight.")
AddToggle(MiningTab, "Auto Equip Pickaxe", State.AutoEquipPickaxe, function(v)
    State.AutoEquipPickaxe = v
    SaveConfig()
end)
AddToggle(MiningTab, "Hit RockCritical", State.AutoHitCritical, function(v)
    State.AutoHitCritical = v
    SaveConfig()
end)
AddSlider(MiningTab, "Mine Range", 10, 2000, State.MineRange, function(v)
    State.MineRange = v
    SaveConfig()
end, " studs", 1)
AddSlider(MiningTab, "Stop at Rock HP % (0 = off)", 0, 95, State.RockStopHP, function(v)
    State.RockStopHP = v
    SaveConfig()
end, "%", 1)
AddDropdown(MiningTab, "Rock Skip Filter", HardcodedRocks, State.SkipFilterRocksArray, true, function(sel)
    State.SkipFilterRocksArray = sel
    table.clear(State.SkipFilterRocks)
    for _, n in ipairs(sel) do State.SkipFilterRocks[n] = true end
    SaveConfig()
end)
AddSlider(MiningTab, "Mining Standoff", 1, 20, State.MiningStandoff, function(v)
    State.MiningStandoff = v
    SaveConfig()
end, " studs", 0.5)
AddDropdown(MiningTab, "Mining Movement", {"Tween", "Teleport"}, State.MiningMovement, false, function(o)
    State.MiningMovement = o[1] or "Tween"
    SaveConfig()
end)
AddSlider(MiningTab, "Swing Speed", 0.05, 1, State.SwingSpeed, function(v)
    State.SwingSpeed = v
    SaveConfig()
end, " s", 0.05)

AddButton(MiningTab, "Debug Rock Scan", function()
    -- shows where rocks get filtered out (prints to F9 console)
    local folder = Workspace:FindFirstChild("Rocks")
    if not folder then print("[KissoHub] workspace.Rocks not found"); return end
    local _, hrp = GetChar()
    local c = {models = 0, health = 0, init = 0, hitbox = 0, filter = 0, ore = 0, range = 0}
    local names = {}
    for _, m in ipairs(folder:GetDescendants()) do
        if m:IsA("Model") then
            c.models += 1
            if (m:GetAttribute("Health") or 0) > 0 then c.health += 1
                if m:GetAttribute("IsInitiated") == true then c.init += 1
                    local hb = m:FindFirstChild("Hitbox")
                    if hb then c.hitbox += 1
                        local base = GetBaseMobName(m.Name)
                        names[base] = (names[base] or 0) + 1
                        if next(State.RockFilter) == nil or State.RockFilter[base] then c.filter += 1
                            local ore = GetRockOre(m)
                            if not (State.SkipRock and next(State.SkipRockOreMap)) or not ore or State.SkipRockOreMap[ore] then c.ore += 1
                                if hrp and (hb.Position - hrp.Position).Magnitude <= State.MineRange then c.range += 1 end
                            end
                        end
                    end
                end
            end
        end
    end
    print(("[KissoHub] models=%d  hp>0=%d  initiated=%d  hitbox=%d  rockFilter=%d  oreFilter=%d  inRange=%d")
        :format(c.models, c.health, c.init, c.hitbox, c.filter, c.ore, c.range))
    for n, k in pairs(names) do print("   rock name:", n, k) end
    -- dump the attributes of the first rock model found, to see what the game actually sets
    for _, m in ipairs(folder:GetDescendants()) do
        if m:IsA("Model") and m:FindFirstChild("Hitbox") then
            print("   sample rock:", m:GetFullName())
            for k, v in pairs(m:GetAttributes()) do print("      attr", k, v) end
            break
        end
    end
end, "Prints how many rocks pass each check.")

MiningTab:CreateDivider({ text = "float" })
AddToggle(MiningTab, "Float While Mining", State.MiningFloat, function(v)
    State.MiningFloat = v
    MineHoldCF = nil   -- recompute the spot with the new mode
    if not v and not State.AutoAttack then
        local _, hrp = GetChar()
        if hrp then hrp.Anchored = false end
    end
    SaveConfig()
end, "Hover beside the rock facing it instead of dropping to the ground.")
AddDropdown(MiningTab, "Float Method", {"Anchor", "Platform"}, State.FloatMethod, false, function(o)
    State.FloatMethod = o[1] or "Anchor"
    if State.FloatMethod ~= "Platform" then RemovePlatform() end
    MineHoldCF = nil
    SaveConfig()
end)
AddSlider(MiningTab, "Float Height", -10, 15, State.MiningFloatHeight, function(v)
    State.MiningFloatHeight = v
    MineHoldCF = nil
    SaveConfig()
end, " studs", 0.5)

MiningTab:CreateDivider({ text = "rock filter" })
AddDropdown(MiningTab, "Rock Filter", HardcodedRocks, State.RockFilterArray, true, function(sel)
    State.RockFilterArray = sel
    table.clear(State.RockFilter)
    for _, n in ipairs(sel) do State.RockFilter[n] = true end
    SaveConfig()
end)

MiningTab:CreateDivider({ text = "skip rock" })
AddToggle(MiningTab, "Skip Rock (ore filter)", State.SkipRock, function(v)
    State.SkipRock = v
    SaveConfig()
end)
AddDropdown(MiningTab, "Ore Filter Rock", HardcodedRocks, State.OreFilterRocksArray, true, function(sel)
    State.OreFilterRocksArray = sel
    table.clear(State.OreFilterRocks)
    for _, n in ipairs(sel) do State.OreFilterRocks[n] = true end
    SaveConfig()
end)
local oreDD = AddDropdown(MiningTab, "Only Mine These Ores",
    MergeOptions(GetKnownOres(), State.SkipRockOreArray),
    State.SkipRockOreArray, true, function(sel)
        State.SkipRockOreArray = sel
        table.clear(State.SkipRockOreMap)
        for _, n in ipairs(sel) do State.SkipRockOreMap[n] = true end
        SaveConfig()
    end)
AddButton(MiningTab, "Refresh Ore List", function()
    local list = MergeOptions(GetKnownOres(), State.SkipRockOreArray)
    oreDD:Refresh(list)
    KissoCore.SafeNotify(Window, "Ore list", ("Refreshed: %d ores."):format(#list), 3)
end)
-- Rocks may not have streamed in at build time; refresh the ore list once later
task.delay(6, function()
    if Alive then
        pcall(function() oreDD:Refresh(MergeOptions(GetKnownOres(), State.SkipRockOreArray)) end)
    end
end)

MiningTab:CreateDivider({ text = "ore esp" })
AddToggle(MiningTab, "Ore ESP", State.OreESP, function(v)
    State.OreESP = v
    if not v then ClearOreBillboards() end
    SaveConfig()
end)

-- ---------------- Misc ----------------
-- ---------------- Auto Sell ----------------
do   -- scoped: the main chunk is at Luau's 200-local limit
local SellTab = Window:CreateTab({ name = "Auto Sell" })
SellTab:CreateSection({ name = "Greedy Cey" })
AddToggle(SellTab, "Auto Sell", State.AutoSell, function(v)
    State.AutoSell = v
    Sell.LastSell = 0          -- sell on the next check
    SaveConfig()
end, "Sells ores to Greedy Cey every Sell Interval.")
AddDropdown(SellTab, "Sell Mode", {"Sell Selected", "Sell All Except Selected"}, State.SellMode, false, function(o)
    State.SellMode = o[1] or "Sell Selected"
    SaveConfig()
end)
local function SellOreOptions()
    local list = GetKnownOres()
    for ore in pairs(Sell.GetOres and Sell.GetOres() or {}) do table.insert(list, ore) end
    table.sort(list)
    return MergeOptions(list, State.SellOresArray)
end
local sellDD = AddDropdown(SellTab, "Ores", SellOreOptions(), State.SellOresArray, true, function(sel)
    State.SellOresArray = sel
    SaveConfig()
end)
AddButton(SellTab, "Refresh Ore List", function()
    pcall(function() sellDD:Refresh(SellOreOptions()) end)
end, "Adds the ores currently in your inventory.")
AddSlider(SellTab, "Keep Amount", 0, 100, State.SellKeep, function(v)
    State.SellKeep = v
    SaveConfig()
end, " each", 1)
AddSlider(SellTab, "Sell Interval", 10, 900, State.SellInterval, function(v)
    State.SellInterval = v
    SaveConfig()
end, " s", 5)
AddToggle(SellTab, "Go To Merchant", State.SellGoToMerchant, function(v)
    State.SellGoToMerchant = v
    SaveConfig()
end, "Teleport next to Greedy Cey to sell, then back to where you were.")
AddButton(SellTab, "Sell Now", function() Sell.Run(true) end)
AddButton(SellTab, "Print Inventory Ores", function()
    local ores = Sell.GetOres()
    if next(ores) == nil then print("[KissoHub] inventory not found / empty (needs getgc)"); return end
    for ore, n in pairs(ores) do print("   " .. ore, n) end
end, "Debug: prints ore counts to the console (F9).")
end

local MiscTab = Window:CreateTab({ name = "Misc" })
MiscTab:CreateSection({ name = "Anti Void" })
AddToggle(MiscTab, "Anti Void", State.AntiVoid, function(v)
    State.AntiVoid = v
    SaveConfig()
end, "Teleports you back if you fall below the Y level.")
AddSlider(MiscTab, "Anti Void Y", -500, 100, State.AntiVoidY, function(v)
    State.AntiVoidY = v
    SaveConfig()
end, " studs", 1)

MiscTab:CreateSection({ name = "Social distancing😆" })
AddToggle(MiscTab, "Social distancing😆", State.SocialDistancing, function(v)
    State.SocialDistancing = v
    if not v then Social.Stop() end
    SaveConfig()
end, "Needs Auto Attack on. At low HP, stop fighting and keep away from nearby mobs (any direction) until healed.")
AddSlider(MiscTab, "Keep Distance", 5, 150, State.SocialRange, function(v)
    State.SocialRange = v
    SaveConfig()
end, " studs", 1)
AddSlider(MiscTab, "Trigger HP", 1, 99, State.SocialTriggerHP, function(v)
    State.SocialTriggerHP = v
    SaveConfig()
end, "%", 1)
AddSlider(MiscTab, "Resume HP", 1, 100, State.SocialResumeHP, function(v)
    State.SocialResumeHP = v
    SaveConfig()
end, "%", 1)

MiscTab:CreateSection({ name = "Raid Auto Retry" })
AddToggle(MiscTab, "Auto Retry", State.AutoRetry, function(v)
    State.AutoRetry = v
    StartRaidWatcher()
    SaveConfig()
end)
AddToggle(MiscTab, "Only Retry on Win", State.AutoRetryOnlyOnWin, function(v)
    State.AutoRetryOnlyOnWin = v
    SaveConfig()
end)
AddSlider(MiscTab, "Retry Delay", 0.5, 10, State.AutoRetryDelay, function(v)
    State.AutoRetryDelay = v
    SaveConfig()
end, " s", 0.1)
AddSlider(MiscTab, "Max Retry Attempts", 1, 10, State.AutoRetryMaxAttempts, function(v)
    State.AutoRetryMaxAttempts = v
    SaveConfig()
end, "x", 1)
AddButton(MiscTab, "Force Retry Now", function() ForceRetry() end, "Votes Retry now (RaidService Vote).")
AddButton(MiscTab, "Dump Raid Remotes", function()
    print("-- Remotes with 'raid' --")
    for _, obj in ipairs(ReplicatedStorage:GetDescendants()) do
        if (obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction"))
            and obj.Name:lower():find("raid") then
            print(obj:GetFullName())
        end
    end
end, "Prints matching remote paths to the console.")

KissoCore.SafeNotify(Window, "KissoHub", "The Forge loaded. Press RightShift to show or hide the window.", 5)

-- =================================================================
-- ORE ESP
-- =================================================================
local ESPParent = LocalPlayer:WaitForChild("PlayerGui")
local OreESPFolder = new("Folder", {Name = "KissoHub_OreESP", Parent = ESPParent})
local OreBillboards = setmetatable({}, {__mode = "k"})

local function MakeOreBillboard(part, oreName)
    if OreBillboards[part] or not part.Parent then return end
    local bb = new("BillboardGui", {
        Name = "KissoHub_OreESP",
        Adornee = part,
        Size = UDim2.new(0, 160, 0, 32),
        StudsOffset = Vector3.new(0, 3, 0),
        AlwaysOnTop = true,
        ResetOnSpawn = false,
        MaxDistance = 600,
        Parent = OreESPFolder,
    })
    new("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = State.OreESPColor,
        TextStrokeTransparency = 0,
        TextStrokeColor3 = Color3.fromRGB(0, 0, 0),
        Text = oreName,
        Parent = bb,
    })
    OreBillboards[part] = bb
end

function ClearOreBillboards()
    for part, bb in pairs(OreBillboards) do
        if bb and bb.Parent then bb:Destroy() end
    end
    table.clear(OreBillboards)
end

local function UpdateOreESP()
    if not State.OreESP then
        if next(OreBillboards) ~= nil then ClearOreBillboards() end
        return
    end
    if not RocksFolder then return end
    local found = {}
    -- rock models carrying Ore / Material attributes (Eclipse Rock, Moon Stone, ...)
    for model in pairs(RockModels) do
        if model.Parent then
            local ore = model:GetAttribute("Ore")
            if type(ore) == "string" and ore ~= "" then
                local adornee = model:FindFirstChild("Hitbox") or model.PrimaryPart
                    or model:FindFirstChildWhichIsA("BasePart", true)
                if adornee then
                    local mat = model:GetAttribute("Material")
                    if type(mat) == "string" and mat ~= "" then
                        found[adornee] = ore .. "  [" .. mat .. "]"
                    else
                        found[adornee] = ore
                    end
                end
            end
        end
    end
    -- loose parts that carry their own Ore attribute
    for desc in pairs(RockParts) do
        if desc.Parent and not found[desc] then
            local oreName = desc:GetAttribute("Ore")
            if type(oreName) == "string" and oreName ~= "" then found[desc] = oreName end
        end
    end
    for part, oreName in pairs(found) do
        if not OreBillboards[part] then
            MakeOreBillboard(part, oreName)
        else
            local bb = OreBillboards[part]
            local lbl = bb:FindFirstChildOfClass("TextLabel")
            if lbl and lbl.Text ~= oreName then lbl.Text = oreName end
        end
    end
    for part, bb in pairs(OreBillboards) do
        if not found[part] or not part.Parent then
            bb:Destroy()
            OreBillboards[part] = nil
        end
    end
end

task.spawn(function()
    while Alive do
        task.wait(0.5)
        pcall(UpdateOreESP)
    end
end)

-- =================================================================
-- QUICK BUTTON
-- =================================================================
local settingEscape = false

function SetEscapeMode(value)
    if settingEscape or EscapeMode == value then return end
    settingEscape = true
    EscapeMode = value
    if not value then escapeAnchor = nil end
    pcall(function()
        if UI.EscapeToggle then UI.EscapeToggle:Set(value, true) end
    end)
    settingEscape = false
    UpdateQuickBtn()
end

function UpdateQuickBtn()
    if not QuickBtn then return end
    if not State.AutoAttack then
        QuickBtn.Text = "ESCAPE"
        QuickBtn.TextColor3 = Color3.fromRGB(80, 80, 90)
        QuickBtn.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
        QuickBtn.TextTransparency = 0.5
    elseif EscapeMode then
        QuickBtn.Text = "LAND"
        QuickBtn.TextColor3 = Color3.fromRGB(255, 100, 100)
        QuickBtn.BackgroundColor3 = Color3.fromRGB(50, 20, 25)
        QuickBtn.TextTransparency = 0
    else
        QuickBtn.Text = "ESCAPE"
        QuickBtn.TextColor3 = Color3.fromRGB(190, 40, 220)
        QuickBtn.BackgroundColor3 = Color3.fromRGB(25, 22, 38)
        QuickBtn.TextTransparency = 0
    end
end

function CreateQuickButton()
    if QuickGui then QuickGui:Destroy() end
    if not State.ShowQuickButton then return end
    QuickGui = new("ScreenGui", {
        Name = "KissoHub_QuickBtn",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        Parent = LocalPlayer:WaitForChild("PlayerGui"),
    })
    QuickBtn = new("TextButton", {
        Size = UDim2.new(0, 120, 0, 40),
        Position = UDim2.new(1, -140, 0.5, -20),
        BackgroundColor3 = Color3.fromRGB(25, 22, 38),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        Text = "ESCAPE",
        AutoButtonColor = true,
        Parent = QuickGui,
    })
    corner(QuickBtn, 8)
    stroke(QuickBtn, Color3.fromRGB(0, 200, 255), 1)
    QuickBtn.MouseButton1Click:Connect(function()
        if not State.AutoAttack then return end
        SetEscapeMode(not EscapeMode)
    end)
    UpdateQuickBtn()
end

if State.ShowQuickButton then CreateQuickButton() end

-- =================================================================
-- RESPAWN + KEYBINDS
-- =================================================================
Track(LocalPlayer.CharacterAdded:Connect(function()
    voidRecoveryUntil = 0
    CancelActiveTween()
    StopWalking()
    SetNoclip(false)
    MoveState = "none"
    LockedTarget = nil
    TweenTarget = nil
    ShieldPumpkin = nil
    DodgeActive = false
    MineHoldRock, MineHoldCF = nil, nil
    pcall(RemovePlatform)
    lockMob = nil
    holdCF = nil
    if alignPos then pcall(function() alignPos:Destroy() end); alignPos = nil end
    if alignOri then pcall(function() alignOri:Destroy() end); alignOri = nil end
    if attach0 then pcall(function() attach0:Destroy() end); attach0 = nil end
    SetEscapeMode(false)
    respawnHoldUntil = os.clock() + RESPAWN_HOLD_SECONDS
end))

-- Anti-void: check fast (0.1s), refresh the "last safe" position every 3rd tick (0.3s)
task.spawn(function()
    local n = 0
    while Alive do
        task.wait(0.1)
        n = n + 1
        if State.AntiVoid then
            pcall(AntiVoidCheck)
            if n % 3 == 0 then pcall(UpdateSafePosition) end
        end
    end
end)

Track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == ESCAPE_KEY and State.AutoAttack then
        SetEscapeMode(not EscapeMode)
    end
    if input.KeyCode == Enum.KeyCode.RightShift then
        pcall(function() Window:ToggleHide() end)
    end
end))

-- =================================================================
-- COMBAT LOOP
-- =================================================================
-- Finds a tool by kind: "weapon" prefers the tool named "Weapon" (what v1.7.4 used),
-- "pickaxe" prefers "Pickaxe". Falls back to any tool of that kind. Checks character, then backpack.
-- exactName (optional) is tried first, e.g. the boss shield's required PickaxeTool name.
local function FindTool(kind, exactName)
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChild("Backpack")
    local wantPick = (kind == "pickaxe")
    if exactName then
        local e = (char and char:FindFirstChild(exactName)) or (backpack and backpack:FindFirstChild(exactName))
        if e and e:IsA("Tool") then return e end
    end
    local wantName = wantPick and "Pickaxe" or "Weapon"
    local t = (char and char:FindFirstChild(wantName)) or (backpack and backpack:FindFirstChild(wantName))
    if t and t:IsA("Tool") then return t end
    for _, container in ipairs({char, backpack}) do
        if container then
            for _, item in ipairs(container:GetChildren()) do
                if item:IsA("Tool") and ((item.Name:lower():find("pick") ~= nil) == wantPick) then
                    return item
                end
            end
        end
    end
    return nil
end

-- Swings the right tool. equip = allowed to pull it out of the backpack.
local function ActivateTool(kind, equip, exactName)
    local char, _, hum = GetChar()
    if not char or not hum or hum.Health <= 0 then return end
    local tool = FindTool(kind, exactName)
    if not tool then return end
    if tool.Parent ~= char then
        if not equip then return end
        pcall(function() hum:EquipTool(tool) end)          -- v1.7.4 always equipped first
    end
    pcall(function() tool:Activate() end)                   -- client swing / animation
    if ToolActivated then
        pcall(function() ToolActivated:InvokeServer(tool.Name, nil) end)  -- server wants the NAME, not the Tool
    end
end

-- Blacklists a locked target that we can't damage or can't reach
local function CheckLockProgress(mob, hrp, dist)
    local now = os.clock()
    -- raid bosses have armor/invulnerable phases: never blacklist them
    if mob:GetAttribute("RaidBoss") == true then lockMob = nil; return false end
    local mobHum = mob:FindFirstChildOfClass("Humanoid")
    -- armor soaks damage before health moves, so count both as one pool
    local hp = (mobHum and mobHum.Health or 0) + (tonumber(mob:GetAttribute("Armor")) or 0)
    if mob ~= lockMob then
        lockMob = mob
        lockHP, lockHPAt = hp, now
        lockBest, lockBestAt = dist, now
        return false
    end
    -- shielded boss can't take damage: don't count that as "stuck"
    if IsEscaping() or Gliding or now < voidRecoveryUntil or mob:GetAttribute("ShieldActive") == true then
        lockHPAt, lockBestAt = now, now
        lockHP = hp
        return false
    end
    if hp < lockHP - 0.01 then lockHPAt = now end
    lockHP = hp
    if dist < lockBest - 2 then lockBest, lockBestAt = dist, now end
    local inRange = dist <= math.max(State.Distance, IsEclipseBoss(mob) and State.EclipseDistance or 0) + 15   -- match the attack reach below
    local stuck = (inRange and now - lockHPAt > BLACKLIST_NO_DAMAGE)
        or (not inRange and now - lockBestAt > BLACKLIST_NO_PROGRESS)
    if stuck then
        TargetBlacklist[mob] = now + BLACKLIST_SECONDS
        lockMob = nil
        return true
    end
    return false
end

-- Selected teammate's character, or nil if follow is off / they're dead / not in the server
local function GetFollowChar()
    if not State.FollowTeammate or State.FollowPlayerName == "" then return nil end
    local p = Players:FindFirstChild(State.FollowPlayerName)
    if not p or not p:IsA("Player") or p == LocalPlayer then return nil end
    local c = p.Character
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not h or h.Health <= 0 or not c:FindFirstChild("HumanoidRootPart") then return nil end
    return c
end

-- =================================================================
-- BOSS: AUTO DODGE + AUTO BREAK SHIELD
-- =================================================================
local CollectionService = game:GetService("CollectionService")
-- live bosses in workspace.Living may use the internal name or the DisplayName
local DODGE_BOSSES = {
    ["Moon Boss"] = true, ["Sun Boss"] = true, ["Eclipse Boss"] = true,
    ["Selun"] = true, ["Aurel"] = true, ["Eclipse Sovereign"] = true,
}

-- Minimum dodge time per skill (seconds) for skills whose damage outlasts the animation.
-- Values come from Shared.Data.<Boss>: orbit laps, pools, durations, etc.
local SKILL_HOLD = {
    Sunthrow = 3.6, ShieldThrow = 3.2,             -- Orbit.Laps * LapTime + travel
    Excalibur = 4.5, Sunwalk = 12,                 -- Windup + Charge + Swing / Duration
    Eclipsefall = 2.0, Moonstrike = 1.8, Block = 2.8,
    Sandshield = 4.0, Sunfall = 4.5, Sunburst = 3.2,
    CrescentDescent = 1.6, SandViper = 1.8, NightVeil = 4.5, Lattice = 6.5,
}
local DEFAULT_HOLD = 1.5
local COMBO_HOLD = 0.9

-- AnimationId -> skill name, built from ReplicatedStorage.Assets.Animations[<Boss>]
local BossAnimIds = {}
local function BuildBossAnimIds()
    table.clear(BossAnimIds)
    pcall(function()
        local folder = ReplicatedStorage:WaitForChild("Assets", 10):WaitForChild("Animations", 10)
        for bossName in pairs(DODGE_BOSSES) do
            local f = folder:FindFirstChild(bossName)
            if f then
                for _, a in ipairs(f:GetChildren()) do
                    if a:IsA("Animation") and a.AnimationId ~= "" then
                        BossAnimIds[a.AnimationId] = a.Name
                    end
                end
            end
        end
    end)
end
task.spawn(BuildBossAnimIds)

-- nil = ignore (Stun / idle / walk), otherwise how long to stay away
local function SkillHoldTime(skill)
    if not skill or skill == "Stun" then return nil end
    if skill:match("^Attack%d") then
        return State.DodgeCombos and COMBO_HOLD or nil
    end
    return SKILL_HOLD[skill] or DEFAULT_HOLD
end

local dodgeUntil = 0
local lastSkillTrack = setmetatable({}, { __mode = "k" })   -- don't re-extend on the same track forever
local scannedBoss = setmetatable({}, { __mode = "k" })

-- The live boss in workspace.Living carries its own Animation objects: add their ids too
local function ScanLiveBossAnims(mob)
    if scannedBoss[mob] then return end
    scannedBoss[mob] = true
    for _, d in ipairs(mob:GetDescendants()) do
        if d:IsA("Animation") and d.AnimationId ~= "" then
            BossAnimIds[d.AnimationId] = BossAnimIds[d.AnimationId] or d.Name
        end
    end
end

local function IsDodgeBoss(mob)
    if not mob:IsA("Model") then return false end
    if DODGE_BOSSES[GetBaseMobName(mob.Name)] then return true end
    local dn = mob:GetAttribute("DisplayName") or mob:GetAttribute("Name")
    return type(dn) == "string" and DODGE_BOSSES[dn] == true
end

local function DodgeTick()
    if not State.AutoDodgeBoss or not State.AutoAttack then
        DodgeActive, DodgeSkill = false, nil
        return
    end
    local _, hrp = GetChar()
    local living = Workspace:FindFirstChild("Living")
    if not hrp or not living then return end
    local now = os.clock()
    for _, mob in ipairs(living:GetChildren()) do
        if IsDodgeBoss(mob) then
            local hum = mob:FindFirstChildOfClass("Humanoid")
            local alive = (hum and hum.Health > 0) or (not hum and (mob:GetAttribute("Health") or 1) > 0)
            if alive and (mob:GetPivot().Position - hrp.Position).Magnitude <= State.DodgeRange then
                ScanLiveBossAnims(mob)
                -- Animator can sit under the Humanoid or an AnimationController
                local animator = mob:FindFirstChildWhichIsA("Animator", true)
                local tracks = animator and animator:GetPlayingAnimationTracks() or {}
                for _, track in ipairs(tracks) do
                    local anim = track.Animation
                    local skill = anim and (BossAnimIds[anim.AnimationId] or anim.Name) or track.Name
                    local hold = SkillHoldTime(skill)
                    if hold and track.IsPlaying then
                        -- dodge for whatever is left of the animation, or the skill's minimum, whichever is longer
                        local left = (track.Length > 0) and (track.Length - track.TimePosition) / math.max(track.Speed, 0.01) or 0
                        if not lastSkillTrack[track] then
                            lastSkillTrack[track] = true
                            dodgeUntil = math.max(dodgeUntil, now + math.max(left, hold) + 0.25)
                            DodgeSkill = skill
                        else
                            dodgeUntil = math.max(dodgeUntil, now + left + 0.25)
                        end
                    end
                end
            end
        end
    end
    DodgeActive = now < dodgeUntil
    if not DodgeActive then DodgeSkill = nil end
end

task.spawn(function()
    while Alive do
        task.wait(0.05)
        pcall(DodgeTick)
    end
end)

-- BossSummons[Owner].Shield.PickaxeTool = the exact tool the shield objective wants
local BossSummons = nil
task.spawn(function()
    pcall(function()
        BossSummons = require(ReplicatedStorage:WaitForChild("Shared", 10):WaitForChild("Data", 10):WaitForChild("BossSummons", 10))
    end)
end)

local function PumpkinBoss(p)
    local v = p:FindFirstChild("Boss")
    return v and v:IsA("ObjectValue") and v.Value or nil
end

local function PumpkinAlive(p)
    if not p or not p.Parent or not CollectionService:HasTag(p, "BossShieldPumpkin") then return false end
    local h = p:GetAttribute("Health")
    if h ~= nil and h <= 0 then return false end
    local boss = PumpkinBoss(p)
    return boss ~= nil and boss.Parent ~= nil and boss:GetAttribute("ShieldActive") == true
end

local function PumpkinToolName(p)
    local owner = p:GetAttribute("Owner")
    local cfg = owner and BossSummons and BossSummons[owner]
    return cfg and cfg.Shield and cfg.Shield.PickaxeTool or nil
end

-- nearest live pumpkin of a shielded boss within attack range (keeps the current one while it lives)
local function GetShieldPumpkin(hrp)
    if not State.AutoBreakShield then return nil end
    if ShieldPumpkin and PumpkinAlive(ShieldPumpkin) then return ShieldPumpkin end
    local maxRange = State.NearbyAttack and State.NearbyRange or State.AttackRange
    local best, bestDist = nil, maxRange
    for _, p in ipairs(CollectionService:GetTagged("BossShieldPumpkin")) do
        if p:IsA("Model") and PumpkinAlive(p) then
            local d = (p:GetPivot().Position - hrp.Position).Magnitude
            if d <= bestDist then best, bestDist = p, d end
        end
    end
    return best
end

-- Pathfinding can't rise, so a walking dodge backs straight away from the boss
local function WalkAwayFrom(hum, hrp, fromPos)
    local away = Vector3.new(hrp.Position.X - fromPos.X, 0, hrp.Position.Z - fromPos.Z)
    if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
    StopWalking()
    hum:MoveTo(hrp.Position + away.Unit * 40)
end

-- Social distancing: enters at SocialTriggerHP%, leaves at SocialResumeHP%.
-- While active it never attacks / mines; it only moves away from live mobs inside SocialRange.
function Social.Stop()
    Social.Active, Social.Goal = false, nil
end

function Social.Update(hrp, hum)
    if not State.SocialDistancing or not State.AutoAttack then
        if Social.Active then Social.Stop() end
        return
    end
    local pct = hum.Health / math.max(hum.MaxHealth, 1) * 100
    local trigger = State.SocialTriggerHP
    local resume = math.max(State.SocialResumeHP, trigger + 1)
    if not Social.Active then
        if pct > trigger then return end
        Social.Active = true
    elseif pct >= resume then
        Social.Stop()
        return
    end
    -- push away from every live mob inside the range (closer = stronger), in 3D
    local range = State.SocialRange
    local pos = hrp.Position
    local dir, nearest = Vector3.zero, math.huge
    local living = Workspace:FindFirstChild("Living")
    if living then
        for _, mob in ipairs(living:GetChildren()) do
            if mob:IsA("Model") and mob:GetAttribute("IsNpc") == true then
                local mh = mob:FindFirstChildOfClass("Humanoid")
                if mh and mh.Health > 0 then
                    local away = pos - mob:GetPivot().Position
                    local d = away.Magnitude
                    if d <= range then
                        if d < 0.1 then away, d = Vector3.new(0, 1, 0), 0.1 end
                        dir += away.Unit * ((range - d) / range + 0.1)
                        if d < nearest then nearest = d end
                    end
                end
            end
        end
    end
    if nearest == math.huge then
        Social.Goal = nil                       -- nobody close: hold position
        return
    end
    local dirU = dir.Magnitude > 0.05 and dir.Unit or Vector3.new(0, 1, 0)   -- surrounded: go up
    -- standing near the ground: don't dig down into it
    if dirU.Y < 0 then
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { hrp.Parent, living }
        if Workspace:Raycast(pos, Vector3.new(0, -8, 0), params) then
            local flat = Vector3.new(dirU.X, 0, dirU.Z)
            dirU = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 1, 0)
        end
    end
    local goal = pos + dirU * math.max(range + 6 - nearest, 6)
    Social.Goal = Vector3.new(goal.X, math.max(goal.Y, State.AntiVoidY + 25), goal.Z)
end

local function CombatTick()
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    if os.clock() < respawnHoldUntil then return end
    if Gliding or Sell.Busy then return end   -- mining glide / selling trip owns the character
    Social.Update(hrp, hum)
    if Social.Active then
        FollowChar = nil
        if State.AttackMovement == "Pathfinding" then
            -- walking can't rise: only the horizontal part of the escape direction is used
            EnsureMoveState("walk")
            StopWalking()
            local g = Social.Goal
            hum:MoveTo(g and Vector3.new(g.X, hrp.Position.Y, g.Z) or hrp.Position)
        else
            EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")   -- MoverFrame does the moving
        end
        return
    end
    if not State.AutoAttack then
        LockedTarget = nil
        TweenTarget = nil
        FollowChar = nil
        ShieldPumpkin = nil
        lockMob = nil
        return
    end
    if LockedTarget and not IsTargetValid(LockedTarget, hrp) then
        LockedTarget = nil
        TweenTarget = nil
    end
    if not LockedTarget then LockedTarget = GetTarget() end
    -- Boss shield up: break its pumpkins with the pickaxe before anything else
    local pumpkin = GetShieldPumpkin(hrp)
    ShieldPumpkin = pumpkin
    if pumpkin then
        FollowChar = nil
        lockMob = nil
        local pPos = pumpkin:GetPivot().Position
        local pDist = (pPos - hrp.Position).Magnitude
        local bossPos = (PumpkinBoss(pumpkin) or pumpkin):GetPivot().Position
        if State.AttackMovement == "Pathfinding" then
            EnsureMoveState("walk")
            if DodgeActive then WalkAwayFrom(hum, hrp, bossPos) else WalkToward(hum, hrp, pPos, pumpkin, 4) end
        else
            EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")
            TweenTarget = pumpkin
        end
        local ext = pumpkin:GetExtentsSize()
        if not IsEscaping() and pDist <= math.max(ext.X, ext.Y, ext.Z) / 2 + 10 then
            ActivateTool("pickaxe", true, PumpkinToolName(pumpkin))   -- weapon gets re-equipped after the shield breaks
        end
        return
    end
    local mob = LockedTarget
    if not mob then
        TweenTarget = nil
        lockMob = nil
        FollowChar = GetFollowChar()                            -- MoverFrame trails this in Fly / Tween
        if State.AttackMovement == "Tween" then
            EnsureMoveState("tween")
        elseif State.AttackMovement == "Fly (Classic)" then
            EnsureMoveState("fly")
        else
            EnsureMoveState("walk")                             -- don't leave a stale fly/tween state behind
            local theirRoot = FollowChar and FollowChar:FindFirstChild("HumanoidRootPart")
            if theirRoot and not IsEscaping() then
                WalkToward(hum, hrp, theirRoot.Position, FollowChar, State.FollowDistance)
            elseif walkWaypoints then
                StopWalking()                                   -- teammate gone: stop where we are
                hum:MoveTo(hrp.Position)
            end
        end
        return
    end
    FollowChar = nil                                            -- a mob takes priority over following
    local mobPos = mob:GetPivot().Position
    local dist = (mobPos - hrp.Position).Magnitude
    if CheckLockProgress(mob, hrp, dist) then
        LockedTarget = nil
        TweenTarget = nil
        return
    end
    -- v1.7.4 reach: generous in the air (fly lags the mob), tight when walking
    local reach
    if State.AttackMovement == "Pathfinding" then
        EnsureMoveState("walk")
        if DodgeActive then
            WalkAwayFrom(hum, hrp, mobPos)
        elseif EffectiveMode(mob) == "Behind" or EffectiveMode(mob) == "EclipseDiag" then
            -- walking can't go up: use the ground-level part of the Eclipse spot
            local behindDist = EffectiveMode(mob) == "EclipseDiag"
                and math.cos(math.rad(math.clamp(State.EclipseAngle, 0, 89))) * State.EclipseDistance or nil
            WalkToward(hum, hrp, BehindPos(mob, behindDist), mob, 1.5)   -- walk to the spot behind it
            local look = Vector3.new(mobPos.X, hrp.Position.Y, mobPos.Z)
            if (look - hrp.Position).Magnitude > 0.5 then hrp.CFrame = CFrame.lookAt(hrp.Position, look) end
        else
            WalkToward(hum, hrp, mobPos, mob)
        end
        reach = State.Distance + 4
    else
        EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")
        TweenTarget = mob
        reach = math.max(State.Distance + 15, State.AboveOffset + 15, State.BelowOffset + 15)
        if EffectiveMode(mob) == "EclipseDiag" then reach = math.max(reach, State.EclipseDistance + 15) end
    end
    if not IsEscaping() and dist <= reach then ActivateTool("weapon", true) end
end

task.spawn(function()
    while Alive do
        task.wait(0.05)
        pcall(CombatTick)
    end
end)

-- =================================================================
-- MINING LOOP
-- =================================================================
-- mining loop state (one table: the main chunk is close to Luau's 200-local limit)
local M = { lastRockScan = 0, noRockSince = nil, progRock = nil, progHP = 0, progAt = 0, lastWarn = 0 }

local function MiningTick()
    if Sell.Busy then return end
    if not State.AutoMine then
        EnsureMiningCleanup()
        return
    end
    if IsEscaping() then return end
    -- With Auto Attack on, mine only while there's nothing to fight / follow / break
    if State.AutoAttack and MinePlatform then RemovePlatform() end   -- fly mover takes over
    if State.AutoAttack and (LockedTarget or FollowChar or ShieldPumpkin) then return end
    local _, hrp, hum = GetChar()
    if not hrp or not hum or hum.Health <= 0 then return end
    if os.clock() < respawnHoldUntil then return end
    -- stick to the current rock until it breaks (like v1.6.5) instead of re-picking the nearest every tick
    local now = os.clock()
    local rock = MineHoldRock
    local rh = rock and rock:GetAttribute("Health")
    -- rescan every 2s even while busy, so recovery is noticed and recovered rocks jump the queue
    if now - M.lastRockScan > 2 then
        M.lastRockScan = now
        local better = GetNearestRock()
        if better and better ~= rock and RK.RecoveredAt[better] and not (rock and RK.RecoveredAt[rock]) then
            rock = better
            MineHoldRock, MineHoldCF = nil, nil
            M.progRock = nil
        end
    end
    if not rock or not rock.Parent or (rh ~= nil and rh <= 0) or OreUnwanted(rock) or RockBelowStop(rock)
        or (RK.SkipUntil[rock] and now < RK.SkipUntil[rock]) then
        if rock and rock == MineHoldRock then RK.RecoveredAt[rock] = nil end   -- done with it
        MineHoldRock, MineHoldCF = nil, nil
        M.progRock = nil
        rock = GetNearestRock()
        M.lastRockScan = now
    end
    if not rock then
        -- nothing to mine right now: keep hovering and keep scanning for a few seconds
        -- before letting go, so a rock respawning / recovering picks straight back up
        M.noRockSince = M.noRockSince or now
        if now - M.noRockSince > 6 then EnsureMiningCleanup() end
        return
    end
    M.noRockSince = nil
    -- must match the part GlideInner aims for
    local hitbox = rock:FindFirstChild("Hitbox")
    if not hitbox then return end
    -- flat (XZ) distance: big rocks have a tall Hitbox, so 3D distance never got under reach
    -- and it either kept re-gliding or never swung
    local d = hitbox.Position - hrp.Position
    local flat = Vector3.new(d.X, 0, d.Z).Magnitude
    local reach = math.max(10, State.MiningStandoff + 5) + math.max(hitbox.Size.X, hitbox.Size.Z) / 2
    if flat > reach or math.abs(d.Y) > hitbox.Size.Y / 2 + 12 then
        GlideToRock(rock)
    else
        if MineHoldRock ~= rock or not MineHoldCF then
            MineHoldRock, MineHoldCF = rock, RockHoldCFrame(rock, hrp.Position)
            M.critPos = State.AutoHitCritical and GetRockCritical(rock) or nil
        elseif State.AutoHitCritical then
            -- the critical spot jumps around after hits: follow it
            local cp = GetRockCritical(rock)
            if cp and (not M.critPos or (cp - M.critPos).Magnitude > 0.5) then
                M.critPos = cp
                MineHoldCF = RockHoldCFrame(rock, hrp.Position) or MineHoldCF
            end
        end
        -- Float: pin in the air facing the rock (Auto Attack off = Anchor / Platform; on = MoverFrame holds it)
        ApplyFloatHold()
        ActivateTool("pickaxe", State.AutoEquipPickaxe)       -- swaps weapon -> pickaxe if equip is on
        -- no-damage watchdog: pickaxe too weak (RequiredDamage) or hits not landing -> skip it for 25s
        local hp = rock:GetAttribute("Health")
        if hp ~= nil then
            if M.progRock ~= rock or hp < M.progHP - 0.01 then
                M.progRock, M.progHP, M.progAt = rock, hp, now
            elseif now - M.progAt > 8 then
                RK.SkipUntil[rock] = now + 25
                MineHoldRock, MineHoldCF, M.progRock = nil, nil, nil
            end
        end
    end
end

task.spawn(function()
    while Alive do
        task.wait(State.SwingSpeed)
        local ok, err = pcall(MiningTick)
        if not ok and os.clock() - M.lastWarn > 3 then   -- errors used to vanish silently
            M.lastWarn = os.clock()
            warn("[KissoHub] MiningTick error: " .. tostring(err))
        end
    end
end)

-- =================================================================
-- AUTO SELL  (Greedy Cey)
-- =================================================================
-- Flow captured from the game:
--   ProximityService.RF.ForceDialogue:InvokeServer(workspace.Proximity["Greedy Cey"], "SellConfirmMisc")
--   DialogueService.RF.RunCommand:InvokeServer("SellConfirm", { Basket = { [ore] = amount } })
-- Ore counts = number entries in the player replica's Data.Inventory (Misc / Equipments are tables).
function Sell.KnitRF(service, name)
    local ok, r = pcall(function()
        return ReplicatedStorage.Shared.Packages.Knit.Services[service].RF[name]
    end)
    return ok and r or nil
end

-- the ReplicaClient replica tagged with our UserId that holds Data.Inventory
function Sell.FindReplica()
    local r = Sell.Replica
    if r and type(r.Data) == "table" and type(r.Data.Inventory) == "table" then return r end
    Sell.Replica = nil
    if not getgc or os.clock() - Sell.LastScan < 10 then return nil end
    Sell.LastScan = os.clock()
    for _, t in ipairs(getgc(true)) do
        if type(t) == "table" then
            local tags, data = rawget(t, "Tags"), rawget(t, "Data")
            if type(tags) == "table" and type(data) == "table"
                and rawget(tags, "UserId") == LocalPlayer.UserId and type(rawget(data, "Inventory")) == "table" then
                Sell.Replica = t
                return t
            end
        end
    end
    return nil
end

-- { [oreName] = count } (only number entries)
function Sell.GetOres()
    local r = Sell.FindReplica()
    local out = {}
    if not r then return out end
    for k, v in pairs(r.Data.Inventory) do
        if type(k) == "string" and type(v) == "number" and v > 0 then out[k] = v end
    end
    return out
end

function Sell.BuildBasket()
    local picked = {}
    for _, n in ipairs(State.SellOresArray or {}) do picked[n] = true end
    local except = (State.SellMode == "Sell All Except Selected")
    local keep = math.max(0, math.floor(tonumber(State.SellKeep) or 0))
    local basket, any = {}, false
    for ore, count in pairs(Sell.GetOres()) do
        local chosen = (picked[ore] == true) ~= except      -- selected XOR "except" mode
        if chosen and count > keep then
            basket[ore] = count - keep
            any = true
        end
    end
    return any and basket or nil
end

function Sell.Run(manual)
    if Sell.Busy then return end
    local basket = Sell.BuildBasket()
    if not basket then
        if manual then
            local why = Sell.FindReplica() and "nothing to sell with these settings" or "inventory not found (needs getgc)"
            KissoCore.SafeNotify(Window, "Auto Sell", why, 4)
        end
        return
    end
    local prox = Workspace:FindFirstChild("Proximity")
    local merchant = prox and prox:FindFirstChild("Greedy Cey")
    local runCmd = Sell.KnitRF("DialogueService", "RunCommand")
    local forceDlg = Sell.KnitRF("ProximityService", "ForceDialogue")
    if not merchant or not runCmd then
        if manual then warn("[KissoHub] Auto Sell: Greedy Cey / RunCommand not found in this server") end
        return
    end
    Sell.Busy = true
    Sell.LastSell = os.clock()
    task.spawn(function()
        local _, hrp = GetChar()
        local saved, savedAnchored
        local ok, err = pcall(function()
            -- let a running mining glide finish first
            local t0 = os.clock()
            while Gliding and os.clock() - t0 < 5 do task.wait(0.1) end
            CancelActiveTween()
            if State.SellGoToMerchant and hrp then
                saved, savedAnchored = hrp.CFrame, hrp.Anchored
                local mcf = merchant:GetPivot()
                local spot = mcf.Position + mcf.LookVector * 5        -- stand in front of the NPC (dialogue range 18)
                hrp.Anchored = true
                hrp.CFrame = CFrame.lookAt(spot, Vector3.new(mcf.Position.X, spot.Y, mcf.Position.Z))
                task.wait(0.4)
            end
            -- open the sell dialogue like the game does, then confirm the basket
            if forceDlg then pcall(function() forceDlg:InvokeServer(merchant, "SellConfirmMisc") end) end
            task.wait(0.3)
            runCmd:InvokeServer("SellConfirm", { Basket = basket })
            task.wait(0.3)
        end)
        -- the dialogue adds Status.DisableBackpack; drop it so tools still equip
        local char = LocalPlayer.Character
        local status = char and char:FindFirstChild("Status")
        local db = status and status:FindFirstChild("DisableBackpack")
        if db then pcall(function() db:Destroy() end) end
        if saved and hrp and hrp.Parent then
            hrp.CFrame = saved
            hrp.Anchored = savedAnchored
            hrp.AssemblyLinearVelocity = Vector3.zero
        end
        Sell.Busy = false
        if not ok then warn("[KissoHub] Auto Sell error: " .. tostring(err)) end
        local n = 0
        for _ in pairs(basket) do n += 1 end
        KissoCore.SafeNotify(Window, "Auto Sell", ("Sold %d ore type(s)."):format(n), 3)
    end)
end

task.spawn(function()
    while Alive do
        task.wait(1)
        if State.AutoSell and not Sell.Busy
            and os.clock() - Sell.LastSell >= math.max(10, tonumber(State.SellInterval) or 120) then
            Sell.LastSell = os.clock()      -- also throttles retries when there's nothing to sell
            pcall(Sell.Run, false)
        end
    end
end)

-- =================================================================
-- STARTUP + CLEANUP
-- =================================================================
-- Connect the raid watcher from a saved config, and retry if the remotes weren't found yet
StartRaidWatcher()
task.spawn(function()
    while Alive do
        task.wait(10)
        if State.AutoRetry and not raidConn then pcall(StartRaidWatcher) end
    end
end)

genv.KissoHubCleanup = function()
    Alive = false
    for _, c in ipairs(Conns) do pcall(function() c:Disconnect() end) end
    for _, c in ipairs(rockConns) do pcall(function() c:Disconnect() end) end
    if raidConn then pcall(function() raidConn:Disconnect() end); raidConn = nil end
    State.AutoAttack = false
    State.AutoMine = false
    Social.Active = false
    pcall(RestoreMovementState)
    pcall(ClearOreBillboards)
    pcall(RemovePlatform)
    if OreESPFolder then pcall(function() OreESPFolder:Destroy() end) end
    if QuickGui then pcall(function() QuickGui:Destroy() end) end
    if Window then pcall(function() Window:Unload() end) end
end