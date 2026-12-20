-- =================================================================
--   KissoHub v1.9.17  (Rayfield Gen2 UI)
--   v1.9.17: Frost Wyrm, Ice Dwarf, Krampus, Wendigo added to the default reroll targets
--   v1.9.16: race list updated (Frost Wyrm, Ice Dwarf, Krampus, Wendigo added)
--   v1.9.15: new Forge tab (auto hammer/melt/pour/mold + golem autoplay), tab icons
--   v1.9.14: new Pity Tracker tab (ore pity per rock + weekly pity caps, Bag-style stat grid)
--   v1.9.13: Fallen Angel added to the default reroll targets
--   v1.9.12: rare races selected by default in Auto Reroll Race
--   v1.9.11: race list updated (Human, Dwarf, Dragon added)
--   v1.9.10: Diagonal Angle slider back
--   v1.9.9: Anti AFK (Misc tab)
--   v1.9.8: settings cleanup. Position modes = Diagonal / Behind (+ Lock Behind),
--           Pathfinding / Nearby Attack / Above / Below / Orbit removed, Float uses a
--           platform only, Fly Speed also drives mining glide, new Player ESP,
--           new Auto Reroll Race tab, mining settings renamed
--   v1.9.7: Auto Sell tab (Greedy Cey: ForceDialogue + RunCommand "SellConfirm")
--   v1.9.6: Raid Auto Retry uses RaidService.RF.Vote:InvokeServer("Retry");
--           Max Retry Attempts now actually used
--   v1.9.5: "Behind" position mode (always stays at the enemy's back);
--           Eclipse Boss is hardcoded to use Behind
--   v1.9.4: Auto Dodge Boss Skills (Moon / Sun / Eclipse Boss, reads their
--           playing animations) + Auto Break Boss Shield (pickaxe the
--           BossShieldPumpkins while the boss's ShieldActive is on)
--   v1.9.3: Follow Teammate (follows a selected player while Auto Attack
--           has no mob to fight; works with Fly and Tween)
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

-- Rayfield Gen2 (stable channel)
local Rayfield, Window = nil, nil
do
    local ok, lib = pcall(function()
        return loadstring(game:HttpGet("https://sirius.menu/gen2"))()
    end)
    if not ok or not lib then
        Alive = false
        warn("[KissoHub] Could not load Rayfield Gen2: " .. tostring(lib))
        return
    end
    Rayfield = lib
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
local POSITION_MODES   = {"Diagonal", "Behind"}
local ATTACK_MOVEMENTS = {"Fly (Classic)", "Tween"}

local State = {
    AutoAttack = false, TargetMobsArray = {}, TargetMobs = {},
    AttackRange = 100,
    AttackMovement = "Fly (Classic)", ConfigVersion = 4,
    PositionMode = "Diagonal", LockBehind = false, Distance = 10, FlySpeed = 50,
    AntiVoid = true, AntiVoidY = -50,
    DiagonalAngle = 35, DiagonalRotSpeed = 1.0,
    EscapeHeight = 60, ShowQuickButton = true,
    AutoEscapeLowHP = false, LowHPThreshold = 35, LowHPResume = 80,
    AutoMine = false, AutoEquipPickaxe = true, AutoHitCritical = false,
    MiningStandoff = 6, MiningMovement = "Tween", MiningFloat = true, MiningFloatHeight = 0, MineRange = 500, SwingSpeed = 0.15, RockStopHP = 0,
    OreFilterRocksArray = {}, OreFilterRocks = {},
    SkipFilterRocksArray = {}, SkipFilterRocks = {},
    RockFilterArray = {}, RockFilter = {},
    SkipRock = false, SkipRockOreArray = {}, SkipRockOreMap = {},
    OreESP = false, OreESPColor = Color3.fromRGB(255, 200, 80),
    AutoRetry = false, AutoRetryOnlyOnWin = false, AutoRetryDelay = 1.5, AutoRetryMaxAttempts = 3,
    AutoSell = false, SellMode = "Sell Selected", SellOresArray = {}, SellKeep = 0,
    SellInterval = 120, SellGoToMerchant = true, SellMovement = "Tween", SellOneSession = true,
    AntiAFK = true, PlayerESP = false, RerollRacesArray = {"Angel", "Demon", "Orc Lord", "Dryad", "Archangel", "Kitsune", "Dragon", "Fallen Angel", "Frost Wyrm", "Ice Dwarf", "Krampus", "Wendigo"}, RerollDelay = 0.5,
    FollowTeammate = false, FollowPlayerName = "", FollowDistance = 8,
    AutoDodgeBoss = false, DodgeCombos = false, DodgeRange = 120, AutoBreakShield = false,
    LiveStats = true, PityAutoRefresh = false,
    ForgeMinigames = false, ForgeGolem = false, ForgeAccept = false, ForgeOffsetMs = -10,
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
            if not table.find(POSITION_MODES, State.PositionMode) then State.PositionMode = "Diagonal" end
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
            State.RerollRacesArray = State.RerollRacesArray or {}
            if not data.RerollDefaultsV4 then   -- old config: apply the new default selection once
                State.RerollRacesArray = {"Angel", "Demon", "Orc Lord", "Dryad", "Archangel", "Kitsune", "Dragon", "Fallen Angel", "Frost Wyrm", "Ice Dwarf", "Krampus", "Wendigo"}
            end
            State.RerollDefaultsV4 = true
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

local lastFlatLook = Vector3.new(0, 0, -1)
local RESPAWN_HOLD_SECONDS = 5
local respawnHoldUntil = 0
local diagonalAzimuth = 0
local diagonalDirection = 1
local diagonalFlipAt = 0
local ESCAPE_KEY = Enum.KeyCode.X
local EscapeMode = false
local DodgeActive = false   -- true while a boss skill is being dodged (separate from manual/low-HP escape)
local DodgeSkill = nil
local ShieldPumpkin = nil  -- BossShieldPumpkin currently being broken
local MineHoldRock, MineHoldCF = nil, nil  -- float-mining hover spot
local MinePlatform = nil                   -- invisible part used by Float Method = "Platform"
local RR = { On = false }          -- Auto Reroll Race
RR.List = {   -- from ReplicatedStorage Races + the Race Chances panel
    "Angel", "Archangel", "Demon", "Developer", "Dragon", "Dragonborn",
    "Dryad", "Dwarf", "Elf", "Fairy", "Fallen Angel", "Felynx", "Frost Wyrm", "Goblin", "Golem",
    "Human", "Ice Dwarf", "Imp", "Kitsune", "Krampus", "Minotaur", "Orc", "Orc Lord", "Shadow",
    "Undead", "Vampire", "Wendigo", "Zombie",
}
local PE = { Items = {} }         -- Player ESP
local AFK = { LastKick = 0 }     -- Anti AFK
local Sell = { Busy = false, Replica = nil, LastScan = 0, LastSell = 0, SessionOpened = false, HookInstalled = false }  -- Auto Sell (fields filled later)
local function IsEscaping() return EscapeMode or DodgeActive end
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

local function RestoreMovementState()
    CancelActiveTween()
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
local function BehindPos(mob)
    local root = mob:FindFirstChild("HumanoidRootPart") or mob.PrimaryPart
    local cf = root and root.CFrame or mob:GetPivot()
    local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
    if look.Magnitude < 0.1 then look = Vector3.new(0, 0, -1) end
    return cf.Position - look.Unit * State.Distance
end

-- Lock Behind (setting) or the Eclipse Boss (hardcoded) always use "Behind", whatever Position Mode is set to
local function IsEclipseBoss(mob)
    if not mob or not mob:IsA("Model") then return false end
    if GetBaseMobName(mob.Name) == "Eclipse Boss" or mob.Name == "Eclipse Sovereign" then return true end
    local dn = mob:GetAttribute("DisplayName")
    return dn == "Eclipse Sovereign" or dn == "Eclipse Boss"
end

local function EffectiveMode(mob)
    if State.LockBehind or IsEclipseBoss(mob) then return "Behind" end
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
    if mode == "Diagonal" then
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
        mode = "Pumpkin"   -- not Diagonal/Behind: no orbit speed boost or snap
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
    end
    -- Behind + close: no speed cap, so a spinning mob can't swing its front onto us
    local behindSnap = (mode == "Behind") and not IsEscaping() and (mobPos - hrp.Position).Magnitude <= State.Distance * 3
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
    if not IsEscaping() and mode == "Diagonal" and (mobPos - hrp.Position).Magnitude <= State.Distance * 3 then
        local radius = State.Distance * math.cos(math.rad(State.DiagonalAngle))
        speed = math.max(speed, radius * State.DiagonalRotSpeed * 2)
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
    local maxRange = State.AttackRange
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
    local maxRange = State.AttackRange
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

-- Pins you at MineHoldCF on the platform (Auto Attack off only;
-- with Auto Attack on, the fly mover holds the spot instead)
local function ApplyFloatHold()
    if not State.MiningFloat or not MineHoldCF or State.AutoAttack then return end
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    -- Platform (permanent): stand on an invisible part, not anchored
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
    local level = true   -- platform is permanent: always stay upright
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
    local duration = dist / math.max(10, State.FlySpeed * 2)   -- same speed as combat flying
    CancelActiveTween()
    local tween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetCFrame})
    ActiveTween = tween
    tween:Play()
    local startTime = tick()
    while tick() - startTime < duration + 0.5 do
        if tween.PlaybackState == Enum.PlaybackState.Completed then break end
        if not hrp.Parent or hum.Health <= 0 then break end
        if not State.AutoMine or EscapeMode or not rock.Parent then break end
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
local function AddDropdown(tab, name, options, value, multi, cb, description)
    local initial
    if multi then
        initial = table.clone(asList(value))
    elseif type(value) == "string" then
        initial = value
    end
    return tab:CreateDropdown({
        name = name,
        description = description,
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

Window = Rayfield:CreateWindow({
    name = "KissoHub",
    subtitle = "v1.9.15  |  The Forge",
    sidebarLayout = true,
    theme = "cobalt",
})

UI.SessionStart = os.time()
UI.Stats = {}
UI.StateTag = Window:CreateTag({ text = "IDLE", color = Color3.fromRGB(190, 40, 220) })
Window:CreateTag({ text = "v1.9.15", color = Color3.fromRGB(0, 200, 255) })

-- ---------------- Home ----------------
do
    local HomeTab = Window:CreateTab({ name = "🏠 Home" })
    HomeTab:CreateSection({ name = "📊 Session Stats" })
    local grid = HomeTab:CreateGroup()
    local left = grid:CreateGroup({ direction = "column" })
    local right = grid:CreateGroup({ direction = "column" })
    UI.Stats.Session  = left:CreateStat({ name = "⏱️ Session", value = 0, suffix = " m", compact = true })
    UI.Stats.Fps      = left:CreateStat({ name = "🎮 FPS", value = 60, compact = true })
    UI.Stats.Players  = left:CreateStat({ name = "👥 Players", value = 1, compact = true })
    UI.Stats.Features = left:CreateStat({ name = "⚙️ Features", value = 0, compact = true })
    UI.Stats.Health   = right:CreateStat({ name = "❤️ HP", value = 100, compact = true })
    UI.Stats.Mobs     = right:CreateStat({ name = "⚔️ Mobs", value = 0, compact = true })
    UI.Stats.Rocks    = right:CreateStat({ name = "🪨 Rocks", value = 0, compact = true })
    UI.Stats.Ores     = right:CreateStat({ name = "💎 Ores", value = 0, compact = true })

    HomeTab:CreateDivider({ text = "performance" })
    AddToggle(HomeTab, "⚡ Live Stats Refresh", State.LiveStats, function(v)
        State.LiveStats = v
        if not v and UI.StateTag then
            pcall(function() UI.StateTag:Set({ text = "STATS OFF", color = Color3.fromRGB(120, 120, 140) }) end)
        end
        SaveConfig()
    end, "Updates Home stats & status badge every 0.5s. Disable if it causes lag.")

    HomeTab:CreateDivider({ text = "server" })
    HomeTab:CreateSection({ name = "🌐 Server Utilities" })
    HomeTab:CreateButton({ name = "📋 Copy Job ID", callback = function()
        if setclipboard then
            setclipboard(game.JobId)
            pcall(function() Window:Notify({ title = "Server", content = "Job ID copied to clipboard.", duration = 3 }) end)
        end
    end })
    HomeTab:CreateButton({ name = "🔄 Rejoin Server", callback = function()
        game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
    end })
end

UI.Bag = { Items = {}, Left = nil, Right = nil, LeftCount = 0, RightCount = 0, TotalStat = nil, TypesStat = nil, Syncing = false }
UI.Bag.Icons = {
    ["Amethyst"] = "94853382794620",
    ["Galaxite"] = "133799735725198",
    ["Bamboo"] = "71191314588654",
    ["Onite"] = "74898965590508",
    ["Rivalite"] = "87905552411989",
    ["Obsidian"] = "132627461918929",
    ["Moon Stone"] = "78887737587499",
    ["Darkryte"] = "80276801314956",
    ["Marblite"] = "84508092210510",
    ["Blue Gem Quill"] = "81735566603941",
    ["Cuprite"] = "115228123013160",
    ["Kyubite"] = "132792620975072",
    ["Gulabite"] = "91712536581683",
    ["Crimson Crystal"] = "136219709612173",
    ["Kyomutite"] = "101524452577788",
    ["Dark Boneite"] = "72098487777034",
    ["Graphite"] = "108629331531583",
    ["Fireite"] = "92779880689854",
    ["Cryptex"] = "129708774983222",
    ["Emerald"] = "81943454494728",
    ["Cyanite Jade"] = "87714364592361",
    ["Magenta Crystal"] = "90905657786147",
    ["Evil Eye"] = "138870748650436",
    ["Dorabell"] = "100468103917583",
    ["Moltenfrost"] = "106715120990881",
    ["Crimsonite"] = "122900417899384",
    ["Lgarite"] = "97525792418294",
    ["Malachite"] = "138334889043952",
    ["Aurelia-no-Ki"] = "139536182184976",
    ["Duquack"] = "109108372844384",
    ["Gargantuan"] = "89644068018923",
    ["Lightite"] = "71745650251093",
    ["Bismuth"] = "128358670089687",
    ["Golem Heart"] = "128392869919963",
    ["Blue Crystal"] = "88017740170465",
    ["Coinite"] = "91255407833917",
    ["Cardboardite"] = "86594847295402",
    ["Bananite"] = "117317961847625",
    ["Heavenite"] = "100272467850589",
    ["Fichillium"] = "106395553857011",
    ["Mistvein"] = "87200845038306",
    ["Jade"] = "88859659342773",
    ["Melonite"] = "100724234351281",
    ["Onyx"] = "75185160264110",
    ["Oni Mask"] = "131190313458701",
    ["Diamond"] = "101666614578926",
    ["Pumpkinite"] = "91541199331552",
    ["Prismatic Heart"] = "105088812137473",
    ["Quartz"] = "93287983032247",
    ["Etherealite"] = "104406288784591",
    ["Orange Crystal"] = "75931677186604",
    ["Azuryxite"] = "100863469130447",
    ["Rock Seed"] = "84220720701228",
    ["Lucky Cat"] = "115918189143478",
    ["Poopite"] = "127162566676135",
    ["Mythril"] = "91797503081453",
    ["Rainbow Crystal"] = "72359557683052",
    ["Boneite"] = "94058120791292",
    ["Aqujade"] = "108696554045249",
    ["Fruite"] = "102868701495232",
    ["Mushroomite"] = "82769620657512",
    ["Lapis Lazuli"] = "118718206440938",
    ["Frogite"] = "89249025544217",
    ["Platinum"] = "119662460903003",
    ["Neurotite"] = "139185910803202",
    ["North Star"] = "71855711104524",
    ["Meteorite"] = "86616991177337",
    ["Matter"] = "71785728429318",
    ["Mosasaursit"] = "113220746651149",
    ["Grass"] = "80978346375661",
    ["Eye Ore"] = "123627311562174",
    ["Magmaite"] = "87486857900007",
    ["Duranite"] = "128622619926407",
    ["Larimar"] = "91206265691746",
    ["Anti Matter"] = "118996034179288",
    ["Magit"] = "95955837001601",
    ["Heat Steel"] = "116098296373586",
    ["Heart Of The Island"] = "130846862431587",
    ["Demonite"] = "124790386390284",
    ["Iron"] = "95594440251741",
    ["Aite"] = "79748699863646",
    ["Aether Lotus"] = "124302330260951",
    ["Fichilliumorite"] = "115537367505766",
    ["Kitsunite"] = "125732407400645",
    ["Kokorite"] = "138990619032644",
    ["Iceite"] = "137886811028434",
    ["Heavenly Orb"] = "138032603772818",
    ["Copper"] = "139946426731035",
    ["Aetherit"] = "83697461014685",
    ["Green Crystal"] = "81237147728141",
    ["Gold"] = "137646985091220",
    ["Galestor"] = "117992337341817",
    ["Frost Fossil"] = "105500904134294",
    ["Fierce Jade"] = "113608089712719",
    ["Ancienite"] = "75569749324136",
    ["Pumice"] = "131886203985388",
    ["Earthite"] = "102986762887978",
    ["Ceyite"] = "82622958009082",
    ["Candy Ore"] = "89042347074295",
    ["Cobalt"] = "107486710252149",
    ["Arcane Crystal"] = "121332217719231",
    ["Stone"] = "117171695446688",
    ["Roosite"] = "140407967888300",
    ["Silver"] = "107583416522264",
    ["Sapphire"] = "132415672487297",
    ["Stolen Heart"] = "124942254752260",
    ["Sanctis"] = "140648156868124",
    ["Sun Stone"] = "97432186221373",
    ["Ruby"] = "120950630887630",
    ["Takiseki"] = "85197905449624",
    ["Tungsten"] = "136925119857289",
    ["Volcanic Rock"] = "108221031832000",
    ["Suryafal"] = "131214394603065",
    ["Seedheart"] = "71073975105912",
    ["Velchire"] = "92876550947200",
    ["Zenstone"] = "78241311292528",
    ["Water Stone"] = "80268846006121",
    ["Tide Carve"] = "107895942824008",
    ["Sakuranite"] = "97405639376135",
    ["Sulfur"] = "124926573323385",
    ["Slimite"] = "131117462807628",
    ["Sentira"] = "123382132691395",
    ["Yang"] = "89856706651253",
    ["Titanium"] = "87188166890126",
    ["Yin"] = "86610795387370",
    ["Wolfarite"] = "138495698924158",
    ["Star Dust"] = "132008793062817",
    ["Starite"] = "94323294134112",
    ["Yin-Yang"] = "137705978339871",
    ["Zephyte"] = "116216782537758",
    ["Uranium"] = "118208768936575",
    ["Scheelite"] = "98602112665316",
    ["Voidstar"] = "72615982032485",
    ["Tiger's Eye"] = "113834990152078",
    ["Yeti Heart"] = "113411526182578",
    ["Sand Stone"] = "75128673904098",
    ["Takenokoishi"] = "131658566469711",
    ["Tin"] = "116282191656366",
    ["Viridite"] = "104463340606069",
    ["Vooite"] = "117235885453300",
    ["Sakurite"] = "131266947619204",
    ["Voidfractal"] = "106035355465636",
    ["Root Spire"] = "114409895381299",
    ["Topaz"] = "99963246477735",
    ["Vanegos"] = "129371508422474",
    ["Shikanite"] = "126658027893351",
    ["Singularity"] = "81864894073448",
    ["Snowite"] = "136135346547104",
    ["Supermassive Black Hole"] = "79150871055806",
    ["Ryuseki"] = "106314641556246",
    ["Wraith"] = "119544838967405",
    ["Sealed Curse"] = "94797740982106",
    ["Bizzarite"] = "119670717766301",
    ["Frost Star"] = "94555071777718",
    ["Frost Core"] = "75565471763413",
    ["Tetrinite"] = "89322307014438",
    ["Echotite"] = "86950749387590",
    ["Royal Boneite"] = "102674407744730",
    ["Umutite"] = "101891395468328",
    ["Fireatacckite"] = "77723960856531",
    ["Ruined Mask"] = "81588817432214",
    ["Aidaite"] = "117498048519792",
    ["Dunewhirl Fossil"] = "86531850360563",
    ["Holy Iris"] = "122466769401456",
    ["Cursed Orb"] = "77908731183914",
    ["Merfarukite"] = "119692117964138",
    ["Invertite"] = "111030706313776",
    ["Dustshard"] = "85923089985260",
    ["Desert Lapis"] = "76075385607177",
    ["Ewalkerite"] = "93366078891663",
}

function UI.Bag.DestroyStat(entry)
    if not entry then return end
    local obj = entry.stat
    if obj then
        if type(obj.Destroy) == "function" then
            pcall(function() obj:Destroy() end)
        elseif type(obj.Remove) == "function" then
            pcall(function() obj:Remove() end)
        end
        if type(obj) == "table" then
            for _, v in pairs(obj) do
                if typeof(v) == "Instance" and v.Parent then
                    pcall(function() v:Destroy() end)
                end
            end
        elseif typeof(obj) == "Instance" and obj.Parent then
            pcall(function() obj:Destroy() end)
        end
    end
    if entry.col == "left" then
        UI.Bag.LeftCount = math.max(0, UI.Bag.LeftCount - 1)
    elseif entry.col == "right" then
        UI.Bag.RightCount = math.max(0, UI.Bag.RightCount - 1)
    end
end

function UI.Bag.Sync(allowScan)
    if UI.Bag.Syncing or not UI.Bag.Left or not UI.Bag.Right then return end
    UI.Bag.Syncing = true
    local ok, err = pcall(function()
    local r = Sell and Sell.Replica
    if (not r or type(r.Data) ~= "table" or type(r.Data.Inventory) ~= "table") and allowScan and Sell and Sell.FindReplica then
        r = Sell.FindReplica()
    end
    local ores = {}
    local total, types = 0, 0
    if r and type(r.Data) == "table" and type(r.Data.Inventory) == "table" then
        for k, v in pairs(r.Data.Inventory) do
            if type(k) == "string" and type(v) == "number" and v > 0 then
                ores[k] = v
                total += v
                types += 1
            end
        end
    end

    if UI.Bag.TotalStat then pcall(function() UI.Bag.TotalStat:Set(total) end) end
    if UI.Bag.TypesStat then pcall(function() UI.Bag.TypesStat:Set(types) end) end

    -- Remove ores no longer in inventory
    for ore, entry in pairs(UI.Bag.Items) do
        if not ores[ore] then
            UI.Bag.DestroyStat(entry)
            UI.Bag.Items[ore] = nil
        end
    end

    -- Add new ores or update counts (sorted alphabetically for newly added ores)
    local names = {}
    for ore in pairs(ores) do table.insert(names, ore) end
    table.sort(names)

    for _, ore in ipairs(names) do
        local count = ores[ore]
        local entry = UI.Bag.Items[ore]
        if entry then
            pcall(function() entry.stat:Set(count) end)
        else
            local useLeft = UI.Bag.LeftCount <= UI.Bag.RightCount
            local parentCol = useLeft and UI.Bag.Left or UI.Bag.Right
            local iconId = UI.Bag.Icons[ore]
            local cfg = {
                name = ore,
                value = count,
                compact = true,
            }
            if iconId then cfg.icon = "rbxassetid://" .. iconId end
            local ok, statObj = pcall(function() return parentCol:CreateStat(cfg) end)
            if ok and statObj then
                UI.Bag.Items[ore] = { stat = statObj, col = useLeft and "left" or "right" }
                if useLeft then
                    UI.Bag.LeftCount += 1
                else
                    UI.Bag.RightCount += 1
                end
            end
        end
    end
    end)
    UI.Bag.Syncing = false
    if not ok then warn("[KissoHub] Bag.Sync error:", err) end
end

-- ---------------- Bag ----------------
do
    local BagTab = Window:CreateTab({ name = "🎒 Bag" })
    BagTab:CreateSection({ name = "📊 Bag Summary" })
    local sumGrid = BagTab:CreateGroup()
    local sumL = sumGrid:CreateGroup({ direction = "column" })
    local sumR = sumGrid:CreateGroup({ direction = "column" })
    UI.Bag.TotalStat = sumL:CreateStat({ name = "💎 Total Ores", value = 0, compact = true })
    UI.Bag.TypesStat = sumR:CreateStat({ name = "📦 Ore Types", value = 0, compact = true })

    BagTab:CreateButton({ name = "🔄 Refresh Bag", callback = function()
        UI.Bag.Sync(true)
        pcall(function() Window:Notify({ title = "Bag", content = "Bag synced with inventory.", duration = 2 }) end)
    end })

    BagTab:CreateDivider({ text = "ores in bag" })
    BagTab:CreateSection({ name = "💎 Ores" })
    local oreGrid = BagTab:CreateGroup()
    UI.Bag.Left  = oreGrid:CreateGroup({ direction = "column" })
    UI.Bag.Right = oreGrid:CreateGroup({ direction = "column" })
    task.defer(function() UI.Bag.Sync(true) end)
end

-- ---------------- Pity Tracker ----------------
-- Reads the game's own OrePity + OreWeeklyCap modules (same data DungeonView's loot panel uses)
-- and the live counts from the player replica. Same stat grid + ore icons as the Bag tab.
do   -- scoped: the main chunk is at Luau's 200-local limit
local PT = {
    Tab = nil, OrePity = nil, WeeklyCap = nil,
    Sections = {},                 -- [title] = { Left, Right, Items, Counts }
    WeekLeft = nil, WeekRight = nil,
    WeekItems = {}, WeekCounts = { l = 0, r = 0 },
    RocksStat = nil, WeekStat = nil,
    Syncing = false,
}

local function LoadModule(name)
    local Shared = ReplicatedStorage:FindFirstChild("Shared")
    local Data = Shared and Shared:FindFirstChild("Data")
    local mod = Data and Data:FindFirstChild(name)
    if mod and mod:IsA("ModuleScript") then
        local ok, res = pcall(require, mod)
        if ok and type(res) == "table" then return res end
    end
    return nil
end

local function DestroyStat(obj)
    if not obj then return end
    if type(obj.Destroy) == "function" then
        pcall(function() obj:Destroy() end)
    elseif type(obj.Remove) == "function" then
        pcall(function() obj:Remove() end)
    end
    if type(obj) == "table" then
        for _, v in pairs(obj) do
            if typeof(v) == "Instance" and v.Parent then pcall(function() v:Destroy() end) end
        end
    elseif typeof(obj) == "Instance" and obj.Parent then
        pcall(function() obj:Destroy() end)
    end
end

-- counts = { l = n, r = n } (persistent table, balances the two columns like the Bag tab)
local function UpsertStat(items, left, right, counts, key, value, label, iconId)
    local entry = items[key]
    if entry then
        pcall(function() entry.stat:Set(value) end)
        return
    end
    local useLeft = counts.l <= counts.r
    local cfg = { name = label, value = value, compact = true }
    if iconId then cfg.icon = "rbxassetid://" .. iconId end
    local ok, statObj = pcall(function() return (useLeft and left or right):CreateStat(cfg) end)
    if ok and statObj then
        items[key] = { stat = statObj, col = useLeft and "l" or "r" }
        if useLeft then counts.l += 1 else counts.r += 1 end
    end
end

local function PruneStats(items, counts, keep)
    for key, entry in pairs(items) do
        if not keep[key] then
            DestroyStat(entry.stat)
            counts[entry.col] = math.max(0, counts[entry.col] - 1)
            items[key] = nil
        end
    end
end

-- Pity thresholds for a rock. OrePity.For(rock, tier) (used by the game for tiered rocks) returns
-- (thresholds, dataKey); otherwise OrePity.Rocks[rock]. Returns a list of { key, thr }.
local function PityTablesFor(rockName)
    local out, seen = {}, {}
    local P = PT.OrePity
    if type(P.For) == "function" then
        for tier = 1, 10 do
            local ok, thr, key = pcall(P.For, rockName, tier)
            if ok and type(thr) == "table" then
                key = key or rockName
                if not seen[key] then
                    seen[key] = true
                    table.insert(out, { key = key, thr = thr })
                end
            end
        end
    end
    if #out == 0 and type(P.Rocks) == "table" and type(P.Rocks[rockName]) == "table" then
        out[1] = { key = rockName, thr = P.Rocks[rockName] }
    end
    return out
end

local function Entry(prefix, ore, got, cap)
    return {
        key = prefix .. "|" .. ore,
        label = ore .. " (" .. math.floor(got / math.max(cap, 1) * 100) .. "%)",
        value = got .. "/" .. cap,
        icon = UI.Bag.Icons[ore],
    }
end

function PT.Sync()
    if PT.Syncing or not PT.Tab then return end
    PT.OrePity = PT.OrePity or LoadModule("OrePity")
    PT.WeeklyCap = PT.WeeklyCap or LoadModule("OreWeeklyCap")
    if not PT.OrePity then
        if PT.RocksStat then pcall(function() PT.RocksStat:Set(0) end) end
        return
    end
    PT.Syncing = true
    local ok, err = pcall(function()
        local replica = Sell.FindReplica()
        local data = (replica and type(replica.Data) == "table") and replica.Data or {}
        local orePity = type(data.OrePity) == "table" and data.OrePity or {}
        local order = type(PT.OrePity.Order) == "table" and PT.OrePity.Order or {}

        -- per-rock sections (rarest ore first, same as the game's loot panel)
        local sections = {}
        local rockNames = {}
        for rn in pairs(type(PT.OrePity.Rocks) == "table" and PT.OrePity.Rocks or {}) do
            table.insert(rockNames, rn)
        end
        table.sort(rockNames)
        for _, rockName in ipairs(rockNames) do
            for _, t in ipairs(PityTablesFor(rockName)) do
                local mine = type(orePity[t.key]) == "table" and orePity[t.key] or {}
                local entries = {}
                for i = #order, 1, -1 do
                    local ore = order[i]
                    local cap = t.thr[ore]
                    if type(cap) == "number" then
                        local got = math.clamp(math.floor(tonumber(mine[ore]) or 0), 0, cap)
                        table.insert(entries, Entry(t.key, ore, got, cap))
                    end
                end
                if #entries > 0 then
                    table.insert(sections, { title = "YOUR PITY · " .. string.upper(t.key), entries = entries })
                end
            end
        end

        -- weekly cap section
        local weekEntries, weekTotal = {}, 0
        local W = PT.WeeklyCap
        if W and type(W.Ores) == "table" then
            local counts = {}
            if type(W.Saved) == "function" then
                local wok, res = pcall(W.Saved, data)
                if wok and type(res) == "table" and type(res.Counts) == "table" then counts = res.Counts end
            end
            for i = #order, 1, -1 do
                local ore = order[i]
                local cap = W.Ores[ore]
                if type(cap) == "number" then
                    local got = math.min(math.floor(tonumber(counts[ore]) or 0), cap)
                    weekTotal += got
                    table.insert(weekEntries, Entry("week", ore, got, cap))
                end
            end
        end

        if PT.RocksStat then pcall(function() PT.RocksStat:Set(#sections) end) end
        if PT.WeekStat then pcall(function() PT.WeekStat:Set(weekTotal) end) end

        -- rock sections: created on first sight, then just updated
        local seen = {}
        for _, sec in ipairs(sections) do
            seen[sec.title] = true
            local cur = PT.Sections[sec.title]
            if not cur then
                PT.Tab:CreateSection({ name = "🪨 " .. sec.title })
                local grid = PT.Tab:CreateGroup()
                cur = {
                    Left = grid:CreateGroup({ direction = "column" }),
                    Right = grid:CreateGroup({ direction = "column" }),
                    Items = {}, Counts = { l = 0, r = 0 },
                }
                PT.Sections[sec.title] = cur
            end
            local keep = {}
            for _, e in ipairs(sec.entries) do
                keep[e.key] = true
                UpsertStat(cur.Items, cur.Left, cur.Right, cur.Counts, e.key, e.value, e.label, e.icon)
            end
            PruneStats(cur.Items, cur.Counts, keep)
        end
        for title, cur in pairs(PT.Sections) do
            if not seen[title] then   -- section vanished: empty it (the header can't be removed)
                PruneStats(cur.Items, cur.Counts, {})
            end
        end

        local keep = {}
        for _, e in ipairs(weekEntries) do
            keep[e.key] = true
            UpsertStat(PT.WeekItems, PT.WeekLeft, PT.WeekRight, PT.WeekCounts, e.key, e.value, e.label, e.icon)
        end
        PruneStats(PT.WeekItems, PT.WeekCounts, keep)
    end)
    PT.Syncing = false
    if not ok then warn("[KissoHub] PityTracker.Sync error: " .. tostring(err)) end
end

local PityTab = Window:CreateTab({ name = "💎 Pity Tracker" })
PT.Tab = PityTab
PityTab:CreateSection({ name = "📊 Pity Summary" })
local sumGrid = PityTab:CreateGroup()
local sumL = sumGrid:CreateGroup({ direction = "column" })
local sumR = sumGrid:CreateGroup({ direction = "column" })
PT.RocksStat = sumL:CreateStat({ name = "🪨 Rocks Tracked", value = 0, compact = true })
PT.WeekStat  = sumR:CreateStat({ name = "📅 Week Total", value = 0, compact = true })

PityTab:CreateButton({ name = "🔄 Refresh Pity", callback = function()
    PT.Sync()
    pcall(function() Window:Notify({ title = "Pity Tracker", content = "Pity counts refreshed.", duration = 2 }) end)
end })
AddToggle(PityTab, "⚡ Auto Refresh (30s)", State.PityAutoRefresh, function(v)
    State.PityAutoRefresh = v
    SaveConfig()
end, "Re-reads your pity counts every 30 seconds.")

PityTab:CreateDivider({ text = "this week" })
PityTab:CreateSection({ name = "📅 PITY THIS WEEK" })
local weekGrid = PityTab:CreateGroup()
PT.WeekLeft  = weekGrid:CreateGroup({ direction = "column" })
PT.WeekRight = weekGrid:CreateGroup({ direction = "column" })

task.spawn(function()
    task.wait(3)   -- let the replica / modules settle
    while Alive do
        pcall(PT.Sync)
        for _ = 1, 30 do
            if not Alive then return end
            task.wait(1)
            if not State.PityAutoRefresh then break end
        end
        while Alive and not State.PityAutoRefresh do task.wait(1) end
    end
end)
end

-- ---------------- Forge (auto minigames) ----------------
-- You pick ores + press FORGE yourself; the minigames then play themselves.
--  * Hammer: wraps the game's OnClientInvoke and clicks each ring at Lifetime*25/44 (the PERFECT moment)
--  * Mold taps: fired through the mold's ClickDetector
--  * Melt / Pour (no FastForge): replaced by a "perfect play" timer returning StartTime+elapsed
--  * Golem: switches on the game's own GolemMinigame.AutoPlay (always Perfect)
do
local FG = { Notes = 0, Perfect = 0, Grade = "-", Stage = "Idle", Conns = {} }
genv.__KH_Forge = FG
local function fgTrack(c) table.insert(FG.Conns, c); return c end
local function fgFire(sig)
    if firesignal and pcall(firesignal, sig) then return end
    if getconnections then for _, c in ipairs(getconnections(sig)) do pcall(function() c:Fire() end) end end
end

local ok, err = pcall(function()
    local RSs = ReplicatedStorage
    local Knit   = require(RSs.Shared.Packages.Knit)
    local Clock  = require(RSs.Shared.Clock)
    local ForgeC = Knit.GetController("ForgeController")
    local UIC    = Knit.GetController("UIController")
    local FCF    = RSs.Controllers.ForgeController
    FG.ForgeC, FG.UIC = ForgeC, UIC

    -- Melt / Pour
    local MeltM, PourM = require(FCF.MeltMinigame), require(FCF.PourMinigame)
    local origMelt, origPour = MeltM.Start, PourM.Start
    local function active() return Alive and (State.ForgeMinigames or State.ForgeGolem) end
    MeltM.Start = function(self, d)
        if not active() then return origMelt(self, d) end
        local off = Clock.Now() - d.StartTime
        task.wait(d.RequiredTime * 1.15 + 0.25)
        local okp, list = pcall(function() return UIC.Modules.Forge.physicalOres end)
        if okp and type(list) == "table" then for _, o in pairs(list) do pcall(function() o:Destroy() end) end end
        return Clock.Now() - off - 0.016
    end
    PourM.Start = function(self, d)
        if not active() then return origPour(self, d) end
        local off = Clock.Now() - d.StartTime
        task.wait(d.RequiredTime + 0.3)
        return Clock.Now() - off - 0.016
    end

    -- Hammer notes
    local HRF = FCF.HammerMinigame:WaitForChild("RemoteFunction")
    genv.__KH_wrapped = genv.__KH_wrapped or setmetatable({}, { __mode = "k" })
    if not genv.__KH_hooked and hookmetamethod then
        genv.__KH_hooked = true
        local old; old = hookmetamethod(game, "__newindex", newcclosure(function(self, k, v)
            local st = genv.__KH_Forge
            if st and st.Hooked and State.ForgeMinigames and Alive and rawequal(self, HRF)
               and k == "OnClientInvoke" and type(v) == "function" and not genv.__KH_wrapped[v] then
                local orig = v
                v = function(p, ...)
                    if type(p) == "table" and p.Lifetime then st.Life = p.Lifetime end
                    return orig(p, ...)
                end
                genv.__KH_wrapped[v] = true
            end
            return old(self, k, v)
        end))
    end
    FG.Hooked, FG.Life = true, 1.5
    local HGui = UIC.PlayerGui:WaitForChild("Forge"):WaitForChild("HammerMinigame")
    fgTrack(HGui.ChildAdded:Connect(function(c)
        if not (Alive and State.ForgeMinigames) then return end
        if c:IsA("GuiButton") then
            local tAdd, life = os.clock(), FG.Life
            FG.Notes = FG.Notes + 1
            task.spawn(function()
                local target = tAdd + life * 25 / 44 + (State.ForgeOffsetMs or -10) / 1000
                while os.clock() < target - 0.03 do task.wait() end
                while os.clock() < target do RunService.Heartbeat:Wait() end
                if c.Parent then fgFire(c.MouseButton1Click) end
            end)
        else
            FG.Grade = c.Name
            if c.Name == "Perfect" then FG.Perfect = FG.Perfect + 1 end
            if FG.Refresh then FG.Refresh() end
        end
    end))
    fgTrack(workspace:WaitForChild("Debris").ChildAdded:Connect(function(c)
        if not (Alive and State.ForgeMinigames and ForgeC.ForgeActive) then return end
        if not c.Name:lower():find("mold") then return end
        local cd = c:WaitForChild("ClickDetector", 3)
        if not cd then return end
        task.wait(2.0)   -- the game connects MouseClick after task.wait(1.8)
        for _ = 1, 3 do
            if not c.Parent then break end
            pcall(fireclickdetector, cd); task.wait(0.35)
        end
    end))

    -- Golem autoplay
    FG.GolemM = require(FCF.GolemMinigame)
    FG.GolemM.AutoPlay = State.ForgeGolem == true

    -- Stage + warnings + optional auto Accept
    fgTrack(game:GetService("LogService").MessageOut:Connect(function(msg)
        if msg:find("%[Forge%]") or msg:find("failed to initiate forging") then
            FG.Warn = msg:sub(1, 80); if FG.Refresh then FG.Refresh() end
        end
    end))
    task.spawn(function()
        local lastAccept, n = 0, 0
        while Alive and genv.__KH_Forge == FG do
            local s = ForgeC.Sequence
            if s ~= FG.Stage then FG.Stage = s or "Idle"; if FG.Refresh then FG.Refresh() end end
            if State.ForgeAccept and s == "Showcase" and os.clock() - lastAccept > 0.7 then
                lastAccept = os.clock(); n = n + 1
                local gui = UIC.PlayerGui:FindFirstChild("Forge")
                for _, d in ipairs(gui and gui:GetDescendants() or {}) do
                    if d.Name == "AcceptButton" then
                        local b = d:IsA("GuiButton") and d or d:FindFirstChildWhichIsA("GuiButton", true)
                        if b and b.Visible then fgFire(n % 2 == 1 and b.MouseButton1Click or b.Activated); break end
                    end
                end
            end
            task.wait(0.25)
        end
    end)

    genv.__KH_ForgeStop = function()
        FG.Hooked = false
        for _, c in ipairs(FG.Conns) do pcall(function() c:Disconnect() end) end
        MeltM.Start, PourM.Start = origMelt, origPour
        if FG.GolemM then FG.GolemM.AutoPlay = false end
    end
end)
if not ok then FG.Warn = "setup failed: " .. tostring(err):sub(1, 70) end

-- UI
local ForgeTab = Window:CreateTab({ name = "🔨 Forge" })
ForgeTab:CreateSection({ name = "📊 Forge Status" })
local fgGrid = ForgeTab:CreateGroup()
local fgL = fgGrid:CreateGroup({ direction = "column" })
local fgR = fgGrid:CreateGroup({ direction = "column" })
local stStage   = fgL:CreateStat({ name = "🔥 Stage", value = "Idle", compact = true })
local stGrade   = fgR:CreateStat({ name = "🎯 Last Hit", value = "-", compact = true })
local stNotes   = fgL:CreateStat({ name = "🔨 Notes Hit", value = 0, compact = true })
local stPerfect = fgR:CreateStat({ name = "✨ Perfects", value = 0, compact = true })
FG.Refresh = function()
    pcall(function()
        stStage:Set(tostring(FG.Stage)); stGrade:Set(tostring(FG.Grade))
        stNotes:Set(FG.Notes); stPerfect:Set(FG.Perfect)
    end)
end

ForgeTab:CreateSection({ name = "🗡️ Auto Forge (Weapons / Armor)" })
AddToggle(ForgeTab, "🔨 Auto Minigames", State.ForgeMinigames, function(v)
    State.ForgeMinigames = v; SaveConfig()
end, "Select ores and press FORGE yourself - mold taps, melt, pour and hammer notes play perfectly.")
AddSlider(ForgeTab, "⏱️ Hammer Click Offset", -50, 50, State.ForgeOffsetMs or -10, function(v)
    State.ForgeOffsetMs = v; SaveConfig()
end, " ms", 1)

ForgeTab:CreateSection({ name = "🗿 Auto Forge (Golem)" })
AddToggle(ForgeTab, "🗿 Golem Auto Play", State.ForgeGolem, function(v)
    State.ForgeGolem = v; SaveConfig()
    if FG.GolemM then FG.GolemM.AutoPlay = v end
end, "Uses the game's own Perfect autoplay for the golem pour + build minigames.")

ForgeTab:CreateSection({ name = "⚙️ Options" })
AddToggle(ForgeTab, "✅ Auto Accept Result", State.ForgeAccept, function(v)
    State.ForgeAccept = v; SaveConfig()
end, "Clicks Accept on the result card automatically.")
ForgeTab:CreateButton({ name = "🧹 Reset Counters", callback = function()
    FG.Notes, FG.Perfect, FG.Grade, FG.Warn = 0, 0, "-", nil
    FG.Refresh()
end })
local warnStat = ForgeTab:CreateStat({ name = "⚠️ Last Warning", value = FG.Warn or "none", compact = true })
local _r = FG.Refresh
FG.Refresh = function() _r(); pcall(function() warnStat:Set(FG.Warn or "none") end) end
end

-- ---------------- Auto Attack ----------------
local CombatTab = Window:CreateTab({ name = "⚔️ Auto Attack" })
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
    Window:Notify({ title = "Mob list", content = ("Refreshed: %d mobs."):format(#newList), duration = 3 })
end)
AddSlider(CombatTab, "Auto Attack Range", 10, 15000, State.AttackRange, function(v)
    State.AttackRange = v
    SaveConfig()
end, " studs", 1)

CombatTab:CreateSection({ name = "Movement" })
AddDropdown(CombatTab, "Movement Method", ATTACK_MOVEMENTS, State.AttackMovement, false, function(o)
    State.AttackMovement = o[1] or "Fly (Classic)"
    SaveConfig()
end)
AddDropdown(CombatTab, "Position Mode", POSITION_MODES, State.PositionMode, false, function(o)
    State.PositionMode = o[1] or "Diagonal"
    if State.PositionMode == "Diagonal" then
        diagonalAzimuth = math.random() * math.pi * 2
        diagonalDirection = math.random() < 0.5 and 1 or -1
        diagonalFlipAt = os.clock() + math.random(4, 8)
    end
    SaveConfig()
end, "Diagonal circles the mob at an angle. Behind stays at its back.")
AddToggle(CombatTab, "Lock Behind", State.LockBehind, function(v)
    State.LockBehind = v
    SaveConfig()
end, "Always stay behind the mob, whatever Position Mode is. (Eclipse Boss always does.)")
AddSlider(CombatTab, "Distance", 5, 100, State.Distance, function(v)
    State.Distance = v
    SaveConfig()
end, " studs", 1)
AddSlider(CombatTab, "Fly Speed", 10, 500, State.FlySpeed, function(v)
    State.FlySpeed = v
    SaveConfig()
end, " s/s", 1)
AddSlider(CombatTab, "Diagonal Angle", 5, 85, State.DiagonalAngle, function(v)
    State.DiagonalAngle = v
    SaveConfig()
end, " deg", 1)
AddSlider(CombatTab, "Diagonal Rot Speed", 0, 20, State.DiagonalRotSpeed, function(v)
    State.DiagonalRotSpeed = v
    SaveConfig()
end, nil, 0.1)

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
    Window:Notify({ title = "Players", content = ("Refreshed: %d players."):format(#GetTeammateNames()), duration = 3 })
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
AddToggle(CombatTab, "Auto Escape on Low HP", State.AutoEscapeLowHP, function(v)
    State.AutoEscapeLowHP = v
    SaveConfig()
end)
AddSlider(CombatTab, "Low HP Trigger", 1, 99, State.LowHPThreshold, function(v)
    State.LowHPThreshold = v
    SaveConfig()
end, "%", 1)
AddSlider(CombatTab, "Resume HP", 1, 100, State.LowHPResume, function(v)
    State.LowHPResume = v
    SaveConfig()
end, "%", 1)

-- ---------------- Auto Mining ----------------
local MiningTab = Window:CreateTab({ name = "⛏️ Auto Mining" })
MiningTab:CreateSection({ name = "Mining" })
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
AddDropdown(MiningTab, "Mining Movement", {"Tween", "Teleport"}, State.MiningMovement, false, function(o)
    State.MiningMovement = o[1] or "Tween"
    SaveConfig()
end, "Tween speed uses Fly Speed (Auto Attack tab).")
AddSlider(MiningTab, "Swing Speed", 0.05, 1, State.SwingSpeed, function(v)
    State.SwingSpeed = v
    SaveConfig()
end, " s", 0.05)
AddSlider(MiningTab, "Mining Distance", 1, 20, State.MiningStandoff, function(v)
    State.MiningStandoff = v
    SaveConfig()
end, " studs", 0.5)
AddToggle(MiningTab, "Float While Mining", State.MiningFloat, function(v)
    State.MiningFloat = v
    MineHoldCF = nil
    if not v then RemovePlatform() end
    SaveConfig()
end, "Stand on an invisible platform beside the rock instead of dropping to the ground.")
AddSlider(MiningTab, "Mining Height", -10, 15, State.MiningFloatHeight, function(v)
    State.MiningFloatHeight = v
    MineHoldCF = nil
    SaveConfig()
end, " studs", 0.5)

MiningTab:CreateSection({ name = "Target Rock" })
AddDropdown(MiningTab, "Target Rock", HardcodedRocks, State.RockFilterArray, true, function(sel)
    State.RockFilterArray = sel
    table.clear(State.RockFilter)
    for _, n in ipairs(sel) do State.RockFilter[n] = true end
    SaveConfig()
end, "Only mine these rocks. Empty = all rocks.")

MiningTab:CreateSection({ name = "Skip Rock" })
AddToggle(MiningTab, "Skip Rock", State.SkipRock, function(v)
    State.SkipRock = v
    SaveConfig()
end, "Skip rocks that don't show one of the Only Mine Ores.")
local oreDD = AddDropdown(MiningTab, "Only Mine Ores",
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
    Window:Notify({ title = "Ore list", content = ("Refreshed: %d ores."):format(#list), duration = 3 })
end)
AddDropdown(MiningTab, "Ore Filter Rock", HardcodedRocks, State.OreFilterRocksArray, true, function(sel)
    State.OreFilterRocksArray = sel
    table.clear(State.OreFilterRocks)
    for _, n in ipairs(sel) do State.OreFilterRocks[n] = true end
    SaveConfig()
end, "Skip Rock only applies to these rocks. Empty = every rock.")
AddSlider(MiningTab, "Stop at Rock HP % (0 = off)", 0, 95, State.RockStopHP, function(v)
    State.RockStopHP = v
    SaveConfig()
end, "%", 1)
AddDropdown(MiningTab, "Rock Skip Filter", HardcodedRocks, State.SkipFilterRocksArray, true, function(sel)
    State.SkipFilterRocksArray = sel
    table.clear(State.SkipFilterRocks)
    for _, n in ipairs(sel) do State.SkipFilterRocks[n] = true end
    SaveConfig()
end, "Stop at Rock HP % only applies to these rocks. Empty = every rock.")
-- Rocks may not have streamed in at build time; refresh the ore list once later
task.delay(6, function()
    if Alive then
        pcall(function() oreDD:Refresh(MergeOptions(GetKnownOres(), State.SkipRockOreArray)) end)
    end
end)

MiningTab:CreateSection({ name = "Extras" })
AddToggle(MiningTab, "Ore ESP", State.OreESP, function(v)
    State.OreESP = v
    if not v then ClearOreBillboards() end
    SaveConfig()
end)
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

-- ---------------- Misc ----------------
-- ---------------- Auto Sell ----------------
do   -- scoped: the main chunk is at Luau's 200-local limit
local SellTab = Window:CreateTab({ name = "💰 Auto Sell" })
SellTab:CreateSection({ name = "Greedy Cey" })
AddToggle(SellTab, "Auto Sell", State.AutoSell, function(v)
    State.AutoSell = v
    SaveConfig()
    if v then
        Sell.StartLoop()
    else
        Sell.LoopId = (Sell.LoopId or 0) + 1
    end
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
    Sell.LastSell = 0
    SaveConfig()
end, " s", 5)
AddToggle(SellTab, "Go To Merchant", State.SellGoToMerchant, function(v)
    State.SellGoToMerchant = v
    SaveConfig()
end, "Move to Greedy Cey to open the sell dialogue, then return.")
AddDropdown(SellTab, "Sell Movement", {"Tween", "Teleport", "None (Remote Only)"}, State.SellMovement, false, function(o)
    State.SellMovement = o[1] or "Tween"
    SaveConfig()
end, "Tween uses Fly Speed (Auto Attack tab).")
AddToggle(SellTab, "One-Time NPC Session", State.SellOneSession, function(v)
    State.SellOneSession = v
    SaveConfig()
end, "Opens Greedy Cey dialogue once, then sells remotely without going back to the NPC.")
AddButton(SellTab, "Reset NPC Session", function()
    Sell.SessionOpened = false
    pcall(function() Window:Notify({ title = "Auto Sell", content = "NPC session reset. Next sell will re-open dialogue.", duration = 3 }) end)
end)
AddButton(SellTab, "Sell Now", function() Sell.Run(true) end)
AddButton(SellTab, "Print Inventory Ores", function()
    local ores = Sell.GetOres()
    if next(ores) == nil then print("[KissoHub] inventory not found / empty (needs getgc)"); return end
    for ore, n in pairs(ores) do print("   " .. ore, n) end
end, "Debug: prints ore counts to the console (F9).")
end

-- ---------------- Auto Reroll Race ----------------
do
local RerollTab = Window:CreateTab({ name = "🎲 Auto Reroll Race" })
RerollTab:CreateSection({ name = "Reroll" })
RR.Toggle = AddToggle(RerollTab, "Auto Reroll", false, function(v)
    RR.On = v
    if v then RR.Start() end
end, "Rerolls until you get one of the target races, then stops. Rarest: Kitsune / Archangel 0.1%, Angel / Demon / Orc Lord / Dryad 0.25%.")
AddDropdown(RerollTab, "Target Race(s)", MergeOptions(RR.List, State.RerollRacesArray), State.RerollRacesArray, true, function(sel)
    State.RerollRacesArray = sel
    SaveConfig()
    if #sel == 0 and RR.On then RR.Stop("Reroll stopped", "No target races selected.") end
end)
AddSlider(RerollTab, "Reroll Delay", 0.1, 2, State.RerollDelay, function(v)
    State.RerollDelay = v
    SaveConfig()
end, " s", 0.1)
AddButton(RerollTab, "Print Current Race", function()
    print("[KissoHub] current race: " .. RR.Current())
end, "Debug: prints your current race to the console (F9).")
end

local MiscTab = Window:CreateTab({ name = "⚙️ Misc" })
MiscTab:CreateSection({ name = "Anti AFK" })
AddToggle(MiscTab, "Anti AFK", State.AntiAFK, function(v)
    State.AntiAFK = v
    SaveConfig()
end, "Stops the 20-minute idle kick.")

MiscTab:CreateSection({ name = "Player ESP" })
AddToggle(MiscTab, "Player ESP", State.PlayerESP, function(v)
    State.PlayerESP = v
    if not v then PE.Clear() end
    SaveConfig()
end, "Name, distance and health over every other player, visible through walls.")

MiscTab:CreateSection({ name = "Anti Void" })
AddToggle(MiscTab, "Anti Void", State.AntiVoid, function(v)
    State.AntiVoid = v
    SaveConfig()
end, "Teleports you back if you fall below the Y level.")
AddSlider(MiscTab, "Anti Void Y", -500, 100, State.AntiVoidY, function(v)
    State.AntiVoidY = v
    SaveConfig()
end, " studs", 1)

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

pcall(function()
    Window:Notify({
        title = "KissoHub",
        content = "Loaded. Press RightShift to show or hide the window.",
        duration = 5,
    })
end)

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
    local inRange = dist <= State.Distance + 15                -- match the attack reach below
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
    local maxRange = State.AttackRange
    local best, bestDist = nil, maxRange
    for _, p in ipairs(CollectionService:GetTagged("BossShieldPumpkin")) do
        if p:IsA("Model") and PumpkinAlive(p) then
            local d = (p:GetPivot().Position - hrp.Position).Magnitude
            if d <= bestDist then best, bestDist = p, d end
        end
    end
    return best
end

local function CombatTick()
    local _, hrp, hum = GetChar()
    if not hrp or not hum then return end
    if os.clock() < respawnHoldUntil then return end
    if Gliding or Sell.Busy then return end   -- mining glide / selling trip owns the character
    if State.AutoEscapeLowHP and State.AutoAttack then
        local pct = hum.Health / math.max(hum.MaxHealth, 1) * 100
        if not EscapeMode and pct <= State.LowHPThreshold then
            SetEscapeMode(true)
        elseif EscapeMode and pct >= State.LowHPResume then
            SetEscapeMode(false)
        end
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
        EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")
        TweenTarget = pumpkin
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
        EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")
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
    -- v1.7.4 reach: generous, because flying lags behind the mob
    EnsureMoveState(State.AttackMovement == "Tween" and "tween" or "fly")
    TweenTarget = mob
    local reach = State.Distance + 15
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

function Sell.KnitRE(service, name)
    local ok, r = pcall(function()
        return ReplicatedStorage.Shared.Packages.Knit.Services[service].RE[name]
    end)
    return ok and r or nil
end

-- Prevents DialogueHandler from freezing the character ONLY while Auto Sell is running.
-- Leaves Greedy Cey's UI untouched for normal manual interaction.
function Sell.HookDialogueRemote()
    if Sell.HookInstalled then return end
    if not getconnections or not hookfunction then return end
    local ok, dlgRemote = pcall(function()
        return ReplicatedStorage:FindFirstChild("DialogueEvents") and ReplicatedStorage.DialogueEvents:FindFirstChild("DialogueRemote")
    end)
    if not ok or not dlgRemote then return end
    Sell.HookInstalled = true
    pcall(function()
        for _, conn in ipairs(getconnections(dlgRemote.OnClientEvent)) do
            if conn.Function then
                local oldFn
                oldFn = hookfunction(conn.Function, function(...)
                    if Alive and Sell.Busy then
                        return
                    end
                    return oldFn(...)
                end)
            end
        end
    end)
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

function Sell.TweenTo(hrp, hum, targetCF)
    if not hrp or not hrp.Parent then return end
    SetNoclip(true)
    DisableRagdoll()
    hrp.Anchored = true
    local dist = (hrp.Position - targetCF.Position).Magnitude
    if dist < 2 then
        hrp.CFrame = targetCF
        return
    end
    local duration = dist / math.max(10, State.FlySpeed * 2)
    CancelActiveTween()
    local tween = TweenService:Create(hrp, TweenInfo.new(duration, Enum.EasingStyle.Linear), {CFrame = targetCF})
    ActiveTween = tween
    tween:Play()
    local startTime = os.clock()
    while os.clock() - startTime < duration + 0.5 do
        if tween.PlaybackState == Enum.PlaybackState.Completed then break end
        if not hrp.Parent or (hum and hum.Health <= 0) or not Alive then break end
        task.wait(0.05)
    end
    pcall(function() tween:Cancel() end)
    if ActiveTween == tween then ActiveTween = nil end
end

function Sell.Run(manual)
    if Sell.Busy then return end
    local basket = Sell.BuildBasket()
    if not basket then
        if manual then
            local why = Sell.FindReplica() and "nothing to sell with these settings" or "inventory not found (needs getgc)"
            pcall(function() Window:Notify({ title = "Auto Sell", content = why, duration = 4 }) end)
        end
        return
    end
    local prox = Workspace:FindFirstChild("Proximity")
    local merchant = prox and prox:FindFirstChild("Greedy Cey")
    local runCmd = Sell.KnitRF("DialogueService", "RunCommand")
    local forceDlg = Sell.KnitRF("ProximityService", "ForceDialogue")
    if not runCmd or (not merchant and (not State.SellOneSession or not Sell.SessionOpened)) then
        if manual then warn("[KissoHub] Auto Sell: Greedy Cey / RunCommand not found in this server") end
        return
    end
    Sell.Busy = true
    Sell.LastSell = os.clock()
    task.spawn(function()
        local _, hrp, hum = GetChar()
        local saved, savedAnchored
        local needSession = (not State.SellOneSession) or (not Sell.SessionOpened)
        local shouldMove = State.SellGoToMerchant and (State.SellMovement ~= "None (Remote Only)") and needSession and merchant ~= nil
        local ok, err = pcall(function()
            if shouldMove and hrp then
                -- let a running mining glide finish first
                local t0 = os.clock()
                while Gliding and os.clock() - t0 < 5 do task.wait(0.1) end
                CancelActiveTween()
                saved, savedAnchored = hrp.CFrame, hrp.Anchored
                local mcf = merchant:GetPivot()
                local spot = mcf.Position + mcf.LookVector * 5        -- stand in front of the NPC (dialogue range 18)
                local targetCF = CFrame.lookAt(spot, Vector3.new(mcf.Position.X, spot.Y, mcf.Position.Z))
                if State.SellMovement == "Tween" then
                    Sell.TweenTo(hrp, hum, targetCF)
                else
                    hrp.Anchored = true
                    hrp.CFrame = targetCF
                end
                task.wait(0.4)
            end
            Sell.HookDialogueRemote()
            -- open the sell dialogue like the game does (or only once if One-Time NPC Session is enabled)
            if needSession and forceDlg and merchant then
                local dlgOk = pcall(function() forceDlg:InvokeServer(merchant, "SellConfirmMisc") end)
                if dlgOk then Sell.SessionOpened = true end
                task.wait(0.3)
            end
            runCmd:InvokeServer("SellConfirm", { Basket = basket })
            task.wait(0.3)
        end)
        -- the dialogue adds Status.DisableBackpack; drop it so tools still equip
        local char = LocalPlayer.Character
        local status = char and char:FindFirstChild("Status")
        local db = status and status:FindFirstChild("DisableBackpack")
        if db then pcall(function() db:Destroy() end) end
        if saved and hrp and hrp.Parent then
            if State.SellMovement == "Tween" then
                Sell.TweenTo(hrp, hum, saved)
            else
                hrp.CFrame = saved
            end
            hrp.Anchored = savedAnchored
            hrp.AssemblyLinearVelocity = Vector3.zero
            RestoreMovementState()
        end
        Sell.Busy = false
        if not ok then
            Sell.SessionOpened = false
            warn("[KissoHub] Auto Sell error: " .. tostring(err))
        end
        local n = 0
        for _ in pairs(basket) do n += 1 end
        pcall(function() Window:Notify({ title = "Auto Sell", content = ("Sold %d ore type(s)."):format(n), duration = 3 }) end)
    end)
end

-- Direct Sell-Now loop: runs Sell.Run(false) on toggle ON and repeats every SellInterval
Sell.LoopId = 0
function Sell.StartLoop()
    Sell.LoopId += 1
    local myId = Sell.LoopId
    task.spawn(function()
        while Alive and State.AutoSell and Sell.LoopId == myId do
            if not Sell.Busy then
                pcall(Sell.Run, false)
            end
            local interval = math.max(10, tonumber(State.SellInterval) or 120)
            local elapsed = 0
            while Alive and State.AutoSell and Sell.LoopId == myId and elapsed < interval do
                task.wait(1)
                elapsed += 1
                interval = math.max(10, tonumber(State.SellInterval) or 120)
            end
        end
    end)
end
if State.AutoSell then Sell.StartLoop() end

-- =================================================================
-- HOME LIVE STATS & STATE TAG
-- =================================================================
do
    local frames, lastFpsTick, currentFps = 0, os.clock(), 60
    Track(RunService.RenderStepped:Connect(function()
        if not State.LiveStats then return end
        frames += 1
        local now = os.clock()
        if now - lastFpsTick >= 0.5 then
            currentFps = math.floor(frames / (now - lastFpsTick) + 0.5)
            frames = 0
            lastFpsTick = now
        end
    end))

    task.spawn(function()
        while Alive do
            if not State.LiveStats then
                task.wait(1)
            else
                task.wait(0.5)
                pcall(function()
                    local mins = math.floor((os.time() - (UI.SessionStart or os.time())) / 60)
                    local active = 0
                    for _, k in ipairs({
                        "AutoAttack", "AutoMine", "AutoSell", "AutoRetry",
                        "AutoDodgeBoss", "AutoBreakShield", "AutoEscapeLowHP",
                        "OreESP", "PlayerESP", "FollowTeammate", "AntiAFK",
                    }) do
                        if State[k] then active += 1 end
                    end

                    local _, _, hum = GetChar()
                    local hp = hum and math.floor(hum.Health) or 0

                    local living = Workspace:FindFirstChild("Living")
                    local mobCount = living and #living:GetChildren() or 0

                    local rocks = Workspace:FindFirstChild("Rocks")
                    local rockCount = rocks and #rocks:GetChildren() or 0

                    -- Read cached replica only (never triggers getgc from the Home loop)
                    local oreTotal = 0
                    local r = Sell.Replica
                    if r and type(r.Data) == "table" and type(r.Data.Inventory) == "table" then
                        for k, v in pairs(r.Data.Inventory) do
                            if type(k) == "string" and type(v) == "number" and v > 0 then
                                oreTotal += v
                            end
                        end
                    end

                    if UI.Stats.Session  then UI.Stats.Session:Set(mins) end
                    if UI.Stats.Fps      then UI.Stats.Fps:Set(currentFps) end
                    if UI.Stats.Players  then UI.Stats.Players:Set(#Players:GetPlayers()) end
                    if UI.Stats.Features then UI.Stats.Features:Set(active) end
                    if UI.Stats.Health   then UI.Stats.Health:Set(hp) end
                    if UI.Stats.Mobs     then UI.Stats.Mobs:Set(mobCount) end
                    if UI.Stats.Rocks    then UI.Stats.Rocks:Set(rockCount) end
                    if UI.Stats.Ores     then UI.Stats.Ores:Set(oreTotal) end

                    if UI.StateTag then
                        if Sell.Busy then
                            UI.StateTag:Set({ text = "SELLING", color = Color3.fromRGB(0, 200, 255) })
                        elseif IsEscaping() then
                            UI.StateTag:Set({ text = "ESCAPING", color = Color3.fromRGB(255, 80, 80) })
                        elseif State.AutoAttack and LockedTarget then
                            UI.StateTag:Set({ text = "COMBAT", color = Color3.fromRGB(255, 100, 100) })
                        elseif State.AutoMine and (Gliding or MineHoldRock) then
                            UI.StateTag:Set({ text = "MINING", color = Color3.fromRGB(255, 190, 40) })
                        elseif State.AutoAttack then
                            UI.StateTag:Set({ text = "AUTO ATTACK", color = Color3.fromRGB(255, 130, 40) })
                        elseif State.AutoMine then
                            UI.StateTag:Set({ text = "AUTO MINE", color = Color3.fromRGB(255, 200, 80) })
                        elseif State.FollowTeammate then
                            UI.StateTag:Set({ text = "FOLLOWING", color = Color3.fromRGB(60, 160, 255) })
                        elseif active > 0 then
                            UI.StateTag:Set({ text = "ACTIVE", color = Color3.fromRGB(0, 220, 130) })
                        else
                            UI.StateTag:Set({ text = "IDLE", color = Color3.fromRGB(190, 40, 220) })
                        end
                    end
                end)
            end
        end
    end)
end

-- =================================================================
-- ANTI AFK
-- =================================================================
-- Roblox fires Player.Idled after ~20 min without input; a fake click resets the timer.
-- Backup: a tiny camera nudge every 4 min, in case the Idled event is blocked.
Track(LocalPlayer.Idled:Connect(function()
    if not State.AntiAFK then return end
    AFK.LastKick = os.clock()
    pcall(function()
        local VU = game:GetService("VirtualUser")
        VU:CaptureController()
        VU:ClickButton2(Vector2.new(0, 0))
    end)
end))
task.spawn(function()
    while Alive do
        task.wait(30)
        if State.AntiAFK and os.clock() - AFK.LastKick > 240 then
            AFK.LastKick = os.clock()
            pcall(function()
                local VU = game:GetService("VirtualUser")
                VU:CaptureController()
                VU:ClickButton2(Vector2.new(0, 0))
            end)
        end
    end
end)

-- =================================================================
-- PLAYER ESP
-- =================================================================
function PE.Remove(p)
    local it = PE.Items[p]
    PE.Items[p] = nil
    if it then
        pcall(function() it.Gui:Destroy() end)
        pcall(function() it.HL:Destroy() end)
    end
end

function PE.Clear()
    for p in pairs(table.clone(PE.Items)) do PE.Remove(p) end
    if PE.Folder then pcall(function() PE.Folder:Destroy() end); PE.Folder = nil end
end

function PE.Update()
    if not State.PlayerESP then
        if next(PE.Items) or PE.Folder then PE.Clear() end
        return
    end
    if not PE.Folder or not PE.Folder.Parent then
        PE.Folder = Instance.new("Folder")
        PE.Folder.Name = "KissoHub_PlayerESP"
        PE.Folder.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
    local _, myHrp = GetChar()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer then
            local c = p.Character
            local root = c and c:FindFirstChild("HumanoidRootPart")
            local hum = c and c:FindFirstChildOfClass("Humanoid")
            local it = PE.Items[p]
            if root and hum and hum.Health > 0 then
                if it and (it.Char ~= c or not it.Gui.Parent) then PE.Remove(p); it = nil end
                if not it then
                    local gui = Instance.new("BillboardGui")
                    gui.Name = "ESP"
                    gui.Adornee = root
                    gui.Size = UDim2.new(0, 200, 0, 40)
                    gui.StudsOffset = Vector3.new(0, 3.5, 0)
                    gui.AlwaysOnTop = true
                    gui.ResetOnSpawn = false
                    gui.Parent = PE.Folder
                    local lbl = Instance.new("TextLabel")
                    lbl.Size = UDim2.fromScale(1, 1)
                    lbl.BackgroundTransparency = 1
                    lbl.Font = Enum.Font.GothamBold
                    lbl.TextSize = 13
                    lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
                    lbl.TextStrokeTransparency = 0
                    lbl.Parent = gui
                    local hl = Instance.new("Highlight")
                    hl.Adornee = c
                    hl.FillColor = Color3.fromRGB(0, 200, 255)
                    hl.FillTransparency = 0.75
                    hl.OutlineColor = Color3.fromRGB(0, 200, 255)
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent = PE.Folder
                    it = { Gui = gui, Label = lbl, HL = hl, Char = c }
                    PE.Items[p] = it
                end
                local d = myHrp and (root.Position - myHrp.Position).Magnitude or 0
                local name = (p.DisplayName ~= "" and p.DisplayName ~= p.Name) and (p.DisplayName .. " (@" .. p.Name .. ")") or p.Name
                it.Label.Text = ("%s\n[%dm]  %d/%d HP"):format(name, d, hum.Health, hum.MaxHealth)
            elseif it then
                PE.Remove(p)
            end
        end
    end
    for p in pairs(table.clone(PE.Items)) do
        if not p.Parent then PE.Remove(p) end
    end
end

task.spawn(function()
    while Alive do
        task.wait(0.25)
        pcall(PE.Update)
    end
end)

-- =================================================================
-- AUTO REROLL RACE   (RaceService.RF.Reroll)
-- =================================================================

-- current race = the first child of the character's RaceFolder
function RR.Current()
    local char = LocalPlayer.Character
    local folder = char and char:FindFirstChild("RaceFolder")
    if not folder then
        local living = Workspace:FindFirstChild("Living")
        local m = living and living:FindFirstChild(LocalPlayer.Name)
        folder = m and m:FindFirstChild("RaceFolder")
    end
    local child = folder and folder:GetChildren()[1]
    return child and child.Name or "Unknown"
end

function RR.HasTarget()
    local cur = RR.Current()
    for _, r in ipairs(State.RerollRacesArray) do
        if cur:lower() == tostring(r):lower() then return true, cur end
    end
    return false, cur
end

function RR.Remote()
    local ok, r = pcall(function()
        return ReplicatedStorage.Shared.Packages.Knit.Services.RaceService.RF.Reroll
    end)
    return ok and r or nil
end

function RR.Stop(title, text)
    RR.On = false
    if RR.Toggle then pcall(function() RR.Toggle:Set(false, true) end) end
    if title then pcall(function() Window:Notify({ title = title, content = text, duration = 5 }) end) end
end

function RR.Start()
    local remote = RR.Remote()
    if not remote then return RR.Stop("Auto Reroll Race", "RaceService.RF.Reroll not found.") end
    if #State.RerollRacesArray == 0 then return RR.Stop("Auto Reroll Race", "Select at least one target race first.") end
    local has, cur = RR.HasTarget()
    if has then return RR.Stop("Auto Reroll Race", "You already have " .. cur .. ".") end
    task.spawn(function()
        while Alive and RR.On do
            local got, now = RR.HasTarget()
            if got then
                RR.Stop("Target reached!", "You rolled: " .. now)
                break
            end
            pcall(function() remote:InvokeServer() end)
            task.wait(math.max(0.1, tonumber(State.RerollDelay) or 0.5))
        end
    end)
end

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
    pcall(RestoreMovementState)
    pcall(ClearOreBillboards)
    pcall(RemovePlatform)
    RR.On = false
    if genv.__KH_ForgeStop then pcall(genv.__KH_ForgeStop) end
    pcall(PE.Clear)
    if OreESPFolder then pcall(function() OreESPFolder:Destroy() end) end
    if QuickGui then pcall(function() QuickGui:Destroy() end) end
    if Window then pcall(function() Window:Unload() end) end
end
