--[[
═══════════════════════════════════════════════════════════════════
  KissoForest  |  v2.3.0   (standalone, no external libraries)

  • Every category has its OWN toggle, color, name filter and spawn alert.
  • Re-executing destroys the previous copy first (and restores Misc changes).
  • Labels / boxes / chams / tracers disappear the moment an object is gone.
  • Special NPCs (Mira, BlackSmith, Wondering Trader) are searched for
    continuously, from any distance, and announced when they appear.
  • Misc tab: Loop WalkSpeed, Loop Fullbright, Remove Textures, No Fog
    (every one of them is fully restored when switched off or unloaded).
  • Quick Access panel, navigator arrow, teleport-to-target + swap back.

  Menu: RightShift (or the floating ◈ button).  ESP on/off: RightControl.
═══════════════════════════════════════════════════════════════════
]]

-- ═══════════════════════════════════════════════════════════════
-- 0. SINGLE-INSTANCE GUARD
-- ═══════════════════════════════════════════════════════════════
local ENV          = (getgenv and getgenv()) or _G
local INSTANCE_KEY = "__KISSO_FOREST_INSTANCE__"
local VERSION      = "2.3.0"

if type(ENV[INSTANCE_KEY]) == "table" and type(ENV[INSTANCE_KEY].Destroy) == "function" then
    pcall(ENV[INSTANCE_KEY].Destroy)
end
ENV[INSTANCE_KEY] = nil

-- ═══════════════════════════════════════════════════════════════
-- 1. SERVICES / ROOTS
-- ═══════════════════════════════════════════════════════════════
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local HttpService      = game:GetService("HttpService")
local TextService      = game:GetService("TextService")
local Lighting         = game:GetService("Lighting")
local Workspace        = game:GetService("Workspace")
local CoreGui          = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

local function GetGuiRoot()
    if gethui then
        local ok, r = pcall(gethui)
        if ok and typeof(r) == "Instance" then return r end
    end
    local ok = pcall(function()
        local f = Instance.new("Folder")
        f.Parent = CoreGui
        f:Destroy()
    end)
    if ok then return CoreGui end
    return LocalPlayer:WaitForChild("PlayerGui")
end
local GuiRoot = GetGuiRoot()

-- fallback sweep for leftovers of an older copy
for _, root in ipairs({ GuiRoot, CoreGui, LocalPlayer:FindFirstChildOfClass("PlayerGui") }) do
    pcall(function()
        for _, c in ipairs(root:GetChildren()) do
            if c.Name == "KissoForest_UI" or c.Name == "KissoForest_World" then c:Destroy() end
        end
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- 2. THEME / PALETTE / HELPERS
-- ═══════════════════════════════════════════════════════════════
local Theme = {
    bg        = Color3.fromRGB(22, 22, 28),
    panel     = Color3.fromRGB(34, 34, 42),
    elem      = Color3.fromRGB(72, 72, 86),
    elemHover = Color3.fromRGB(98, 98, 116),
    stroke    = Color3.fromRGB(255, 255, 255),
    accent    = Color3.fromRGB(10, 132, 255),
    accent2   = Color3.fromRGB(100, 210, 255),
    text      = Color3.fromRGB(255, 255, 255),
    sub       = Color3.fromRGB(174, 174, 190),
    off       = Color3.fromRGB(84, 84, 96),
    danger    = Color3.fromRGB(255, 69, 58),
    good      = Color3.fromRGB(48, 209, 88),
    onFill    = Color3.fromRGB(10, 74, 140),
}

local Palette = {
    Cyan    = Color3.fromRGB(0, 200, 255),
    Blue    = Color3.fromRGB(80, 130, 255),
    Violet  = Color3.fromRGB(160, 110, 255),
    Magenta = Color3.fromRGB(230, 80, 220),
    Pink    = Color3.fromRGB(255, 120, 190),
    Red     = Color3.fromRGB(255, 80, 90),
    Orange  = Color3.fromRGB(255, 150, 50),
    Yellow  = Color3.fromRGB(255, 225, 80),
    Lime    = Color3.fromRGB(120, 255, 120),
    White   = Color3.fromRGB(240, 240, 250),
}
local PaletteOrder = { "Cyan", "Blue", "Violet", "Magenta", "Pink", "Red", "Orange", "Yellow", "Lime", "White" }

local function New(class, props, kids)
    local o = Instance.new(class)
    local parent
    for k, v in pairs(props or {}) do
        if k == "Parent" then parent = v else o[k] = v end
    end
    for _, c in ipairs(kids or {}) do c.Parent = o end
    if parent then o.Parent = parent end
    return o
end

local function Corner(o, r)
    if r >= 7 then r = math.floor(r * 1.5) end
    return New("UICorner", { CornerRadius = UDim.new(0, r), Parent = o })
end

local function Stroke(o, color, thickness, transparency)
    return New("UIStroke", {
        Color = color, Thickness = thickness or 1, Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o,
    })
end

local function Tween(o, t, goal)
    local tw = TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
    tw:Play()
    return tw
end

local function Measure(text, size, font)
    local ok, v = pcall(function()
        return TextService:GetTextSize(text, size, font, Vector2.new(1000, 100))
    end)
    if ok and v then return v.X end
    return #text * size * 0.55
end

local function Esc(s)
    return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function Prettify(name)
    name = name:gsub("_", " ")
    name = name:gsub("(%l)(%u)", "%1 %2")
    name = name:gsub("(%a)(%d)", "%1 %2")
    name = name:gsub("%s+", " ")
    return (name:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- ═══════════════════════════════════════════════════════════════
-- 3. CATEGORIES + CONFIG
-- ═══════════════════════════════════════════════════════════════
-- fields: group, label, icon, path (from workspace), color, on (default enabled),
--         health (shows HP), hostile (proximity alert), spawn (default spawn alert),
--         always (ignores range / caps), special (search), deepName (Lua pattern search)
local Groups     = { "Creatures", "Forest", "World", "NPCs" }
local GroupIcons = { Creatures = "", Forest = "", World = "", NPCs = "" }

local Categories = {
    -- creatures
    { id = "Animals",      group = "Creatures", label = "Animals",       icon = "", path = { "Animals" },      color = "Lime",    on = true, health = true },
    { id = "Goblins",      group = "Creatures", label = "Goblins",       icon = "", path = { "Goblins" },      color = "Red",     on = true, health = true, hostile = true },
    { id = "Wolves",       group = "Creatures", label = "Wolves",        icon = "", path = { "Wolves" },       color = "Orange",  on = true, health = true, hostile = true },
    { id = "Slimes",       group = "Creatures", label = "Slimes",        icon = "", path = { "Slimes" },       color = "Cyan",    on = true, health = true, hostile = true },
    { id = "RoyalSlimes",  group = "Creatures", label = "Royal Slimes",  icon = "", path = { "RoyalSlimes" },  color = "Violet",  on = true, health = true, hostile = true },
    { id = "SnowMonsters", group = "Creatures", label = "Snow Monsters", icon = "", path = { "SnowMonsters" }, color = "Blue",    on = true, health = true, hostile = true },
    { id = "Voidlings",    group = "Creatures", label = "Voidlings",     icon = "", path = { "Voidlings" },    color = "Magenta", on = true, health = true, hostile = true },
    { id = "Mothmen",      group = "Creatures", label = "Mothmen",       icon = "", path = { "Mothmen" },      color = "Pink",    on = true, health = true, hostile = true },
    { id = "ArenaBosses",  group = "Creatures", label = "Arena Bosses",  icon = "", path = { "ArenaBosses" },  color = "Red",     on = true, health = true, hostile = true, spawn = true, always = true },
    { id = "VoidBoss",     group = "Creatures", label = "Void Boss",     icon = "", path = { "VoidBoss" },     color = "Red",     on = true, health = true, hostile = true, spawn = true, always = true },
    -- forest
    { id = "Chests",          group = "Forest", label = "Chests",           icon = "", path = { "Forest99", "Chests" },          color = "Yellow", on = true },
    { id = "WoodDrops",       group = "Forest", label = "Wood Drops",       icon = "", path = { "Forest99", "WoodDrops" },       color = "Orange", on = true },
    { id = "ScrapPiles",      group = "Forest", label = "Scrap Piles",      icon = "", path = { "Forest99", "ScrapPiles" },      color = "White",  on = true },
    { id = "WildCarrots",     group = "Forest", label = "Wild Carrots",     icon = "", path = { "Forest99", "WildCarrots" },     color = "Lime",   on = true },
    { id = "EarthGolemSpots", group = "Forest", label = "Earth Golem Spots", icon = "", path = { "Forest99", "EarthGolemSpots" }, color = "Violet", on = true },
    { id = "CraftedBuildings",group = "Forest", label = "Crafted Buildings", icon = "", path = { "Forest99", "CraftedBuildings" },color = "Blue",   on = false },
    { id = "Buildings",       group = "Forest", label = "Buildings (Generated)", icon = "", path = { "Forest99", "GeneratedAssets" }, color = "Cyan", on = true },
    { id = "Base",            group = "Forest", label = "Base (Camp Spawn)", icon = "", path = { "Forest99", "Tiles", "Tile_0_0", "CampSpawn" }, color = "Lime", on = true, always = true },
    -- world
    { id = "LooseItems",       group = "World", label = "Loose Items",        icon = "", path = { "LooseItems" },       color = "Yellow",  on = true },
    { id = "SanctuaryZones",   group = "World", label = "Sanctuary Zones",    icon = "", path = { "SanctuaryZones" },   color = "Cyan",    on = false },
    { id = "VoidSpawners",     group = "World", label = "Void Spawners",      icon = "", path = { "VoidSpawners" },     color = "Magenta", on = true, spawn = true },
    { id = "VoidStaffDaggers", group = "World", label = "Void Staff Daggers", icon = "", path = { "VoidStaffDaggers" }, color = "Pink",    on = true },
    { id = "WinterSnowLocal",  group = "World", label = "Winter Snow (Local)", icon = "", path = { "WinterSnowLocal" },  color = "White",   on = false },
    { id = "GoblinArrows",     group = "World", label = "Goblin Arrows",      icon = "", path = { "GoblinArrows" },     color = "Orange",  on = false },
    -- npcs
    { id = "Refuge",     group = "NPCs", label = "Refuge Survivors", icon = "", path = { "Forest99", "RefugeEncounters" }, deepName = "^VNPC", color = "Cyan",   on = true, spawn = true, always = true },
    { id = "SpecialNPC", group = "NPCs", label = "Special NPCs",     icon = "", path = { "Forest99", "GeneratedAssets" }, special = true,       color = "Yellow", on = true, spawn = true, always = true },
}

local CategoryByLabel = {}
local CategoryById = {}
for _, cat in ipairs(Categories) do
    CategoryByLabel[cat.label] = cat
    CategoryById[cat.id] = cat
end

local CONFIG_DIR  = "KissoForest"
local CONFIG_FILE = CONFIG_DIR .. "/config.json"
local HasFS = (writefile and readfile and isfile and isfolder and makefolder) ~= nil

local Defaults = {
    Enabled = true,
    -- range / performance
    MaxDistance = 1200, MinDistance = 0, MaxPerCategory = 60, MaxTotal = 250, RefreshRate = 0.5,
    -- labels
    LabelStyle = "Detailed", TextSize = 12,
    ShowDistance = true, ShowHealth = true, CleanNames = true, FadeByDistance = true,
    -- adornments
    Box = true, Chams = false, ChamsFill = 0.6,
    Tracers = false, TracerOrigin = "Bottom",
    -- utility
    HUD = true, QuickPanel = true, QuickCollapsed = false,
    ProximityAlert = true, AlertDistance = 60, AlertCooldown = 8,
    Notifications = true, AutoSave = true,
    MenuKey = "RightShift", MasterKey = "RightControl",
    ExtraSpecial = "", NavTarget = "Off",
    -- misc
    WalkSpeedOn = false, WalkSpeed = 32,
    FullbrightOn = false, NoFogOn = false, RemoveTexOn = false,
    -- farm
    AutoAttack = false, AutoChop = false, AutoDrops = false, AutoFood = false, AutoWood = false, AutoScrap = false, AutoGear = false, AutoChest = false, AutoM1 = false, IdleReturn = false, BasePriority = true, FogGuard = true, LowHPRetreat = false, RetreatHP = 50, ResumeHP = 80, FloatHeight = 40,
    AutoFeed = false, AutoBench = false, AutoDropFull = false, SilentAim = false,
    DropNames = "", WeaponName = "", NoBaseCollect = false, BaseSkipRadius = 40, InstantOpen = false, RangedDistance = 30, FloatingUI = true, Blur = true, AutoDrag = false, DragTo = "Base", DropHeight = 4, DragInterval = 0.8,
    DragWood = true, DragScrap = true, DragFood = false, DragGear = false, DragOther = false,
    AutoEat = false, EatBelow = 50, EatEvery = 45, AutoEmpress = false, AutoTransform = false, TeleportMode = false, DynamicCombat = false, SafeDistance = 14,
    FarmTeleport = true, FarmRange = 200, TweenSpeed = 40,
    SwingDelay = 0.6, BowCharge = 0.8,
    Categories = {},
}
for _, cat in ipairs(Categories) do
    Defaults.Categories[cat.id] = {
        Enabled = cat.on, Color = cat.color, Filter = cat.filter or "", Spawn = cat.spawn or false,
    }
end

local function DeepCopy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = (type(v) == "table") and DeepCopy(v) or v end
    return out
end

local function Merge(dst, src)
    for k, v in pairs(src) do
        if dst[k] ~= nil and type(dst[k]) == type(v) then
            if type(v) == "table" then Merge(dst[k], v) else dst[k] = v end
        end
    end
end

local function Assign(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" and type(dst[k]) == "table" then Assign(dst[k], v) else dst[k] = v end
    end
end

local cfg = DeepCopy(Defaults)
if HasFS then
    pcall(function()
        if isfile(CONFIG_FILE) then Merge(cfg, HttpService:JSONDecode(readfile(CONFIG_FILE))) end
    end)
end
for _, cat in ipairs(Categories) do
    local cc = cfg.Categories[cat.id]
    if not Palette[cc.Color] then cc.Color = cat.color end
end
if cfg.LabelStyle ~= "Detailed" and cfg.LabelStyle ~= "Compact" then cfg.LabelStyle = "Detailed" end
if cfg.TracerOrigin ~= "Bottom" and cfg.TracerOrigin ~= "Center" and cfg.TracerOrigin ~= "Mouse" then cfg.TracerOrigin = "Bottom" end
if cfg.NavTarget ~= "Off" and not CategoryByLabel[cfg.NavTarget] then cfg.NavTarget = "Off" end

cfg.AutoAttack, cfg.AutoChop, cfg.AutoDrops, cfg.AutoFood = false, false, false, false   -- never auto-start
cfg.AutoFeed, cfg.AutoBench, cfg.AutoDropFull, cfg.SilentAim = false, false, false, false
cfg.AutoWood, cfg.AutoScrap, cfg.AutoGear = false, false, false
cfg.AutoChest, cfg.AutoM1 = false, false
cfg.IdleReturn, cfg.LowHPRetreat = false, false
cfg.AutoDrag, cfg.AutoEat, cfg.AutoEmpress, cfg.AutoTransform = false, false, false, false

local Alive = true
local Connections = {}
local function Connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Connections, c)
    return c
end

local savePending = false
local function SaveConfig(force)
    if not HasFS then return end
    if not cfg.AutoSave and not force then return end
    if savePending then return end
    savePending = true
    task.delay(0.5, function()
        savePending = false
        pcall(function()
            if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
            writefile(CONFIG_FILE, HttpService:JSONEncode(cfg))
        end)
    end)
end

-- ═══════════════════════════════════════════════════════════════
-- 4. ROOT GUIS + FORWARD DECLARATIONS
-- ═══════════════════════════════════════════════════════════════
local UIRoot = New("ScreenGui", {
    Name = "KissoForest_UI", ResetOnSpawn = false, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 999, Parent = GuiRoot,
})
local WorldFolder = New("Folder", { Name = "KissoForest_World", Parent = GuiRoot })
local TracerLayer = New("Frame", {
    Name = "Tracers", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
    Active = false, ZIndex = 1, Parent = UIRoot,
})

local Toast, RequestScan, RefreshLabelLayouts, RecolorAll, RefreshControls, ApplyQuickCollapse

-- ═══════════════════════════════════════════════════════════════
-- 5. ESP CORE
-- ═══════════════════════════════════════════════════════════════
local Tracked = {}          -- [Instance] = entry
local NavNearest = nil      -- entry of the nearest navigation target
local DeepCache = {}        -- [cat.id] = { container, t, dirty, list }
local Watched = setmetatable({}, { __mode = "k" })
local WatchedDeep = setmetatable({}, { __mode = "k" })

local function GetContainer(path)
    local cur = Workspace
    for _, n in ipairs(path) do
        cur = cur and cur:FindFirstChild(n)
        if not cur then return nil end
    end
    return cur
end

local function IsEntity(i) return i:IsA("Model") or i:IsA("BasePart") end

local function Collect(container, out, depth)
    for _, c in ipairs(container:GetChildren()) do
        if IsEntity(c) then
            out[#out + 1] = c
        elseif c:IsA("Folder") and depth < 3 then
            Collect(c, out, depth + 1)
        end
    end
end

-- React instantly when something is added to / removed from a watched container
local function WatchContainer(container, deep, cat)
    if not Watched[container] then
        Watched[container] = true
        Connect(container.ChildAdded, function() RequestScan() end)
        Connect(container.ChildRemoved, function() RequestScan() end)
    end
    if deep and not WatchedDeep[container] then
        WatchedDeep[container] = true
        Connect(container.DescendantAdded, function(d)
            if not d:IsA("Model") then return end
            if DeepCache[cat.id] then DeepCache[cat.id].dirty = true end
            RequestScan()
        end)
    end
end

local function ResolveDeep(cat, container)
    local c = DeepCache[cat.id]
    local now = os.clock()
    if not c or c.container ~= container or c.dirty or now - c.t > 4 then
        local list = {}
        for _, d in ipairs(container:GetDescendants()) do
            if d:IsA("Model") and d.Name:find(cat.deepName) then list[#list + 1] = d end
        end
        c = { container = container, t = now, dirty = false, list = list }
        DeepCache[cat.id] = c
    end
    local out = {}
    for _, d in ipairs(c.list) do
        if d:IsDescendantOf(Workspace) then out[#out + 1] = d end
    end
    return out
end

-- Special NPCs: Mira / BlackSmith anywhere inside GeneratedAssets (camp numbers change),
-- plus "Wondering Trader" (and common spelling variants) straight under workspace.
local SPECIAL_BASE = { "mira", "blacksmith" }

local function SpecialNames()
    local set = {}
    for _, n in ipairs(SPECIAL_BASE) do set[n] = true end
    for raw in string.gmatch(cfg.ExtraSpecial or "", "[^,]+") do
        local t = raw:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if t ~= "" then set[t] = true end
    end
    return set
end

local function ResolveSpecial(cat)
    local out, seen = {}, {}
    local names = SpecialNames()

    for _, c in ipairs(Workspace:GetChildren()) do
        local n = c.Name:lower()
        if IsEntity(c) and (n == "wondering trader" or n == "wandering trader" or names[n]) and not seen[c] then
            seen[c] = true
            out[#out + 1] = c
        end
    end

    local ga = GetContainer(cat.path)
    if ga then
        WatchContainer(ga, true, cat)
        local cache = DeepCache[cat.id]
        local now = os.clock()
        if not cache or cache.container ~= ga or cache.dirty or now - cache.t > 3 then
            local list = {}
            for _, d in ipairs(ga:GetDescendants()) do
                if d:IsA("Model") and names[d.Name:lower()] then list[#list + 1] = d end
            end
            cache = { container = ga, t = now, dirty = false, list = list }
            DeepCache[cat.id] = cache
        end
        for _, d in ipairs(cache.list) do
            if d:IsDescendantOf(Workspace) and not seen[d] then
                seen[d] = true
                out[#out + 1] = d
            end
        end
    end
    return out
end

-- Folder -> children (sub-folders searched) | Model -> child models or itself | Part -> itself
local function ResolveEntities(cat)
    if cat.special then return ResolveSpecial(cat) end
    local container = GetContainer(cat.path)
    if not container then return {} end
    WatchContainer(container, cat.deepName ~= nil, cat)
    if cat.deepName then return ResolveDeep(cat, container) end

    local out = {}
    if IsEntity(container) then
        if container:IsA("Model") then
            local hasChildModel = false
            for _, c in ipairs(container:GetChildren()) do
                if c:IsA("Model") then
                    hasChildModel = true
                    break
                end
            end
            if hasChildModel then Collect(container, out, 0) else out[1] = container end
        else
            out[1] = container
        end
    else
        Collect(container, out, 0)
    end
    return out
end

local function GetPart(inst)
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function GetDisplayName(inst)
    for _, key in ipairs({ "DisplayName", "ItemName", "Name" }) do
        local v = inst:GetAttribute(key)
        if type(v) == "string" and v ~= "" then return v end
    end
    return inst.Name
end

local function ComputeHeight(inst, part)
    local h = 3
    if inst:IsA("Model") then
        local ok, cf, size = pcall(function() return inst:GetBoundingBox() end)
        if ok and cf and size then
            h = (cf.Position.Y - part.Position.Y) + size.Y / 2 + 1.2
        end
    else
        h = part.Size.Y / 2 + 1.2
    end
    return math.clamp(h, 1.5, 25)
end

local filterCache = {}
local function ParseFilter(str)
    local c = filterCache[str]
    if c then return c end
    c = { inc = {}, exc = {} }
    for raw in string.gmatch(str or "", "[^,]+") do
        local term = raw:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if term ~= "" then
            if term:sub(1, 1) == "!" then
                local t = term:sub(2)
                if t ~= "" then c.exc[#c.exc + 1] = t end
            else
                c.inc[#c.inc + 1] = term
            end
        end
    end
    filterCache[str] = c
    return c
end

local function MatchFilter(f, name)
    name = name:lower()
    for _, t in ipairs(f.exc) do
        if name:find(t, 1, true) then return false end
    end
    if #f.inc == 0 then return true end
    for _, t in ipairs(f.inc) do
        if name:find(t, 1, true) then return true end
    end
    return false
end

local function HealthColor(p)
    return Color3.fromRGB(255, 80, 90):Lerp(Color3.fromRGB(90, 230, 140), math.clamp(p, 0, 1))
end

local function GetHealthPct(e)
    if not e.cat.health then return nil end
    local inst = e.inst
    if not (e.humanoid and e.humanoid.Parent) and inst:IsA("Model") then
        e.humanoid = inst:FindFirstChildOfClass("Humanoid")
    end
    local hum = e.humanoid
    if hum and hum.MaxHealth > 0 then return hum.Health / hum.MaxHealth end
    local h, m = inst:GetAttribute("Health"), inst:GetAttribute("MaxHealth")
    if type(h) == "number" and type(m) == "number" and m > 0 then return h / m end
    return nil
end

local function ColorOf(cat)
    return Palette[cfg.Categories[cat.id].Color] or Palette.Cyan
end

-- ───────── label ─────────
local function BuildLabel(e)
    local bb = New("BillboardGui", {
        Name = "Label", AlwaysOnTop = true, LightInfluence = 0, ResetOnSpawn = false,
        Active = false, Enabled = false, Adornee = e.part,
        Size = UDim2.fromOffset(120, 40),
        StudsOffsetWorldSpace = Vector3.new(0, e.height, 0), Parent = WorldFolder,
    })
    local card = New("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.bg,
        BackgroundTransparency = 0.12, BorderSizePixel = 0, Parent = bb,
    })
    Corner(card, 7)
    local stroke = Stroke(card, e.color, e.cat.special and 2 or 1, 0.35)
    local accent = New("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 5, 0.5, 0),
        Size = UDim2.new(0, 3, 1, -12), BackgroundColor3 = e.color, BorderSizePixel = 0, Parent = card,
    })
    Corner(accent, 2)
    local nameL = New("TextLabel", {
        BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextColor3 = Theme.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
        TextSize = 12, Text = "", Parent = card,
    })
    local infoL = New("TextLabel", {
        BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextColor3 = Theme.sub,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
        TextSize = 10, Text = "", Parent = card,
    })
    local hpBack = New("Frame", {
        BackgroundColor3 = Theme.off, BorderSizePixel = 0, Visible = false, Parent = card,
    })
    Corner(hpBack, 2)
    local hpFill = New("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.good, BorderSizePixel = 0, Parent = hpBack,
    })
    Corner(hpFill, 2)
    e.ui = { bb = bb, card = card, stroke = stroke, accent = accent, nameL = nameL,
             infoL = infoL, hpBack = hpBack, hpFill = hpFill, hasHP = false }
end

local function ApplyLabelLayout(e)
    local ui = e.ui
    if not ui then return end
    local ts = cfg.TextSize
    local detailed = (cfg.LabelStyle == "Detailed")
    local hp = GetHealthPct(e)
    ui.hasHP = (hp ~= nil)
    local showHP = ui.hasHP and cfg.ShowHealth
    local showInfo = cfg.ShowDistance or showHP

    local base = cfg.CleanNames and Prettify(GetDisplayName(e.inst)) or GetDisplayName(e.inst)
    e.displayName = (e.cat.special and "" or "") .. base
    local nameW = Measure(e.displayName, ts, Enum.Font.GothamBold)

    ui.nameL.TextSize = ts
    ui.infoL.TextSize = math.max(ts - 2, 8)
    ui.nameL.RichText = not detailed
    ui.lastName, ui.lastInfo = nil, nil

    local width, height
    if detailed then
        local infoW = showInfo and Measure("99999 studs  •  HP 100%", math.max(ts - 2, 8), Enum.Font.Gotham) or 0
        width  = math.max(nameW, infoW, 50) + 26
        height = ts + 10 + (showInfo and (ts + 2) or 0) + (showHP and 6 or 0)
        ui.nameL.Text = e.displayName
        ui.nameL.Position = UDim2.fromOffset(13, 5)
        ui.nameL.Size = UDim2.new(1, -18, 0, ts + 2)
        ui.infoL.Visible = showInfo
        ui.infoL.Position = UDim2.fromOffset(13, 5 + ts + 2)
        ui.infoL.Size = UDim2.new(1, -18, 0, math.max(ts - 2, 8) + 2)
    else
        width  = nameW + (cfg.ShowDistance and 42 or 0) + 26
        height = ts + 12 + (showHP and 4 or 0)
        ui.nameL.Position = UDim2.fromOffset(13, 0)
        ui.nameL.Size = UDim2.new(1, -18, 1, showHP and -4 or 0)
        ui.infoL.Visible = false
    end

    ui.hpBack.Visible = showHP
    ui.hpBack.Position = UDim2.new(0, 13, 1, -7)
    ui.hpBack.Size = UDim2.new(1, -22, 0, 3)
    ui.bb.Size = UDim2.fromOffset(math.ceil(width), math.ceil(height))
end

-- ───────── entry lifecycle ─────────
local function RemoveEntry(inst)
    local e = Tracked[inst]
    if not e then return end
    Tracked[inst] = nil
    if NavNearest == e then NavNearest = nil end
    if e.conn then pcall(function() e.conn:Disconnect() end) end
    if e.ui and e.ui.bb then pcall(function() e.ui.bb:Destroy() end) end
    if e.box then pcall(function() e.box:Destroy() end) end
    if e.hl then pcall(function() e.hl:Destroy() end) end
    if e.tracer then pcall(function() e.tracer:Destroy() end) end
end

local function CreateEntry(cat, inst)
    local part = GetPart(inst)
    if not part then return nil end
    local e = {
        inst = inst, cat = cat, part = part, color = ColorOf(cat),
        dist = 0, visible = false, alerted = false, always = false,
        humanoid = inst:IsA("Model") and inst:FindFirstChildOfClass("Humanoid") or nil,
        height = ComputeHeight(inst, part),
    }
    BuildLabel(e)
    ApplyLabelLayout(e)
    e.conn = inst.AncestryChanged:Connect(function()
        if not inst:IsDescendantOf(Workspace) then RemoveEntry(inst) end
    end)
    Tracked[inst] = e
    return e
end

RefreshLabelLayouts = function()
    for _, e in pairs(Tracked) do ApplyLabelLayout(e) end
end

RecolorAll = function()
    for _, e in pairs(Tracked) do
        e.color = ColorOf(e.cat)
        if e.ui then
            e.ui.stroke.Color = e.color
            e.ui.accent.BackgroundColor3 = e.color
        end
        if e.box then e.box.Color3 = e.color end
        if e.hl then e.hl.FillColor = e.color; e.hl.OutlineColor = e.color end
        if e.tracer then e.tracer.BackgroundColor3 = e.color end
    end
end

-- ───────── scan (what exists?) ─────────
local LOAD_TIME = os.clock()
local scanBusy, scanCount, lastScanAt = false, 0, 0
local lastSpawnToast = {}
local Announced = {}       -- objects already seen once

local function Scan()
    if scanBusy then return end
    scanBusy = true
    lastScanAt = os.clock()
    local ok, err = pcall(function()
        local cam = Workspace.CurrentCamera
        if not cam then return end
        local origin = cam.CFrame.Position
        local navCat = CategoryByLabel[cfg.NavTarget]
        local desired, dists, alwaysSet, normalList = {}, {}, {}, {}

        if cfg.Enabled then
            for _, cat in ipairs(Categories) do
                local cc = cfg.Categories[cat.id]
                if cc.Enabled then
                    local filt = ParseFilter(cc.Filter)
                    local cands = {}
                    for _, inst in ipairs(ResolveEntities(cat)) do
                        local shown = GetDisplayName(inst)
                        if inst.Parent and MatchFilter(filt, inst.Name .. "\n" .. shown .. "\n" .. Prettify(shown)) then
                            local part = GetPart(inst)
                            if part then
                                cands[#cands + 1] = { inst, (part.Position - origin).Magnitude }
                            end
                        end
                    end
                    table.sort(cands, function(a, b) return a[2] < b[2] end)

                    if cat.always then
                        for _, c in ipairs(cands) do
                            desired[c[1]] = cat
                            dists[c[1]] = c[2]
                            alwaysSet[c[1]] = true
                        end
                    else
                        local taken = 0
                        for _, c in ipairs(cands) do
                            if c[2] <= cfg.MaxDistance and taken < cfg.MaxPerCategory then
                                taken = taken + 1
                                normalList[#normalList + 1] = { c[1], c[2], cat }
                            end
                        end
                        -- navigation target: always keep the nearest one, even out of range or over the caps
                        if navCat == cat and cands[1] then
                            desired[cands[1][1]] = cat
                            dists[cands[1][1]] = cands[1][2]
                            if cands[1][2] > cfg.MaxDistance then alwaysSet[cands[1][1]] = true end
                        end
                    end
                end
            end
            table.sort(normalList, function(a, b) return a[2] < b[2] end)
            for i = 1, math.min(#normalList, cfg.MaxTotal) do
                local n = normalList[i]
                local cur = desired[n[1]]
                if not (cur and cur.always) then
                    desired[n[1]] = n[3]
                    dists[n[1]] = n[2]
                end
            end
        end

        -- remove everything that no longer exists / no longer qualifies
        local stale = {}
        for inst, e in pairs(Tracked) do
            if desired[inst] ~= e.cat then stale[#stale + 1] = inst end
        end
        for _, inst in ipairs(stale) do RemoveEntry(inst) end
        for inst, e in pairs(Tracked) do e.always = alwaysSet[inst] or false end

        -- add new ones (+ spawn alerts, grouped per category)
        scanCount = scanCount + 1
        if scanCount % 100 == 0 then
            for inst in pairs(Announced) do
                if not inst:IsDescendantOf(Workspace) then Announced[inst] = nil end
            end
        end
        local ready = scanCount > 2 and os.clock() - LOAD_TIME > 4
        local newByCat = {}
        for inst, cat in pairs(desired) do
            if not Tracked[inst] then
                local e = CreateEntry(cat, inst)
                if e then
                    e.dist = dists[inst] or 0
                    e.always = alwaysSet[inst] or false
                    if ready and not Announced[inst] and cfg.Categories[cat.id].Spawn then
                        local l = newByCat[cat]
                        if not l then l = {}; newByCat[cat] = l end
                        l[#l + 1] = e
                    end
                    Announced[inst] = true
                end
            end
        end
        for cat, list in pairs(newByCat) do
            local now = os.clock()
            if now - (lastSpawnToast[cat.id] or 0) > 3 then
                lastSpawnToast[cat.id] = now
                table.sort(list, function(a, b) return a.dist < b.dist end)
                local first = list[1]
                local body
                if #list == 1 then
                    body = string.format("%s  ·  %d studs", first.displayName, math.floor(first.dist + 0.5))
                else
                    body = string.format("%d new  ·  nearest %d studs", #list, math.floor(first.dist + 0.5))
                end
                Toast(cat.label .. " spotted", body, first.color)
            end
        end
    end)
    scanBusy = false
    if not ok then warn("[KissoForest] scan error: " .. tostring(err)) end
end

local scanQueued = false
RequestScan = function()
    if scanQueued then return end
    scanQueued = true
    local wait = math.max(0, 0.2 - (os.clock() - lastScanAt))   -- throttle bursts (arrows, drops)
    task.delay(wait, function()
        scanQueued = false
        if Alive then Scan() end
    end)
end

-- ───────── per-tick visual update (10 Hz) ─────────
local lastAlertAt = 0

local function UpdateLabel(e, vis)
    local ui = e.ui
    if not ui then return end
    if ui.bb.Enabled ~= vis then ui.bb.Enabled = vis end
    if not vis then return end

    local dist = math.floor(e.dist + 0.5)
    local hp = GetHealthPct(e)
    if (hp ~= nil) ~= ui.hasHP then ApplyLabelLayout(e) end

    if cfg.LabelStyle == "Detailed" then
        local parts = {}
        if cfg.ShowDistance then parts[#parts + 1] = dist .. " studs" end
        if hp and cfg.ShowHealth then parts[#parts + 1] = "HP " .. math.floor(hp * 100 + 0.5) .. "%" end
        local txt = table.concat(parts, "  •  ")
        if ui.lastInfo ~= txt then ui.infoL.Text = txt; ui.lastInfo = txt end
    else
        local rich = Esc(e.displayName)
        if cfg.ShowDistance then rich = rich .. ' <font color="#98A2C3">' .. dist .. "</font>" end
        if ui.lastName ~= rich then ui.nameL.Text = rich; ui.lastName = rich end
    end

    if hp and cfg.ShowHealth then
        ui.hpFill.Size = UDim2.fromScale(math.clamp(hp, 0, 1), 1)
        ui.hpFill.BackgroundColor3 = HealthColor(hp)
    end

    local alpha = 0
    if cfg.FadeByDistance and not e.always and cfg.MaxDistance > 0 then
        alpha = math.clamp((e.dist / cfg.MaxDistance - 0.5) / 0.5, 0, 1) * 0.6
    end
    local key = math.floor(alpha * 20)
    if ui.lastFade ~= key then
        ui.lastFade = key
        ui.card.BackgroundTransparency = 0.12 + alpha * 0.6
        ui.stroke.Transparency = 0.35 + alpha * 0.6
        ui.nameL.TextTransparency = alpha
        ui.infoL.TextTransparency = alpha
        ui.accent.BackgroundTransparency = alpha
    end
end

local function UpdateAdornments(e, vis)
    if cfg.Box then
        if not e.box then
            e.box = New("SelectionBox", {
                Name = "Box", Adornee = e.inst, Color3 = e.color, LineThickness = 0.03,
                SurfaceTransparency = 1, Visible = false, Parent = WorldFolder,
            })
        end
        e.box.Visible = vis
    elseif e.box then
        e.box:Destroy(); e.box = nil
    end

    if cfg.Chams and vis and e.hlAllowed then
        if not e.hl then
            e.hl = New("Highlight", {
                Name = "Cham", Adornee = e.inst, FillColor = e.color, OutlineColor = e.color,
                OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
                Parent = WorldFolder,
            })
        end
        e.hl.FillTransparency = cfg.ChamsFill
        e.hl.Enabled = true
    elseif e.hl then
        e.hl:Destroy(); e.hl = nil
    end

    if cfg.Tracers then
        if not e.tracer then
            e.tracer = New("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = e.color,
                BackgroundTransparency = 0.35, BorderSizePixel = 0, Visible = false,
                Size = UDim2.fromOffset(0, 2), Parent = TracerLayer,
            })
        end
    elseif e.tracer then
        e.tracer:Destroy(); e.tracer = nil
    end
end

local function UpdateEntries()
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local origin = cam.CFrame.Position
    local now = os.clock()
    local navCat = CategoryByLabel[cfg.NavTarget]
    local navBest, navDist = nil, math.huge

    local chamCands = cfg.Chams and {} or nil
    for inst, e in pairs(Tracked) do
        local part = e.part
        if not part or not part.Parent then
            part = GetPart(inst)
            e.part = part
            if part and e.ui then e.ui.bb.Adornee = part end
        end
        if part and part.Parent then
            e.dist = (part.Position - origin).Magnitude
            local cc = cfg.Categories[e.cat.id]
            local inRange = e.always or (e.dist <= cfg.MaxDistance and e.dist >= cfg.MinDistance)
            e.visible = cfg.Enabled and cc.Enabled and inRange
            if chamCands and e.visible then chamCands[#chamCands + 1] = e end
            if navCat and e.cat == navCat and e.visible and e.dist < navDist then
                navBest, navDist = e, e.dist
            end
        else
            e.visible = false
        end
        e.hlAllowed = false
    end
    NavNearest = navBest

    if chamCands then
        table.sort(chamCands, function(a, b) return a.dist < b.dist end)
        for i = 1, math.min(#chamCands, 30) do chamCands[i].hlAllowed = true end
    end

    for _, e in pairs(Tracked) do
        UpdateLabel(e, e.visible)
        UpdateAdornments(e, e.visible)

        if e.cat.hostile and cfg.ProximityAlert and e.visible then
            if e.dist <= cfg.AlertDistance then
                if not e.alerted and now - lastAlertAt >= cfg.AlertCooldown then
                    e.alerted = true
                    lastAlertAt = now
                    Toast("" .. e.cat.label .. " nearby",
                        string.format("%s  ·  %d studs", e.displayName, math.floor(e.dist + 0.5)), e.color)
                end
            elseif e.alerted and e.dist > cfg.AlertDistance * 1.25 then
                e.alerted = false
            end
        end
    end
end

-- ───────── tracers (every frame) ─────────
local tracersShown = false
Connect(RunService.RenderStepped, function()
    if not cfg.Tracers or not cfg.Enabled then
        if tracersShown then
            for _, e in pairs(Tracked) do if e.tracer then e.tracer.Visible = false end end
            tracersShown = false
        end
        return
    end
    tracersShown = true
    local cam = Workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    local o
    if cfg.TracerOrigin == "Center" then
        o = Vector2.new(vp.X / 2, vp.Y / 2)
    elseif cfg.TracerOrigin == "Mouse" then
        o = UserInputService:GetMouseLocation()
    else
        o = Vector2.new(vp.X / 2, vp.Y)
    end
    for _, e in pairs(Tracked) do
        local tr = e.tracer
        if tr then
            if e.visible and e.part and e.part.Parent then
                local p = cam:WorldToViewportPoint(e.part.Position)
                if p.Z > 0 then
                    local t = Vector2.new(p.X, p.Y)
                    local d = t - o
                    tr.Size = UDim2.fromOffset(d.Magnitude, 2)
                    tr.Position = UDim2.fromOffset((o.X + t.X) / 2, (o.Y + t.Y) / 2)
                    tr.Rotation = math.deg(math.atan2(d.Y, d.X))
                    tr.Visible = true
                else
                    tr.Visible = false
                end
            else
                tr.Visible = false
            end
        end
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- 6. MISC FEATURES  (everything is restorable)
-- ═══════════════════════════════════════════════════════════════
-- ── Loop WalkSpeed ──
local ws = { hum = nil, orig = nil }
local function ApplyWalkSpeed(on)
    if on then
        local hum = ws.hum
        if not (hum and hum.Parent) then
            local char = LocalPlayer.Character
            hum = char and char:FindFirstChildOfClass("Humanoid")
            if not hum then return end
            ws.hum = hum
            ws.orig = (hum.WalkSpeed > 0) and hum.WalkSpeed or 16
        end
        if hum.WalkSpeed ~= cfg.WalkSpeed then hum.WalkSpeed = cfg.WalkSpeed end
    elseif ws.hum then
        if ws.hum.Parent then pcall(function() ws.hum.WalkSpeed = ws.orig or 16 end) end
        ws.hum, ws.orig = nil, nil
    end
end

-- ── Loop Fullbright ──
local FB = {
    Brightness = 2,
    GlobalShadows = false,
    Ambient = Color3.fromRGB(180, 180, 180),
    OutdoorAmbient = Color3.fromRGB(180, 180, 180),
}
FB.ExposureCompensation = 0
local fbOrig = nil
local function ApplyFullbright(on)
    if on then
        if not fbOrig then
            fbOrig = {}
            for k in pairs(FB) do fbOrig[k] = Lighting[k] end
        end
        for k, v in pairs(FB) do
            local cur = Lighting[k]
            if cur ~= v then fbOrig[k] = cur; Lighting[k] = v end
        end
    elseif fbOrig then
        for k, v in pairs(fbOrig) do pcall(function() Lighting[k] = v end) end
        fbOrig = nil
    end
end

-- ── No Fog ──
local nfOrig = nil
local function ApplyNoFog(on)
    if on then
        if not nfOrig then nfOrig = { FogEnd = Lighting.FogEnd, FogStart = Lighting.FogStart, atm = {} } end
        for _, k in ipairs({ "FogStart", "FogEnd" }) do
            local cur = Lighting[k]
            if cur < 9e8 then nfOrig[k] = cur; Lighting[k] = 9e8 end
        end
        for _, a in ipairs(Lighting:GetChildren()) do
            if a:IsA("Atmosphere") then
                if not nfOrig.atm[a] then nfOrig.atm[a] = { Density = a.Density, Haze = a.Haze } end
                if a.Density ~= 0 then nfOrig.atm[a].Density = a.Density; a.Density = 0 end
                if a.Haze ~= 0 then nfOrig.atm[a].Haze = a.Haze; a.Haze = 0 end
            end
        end
    elseif nfOrig then
        pcall(function() Lighting.FogEnd = nfOrig.FogEnd; Lighting.FogStart = nfOrig.FogStart end)
        for a, v in pairs(nfOrig.atm) do
            if a.Parent then pcall(function() a.Density = v.Density; a.Haze = v.Haze end) end
        end
        nfOrig = nil
    end
end

-- ── Remove Textures (chunked, restores every original value) ──
local rt = {
    parts  = setmetatable({}, { __mode = "k" }),   -- BasePart -> Material
    meshes = setmetatable({}, { __mode = "k" }),   -- MeshPart -> TextureID
    decals = setmetatable({}, { __mode = "k" }),   -- Decal/Texture -> Transparency
    apps   = {},                                   -- SurfaceAppearance -> Parent
}
local rtToken = 0

local function StripInst(inst, char)
    if inst:IsA("Terrain") then return end
    if char and inst:IsDescendantOf(char) then return end
    if inst:IsA("BasePart") then
        if rt.parts[inst] == nil and inst.Material ~= Enum.Material.SmoothPlastic then
            rt.parts[inst] = inst.Material
            inst.Material = Enum.Material.SmoothPlastic
        end
        if inst:IsA("MeshPart") and rt.meshes[inst] == nil and inst.TextureID ~= "" then
            rt.meshes[inst] = inst.TextureID
            inst.TextureID = ""
        end
    elseif inst:IsA("Decal") then   -- Texture is a Decal subclass
        if rt.decals[inst] == nil then
            rt.decals[inst] = inst.Transparency
            inst.Transparency = 1
        end
    elseif inst:IsA("SurfaceAppearance") then
        if rt.apps[inst] == nil then
            rt.apps[inst] = inst.Parent
            inst.Parent = nil
        end
    end
end

local function ApplyTextures(on, instant)
    rtToken = rtToken + 1
    local token = rtToken
    task.spawn(function()
        local n = 0
        local function pace()
            n = n + 1
            if not instant and n % 300 == 0 then task.wait() end
        end
        if on then
            local char = LocalPlayer.Character
            for _, inst in ipairs(Workspace:GetDescendants()) do
                if token ~= rtToken then return end
                pcall(StripInst, inst, char)
                pace()
            end
        else
            for part, mat in pairs(rt.parts) do
                if token ~= rtToken then return end
                if part.Parent then pcall(function() part.Material = mat end) end
                rt.parts[part] = nil
                pace()
            end
            for mesh, tex in pairs(rt.meshes) do
                if token ~= rtToken then return end
                if mesh.Parent then pcall(function() mesh.TextureID = tex end) end
                rt.meshes[mesh] = nil
                pace()
            end
            for decal, tr in pairs(rt.decals) do
                if token ~= rtToken then return end
                if decal.Parent then pcall(function() decal.Transparency = tr end) end
                rt.decals[decal] = nil
                pace()
            end
            for app, parent in pairs(rt.apps) do
                if token ~= rtToken then return end
                pcall(function() if parent and parent.Parent then app.Parent = parent end end)
                rt.apps[app] = nil
                pace()
            end
        end
    end)
end

Connect(Workspace.DescendantAdded, function(inst)
    if cfg.RemoveTexOn and Alive then pcall(StripInst, inst, LocalPlayer.Character) end
end)

local function RestoreMisc(instant)
    ApplyWalkSpeed(false)
    ApplyFullbright(false)
    ApplyNoFog(false)
    ApplyTextures(false, instant)
end

Connect(RunService.Heartbeat, function()
    if cfg.WalkSpeedOn then ApplyWalkSpeed(true) end
end)

-- ═══════════════════════════════════════════════════════════════
-- 7. NAVIGATOR + TELEPORT
-- ═══════════════════════════════════════════════════════════════
local lastTPCFrame = nil

local function GetHRP()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart"), char
end

local function TeleportToNav()
    local hrp, char = GetHRP()
    if not hrp then Toast("Teleport", "Character not ready", Theme.danger, true); return end
    if cfg.NavTarget == "Off" then
        Toast("Teleport", "Pick a navigation target first", Theme.danger, true); return
    end
    local e = NavNearest
    if not e or not e.part or not e.part.Parent then
        Toast("Teleport", "No " .. cfg.NavTarget .. " found right now", Theme.danger, true); return
    end
    lastTPCFrame = hrp.CFrame
    local tp = e.part.Position
    local flat = Vector3.new(hrp.Position.X - tp.X, 0, hrp.Position.Z - tp.Z)
    local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
    local dest = tp + dir * 6
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { char, e.inst }
    local r = Workspace:Raycast(dest + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
    local y = r and (r.Position.Y + 3.5) or (tp.Y + 3)
    hrp.CFrame = CFrame.lookAt(Vector3.new(dest.X, y, dest.Z), Vector3.new(tp.X, y, tp.Z))
    hrp.AssemblyLinearVelocity = Vector3.zero
    Toast("Teleported", e.displayName .. "  ·  use ↩ Back to return", e.color, true)
end

local function TeleportBack()
    local hrp = GetHRP()
    if not hrp then return end
    if not lastTPCFrame then Toast("Teleport", "Nothing to go back to yet", Theme.danger, true); return end
    local cur = hrp.CFrame
    hrp.CFrame = lastTPCFrame
    hrp.AssemblyLinearVelocity = Vector3.zero
    lastTPCFrame = cur   -- swap, so pressing again jumps back and forth
end

local function NavOptions()
    local list = { "Off" }
    for _, cat in ipairs(Categories) do
        if cfg.Categories[cat.id].Enabled then list[#list + 1] = cat.label end
    end
    return list
end

local function CycleNav()
    local list = NavOptions()
    local idx = 1
    for i, v in ipairs(list) do
        if v == cfg.NavTarget then idx = i end
    end
    cfg.NavTarget = list[(idx % #list) + 1]
    RequestScan()
end

-- ═══════════════════════════════════════════════════════════════
-- 8. UI
-- ═══════════════════════════════════════════════════════════════
local function MakeDraggable(frame, handle, onTap)
    local dragging, moved, dragStart, startPos = false, false, nil, nil
    Connect(handle.InputBegan, function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, moved = true, false
            dragStart, startPos = input.Position, frame.Position
        end
    end)
    Connect(UserInputService.InputChanged, function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            local d = input.Position - dragStart
            if d.Magnitude > 5 then moved = true end
            if moved then
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                           startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end
    end)
    Connect(UserInputService.InputEnded, function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            if not moved and onTap then onTap() end
        end
    end)
end

-- ───────── toasts ─────────
local ToastHolder = New("Frame", {
    Name = "Toasts", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14),
    Size = UDim2.new(0, 270, 0, 300), BackgroundTransparency = 1, ZIndex = 20, Parent = UIRoot,
})
New("UIListLayout", {
    Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right,
    SortOrder = Enum.SortOrder.LayoutOrder, Parent = ToastHolder,
})
local toastCount = 0

Toast = function(title, text, color, force)
    if not (cfg.Notifications or force) then return end
    color = color or Theme.accent
    toastCount = toastCount + 1

    local card = New("CanvasGroup", {
        Size = UDim2.new(1, 0, 0, 54), BackgroundColor3 = Theme.panel, BorderSizePixel = 0,
        GroupTransparency = 1, LayoutOrder = toastCount, ZIndex = 21, Parent = ToastHolder,
    })
    Corner(card, 9)
    Stroke(card, color, 1, 0.45)
    local bar = New("Frame", {
        Position = UDim2.new(0, 8, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5),
        Size = UDim2.new(0, 3, 1, -18), BackgroundColor3 = color, BorderSizePixel = 0, Parent = card,
    })
    Corner(bar, 2)
    New("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 8), Size = UDim2.new(1, -28, 0, 16),
        Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Theme.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = title, Parent = card,
    })
    New("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 27), Size = UDim2.new(1, -28, 0, 18),
        Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        Text = text or "", Parent = card,
    })
    Tween(card, 0.2, { GroupTransparency = 0 })

    local cards = {}
    for _, c in ipairs(ToastHolder:GetChildren()) do
        if c:IsA("CanvasGroup") then cards[#cards + 1] = c end
    end
    table.sort(cards, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
    while #cards > 4 do
        table.remove(cards, 1):Destroy()
    end

    task.delay(3.8, function()
        if card.Parent then
            Tween(card, 0.25, { GroupTransparency = 1 })
            task.wait(0.3)
            if card.Parent then card:Destroy() end
        end
    end)
end

-- ───────── HUD tracker panel ─────────
local HUD = New("Frame", {
    Name = "HUD", Position = UDim2.new(0, 14, 0, 14), Size = UDim2.new(0, 208, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.08,
    BorderSizePixel = 0, ZIndex = 4, Parent = UIRoot,
})
Corner(HUD, 10)
Stroke(HUD, Theme.stroke, 1, 0.3)
New("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
                   PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = HUD })
New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = HUD })
New("TextLabel", {
    LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.accent,
    TextXAlignment = Enum.TextXAlignment.Left, Text = "◈  ESP TRACKER", Parent = HUD,
})

-- special NPC section (always searching)
local SpecialHeader = New("TextLabel", {
    LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Palette.Yellow,
    TextXAlignment = Enum.TextXAlignment.Left, Text = "SPECIAL NPCs", Parent = HUD,
})
local SpecialRows = {}
for i = 1, 4 do
    SpecialRows[i] = New("TextLabel", {
        LayoutOrder = 1 + i, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1,
        Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.text, RichText = true,
        TextXAlignment = Enum.TextXAlignment.Left, Text = "", Visible = false, Parent = HUD,
    })
end
local HUDRows = {}
for _, cat in ipairs(Categories) do
    if not cat.special then
        local row = New("Frame", { LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Visible = false, Parent = HUD })
        local dot = New("Frame", {
            AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(7, 7),
            BackgroundColor3 = ColorOf(cat), BorderSizePixel = 0, Parent = row,
        })
        Corner(dot, 4)
        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0.6, -14, 1, 0),
            Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.text,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = cat.label, Parent = row,
        })
        local val = New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromScale(0.6, 0), Size = UDim2.fromScale(0.4, 1),
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub, RichText = true,
            TextXAlignment = Enum.TextXAlignment.Right, Text = "", Parent = row,
        })
        HUDRows[cat.id] = { row = row, dot = dot, val = val }
    end
end
MakeDraggable(HUD, HUD)

local CountLabels = {}   -- category cards register their badge here
local NavLine, NavPillText   -- quick panel widgets, assigned below

local function UpdateHUD()
    HUD.Visible = cfg.FloatingUI and cfg.HUD and cfg.Enabled

    local counts, nearest, specials = {}, {}, {}
    for _, e in pairs(Tracked) do
        if e.visible then
            local id = e.cat.id
            counts[id] = (counts[id] or 0) + 1
            if not nearest[id] or e.dist < nearest[id] then nearest[id] = e.dist end
            if e.cat.special then specials[#specials + 1] = e end
        end
    end

    -- category card badges
    for _, cat in ipairs(Categories) do
        local lbl = CountLabels[cat.id]
        if lbl then
            if cfg.Categories[cat.id].Enabled then
                lbl.Text = tostring(counts[cat.id] or 0)
                lbl.TextColor3 = (counts[cat.id] or 0) > 0 and Theme.text or Theme.sub
            else
                lbl.Text = ""
            end
        end
    end

    -- HUD rows (sorted by nearest)
    if HUD.Visible then
        for _, cat in ipairs(Categories) do
            local r = HUDRows[cat.id]
            if r then
                local c = counts[cat.id]
                r.row.Visible = (c ~= nil)
                if c then
                    r.row.LayoutOrder = 100 + math.floor(nearest[cat.id] or 0)
                    r.dot.BackgroundColor3 = ColorOf(cat)
                    r.val.Text = tostring(c) .. string.format('  <font color="#6C7699">%dm</font>', math.floor((nearest[cat.id] or 0) + 0.5))
                end
            end
        end
        table.sort(specials, function(a, b) return a.dist < b.dist end)
        local specialOn = cfg.Categories.SpecialNPC.Enabled
        SpecialHeader.Visible = specialOn
        for i = 1, 4 do
            local row = SpecialRows[i]
            if specialOn and specials[i] then
                row.Visible = true
                row.Text = string.format('%s  <font color="#6C7699">%dm</font>', Esc(specials[i].displayName), math.floor(specials[i].dist + 0.5))
            elseif specialOn and i == 1 then
                row.Visible = true
                row.Text = '<font color="#6C7699">searching…</font>'
            else
                row.Visible = false
            end
        end
    end

    -- navigator readouts
    if NavLine and NavPillText then
        if cfg.NavTarget == "Off" then
            NavPillText.Text = "Nav: Off  (tap to change)"
            NavLine.Text = ""
        else
            NavPillText.Text = "Nav: " .. cfg.NavTarget
            if NavNearest then
                NavLine.Text = string.format("%s  ·  %d studs", NavNearest.displayName, math.floor(NavNearest.dist + 0.5))
            else
                NavLine.Text = "none found right now"
            end
        end
    end
end

-- ───────── main window ─────────
local camVP = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
local winW = math.clamp(camVP.X - 40, 340, 620)
local winH = math.clamp(camVP.Y - 60, 280, 440)
local sideW = (winW < 480) and 108 or 140

local Window = New("Frame", {
    Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
    Size = UDim2.fromOffset(winW, winH), BackgroundColor3 = Theme.bg, BorderSizePixel = 0,
    ZIndex = 5, Parent = UIRoot,
})
Corner(Window, 12)
Stroke(Window, Theme.stroke, 1.2, 0.72)
Window.BackgroundTransparency = 0.2
New("UIGradient", { Rotation = 100, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 205)), Parent = Window })

local TitleBar = New("Frame", {
    Size = UDim2.new(1, 0, 0, 42), BackgroundTransparency = 1, BorderSizePixel = 0, Parent = Window,
})
Corner(TitleBar, 12)
New("Frame", {
    Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 12),
    BackgroundTransparency = 1, BorderSizePixel = 0, Parent = TitleBar,
})
local accentLine = New("Frame", {
    Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.85,
    BackgroundColor3 = Color3.new(1, 1, 1), Parent = TitleBar,
})
local logo = New("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 0), Size = UDim2.new(0, 140, 1, 0),
    Font = Enum.Font.GothamBlack, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = Color3.new(1, 1, 1), Text = "Kisso Forest", Parent = TitleBar,
})
New("TextLabel", {
    BackgroundTransparency = 1, Position = UDim2.fromOffset(160, 2), Size = UDim2.new(0, 60, 1, 0),
    Font = Enum.Font.Gotham, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = Theme.sub, Text = "v" .. VERSION, Parent = TitleBar,
})

local function TitleButton(text, xOffset, hoverColor)
    local b = New("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, xOffset, 0.5, 0), Size = UDim2.fromOffset(28, 28),
        BackgroundColor3 = Theme.elem, AutoButtonColor = false, Font = Enum.Font.GothamBold,
        TextSize = 14, TextColor3 = Theme.sub, Text = text, BorderSizePixel = 0, Parent = TitleBar,
    })
    Corner(b, 7)
    Connect(b.MouseEnter, function() Tween(b, 0.12, { BackgroundColor3 = hoverColor, TextColor3 = Theme.text }) end)
    Connect(b.MouseLeave, function() Tween(b, 0.12, { BackgroundColor3 = Theme.elem, TextColor3 = Theme.sub }) end)
    return b
end
local MinBtn   = TitleButton("—", -46, Theme.elemHover)
local CloseBtn = TitleButton("✕", -12, Theme.danger)
MakeDraggable(Window, TitleBar)

local Sidebar = New("ScrollingFrame", {
    Position = UDim2.fromOffset(0, 44), Size = UDim2.new(0, sideW, 1, -44),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 0,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = Window,
})
New("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 8), Parent = Sidebar })
New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = Sidebar })
New("Frame", {
    Position = UDim2.fromOffset(sideW, 52), Size = UDim2.new(0, 1, 1, -64),
    BackgroundColor3 = Theme.stroke, BackgroundTransparency = 0.5, BorderSizePixel = 0, Parent = Window,
})
local Content = New("Frame", {
    Position = UDim2.fromOffset(sideW + 1, 44), Size = UDim2.new(1, -(sideW + 1), 1, -44),
    BackgroundTransparency = 1, ClipsDescendants = true, Parent = Window,
})

-- tabs ---------------------------------------------------------
local Pages, TabButtons = {}, {}
local RefreshFns = {}

local function SelectTab(name)
    for n, p in pairs(Pages) do p.Visible = (n == name) end
    for n, b in pairs(TabButtons) do
        local on = (n == name)
        b.btn.BackgroundColor3 = Theme.accent
        Tween(b.btn, 0.15, { BackgroundTransparency = on and 0.15 or 1, TextColor3 = on and Theme.text or Theme.sub })
        b.bar.Visible = false
    end
end

local function Row(page, h)
    local r = New("Frame", { Size = UDim2.new(1, 0, 0, h), BackgroundColor3 = Theme.elem, BackgroundTransparency = 0.45, BorderSizePixel = 0, Parent = page })
    Corner(r, 8)
    Stroke(r, Theme.stroke, 1, 0.86)
    return r
end

local function Hover(row, hitbox)
    Connect(hitbox.MouseEnter, function() Tween(row, 0.12, { BackgroundColor3 = Theme.elemHover }) end)
    Connect(hitbox.MouseLeave, function() Tween(row, 0.12, { BackgroundColor3 = Theme.elem }) end)
end

local function RowLabel(row, text, desc, w)
    New("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(12, desc and 6 or 0),
        Size = UDim2.new(w or 0.7, -12, 0, desc and 18 or 36), Font = Enum.Font.GothamMedium, TextSize = 13,
        TextColor3 = Theme.text, TextXAlignment = Enum.TextXAlignment.Left, Text = text, Parent = row,
    })
    if desc then
        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 24), Size = UDim2.new(1, -90, 0, 16),
            Font = Enum.Font.Gotham, TextSize = 10, TextColor3 = Theme.sub,
            TextXAlignment = Enum.TextXAlignment.Left, Text = desc, Parent = row,
        })
    end
end

local function Changed(rescan)
    SaveConfig()
    if rescan then RequestScan() end
end

local ListeningKeybind = nil

local function MakeSwitch(parent, anchorPos)
    local sw = New("Frame", {
        AnchorPoint = Vector2.new(1, 0.5), Position = anchorPos, Size = UDim2.fromOffset(46, 26),
        BackgroundColor3 = Theme.off, BorderSizePixel = 0, Parent = parent,
    })
    Corner(sw, 13)
    local knob = New("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 2, 0.5, 0), Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Parent = sw,
    })
    Corner(knob, 11)
    local function render(on)
        Tween(sw, 0.15, { BackgroundColor3 = on and Theme.good or Theme.off })
        Tween(knob, 0.15, { Position = on and UDim2.new(1, -24, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) })
    end
    return sw, render
end

local function AddTab(name, icon, order)
    local btn = New("TextButton", {
        LayoutOrder = order, Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Theme.elem,
        BackgroundTransparency = 1, AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 13,
        TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left, Text = "   " .. name,
        BorderSizePixel = 0, Parent = Sidebar,
    })
    Corner(btn, 8)
    local bar = New("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(3, 16),
        BackgroundColor3 = Theme.accent, BorderSizePixel = 0, Visible = false, Parent = btn,
    })
    Corner(bar, 2)

    local page = New("ScrollingFrame", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = Theme.accent, CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false, Parent = Content,
    })
    New("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 14),
                       PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14), Parent = page })
    New("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = page })

    Pages[name] = page
    TabButtons[name] = { btn = btn, bar = bar }
    Connect(btn.MouseButton1Click, function() SelectTab(name) end)

    local Tab = {}

    function Tab:Section(text)
        local s = New("Frame", { Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = page })
        New("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Font = Enum.Font.GothamBold, TextSize = 11,
            TextColor3 = Theme.accent, TextXAlignment = Enum.TextXAlignment.Left, Text = string.upper(text), Parent = s,
        })
        New("Frame", {
            Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = Theme.stroke,
            BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = s,
        })
    end

    function Tab:Label(text)
        New("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub, TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left, Text = text, Parent = page,
        })
    end

    function Tab:Toggle(text, desc, get, set)
        local row = Row(page, desc and 46 or 36)
        RowLabel(row, text, desc)
        local _, renderSwitch = MakeSwitch(row, UDim2.new(1, -12, 0.5, 0))
        local hit = New("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row })
        Hover(row, hit)
        local function render() renderSwitch(get()) end
        Connect(hit.MouseButton1Click, function() set(not get()); render() end)
        render()
        RefreshFns[#RefreshFns + 1] = render
    end

    function Tab:Slider(text, min, max, step, suffix, get, set)
        local row = Row(page, 52)
        RowLabel(row, text, nil, 0.6)
        row:FindFirstChildOfClass("TextLabel").Size = UDim2.new(0.6, -12, 0, 28)
        local valL = New("TextLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0),
            Size = UDim2.new(0.4, 0, 0, 28), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.accent,
            TextXAlignment = Enum.TextXAlignment.Right, Text = "", Parent = row,
        })
        local track = New("Frame", {
            Position = UDim2.new(0, 12, 0, 36), Size = UDim2.new(1, -24, 0, 6), BackgroundColor3 = Theme.off,
            BorderSizePixel = 0, Parent = row,
        })
        Corner(track, 3)
        local fill = New("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.accent, BorderSizePixel = 0, Parent = track })
        Corner(fill, 3)
        New("UIGradient", { Color = ColorSequence.new(Theme.accent, Theme.accent2), Parent = fill })
        local knob = New("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(14, 14),
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ZIndex = 2, Parent = track,
        })
        Corner(knob, 7)
        local hit = New("TextButton", {
            Position = UDim2.new(0, 0, 0, 24), Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = row,
        })
        Hover(row, hit)

        local fmt = (step % 1 == 0) and "%d" or "%.2f"
        local function render()
            local v = get()
            local rel = math.clamp((v - min) / (max - min), 0, 1)
            fill.Size = UDim2.fromScale(rel, 1)
            knob.Position = UDim2.fromScale(rel, 0.5)
            local s = string.format(fmt, v)
            if fmt ~= "%d" then s = s:gsub("0+$", ""):gsub("%.$", "") end
            valL.Text = s .. (suffix or "")
        end
        local dragging = false
        local function update(x)
            local rel = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            local v = min + rel * (max - min)
            v = math.floor(v / step + 0.5) * step
            v = math.clamp(v, min, max)
            if v ~= get() then set(v) end
            render()
        end
        Connect(hit.InputBegan, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                update(input.Position.X)
            end
        end)
        Connect(UserInputService.InputChanged, function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                update(input.Position.X)
            end
        end)
        Connect(UserInputService.InputEnded, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        render()
        RefreshFns[#RefreshFns + 1] = render
    end

    function Tab:Dropdown(text, options, get, set, swatches)
        local H, OH = 36, 28
        local holder = New("Frame", {
            Size = UDim2.new(1, 0, 0, H), BackgroundColor3 = Theme.elem, BorderSizePixel = 0,
            ClipsDescendants = true, Parent = page,
        })
        Corner(holder, 8)
        Stroke(holder, Theme.stroke, 1, 0.55)
        local header = New("TextButton", {
            Size = UDim2.new(1, 0, 0, H), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = holder,
        })
        Hover(holder, header)
        RowLabel(header, text, nil, 0.5)
        local chev = New("TextLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(16, 16), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.sub, Text = "▾", Parent = header,
        })
        local valueL = New("TextLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, swatches and -52 or -30, 0.5, 0), Size = UDim2.fromOffset(130, 20),
            Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.accent,
            TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Parent = header,
        })
        local swatch
        if swatches then
            swatch = New("Frame", {
                AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -32, 0.5, 0), Size = UDim2.fromOffset(12, 12),
                BackgroundColor3 = Theme.accent, BorderSizePixel = 0, Parent = header,
            })
            Corner(swatch, 6)
        end
        local buttons = {}
        local function render()
            local cur = get()
            valueL.Text = tostring(cur)
            if swatch then swatch.BackgroundColor3 = Palette[cur] or Theme.sub end
            for opt, b in pairs(buttons) do b.TextColor3 = (opt == cur) and Theme.accent or Theme.text end
        end
        local open = false
        local function toggle(state)
            open = state
            Tween(holder, 0.15, { Size = UDim2.new(1, 0, 0, state and (H + #options * OH + 8) or H) })
            chev.Text = state and "▴" or "▾"
        end
        for i, opt in ipairs(options) do
            local b = New("TextButton", {
                Position = UDim2.new(0, 6, 0, H + 2 + (i - 1) * OH), Size = UDim2.new(1, -12, 0, OH - 2),
                BackgroundColor3 = Theme.elemHover, BackgroundTransparency = 1, AutoButtonColor = false,
                Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = Theme.text,
                TextXAlignment = Enum.TextXAlignment.Left, Text = "   " .. opt, BorderSizePixel = 0, Parent = holder,
            })
            Corner(b, 6)
            if swatches then
                local d = New("Frame", {
                    AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(10, 10),
                    BackgroundColor3 = Palette[opt] or Theme.sub, BorderSizePixel = 0, Parent = b,
                })
                Corner(d, 5)
            end
            Connect(b.MouseEnter, function() Tween(b, 0.1, { BackgroundTransparency = 0.3 }) end)
            Connect(b.MouseLeave, function() Tween(b, 0.1, { BackgroundTransparency = 1 }) end)
            Connect(b.MouseButton1Click, function() set(opt); render(); toggle(false) end)
            buttons[opt] = b
        end
        Connect(header.MouseButton1Click, function() toggle(not open) end)
        render()
        RefreshFns[#RefreshFns + 1] = render
    end

    -- an independent dropdown whose entries refresh while it is open
    function Tab:Picker(title, fetch, pick)
        local H, OH, MAX = 40, 30, 15
        local holder = New("Frame", {
            Size = UDim2.new(1, 0, 0, H), BackgroundColor3 = Theme.elem, BackgroundTransparency = 0.45,
            BorderSizePixel = 0, ClipsDescendants = true, Parent = page,
        })
        Corner(holder, 10)
        Stroke(holder, Theme.stroke, 1, 0.86)
        local header = New("TextButton", { Size = UDim2.new(1, 0, 0, H), BackgroundTransparency = 1, Text = "", Parent = holder })
        local function label(x, w, align, color)
            return New("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.new(x, x == 0 and 14 or 0, 0, 0),
                Size = UDim2.new(w, -14, 0, H), Font = Enum.Font.GothamMedium, TextSize = 13,
                TextColor3 = color, TextXAlignment = align, Text = "", Parent = header,
            })
        end
        label(0, 0.6, Enum.TextXAlignment.Left, Theme.text).Text = title
        local state = label(0.6, 0.4, Enum.TextXAlignment.Right, Theme.sub)
        state.Text = "Show  ▾"
        local open, entries, rows = false, {}, {}
        for i = 1, MAX do
            local b = New("TextButton", {
                Position = UDim2.new(0, 8, 0, H + (i - 1) * OH), Size = UDim2.new(1, -16, 0, OH - 4),
                BackgroundColor3 = Theme.elemHover, BackgroundTransparency = 0.4, BorderSizePixel = 0,
                Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.text,
                TextTruncate = Enum.TextTruncate.AtEnd, Visible = false, Parent = holder,
            })
            Corner(b, 8)
            Connect(b.MouseButton1Click, function() if entries[i] then task.spawn(pick, entries[i]) end end)
            rows[i] = b
        end
        local function refresh()
            local ok, list = pcall(fetch)
            if not ok then warn("[KissoForest] list error: " .. tostring(list)); list = {} end
            entries = list
            for i, b in ipairs(rows) do
                local e = entries[i]
                b.Visible = e ~= nil
                if e then
                    b.Text = e.name .. "  ·  " .. (e.dist and (math.floor(e.dist) .. " studs") or "not loaded")
                end
            end
            local shown = math.min(#entries, MAX)
            if shown == 0 then
                rows[1].Visible, rows[1].Text = true, "Nothing found"
                shown = 1
            end
            state.Text = #entries .. " found  ▴"
            Tween(holder, 0.15, { Size = UDim2.new(1, 0, 0, H + shown * OH + 4) })
        end
        Connect(header.MouseButton1Click, function()
            open = not open
            if not open then
                state.Text = "Show  ▾"
                Tween(holder, 0.15, { Size = UDim2.new(1, 0, 0, H) })
                return
            end
            refresh()
            task.spawn(function()
                while open and Alive and holder.Parent do
                    task.wait(2)
                    if open and page.Visible then refresh() end
                end
            end)
        end)
    end

    function Tab:TextBox(text, placeholder, get, set)
        local row = Row(page, 40)
        RowLabel(row, text, nil, 0.4)
        row:FindFirstChildOfClass("TextLabel").Size = UDim2.new(0.4, -12, 1, 0)
        local box = New("TextBox", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.new(0.6, -14, 0, 26),
            BackgroundColor3 = Theme.bg, BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12,
            TextColor3 = Theme.text, PlaceholderText = placeholder or "", PlaceholderColor3 = Theme.off,
            ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Text = get(), Parent = row,
        })
        Corner(box, 6)
        local bs = Stroke(box, Theme.stroke, 1, 0.3)
        New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = box })
        Connect(box.Focused, function() Tween(bs, 0.12, { Color = Theme.accent }) end)
        Connect(box.FocusLost, function()
            Tween(bs, 0.12, { Color = Theme.stroke })
            set(box.Text)
        end)
        RefreshFns[#RefreshFns + 1] = function() box.Text = get() end
    end

    function Tab:Button(text, callback, danger, confirm)
        local btn = New("TextButton", {
            Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = danger and Color3.fromRGB(60, 24, 32) or Theme.elem,
            AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 13,
            TextColor3 = danger and Theme.danger or Theme.text, Text = text, BorderSizePixel = 0, Parent = page,
        })
        Corner(btn, 8)
        Stroke(btn, danger and Theme.danger or Theme.stroke, 1, danger and 0.5 or 0.55)
        local base = btn.BackgroundColor3
        Connect(btn.MouseEnter, function() Tween(btn, 0.12, { BackgroundColor3 = danger and Color3.fromRGB(80, 30, 40) or Theme.elemHover }) end)
        Connect(btn.MouseLeave, function() Tween(btn, 0.12, { BackgroundColor3 = base }) end)
        local armed = false
        Connect(btn.MouseButton1Click, function()
            if confirm and not armed then
                armed = true
                btn.Text = "Click again to confirm"
                task.delay(2.5, function()
                    if btn.Parent then armed = false; btn.Text = text end
                end)
                return
            end
            armed = false
            btn.Text = text
            callback()
        end)
    end

    function Tab:ButtonRow(items)
        local holder = New("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1, Parent = page })
        local n = #items
        for i, it in ipairs(items) do
            local b = New("TextButton", {
                Position = UDim2.new((i - 1) / n, (i == 1) and 0 or 3, 0, 0),
                Size = UDim2.new(1 / n, (i == 1 or i == n) and -3 or -6, 1, 0),
                BackgroundColor3 = Theme.elem, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
                TextColor3 = Theme.text, Text = it[1], BorderSizePixel = 0, Parent = holder,
            })
            Corner(b, 8)
            Stroke(b, Theme.stroke, 1, 0.55)
            Connect(b.MouseEnter, function() Tween(b, 0.12, { BackgroundColor3 = Theme.elemHover }) end)
            Connect(b.MouseLeave, function() Tween(b, 0.12, { BackgroundColor3 = Theme.elem }) end)
            Connect(b.MouseButton1Click, function() it[2]() end)
        end
    end

    function Tab:Keybind(text, get, set)
        local row = Row(page, 36)
        RowLabel(row, text)
        local kb = New("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(110, 24),
            BackgroundColor3 = Theme.bg, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 12,
            TextColor3 = Theme.accent, Text = get(), BorderSizePixel = 0, Parent = row,
        })
        Corner(kb, 6)
        Stroke(kb, Theme.stroke, 1, 0.3)
        Hover(row, kb)
        Connect(kb.MouseButton1Click, function()
            if ListeningKeybind then ListeningKeybind.finish() end
            kb.Text = "press a key..."
            ListeningKeybind = {
                apply = function(keyName) set(keyName) end,
                finish = function() kb.Text = get() end,
            }
        end)
        RefreshFns[#RefreshFns + 1] = function() kb.Text = get() end
    end

    -- Collapsible category card: header toggle + (color · filter · spawn alert)
    function Tab:Category(cat)
        local cc = cfg.Categories[cat.id]
        local H = 40
        local EXP = H + 126
        local holder = New("Frame", {
            Size = UDim2.new(1, 0, 0, H), BackgroundColor3 = Theme.elem, BorderSizePixel = 0,
            ClipsDescendants = true, Parent = page,
        })
        Corner(holder, 8)
        Stroke(holder, Theme.stroke, 1, 0.55)

        local dot = New("Frame", {
            AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0, H / 2), Size = UDim2.fromOffset(9, 9),
            BackgroundColor3 = ColorOf(cat), BorderSizePixel = 0, Parent = holder,
        })
        Corner(dot, 5)
        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(1, -150, 0, H),
            Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Theme.text,
            TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
            Text = cat.label, Parent = holder,
        })
        local countL = New("TextLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -92, 0, 0),
            Size = UDim2.fromOffset(34, H), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.sub,
            TextXAlignment = Enum.TextXAlignment.Right, Text = "", Parent = holder,
        })
        CountLabels[cat.id] = countL
        local chev = New("TextLabel", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 0),
            Size = UDim2.fromOffset(22, H), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Theme.sub,
            Text = "▾", Parent = holder,
        })
        local _, renderSwitch = MakeSwitch(holder, UDim2.new(1, -12, 0, H / 2))

        local expandBtn = New("TextButton", {
            Size = UDim2.new(1, -70, 0, H), BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = holder,
        })
        local switchBtn = New("TextButton", {
            AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(64, H),
            BackgroundTransparency = 1, Text = "", ZIndex = 3, Parent = holder,
        })
        Connect(expandBtn.MouseEnter, function() Tween(holder, 0.12, { BackgroundColor3 = Theme.elemHover }) end)
        Connect(expandBtn.MouseLeave, function() Tween(holder, 0.12, { BackgroundColor3 = Theme.elem }) end)

        -- expanded content ------------------------------------------------
        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(12, H + 6), Size = UDim2.fromOffset(44, 18),
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left,
            Text = "Color", Parent = holder,
        })
        local palette = New("Frame", {
            Position = UDim2.fromOffset(58, H + 4), Size = UDim2.new(1, -70, 0, 48), BackgroundTransparency = 1, Parent = holder,
        })
        New("UIGridLayout", {
            CellSize = UDim2.fromOffset(20, 20), CellPadding = UDim2.fromOffset(5, 5),
            SortOrder = Enum.SortOrder.LayoutOrder, Parent = palette,
        })
        local swatchBtns = {}
        for i, name in ipairs(PaletteOrder) do
            local sb = New("TextButton", {
                LayoutOrder = i, BackgroundColor3 = Palette[name], Text = "", AutoButtonColor = false,
                BorderSizePixel = 0, Parent = palette,
            })
            Corner(sb, 10)
            swatchBtns[name] = Stroke(sb, Color3.new(1, 1, 1), 2, 1)
            Connect(sb.MouseButton1Click, function()
                cc.Color = name
                RecolorAll()
                Changed()
                for n, st in pairs(swatchBtns) do st.Transparency = (n == name) and 0 or 1 end
                dot.BackgroundColor3 = Palette[name]
            end)
        end

        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(12, H + 62), Size = UDim2.fromOffset(44, 26),
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left,
            Text = "Filter", Parent = holder,
        })
        local box = New("TextBox", {
            Position = UDim2.fromOffset(58, H + 62), Size = UDim2.new(1, -70, 0, 26), BackgroundColor3 = Theme.bg,
            BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Theme.text,
            PlaceholderText = "words, comma separated  (!word = exclude)", PlaceholderColor3 = Theme.off,
            ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Text = cc.Filter, Parent = holder,
        })
        Corner(box, 6)
        local bs = Stroke(box, Theme.stroke, 1, 0.3)
        New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = box })
        Connect(box.Focused, function() Tween(bs, 0.12, { Color = Theme.accent }) end)
        Connect(box.FocusLost, function()
            Tween(bs, 0.12, { Color = Theme.stroke })
            cc.Filter = box.Text
            Changed(true)
        end)

        New("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(12, H + 94), Size = UDim2.new(1, -80, 0, 24),
            Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left,
            Text = "Alert when a new one appears", Parent = holder,
        })
        local _, renderSpawn = MakeSwitch(holder, UDim2.new(1, -12, 0, H + 106))
        local spawnBtn = New("TextButton", {
            Position = UDim2.fromOffset(0, H + 92), Size = UDim2.new(1, 0, 0, 28), BackgroundTransparency = 1,
            Text = "", ZIndex = 3, Parent = holder,
        })
        Connect(spawnBtn.MouseButton1Click, function()
            cc.Spawn = not cc.Spawn
            renderSpawn(cc.Spawn)
            Changed()
        end)

        -- behaviour -------------------------------------------------------
        local open = false
        Connect(expandBtn.MouseButton1Click, function()
            open = not open
            Tween(holder, 0.15, { Size = UDim2.new(1, 0, 0, open and EXP or H) })
            chev.Text = open and "▴" or "▾"
        end)
        Connect(switchBtn.MouseButton1Click, function()
            cc.Enabled = not cc.Enabled
            renderSwitch(cc.Enabled)
            if not cc.Enabled and cfg.NavTarget == cat.label then cfg.NavTarget = "Off" end
            Changed(true)
            RefreshControls()
        end)

        local function render()
            renderSwitch(cc.Enabled)
            renderSpawn(cc.Spawn)
            dot.BackgroundColor3 = Palette[cc.Color] or Theme.accent
            for n, st in pairs(swatchBtns) do st.Transparency = (n == cc.Color) and 0 or 1 end
            box.Text = cc.Filter
        end
        render()
        RefreshFns[#RefreshFns + 1] = render
    end

    return Tab
end

RefreshControls = function()
    for _, fn in ipairs(RefreshFns) do pcall(fn) end
end

-- group helpers
local function SetGroup(group, on)
    for _, cat in ipairs(Categories) do
        if cat.group == group then
            cfg.Categories[cat.id].Enabled = on
            if not on and cfg.NavTarget == cat.label then cfg.NavTarget = "Off" end
        end
    end
    RefreshControls()
    Changed(true)
end
local function GroupAny(group)
    for _, cat in ipairs(Categories) do
        if cat.group == group and cfg.Categories[cat.id].Enabled then return true end
    end
    return false
end

-- ═══ category tabs (each category = its own toggle) ═══
for i, g in ipairs(Groups) do
    local T = AddTab(g, "", 10 + i)
    T:Section(g)
    T:ButtonRow({
        { "Enable all",  function() SetGroup(g, true) end },
        { "Disable all", function() SetGroup(g, false) end },
    })
    for _, cat in ipairs(Categories) do
        if cat.group == g then T:Category(cat) end
    end
    if g == "NPCs" then
        T:Section("Always searching")
        T:TextBox("Extra names", "e.g. Merchant, Guard", function() return cfg.ExtraSpecial end,
            function(v) cfg.ExtraSpecial = v; DeepCache.SpecialNPC = nil; Changed(true) end)
        T:Label("Special NPCs are found from any distance. Built in: Mira, BlackSmith, Wondering Trader. Add more names above (comma separated). You get a pop-up the moment one appears.")
    end
    if g == "Forest" then
        T:Label("Base and Buildings come from workspace.Forest99. Tap a card to change its color, name filter and spawn alert.")
    end
end

-- ═══ VISUALS ═══
local TabVisuals = AddTab("Visuals", "", 20)
TabVisuals:Section("Master")
TabVisuals:Toggle("ESP enabled", "Hotkey in Utility", function() return cfg.Enabled end,
    function(v) cfg.Enabled = v; Changed(true) end)
TabVisuals:Section("Labels")
TabVisuals:Dropdown("Label style", { "Detailed", "Compact" }, function() return cfg.LabelStyle end,
    function(v) cfg.LabelStyle = v; RefreshLabelLayouts(); Changed() end)
TabVisuals:Slider("Text size", 10, 18, 1, " px", function() return cfg.TextSize end,
    function(v) cfg.TextSize = v; RefreshLabelLayouts(); Changed() end)
TabVisuals:Toggle("Show distance", nil, function() return cfg.ShowDistance end,
    function(v) cfg.ShowDistance = v; RefreshLabelLayouts(); Changed() end)
TabVisuals:Toggle("Show creature health", nil, function() return cfg.ShowHealth end,
    function(v) cfg.ShowHealth = v; RefreshLabelLayouts(); Changed() end)
TabVisuals:Toggle("Clean names", "VNPC01_Porter → VNPC 01 Porter", function() return cfg.CleanNames end,
    function(v) cfg.CleanNames = v; RefreshLabelLayouts(); Changed() end)
TabVisuals:Toggle("Fade with distance", "Far labels become see-through", function() return cfg.FadeByDistance end,
    function(v) cfg.FadeByDistance = v; for _, e in pairs(Tracked) do if e.ui then e.ui.lastFade = nil end end; Changed() end)
TabVisuals:Section("Highlights")
TabVisuals:Toggle("Outline boxes", nil, function() return cfg.Box end, function(v) cfg.Box = v; Changed() end)
TabVisuals:Toggle("Chams", "Fills objects through walls (nearest 30 only)", function() return cfg.Chams end,
    function(v) cfg.Chams = v; Changed() end)
TabVisuals:Slider("Chams fill transparency", 0, 1, 0.05, "", function() return cfg.ChamsFill end,
    function(v) cfg.ChamsFill = v; Changed() end)
TabVisuals:Section("Tracers")
TabVisuals:Toggle("Tracer lines", nil, function() return cfg.Tracers end, function(v) cfg.Tracers = v; Changed() end)
TabVisuals:Dropdown("Tracer origin", { "Bottom", "Center", "Mouse" }, function() return cfg.TracerOrigin end,
    function(v) cfg.TracerOrigin = v; Changed() end)
TabVisuals:Section("Range & performance")
TabVisuals:Slider("Max distance", 100, 10000, 50, " studs", function() return cfg.MaxDistance end,
    function(v) cfg.MaxDistance = v; Changed(true) end)
TabVisuals:Slider("Hide closer than", 0, 100, 1, " studs", function() return cfg.MinDistance end,
    function(v) cfg.MinDistance = v; Changed() end)
TabVisuals:Slider("Max per category", 10, 300, 10, "", function() return cfg.MaxPerCategory end,
    function(v) cfg.MaxPerCategory = v; Changed(true) end)
TabVisuals:Slider("Max total labels", 50, 600, 10, "", function() return cfg.MaxTotal end,
    function(v) cfg.MaxTotal = v; Changed(true) end)
TabVisuals:Slider("Rescan interval", 0.1, 2, 0.1, " s", function() return cfg.RefreshRate end,
    function(v) cfg.RefreshRate = v; Changed() end)
TabVisuals:Button("Rescan now", function() RequestScan(); Toast("Rescan", "World re-scanned", Theme.accent, true) end)

-- ═══ MISC ═══
local TabMisc = AddTab("Player", "", 30)
TabMisc:Label("Every option here is fully restored when you switch it off (and when the script is unloaded).")
TabMisc:Section("Movement")
TabMisc:Toggle("Loop WalkSpeed", "Keeps your speed even if the game resets it", function() return cfg.WalkSpeedOn end,
    function(v) cfg.WalkSpeedOn = v; if not v then ApplyWalkSpeed(false) end; Changed() end)
TabMisc:Slider("WalkSpeed", 16, 250, 1, "", function() return cfg.WalkSpeed end,
    function(v) cfg.WalkSpeed = v; Changed() end)
TabMisc:Section("World")
TabMisc:Toggle("Loop Fullbright", "Bright everywhere, even at night", function() return cfg.FullbrightOn end,
    function(v) cfg.FullbrightOn = v; if not v then ApplyFullbright(false) end; Changed() end)
TabMisc:Toggle("No Fog", "Removes fog and atmosphere haze", function() return cfg.NoFogOn end,
    function(v) cfg.NoFogOn = v; if not v then ApplyNoFog(false) end; Changed() end)
TabMisc:Toggle("Remove Textures", "Smooth plastic everywhere, big FPS boost", function() return cfg.RemoveTexOn end,
    function(v) cfg.RemoveTexOn = v; ApplyTextures(v); Changed() end)
TabMisc:Section("Reset")
TabMisc:Button("Restore everything", function()
    cfg.WalkSpeedOn, cfg.FullbrightOn, cfg.NoFogOn, cfg.RemoveTexOn = false, false, false, false
    RestoreMisc()
    RefreshControls()
    Changed()
    Toast("Misc", "All Misc changes restored", Theme.good, true)
end)

-- ═══ UTILITY ═══
local TabUtility = AddTab("Settings", "", 31)
TabUtility:Section("Panels")
local ResetUIPositions, GoBaseAction
TabUtility:Section("Appearance")
TabUtility:Toggle("Background blur", "Blurs the game while the menu is open", function() return cfg.Blur end,
    function(v) cfg.Blur = v; Changed() end)
TabUtility:Toggle("Floating UI", "HUD and quick panel (the K button stays)", function() return cfg.FloatingUI end,
    function(v) cfg.FloatingUI = v; Changed() end)
TabUtility:Button("Reset UI positions", function() if ResetUIPositions then ResetUIPositions() end end)
TabUtility:Toggle("Tracker HUD", "Counts + special NPC finder", function() return cfg.HUD end,
    function(v) cfg.HUD = v; Changed() end)
TabUtility:Toggle("Quick access panel", "Floating shortcuts", function() return cfg.QuickPanel end,
    function(v) cfg.QuickPanel = v; Changed() end)
TabUtility:Toggle("Notifications", nil, function() return cfg.Notifications end,
    function(v) cfg.Notifications = v; Changed() end)
TabUtility:Section("Navigator")
do
    local labels = { "Off" }
    for _, cat in ipairs(Categories) do labels[#labels + 1] = cat.label end
    TabUtility:Dropdown("Navigate to", labels, function() return cfg.NavTarget end,
        function(v)
            cfg.NavTarget = v
            local cat = CategoryByLabel[v]
            if cat then cfg.Categories[cat.id].Enabled = true; RefreshControls() end
            Changed(true)
        end)
end
TabUtility:Button("Teleport to nearest target", TeleportToNav)
TabUtility:Button("↩ Teleport back (swap)", TeleportBack)
TabUtility:Label("The navigator keeps the nearest target of that category tracked even when it is out of range, shows an arrow at the screen edge when it is off-screen, and the teleport buttons use it.")
TabUtility:Section("Creature alerts")
TabUtility:Toggle("Proximity alert", "Pop-up when a hostile gets close", function() return cfg.ProximityAlert end,
    function(v) cfg.ProximityAlert = v; Changed() end)
TabUtility:Slider("Alert distance", 20, 500, 10, " studs", function() return cfg.AlertDistance end,
    function(v) cfg.AlertDistance = v; Changed() end)
TabUtility:Slider("Alert cooldown", 1, 30, 1, " s", function() return cfg.AlertCooldown end,
    function(v) cfg.AlertCooldown = v; Changed() end)
TabUtility:Section("Hotkeys")
TabUtility:Keybind("Show / hide menu", function() return cfg.MenuKey end, function(v)
    if v == cfg.MasterKey then cfg.MasterKey = cfg.MenuKey end
    cfg.MenuKey = v; RefreshControls(); Changed()
end)
TabUtility:Keybind("ESP on / off", function() return cfg.MasterKey end, function(v)
    if v == cfg.MenuKey then cfg.MenuKey = cfg.MasterKey end
    cfg.MasterKey = v; RefreshControls(); Changed()
end)
TabUtility:Section("Config")
TabUtility:Toggle("Auto-save settings", HasFS and "Saved to workspace/KissoForest" or "Executor has no file access",
    function() return cfg.AutoSave end, function(v) cfg.AutoSave = v; Changed() end)
TabUtility:Button("Save now", function()
    SaveConfig(true)
    Toast("Config", HasFS and "Settings saved" or "No file access in this executor", Theme.good, true)
end)
TabUtility:Button("Reset to defaults", function()
    Assign(cfg, DeepCopy(Defaults))
    RestoreMisc()
    RefreshControls(); RefreshLabelLayouts(); RecolorAll(); ApplyQuickCollapse(); RequestScan(); SaveConfig()
    Toast("Config", "Defaults restored", Theme.accent, true)
end, false, true)
TabUtility:Button("Unload", function() if ENV[INSTANCE_KEY] then ENV[INSTANCE_KEY].Destroy() end end, true, true)

-- ═══ FARM (auto attack / chop / collect / camp) ═══
;(function()   -- own function: keeps its locals out of the 200 limit
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local MELEE_REACH, RANGED_REACH, PICK_REACH, FENCE_MARGIN = 7, 58, 5, 6
    local FOOD = { "carrot", "berry", "berries", "meat", "steak", "apple", "mushroom", "fish", "bread", "corn", "pumpkin", "stew", "food" }
    local skip, tries = {}, {}
    local target, since = nil, 0
    local platform, traveling = nil, false
    local basePos, fence, fenceTime = nil, nil, -100
    local bag, lastDeposit = nil, -100

    local function Has(name, words)
        name = name:lower()
        for _, w in ipairs(words) do
            if name:find(w, 1, true) then return true end
        end
        return false
    end

    local function Words(str)
        local out = {}
        for raw in string.gmatch(str, "[^,]+") do
            local w = raw:match("^%s*(.-)%s*$"):lower()
            if w ~= "" then out[#out + 1] = w end
        end
        return out
    end

    local function Remote(name, ...)
        local r = ReplicatedStorage:FindFirstChild(name)
        if r then r:FireServer(...) end
    end

    local function Flat(a, b)
        return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
    end

    -- base camp + fog barrier
    local function Base()
        local c = GetContainer(CategoryById.Base.path)
        if c then basePos = c:GetPivot().Position end
        return basePos
    end

    local function Fence()
        if not cfg.FogGuard then return nil end
        if os.clock() - fenceTime < 2 then return fence end
        fenceTime = os.clock()
        local center, folder = Base(), GetContainer({ "Forest99", "CampfireFogBarrier" })
        if not center or not folder then return fence end
        local parts, best = folder:GetDescendants(), nil
        parts[#parts + 1] = folder
        for _, p in ipairs(parts) do
            if p:IsA("BasePart") then
                local d = Flat(p.Position, center)
                if d > 10 and (not best or d < best) then best = d end
            end
        end
        if best then fence = best - FENCE_MARGIN end
        return fence
    end

    local function Clamp(pos)
        local center, limit = Base(), Fence()
        if not center or not limit or Flat(pos, center) <= limit then return pos end
        local dir = Vector3.new(pos.X - center.X, 0, pos.Z - center.Z).Unit
        return Vector3.new(center.X + dir.X * limit, pos.Y, center.Z + dir.Z * limit)
    end

    local function InZone(p)
        local center = Base()
        if not center then return true end
        return Flat(p, center) <= math.min(cfg.FarmRange, Fence() or math.huge)
    end

    local function Collecting()
        return cfg.AutoWood or cfg.AutoScrap or cfg.AutoGear or cfg.AutoFood or cfg.AutoDrops
    end

    local function Farming()
        return cfg.AutoAttack or cfg.AutoChop or Collecting()
            or cfg.AutoFeed or cfg.AutoBench or cfg.AutoDropFull or cfg.AutoChest or cfg.AutoDrag
    end

    -- platform + tween
    local function ClearPlatform()
        if platform then platform:Destroy(); platform = nil end
    end

    local function PlacePlatform(hrp, hum)
        if not platform or not platform.Parent then
            platform = New("Part", {
                Name = "KissoPlatform", Size = Vector3.new(6, 1, 6), Anchored = true,
                CanQuery = false, CanTouch = false, Transparency = 0.6,
                Material = Enum.Material.ForceField, Color = Theme.accent, Parent = Workspace,
            })
        end
        local feet = hrp.Size.Y / 2 + (hum.RigType == Enum.HumanoidRigType.R6 and 2 or hum.HipHeight)
        platform.CFrame = CFrame.new(hrp.Position - Vector3.new(0, feet + 0.5, 0))
    end

    local retreating, idleSince = false, nil

    local function HPPercent(hum)
        return hum.Health / math.max(hum.MaxHealth, 1) * 100
    end

    local function TweenTo(goal, hrp, char, manual)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then return false end
        if cfg.TeleportMode then
            hrp.CFrame = goal
            hrp.AssemblyLinearVelocity = Vector3.zero
            PlacePlatform(hrp, hum)
            task.wait(0.15)
            return Alive and hrp.Parent ~= nil and hum.Health > 0
        end
        local start = hrp.CFrame
        local duration = (goal.Position - start.Position).Magnitude / math.max(cfg.TweenSpeed, 1)
        local elapsed = 0
        while elapsed < duration do
            elapsed += RunService.Heartbeat:Wait()
            if not Alive or not hrp.Parent or hum.Health <= 0 then return false end
            if not manual and (traveling or not Farming() or not cfg.FarmTeleport) then return false end
            if not manual and cfg.LowHPRetreat and HPPercent(hum) < cfg.RetreatHP then return false end
            hrp.CFrame = start:Lerp(goal, math.min(elapsed / duration, 1))
            hrp.AssemblyLinearVelocity = Vector3.zero
            PlacePlatform(hrp, hum)
        end
        hrp.CFrame = goal
        PlacePlatform(hrp, hum)
        return true
    end

    -- travel to a point, stopping a few studs short
    local function GoNear(pos, stand, manual)
        local hrp, char = GetHRP()
        if not hrp then return false end
        if Flat(hrp.Position, pos) <= stand + 2 then return true end
        local dir = Vector3.new(hrp.Position.X - pos.X, 0, hrp.Position.Z - pos.Z).Unit
        local dest = Vector3.new(pos.X + dir.X * stand, pos.Y + 4, pos.Z + dir.Z * stand)
        return TweenTo(CFrame.new(dest), hrp, char, manual)
    end

    -- run a manual trip without the farm loop fighting it
    local function Trip(fn)
        if traveling then return end
        traveling = true
        task.spawn(function()
            local ok, err = pcall(fn)
            traveling = false
            if not ok then warn("[KissoForest] travel error: " .. tostring(err)) end
        end)
    end

    local function GoBase()
        local pos, hrp = Base(), GetHRP()
        if not pos or not hrp then Toast("Base", "Camp spawn is not loaded yet", Theme.danger, true); return end
        lastTPCFrame = hrp.CFrame
        hrp.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
        hrp.AssemblyLinearVelocity = Vector3.zero
    end

    local function Anchor(prompt)
        local p = prompt.Parent
        if p:IsA("Attachment") then return p.WorldPosition end
        if p:IsA("BasePart") then return p.Position end
        return p:IsA("Model") and p:GetPivot().Position or nil
    end

    local function CampfirePos()
        local fire = GetContainer({ "Forest99", "Campfire" })
        local prompt = fire and fire:FindFirstChild("FeedCampfire", true)
        return (prompt and Anchor(prompt)) or Vector3.new(0, 0.71, 0)
    end

    local function BenchPos()
        local forest = GetContainer({ "Forest99" })
        local prompt = forest and forest:FindFirstChild("FeedShredder", true)   -- any table level
        return (prompt and Anchor(prompt)) or Vector3.new(-3.385, 1.525, -20.028)
    end

    local function Feed(kind, manual)
        local pos
        if kind == "Campfire" then pos = CampfirePos() else pos = BenchPos() end
        if not pos or not GoNear(pos, 6, manual) then return end
        task.wait(0.3)
        if kind == "Campfire" then Remote("CampFeedRemote", "Campfire", "All")
        else Remote("CampFeedRemote", "Shredder") end
        task.wait(0.6)
    end

    -- bag
    local invRemote = ReplicatedStorage:FindFirstChild("InventoryRemote")
    if invRemote then
        Connect(invRemote.OnClientEvent, function(kind, state)
            if kind == "State" and type(state) == "table" then bag = state end
        end)
    end

    local function BagFull()
        local gui = LocalPlayer.PlayerGui:FindFirstChild("ExpeditionInventory")
        if gui and (gui:GetAttribute("CarryFull") == true or gui:GetAttribute("FreeSlots") == 0) then return true end
        return bag ~= nil and type(bag.Carried) == "number" and type(bag.MaxCarry) == "number"
            and bag.Carried >= bag.MaxCarry
    end

    -- never drops equipment, favourites or locked items
    local function DropItems()
        if not bag or type(bag.Slots) ~= "table" then
            Toast("Drop", "Bag contents not seen yet, pick up or move an item once", Theme.danger, true)
            return
        end
        local words, list = Words(cfg.DropNames), {}
        for i, s in ipairs(bag.Slots) do
            if type(s) == "table" and s.Category ~= "Equipment" and not (s.Favorite or s.Locked or s.ClassItem) then
                local wanted
                if #words > 0 then wanted = Has(tostring(s.Name), words) else wanted = not s.Material end
                if wanted then list[#list + 1] = i end
            end
        end
        for _, i in ipairs(list) do
            if not Alive then return end
            Remote("InventoryRemote", "Drop", i, true)
            task.wait(0.25)
        end
    end

    local function Deposit()
        lastDeposit = os.clock()
        if cfg.AutoFeed then Feed("Campfire", false) end
        if cfg.AutoBench then Feed("Shredder", false) end
        task.wait(0.5)
        if cfg.AutoDropFull and BagFull() then
            local pos = Base()
            if pos and GoNear(pos, 0, false) then DropItems() end
        end
    end

    -- targeting
    local function Locate(inst)
        if inst:IsA("Model") then
            local cf, size = inst:GetBoundingBox()
            local trunk = inst:FindFirstChild("Trunk", true)
            local p = (trunk and trunk:IsA("BasePart")) and trunk.Position or inst:GetPivot().Position
            return p, cf.Position.Y - size.Y / 2
        end
        return inst.Position, inst.Position.Y - inst.Size.Y / 2
    end

    local function IsDead(inst)
        local hum = inst:FindFirstChildOfClass("Humanoid")
        if hum then return hum.Health <= 0 end
        local h = inst:GetAttribute("Health")
        return type(h) == "number" and h <= 0
    end

    local function Nearest(list, from, reach, accept)
        local best, bestD, now = nil, math.huge, os.clock()
        local origin = (cfg.BasePriority and Base()) or from
        for _, inst in ipairs(list) do
            if inst:IsDescendantOf(Workspace) and (skip[inst] or 0) < now and GetPart(inst)
                and (not accept or accept(inst)) then
                local p = inst:GetPivot().Position
                local d = Flat(p, origin)
                if d < bestD and InZone(p) and (cfg.FarmTeleport or Flat(p, from) <= reach) then best, bestD = inst, d end
            end
        end
        return best, bestD
    end

    local function Approach(inst, hrp, char, reach, keepMin, stand)
        local p, base = Locate(inst)
        local flat = Vector3.new(hrp.Position.X - p.X, 0, hrp.Position.Z - p.Z)
        if flat.Magnitude > reach or flat.Magnitude < (keepMin or 0) then
            if not cfg.FarmTeleport then return flat.Magnitude <= reach end
            local dir = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(1, 0, 0)
            local dest = Clamp(p + dir * (stand or math.max(reach - 2, 2)))
            local params = RaycastParams.new()
            params.FilterType = Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances = { char, inst }
            local r = Workspace:Raycast(Vector3.new(dest.X, base + 8, dest.Z), Vector3.new(0, -40, 0), params)
            local y = (r and r.Position.Y or base) + 3
            if not TweenTo(CFrame.lookAt(Vector3.new(dest.X, y, dest.Z), Vector3.new(p.X, y, p.Z)), hrp, char) then
                return false
            end
            task.wait(0.1)
        elseif flat.Magnitude > 0.5 then
            hrp.CFrame = CFrame.lookAt(hrp.Position, Vector3.new(p.X, hrp.Position.Y, p.Z))
        end
        return inst:IsDescendantOf(Workspace)
    end

    -- weapons
    local function WeaponKind(t)
        if t:GetAttribute("MageStaff") then return "Mage" end
        if t:GetAttribute("SolemnLament") then return "Funeral" end
        if t:GetAttribute("BowWeapon") then return "Bow" end
        if t:GetAttribute("ForestAxe") then return "Axe" end
        if t:GetAttribute("Weapon") then return "Sword" end
        if t:GetAttribute("WeaponId") and LocalPlayer:GetAttribute("FantasyClass") == "WinterEmpress" then return "Melee" end
        if t:GetAttribute("CombatWeapon") or Has(t.Name, { "axe", "sword", "dagger", "spear", "blade", "hammer" }) then
            return "Melee"
        end
        return nil
    end

    -- the game's own combat settings, when the executor lets us read them
    local function Config(name)
        local module = ReplicatedStorage:FindFirstChild(name)
        local ok, result = pcall(require, module)
        return ok and type(result) == "table" and result or {}
    end
    local bowConfig, funeralConfig = Config("BowCombat"), Config("FuneralCombat")

    local function ArrowTier(tool)
        return tool:GetAttribute("BowAmmoTier") or LocalPlayer:GetAttribute("SelectedArrowTier") or 1
    end

    local function DrawTime(tool)
        local ok, t = pcall(function()
            return bowConfig.FullDrawFor(ArrowTier(tool), bowConfig.ScaleOf(tool))
        end)
        return ok and type(t) == "number" and t + 0.05 or cfg.BowCharge
    end

    local function OutOfArrows(tool)
        local ok, count = pcall(function()
            return LocalPlayer:GetAttribute("Ammo_" .. bowConfig.Ammo[ArrowTier(tool)].Id) or 0
        end)
        return ok and count < 1
    end

    -- unit direction to a target; arrows are led and lifted for their drop.
    -- Math and property reads only, since the silent aim hook calls this.
    local function AimDirection(part, origin, isArrow)
        local point = part.Position
        local speed, gravity = bowConfig.SpeedMax, bowConfig.Gravity
        if isArrow and type(speed) == "number" and type(gravity) == "number" and speed > 0 then
            local t = (point - origin).Magnitude / speed
            point = point + part.AssemblyLinearVelocity * t + Vector3.new(0, 0.5 * gravity * t * t, 0)
        end
        return (point - origin).Unit
    end

    -- equips a tool passing the test; keeps the held one if it already passes
    local function Equip(char, test)
        local hum = char:FindFirstChildOfClass("Humanoid")
        for _, holder in ipairs({ char, LocalPlayer:FindFirstChildOfClass("Backpack") }) do
            for _, t in ipairs(holder:GetChildren()) do
                if t:IsA("Tool") and test(t) then
                    if holder ~= char and hum then hum:EquipTool(t) end
                    return t
                end
            end
        end
        return nil
    end

    local function Watch(inst, limit)
        if inst ~= target then
            target, since = inst, os.clock()
        elseif os.clock() - since > limit then
            skip[inst] = os.clock() + 30
            target = nil
        end
    end

    -- creatures from the enabled Creatures categories, plus the other places
    -- the game itself treats as hostile
    local extra, extraTime = {}, -100
    local function ScanExtra()
        if os.clock() - extraTime < 2 then return extra end
        extraTime, extra = os.clock(), {}
        local extraNames = { Monsters = true, Enemies = true, ArenaBosses = true }
        for _, d in ipairs(Workspace:GetDescendants()) do
            if d:IsA("Humanoid") then
                local model = d.Parent
                if model and model:IsA("Model") and not Players:GetPlayerFromCharacter(model)
                    and model:GetAttribute("Friendly") ~= true then
                    local hostile = model:GetAttribute("Hostile") == true
                    local up = model.Parent
                    while not hostile and up and up ~= Workspace do
                        hostile = extraNames[up.Name] == true
                        up = up.Parent
                    end
                    if hostile then extra[#extra + 1] = model end
                end
            end
        end
        return extra
    end

    local function Mobs()
        local mobs, seen = {}, {}
        local function add(inst)
            if not seen[inst] and not IsDead(inst) and inst:GetAttribute("Friendly") ~= true
                and not Players:GetPlayerFromCharacter(inst) then
                seen[inst] = true
                mobs[#mobs + 1] = inst
            end
        end
        local disabled = {}
        for _, cat in ipairs(Categories) do
            if cat.group == "Creatures" then
                if cfg.Categories[cat.id].Enabled then
                    for _, inst in ipairs(ResolveEntities(cat)) do add(inst) end
                else
                    disabled[cat.path[1]] = true
                end
            end
        end
        for _, inst in ipairs(ScanExtra()) do
            if not (inst.Parent and disabled[inst.Parent.Name]) then add(inst) end
        end
        return mobs
    end

    -- says why auto attack is idle (F9 and on screen, every 6 s at most)
    local lastWhy = -100
    local function Why(text)
        if os.clock() - lastWhy < 6 then return end
        lastWhy = os.clock()
        warn("[KissoForest] auto attack: " .. text)
        Toast("Auto attack", text, Theme.danger, true)
    end

    -- best spot to stand: away from every nearby mob, still in reach of the
    -- target, not behind a wall and not out past the fog barrier
    local function SafeSpot(hrp, char, target, mobs, prefer, side)
        local here, aim = hrp.Position, target.Position
        local threats = {}
        for _, m in ipairs(mobs) do
            local part = m.Parent and (m:FindFirstChild("HumanoidRootPart") or GetPart(m))
            if part and (part.Position - here).Magnitude < 70 then threats[#threats + 1] = part end
        end
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.RespectCanCollide = true
        local ignore = { char }
        for _, m in ipairs(mobs) do ignore[#ignore + 1] = m end
        params.FilterDescendantsInstances = ignore

        local out = Vector3.new(here.X - aim.X, 0, here.Z - aim.Z)
        out = out.Magnitude > 0.1 and out.Unit or Vector3.new(1, 0, 0)
        local circle = Vector3.new(-out.Z, 0, out.X) * side   -- keep strafing one way

        local best, bestScore = here, -math.huge
        for i = 0, 15 do
            local angle = i / 16 * math.pi * 2
            local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
            local spot = Clamp(here + dir * 9)
            local move = spot - here
            local score = dir:Dot(circle) * 25
            score -= math.abs(Flat(spot, aim) - prefer) * 12
            for _, part in ipairs(threats) do
                local d = Flat(spot, part.Position)
                local safe = part == target and math.min(prefer * 0.8, cfg.SafeDistance) or cfg.SafeDistance
                if d < safe then score -= (safe - d) ^ 2 * 3 end
            end
            if move.Magnitude < 4 then score -= 150 end   -- pinned against the barrier
            if Workspace:Raycast(here, move, params) then score -= 600 end
            if score > bestScore then best, bestScore = spot, score end
        end
        local ground = Workspace:Raycast(Vector3.new(best.X, here.Y + 10, best.Z), Vector3.new(0, -40, 0), params)
        return Vector3.new(best.X, ground and ground.Position.Y + 3 or here.Y, best.Z)
    end

    local strafe, strafeTime = 1, 0

    -- wait between attacks, moving around the fight if dynamic combat is on
    local function Fight(duration, hrp, char, target, mobs, prefer)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not (cfg.DynamicCombat and cfg.FarmTeleport and hum) then task.wait(duration); return end
        if os.clock() - strafeTime > 3 then strafe, strafeTime = -strafe, os.clock() end
        local elapsed, think, spot = 0, 1, hrp.Position
        while elapsed < duration do
            local dt = RunService.Heartbeat:Wait()
            elapsed += dt
            think += dt
            if not Alive or not cfg.AutoAttack or traveling or not hrp.Parent or not target.Parent or hum.Health <= 0 then return end
            if cfg.LowHPRetreat and HPPercent(hum) < cfg.RetreatHP then return end
            if think >= 0.15 then
                think, spot = 0, SafeSpot(hrp, char, target, mobs, prefer, strafe)
            end
            local step = spot - hrp.Position
            local speed = math.clamp(cfg.TweenSpeed, 16, 60)
            local pos = hrp.Position
            if step.Magnitude > 0.2 then pos += step.Unit * math.min(speed * dt, step.Magnitude) end
            local look = Vector3.new(target.Position.X, pos.Y, target.Position.Z)
            if (look - pos).Magnitude > 0.1 then hrp.CFrame = CFrame.lookAt(pos, look) end
            hrp.AssemblyLinearVelocity = Vector3.zero
            PlacePlatform(hrp, hum)
        end
    end

    local function Attack(hrp, char, probe)
        local mobs = Mobs()
        local mob, md = Nearest(mobs, hrp.Position, RANGED_REACH)
        if probe then return mob and md end
        if not mob then
            local limit = Fence()
            Why(string.format("%d mobs found, none usable (range %d, fog limit %s)", #mobs,
                cfg.FarmRange, limit and tostring(math.floor(limit)) or "unknown"))
            return false
        end
        local want = cfg.WeaponName:lower()
        local tool = Equip(char, function(t)
            return WeaponKind(t) ~= nil and (want == "" or t.Name:lower():find(want, 1, true) ~= nil)
        end)
        if not tool then Why("no weapon found in hand or backpack"); return false end
        local kind = WeaponKind(tool)
        local prefer
        if kind == "Bow" and OutOfArrows(tool) then Why("out of arrows"); return false end
        if kind == "Axe" or kind == "Sword" or kind == "Melee" then
            local reach = math.clamp(tonumber(tool:GetAttribute("AttackRange")) or MELEE_REACH, 4, 14)
            prefer = math.max(reach - 1.5, 3)
            -- while strafing, only tween again once clearly out of reach
            if not Approach(mob, hrp, char, cfg.DynamicCombat and reach + 4 or reach) then return false end
        else
            local range = RANGED_REACH
            if kind == "Funeral" then
                local ok, length = pcall(function() return funeralConfig.Combo[1].Hitbox.Length end)
                if ok and type(length) == "number" then range = math.min(length, RANGED_REACH) end
            end
            local keep = math.min(cfg.RangedDistance, range * 0.8)
            prefer = keep
            local keepMin = not cfg.DynamicCombat and keep * 0.7 or nil   -- dynamic combat backs off itself
            if not Approach(mob, hrp, char, math.min(keep + 8, range), keepMin, keep) then return false end
        end
        Watch(mob, 30)
        local part = mob:FindFirstChild("HumanoidRootPart") or GetPart(mob)
        if not part then return true end
        local function origin() return (char:FindFirstChild("Head") or hrp).Position end
        local delay = cfg.SwingDelay
        if kind == "Mage" then
            Remote("MageAttack", "Attack", origin(), AimDirection(part, origin()), true)
        elseif kind == "Funeral" then
            Remote("FuneralAttack", "Shoot", origin(), AimDirection(part, origin()))
            delay = tonumber(funeralConfig.Interval) or delay
        elseif kind == "Bow" then
            Remote("BowAttack", "Charge")
            Fight(DrawTime(tool), hrp, char, part, mobs, prefer)
            if Alive and cfg.AutoAttack and part.Parent and tool.Parent == char then
                Remote("BowAttack", "Release", origin(), AimDirection(part, origin(), true))
            else
                Remote("BowAttack", "Cancel")
            end
        elseif char:GetAttribute("WinterMode") and kind == "Melee" then
            Remote("WinterEmpressAction", "Attack")
            delay = math.min(delay, 0.3)
        elseif kind == "Sword" then
            Remote("SwordAttack", "Attack")
        else
            tool:Activate()
            if kind == "Axe" or tool.Name:lower():find("axe", 1, true) then Remote("AxeSwingRemote") end
            tool:Deactivate()
        end
        Fight(delay, hrp, char, part, mobs, prefer)
        return true
    end

    local function Chop(hrp, char, probe)
        local list, folder = {}, GetContainer({ "Forest99", "Trees" })
        if folder then Collect(folder, list, 0) end
        local tree, treeD = Nearest(list, hrp.Position, MELEE_REACH, function(t)
            return not t.Name:lower():find("stump", 1, true) and not t:GetAttribute("Felled")
        end)
        if probe then return tree and treeD end
        if not tree then return false end
        if not Equip(char, function(t) return t.Name:lower():find("axe", 1, true) ~= nil end) then return false end
        if not Approach(tree, hrp, char, MELEE_REACH) then return false end
        Watch(tree, 25)
        Remote("AxeSwingRemote")
        task.wait(cfg.SwingDelay)
        return true
    end

    local definitions = nil
    pcall(function() definitions = require(ReplicatedStorage:FindFirstChild("InventoryDefinitions")).Items end)

    -- which toggle an item belongs to: gear, food, wood, scrap or other
    local function Kind(inst, source)
        local id = inst:GetAttribute("InventoryItemId")
        local def = id and definitions and definitions[id]
        local name = (inst.Name .. " " .. tostring(id or "") .. " " .. GetDisplayName(inst)):lower()
        if def and def.Category == "Equipment" and not def.Food then return "AutoGear" end
        if not def and Has(name, { "axe", "sword", "dagger", "bow", "staff", "spear", "armor", "helmet", "boots", "lantern" })
            and not name:find("bowl", 1, true) then return "AutoGear" end
        if (def and def.Food) or source == "WildCarrots" or Has(name, FOOD) then return "AutoFood" end
        if source == "WoodDrops" or name:find("wood", 1, true) or name:find("log", 1, true) then return "AutoWood" end
        if source == "ScrapPiles" or name:find("scrap", 1, true) then return "AutoScrap" end
        return "AutoDrops"
    end

    local function Items()
        local list = {}
        for _, id in ipairs({ "LooseItems", "WoodDrops", "ScrapPiles", "WildCarrots" }) do
            for _, inst in ipairs(ResolveEntities(CategoryById[id])) do
                if cfg[Kind(inst, id)] then list[#list + 1] = inst end
            end
        end
        return list
    end

    local function Pickup(hrp, char, probe)
        if BagFull() then return false end
        local center = Base()
        local item, itemD = Nearest(Items(), hrp.Position, PICK_REACH, function(i)
            -- leave the pile we dropped at camp alone
            if not center then return not cfg.NoBaseCollect end   -- base unknown: don't risk it
            local radius = cfg.NoBaseCollect and cfg.BaseSkipRadius or (cfg.AutoDropFull and 15 or 0)
            return Flat(i:GetPivot().Position, center) >= radius
        end)
        if probe then return item and itemD end
        if not item or not Approach(item, hrp, char, PICK_REACH) then return false end
        local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
        if prompt and fireproximityprompt then
            fireproximityprompt(prompt)
        else
            Remote("InventoryRemote", "Pickup", item)
        end
        tries[item] = (tries[item] or 0) + 1
        if tries[item] >= 3 then skip[item], tries[item] = os.clock() + 30, nil end
        task.wait(0.35)
        return true
    end

    local function Chest(hrp, char, probe)
        local folder = GetContainer({ "Forest99", "Chests" })
        if not folder then return false end
        local prompts = {}
        local chest, chestD = Nearest(folder:GetChildren(), hrp.Position, 6, function(c)
            local prompt = c:FindFirstChild("OpenChest", true)
            if prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled then
                prompts[c] = prompt
                return true
            end
            return false
        end)
        if probe then return chest and chestD end
        local prompt = chest and prompts[chest]
        local pos = prompt and Anchor(prompt)
        if not pos then return false end
        if Flat(hrp.Position, pos) > 6 and not (cfg.FarmTeleport and GoNear(Clamp(pos), 4, false)) then
            return false
        end
        task.wait(0.2)
        if fireproximityprompt then
            fireproximityprompt(prompt)
        else
            prompt:InputHoldBegin()
            task.wait(prompt.HoldDuration + 0.1)
            prompt:InputHoldEnd()
        end
        skip[chest] = os.clock() + 120
        task.wait(0.8)
        return true
    end

    -- auto M1: uses the held tool like the game's own attack button, so no
    -- screen input is simulated and the camera and touch controls stay free
    task.spawn(function()
        while Alive do
            local _, char = GetHRP()
            local tool = cfg.AutoM1 and char and char:FindFirstChildOfClass("Tool")
            local kind = tool and WeaponKind(tool)
            if kind then
                local ok, err = pcall(function()
                    tool:Activate()
                    if kind == "Axe" then Remote("AxeSwingRemote") end
                    task.wait(kind == "Bow" and DrawTime(tool) or 0.05)
                    tool:Deactivate()
                end)
                if not ok then warn("[KissoForest] auto M1 error: " .. tostring(err)) end
                task.wait(cfg.SwingDelay)
            else
                task.wait(0.2)
            end
        end
    end)

    -- low HP: fly to a point above camp and stay there until recovered
    local function Retreat(hrp, char, hum)
        local pos = Base()
        if cfg.LowHPRetreat and pos and HPPercent(hum) < cfg.RetreatHP then retreating = true end
        if not retreating then return false end
        if not pos then retreating = false; return false end
        if not cfg.LowHPRetreat or HPPercent(hum) >= math.max(cfg.ResumeHP, cfg.RetreatHP) then
            -- come down first so there is no fall
            if TweenTo(CFrame.new(pos + Vector3.new(0, 4, 0)), hrp, char, true) then
                retreating = false
                ClearPlatform()
            end
            return true
        end
        local goal = CFrame.new(pos + Vector3.new(0, cfg.FloatHeight, 0))
        if (hrp.Position - goal.Position).Magnitude > 3 then
            TweenTo(goal, hrp, char, true)
        else
            hrp.CFrame = goal
            hrp.AssemblyLinearVelocity = Vector3.zero
            PlacePlatform(hrp, hum)
        end
        return true
    end

    -- ═══ drag to camp, auto eat, Winter Empress ═══
    local DragJob
    ;(function()
        local dragRemote = ReplicatedStorage:FindFirstChild("ItemDragRemote")
        local session, began = 1000000, {}   -- own numbering, apart from the game's
        if dragRemote then
            Connect(dragRemote.OnClientEvent, function(kind, id, model)
                if kind == "Began" then began[id] = model
                elseif kind == "Denied" or kind == "Ended" then began[id] = false end
            end)
        end

        local KEYS = { AutoWood = "DragWood", AutoScrap = "DragScrap", AutoGear = "DragGear",
                       AutoFood = "DragFood", AutoDrops = "DragOther" }

        local function Destination()
            if cfg.DragTo == "Campfire" then return CampfirePos() end
            if cfg.DragTo == "Workbench" then return BenchPos() end
            return Base()
        end

        local function DragList(dest)
            local list = {}
            for _, id in ipairs({ "LooseItems", "WoodDrops", "ScrapPiles", "WildCarrots" }) do
                for _, inst in ipairs(ResolveEntities(CategoryById[id])) do
                    if cfg[KEYS[Kind(inst, id)]] and inst:GetAttribute("InventoryItemId")
                        and not inst:GetAttribute("Taken") and not inst:GetAttribute("HeldByUserId")
                        and Flat(inst:GetPivot().Position, dest) > 10 then
                        list[#list + 1] = inst
                    end
                end
            end
            return list
        end

        local function Carry(item, dest, hrp, hum)
            session += 1
            local id = session
            dragRemote:FireServer("Begin", item, id, item:GetPivot().Position)
            local started = os.clock()
            while began[id] == nil and os.clock() - started < 1.5 do task.wait() end
            local model = began[id]
            if not model then
                dragRemote:FireServer("End", id)
                skip[item] = os.clock() + 30
                return
            end
            local part = model:IsA("BasePart") and model or model.PrimaryPart
            local holder = part and part:FindFirstChild("ItemDragPosition")
            local sent = 0
            local function place(point)
                if holder and holder.Parent then holder.Position = point end
                if os.clock() - sent >= 1 / 30 then
                    sent = os.clock()
                    dragRemote:FireServer("Move", point, id)
                end
            end

            -- walk the item over, keeping it just in front of the character
            local away = Vector3.new(hrp.Position.X - dest.X, 0, hrp.Position.Z - dest.Z)
            away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
            local goal = Vector3.new(dest.X + away.X * 6, dest.Y + 4, dest.Z + away.Z * 6)
            local ok = true
            while (hrp.Position - goal).Magnitude > 0.5 do
                local dt = RunService.Heartbeat:Wait()
                if not Alive or not cfg.AutoDrag or traveling or began[id] == false or not hrp.Parent
                    or hum.Health <= 0 or (cfg.LowHPRetreat and HPPercent(hum) < cfg.RetreatHP) then
                    ok = false
                    break
                end
                local step = goal - hrp.Position
                local speed = math.min(cfg.TweenSpeed, 60)   -- faster than this drops the item
                local pos = hrp.Position + step.Unit * math.min(speed * dt, step.Magnitude)
                local look = Vector3.new(dest.X, pos.Y, dest.Z)
                hrp.CFrame = (look - pos).Magnitude > 0.1 and CFrame.lookAt(pos, look) or CFrame.new(pos)
                hrp.AssemblyLinearVelocity = Vector3.zero
                PlacePlatform(hrp, hum)
                place(pos - away * 4 + Vector3.new(0, 2, 0))
            end
            if ok then
                local drop = dest + Vector3.new(0, cfg.DropHeight, 0)
                local t = os.clock()
                while os.clock() - t < 0.6 and began[id] ~= false do
                    place(drop)
                    task.wait()
                end
            end
            dragRemote:FireServer("End", id)
            began[id] = nil
            skip[item] = os.clock() + 15
            task.wait(cfg.DragInterval)
        end

        DragJob = function(hrp, char, probe)
            local dest = dragRemote and Destination()
            if not dest then return false end
            local item, d = Nearest(DragList(dest), hrp.Position, 12)
            if probe then return item and d end
            if not item or not Approach(item, hrp, char, 8) then return false end
            Carry(item, dest, hrp, char:FindFirstChildOfClass("Humanoid"))
            return true
        end

        -- auto eat: hold a food tool and use it, then take the old tool back
        local function IsFood(tool)
            local id = tool:GetAttribute("InventoryItemId") or tool:GetAttribute("WeaponId") or tool.Name
            local def = definitions and definitions[id]
            if def then return type(def.Food) == "number" end
            return Has(tool.Name, FOOD)
        end

        local lastEat = -100
        task.spawn(function()
            while Alive do
                task.wait(1)
                local _, char = GetHRP()
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if cfg.AutoEat and hum and hum.Health > 0 then
                    local hunger = LocalPlayer:GetAttribute("Hunger") or char:GetAttribute("Hunger")
                    local due
                    if type(hunger) == "number" then
                        due = hunger < cfg.EatBelow and os.clock() - lastEat > 3
                    else
                        due = os.clock() - lastEat > cfg.EatEvery
                    end
                    if due then
                        local held = char:FindFirstChildOfClass("Tool")
                        local food = Equip(char, IsFood)
                        if food then
                            lastEat = os.clock()
                            task.wait(0.25)
                            food:Activate()
                            task.wait(1.5)
                            if held and held ~= food and held.Parent then hum:EquipTool(held) end
                        end
                    end
                end
            end
        end)

        -- Winter Empress: transform, gate while transformed, glacier throw otherwise
        local empress = Config("WinterEmpress")
        local mana = Config("ManaConfig")
        local function Ready(skill)
            local ok, ready = pcall(function()
                return (LocalPlayer:GetAttribute(empress[skill].Attr) or 0) <= Workspace:GetServerTimeNow()
            end)
            return ok and ready
        end
        local function Affords(key)
            local cost = mana.Costs and mana.Costs[key] or 0
            return (LocalPlayer:GetAttribute("Mana") or cost) >= cost
        end

        task.spawn(function()
            while Alive do
                task.wait(0.3)
                local hrp, char = GetHRP()
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if cfg.AutoEmpress and hum and hum.Health > 0 and LocalPlayer:GetAttribute("FantasyClass") == "WinterEmpress" then
                    local target, best = nil, 60
                    for _, m in ipairs(Mobs()) do
                        local part = m:FindFirstChild("HumanoidRootPart") or GetPart(m)
                        if part and (part.Position - hrp.Position).Magnitude < best then
                            target, best = part, (part.Position - hrp.Position).Magnitude
                        end
                    end
                    if target then
                        local function origin() return (char:FindFirstChild("Head") or hrp).Position end
                        local inMode = char:GetAttribute("WinterMode") == true
                        if cfg.AutoTransform and not inMode and Ready("Mode") then
                            Remote("WinterEmpressAction", "Mode")
                            task.wait(1.5)
                        elseif inMode and Ready("Gate") and Affords("FrostGate") then
                            Remote("WinterEmpressAction", "Gate", origin(), AimDirection(target, origin()))
                            task.wait(1)
                        elseif not inMode and Ready("Throw") and Affords("GlacierThrow") and char:GetAttribute("WinterRelics") then
                            local throw = empress.Throw
                            Remote("WinterEmpressAction", "ThrowStart")
                            task.wait((tonumber(throw.ReadyAt) or 0.6) + (tonumber(throw.ChargeTime) or 1))
                            if Alive and target.Parent and hrp.Parent then
                                Remote("WinterEmpressAction", "ThrowRelease", origin(), AimDirection(target, origin()), true)
                                task.wait(math.max((tonumber(throw.Leave) or 0.3) - 0.06, 0))
                                if target.Parent then
                                    Remote("WinterEmpressAction", "ThrowAim", origin(), AimDirection(target, origin()), true)
                                end
                                task.wait(1)
                            else
                                Remote("WinterEmpressAction", "ThrowCancel")
                            end
                        end
                    end
                end
            end
        end)
    end)()

    local function Step()
        local hrp, char = GetHRP()
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then retreating = false; return end
        if traveling or Retreat(hrp, char, hum) then idleSince = nil; return end
        if (cfg.AutoFeed or cfg.AutoBench or cfg.AutoDropFull) and BagFull() and os.clock() - lastDeposit > 20 then
            Deposit()
            return
        end
        local jobs = {}
        local function job(on, fn)
            if on then
                local d = cfg.BasePriority and fn(hrp, char, true)
                jobs[#jobs + 1] = { fn = fn, d = type(d) == "number" and d or math.huge, order = #jobs }
            end
        end
        job(cfg.AutoAttack, Attack)
        job(cfg.AutoDrag, DragJob)
        job(cfg.AutoChest, Chest)
        job(Collecting(), Pickup)
        job(cfg.AutoChop, Chop)
        table.sort(jobs, function(a, b)
            if a.d ~= b.d then return a.d < b.d end
            return a.order < b.order
        end)
        for _, j in ipairs(jobs) do
            if j.fn(hrp, char) then idleSince = nil; return end
        end
        -- nothing to do for a few seconds: head home
        if not Farming() then ClearPlatform(); return end
        idleSince = idleSince or os.clock()
        if cfg.IdleReturn and cfg.FarmTeleport and os.clock() - idleSince > 3 then
            local pos = Base()
            if pos then GoNear(pos, 0, false) end
        end
    end

    -- silent aim: redirect your own shots at the nearest creature
    local aimPart = nil
    local mageRemote = ReplicatedStorage:FindFirstChild("MageAttack")
    local bowRemote = ReplicatedStorage:FindFirstChild("BowAttack")
    local funeralRemote = ReplicatedStorage:FindFirstChild("FuneralAttack")
    local function Redirect(self, method, ...)
        local part = aimPart
        if not Alive or not cfg.SilentAim or not part or method ~= "FireServer" then return nil end
        local action, origin = ...
        if not ((self == mageRemote and action == "Attack") or (self == bowRemote and action == "Release")
            or (self == funeralRemote and action == "Shoot")) then
            return nil
        end
        if typeof(origin) ~= "Vector3" then return nil end
        local args = table.pack(...)
        args[3] = AimDirection(part, origin, self == bowRemote)
        return args
    end
    ENV.KissoRedirect = Redirect
    if hookmetamethod and getnamecallmethod and not ENV.KissoHooked then
        ENV.KissoHooked = true
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local fn = ENV.KissoRedirect
            if fn then
                local args = fn(self, getnamecallmethod(), ...)
                if args then return old(self, table.unpack(args, 1, args.n)) end
            end
            return old(self, ...)
        end)
    end

    task.spawn(function()
        while Alive do
            aimPart = nil
            local hrp = GetHRP()
            if cfg.SilentAim and hrp then
                local best = RANGED_REACH
                for _, m in ipairs(Mobs()) do
                    local part = m:FindFirstChild("HumanoidRootPart") or GetPart(m)
                    if part and (part.Position - hrp.Position).Magnitude < best then
                        aimPart, best = part, (part.Position - hrp.Position).Magnitude
                    end
                end
            end
            task.wait(0.1)
        end
    end)

    task.spawn(function()
        local lastWarn = 0
        while Alive do
            if Farming() or cfg.LowHPRetreat or retreating then
                local ok, err = pcall(Step)
                if not ok and os.clock() - lastWarn > 3 then
                    lastWarn = os.clock()
                    warn("[KissoForest] farm error: " .. tostring(err))
                end
            elseif not traveling then
                ClearPlatform()
            end
            task.wait(0.15)
        end
        ClearPlatform()
    end)

    -- instant open: zero the hold time on proximity prompts, restore it when off
    local held = {}
    local function Instant(prompt)
        if cfg.InstantOpen and prompt:IsA("ProximityPrompt") and prompt.HoldDuration > 0 then
            held[prompt] = prompt.HoldDuration
            prompt.HoldDuration = 0
        end
    end
    local function RestorePrompts()
        for prompt, duration in pairs(held) do
            if prompt.Parent then prompt.HoldDuration = duration end
        end
        table.clear(held)
    end
    Connect(game:GetService("ProximityPromptService").PromptShown, Instant)
    task.spawn(function()
        local on = false
        while Alive do
            if cfg.InstantOpen ~= on then
                on = cfg.InstantOpen
                if on then
                    for _, d in ipairs(Workspace:GetDescendants()) do Instant(d) end
                else
                    RestorePrompts()
                end
            end
            task.wait(0.3)
        end
        RestorePrompts()
    end)

    GoBaseAction = GoBase

    local function Page(name, order)
        local T = AddTab(name, "", order)
        local P = {}
        function P.Section(text) T:Section(text) end
        function P.Bind(text, desc, key)
            T:Toggle(text, desc, function() return cfg[key] end,
                function(v) cfg[key] = v; Changed(); RefreshControls() end)
        end
        function P.Slide(text, min, max, step, suffix, key)
            T:Slider(text, min, max, step, suffix, function() return cfg[key] end,
                function(v) cfg[key] = v; Changed() end)
        end
        function P.Text(text, hint, key)
            T:TextBox(text, hint, function() return cfg[key] end, function(v) cfg[key] = v; Changed() end)
        end
        function P.Button(text, fn) T:Button(text, fn) end
        function P.Choice(text, options, key)
            T:Dropdown(text, options, function() return cfg[key] end, function(v) cfg[key] = v; Changed() end)
        end
        return P
    end

    local C = Page("Combat", 1)
    C.Section("Attack")
    C.Bind("Auto attack mobs", "Uses the enabled creature types", "AutoAttack")
    C.Bind("Auto M1", "Keeps using your held weapon", "AutoM1")
    C.Bind("Silent aim", "Staff, bow and revolver shots seek creatures", "SilentAim")
    C.Section("Weapon")
    C.Text("Weapon name", "blank = any weapon", "WeaponName")
    C.Slide("Ranged distance", 10, 55, 1, " studs", "RangedDistance")
    C.Slide("Attack delay", 0.2, 2, 0.05, " s", "SwingDelay")
    C.Slide("Bow charge time", 0.1, 2, 0.05, " s", "BowCharge")
    C.Section("Movement")
    C.Bind("Dynamic combat", "Strafes and backs away from crowds", "DynamicCombat")
    C.Slide("Keep away from mobs", 6, 30, 1, " studs", "SafeDistance")
    C.Section("Winter Empress class")
    C.Bind("Auto Empress skills", "Glacier throw, or Frost Gate when transformed", "AutoEmpress")
    C.Bind("Auto transform", "Uses the mode skill when ready", "AutoTransform")
    C.Section("Survival")
    C.Bind("Retreat on low HP", "Floats above camp until recovered", "LowHPRetreat")
    C.Slide("Retreat below HP", 10, 90, 5, "%", "RetreatHP")
    C.Slide("Resume at HP", 20, 100, 5, "%", "ResumeHP")
    C.Slide("Float height", 10, 150, 5, " studs", "FloatHeight")

    local G = Page("Collect", 2)
    G.Section("Gather")
    G.Bind("Auto chop trees", "Uses the axe", "AutoChop")
    G.Bind("Auto open chests", "Moves to chests and opens them", "AutoChest")
    G.Bind("Instant open", "No hold time on prompts", "InstantOpen")
    G.Section("Pick up")
    G.Bind("Wood", "Wood and logs", "AutoWood")
    G.Bind("Scrap", "Scrap piles and items", "AutoScrap")
    G.Bind("Equipment", "Weapons, tools and armor", "AutoGear")
    G.Bind("Food", "Carrots, berries, meat", "AutoFood")
    G.Bind("Other items", "Everything else", "AutoDrops")
    G.Section("Eating")
    G.Bind("Auto eat", "Uses food from your hotbar or backpack", "AutoEat")
    G.Slide("Eat when hunger below", 10, 95, 5, "", "EatBelow")
    G.Slide("Or every (no hunger value)", 10, 180, 5, " s", "EatEvery")
    G.Section("Exclusions")
    G.Bind("No base collect", "Ignore items near camp", "NoBaseCollect")
    G.Slide("No-collect radius", 10, 150, 5, " studs", "BaseSkipRadius")

    local M = Page("Camp", 3)
    M.Section("Actions")
    M.Button("Teleport to base", GoBase)
    M.Button("Feed campfire", function() Trip(function() Feed("Campfire", true) end) end)
    M.Button("Add to workbench", function() Trip(function() Feed("Shredder", true) end) end)
    M.Section("Drag items to camp")
    M.Bind("Auto drag", "Carries selected items one at a time", "AutoDrag")
    M.Choice("Drop at", { "Base", "Campfire", "Workbench" }, "DragTo")
    M.Bind("Drag wood", "Wood and logs", "DragWood")
    M.Bind("Drag scrap", "Scrap piles and items", "DragScrap")
    M.Bind("Drag food", "Carrots, berries, meat", "DragFood")
    M.Bind("Drag equipment", "Weapons and armor", "DragGear")
    M.Bind("Drag other", "Everything else", "DragOther")
    M.Slide("Drop height", 1, 20, 1, " studs", "DropHeight")
    M.Slide("Drop interval", 0.2, 5, 0.1, " s", "DragInterval")
    M.Section("When the bag is full")
    M.Bind("Feed campfire", "Feeds everything it accepts", "AutoFeed")
    M.Bind("Add to workbench", "Deposits at the shredder", "AutoBench")
    M.Bind("Drop items", "Drops them at camp", "AutoDropFull")
    M.Text("Drop only these", "blank = all but crafting materials", "DropNames")

    local R = Page("Farm Settings", 4)
    R.Section("Movement")
    R.Bind("Move to targets", "Off = only act on what is in reach", "FarmTeleport")
    R.Bind("Teleport mode", "Jump to targets instead of tweening", "TeleportMode")
    R.Slide("Tween speed", 16, 300, 2, " studs/s", "TweenSpeed")
    R.Bind("Return to base when idle", "After 3 s with nothing to do", "IdleReturn")
    R.Section("Area and priority")
    R.Slide("Farm range from base", 20, 3000, 10, " studs", "FarmRange")
    R.Bind("Closest to base first", "Targets and items nearest camp", "BasePriority")
    R.Bind("Stay inside fog barrier", "Off = farm the whole range", "FogGuard")
end)()

-- ═══ TELEPORT ═══
;(function()
    local lastSeen = {}
    local function PositionOf(inst)
        if not inst or not inst.Parent then return nil end
        if inst:IsA("Attachment") then return inst.WorldPosition end
        if inst:IsA("BasePart") then return inst.Position end
        local part = inst:FindFirstChild("HumanoidRootPart") or inst:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position
    end

    local function PlayerPosition(p)
        local pos = PositionOf(p.Character) or PositionOf(Workspace:FindFirstChild(p.Name))
        if pos then lastSeen[p] = pos end
        return pos or lastSeen[p]
    end

    local function Entry(out, name, inst, fixed, player)
        local hrp = GetHRP()
        local pos = player and PlayerPosition(player) or fixed or PositionOf(inst)
        out[#out + 1] = { name = name, inst = inst, fixed = fixed, player = player,
                          dist = (pos and hrp) and (pos - hrp.Position).Magnitude or nil }
    end

    local function Sorted(out)
        table.sort(out, function(a, b) return (a.dist or math.huge) < (b.dist or math.huge) end)
        return out
    end

    local function FromCategories(ids)
        local out = {}
        for _, id in ipairs(ids) do
            for _, inst in ipairs(ResolveEntities(CategoryById[id])) do
                if PositionOf(inst) then Entry(out, GetDisplayName(inst), inst) end
            end
        end
        return Sorted(out)
    end

    local function Go(entry)
        local hrp, char = GetHRP()
        if not hrp then return end
        local pos
        if entry.player then pos = PlayerPosition(entry.player)
        else pos = PositionOf(entry.inst) or entry.fixed end
        if not pos then
            Toast("Teleport", entry.name .. " is not loaded by the game yet", Theme.danger, true); return
        end
        pcall(function() LocalPlayer:RequestStreamAroundAsync(pos) end)
        if entry.player then pos = PlayerPosition(entry.player) or pos end
        if not hrp.Parent then return end
        lastTPCFrame = hrp.CFrame
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { char, entry.inst }
        local dest = pos + Vector3.new(4, 0, 0)
        local r = Workspace:Raycast(dest + Vector3.new(0, 25, 0), Vector3.new(0, -80, 0), params)
        hrp.CFrame = CFrame.new(dest.X, r and (r.Position.Y + 3.5) or (pos.Y + 4), dest.Z)
        hrp.AssemblyLinearVelocity = Vector3.zero
        Toast("Teleported", entry.name .. "  ·  Back returns you", Theme.accent, true)
    end

    local function Camp()
        local out = {}
        local forest = GetContainer({ "Forest99" })
        local fire = forest and forest:FindFirstChild("FeedCampfire", true)
        local bench = forest and forest:FindFirstChild("FeedShredder", true)
        local base = GetContainer(CategoryById.Base.path)
        if base then Entry(out, "Base", base) end
        Entry(out, "Campfire", fire and fire.Parent, Vector3.new(0, 0.71, 0))
        Entry(out, "Workbench", bench and bench.Parent, Vector3.new(-3.385, 1.525, -20.028))
        return out
    end

    local SPECIAL = {
        { "Crystal Mountain Portal", { "Forest99", "Mountains", "09_CrystalMountainPortal", "QueueAura" } },
        { "Void Boss Arena", { "Forest99", "VoidLandmarks", "Void_Boss_Arena" } },
        { "Goblin Champion Arena", { "Forest99", "DeadlandLandmarks", "GoblinChampionArena_200_001", "ChampionSummonPoint" } },
        { "Earth Golem", { "ArenaBosses", "EarthGolem" } },
    }
    local known = {}
    local function Special()
        local out = {}
        for _, s in ipairs(SPECIAL) do
            local inst = GetContainer(s[2])
            local pos = PositionOf(inst)
            if pos then known[s[1]] = pos end
            Entry(out, s[1], inst, known[s[1]])
        end
        return out
    end

    local function PlayerList()
        local out = {}
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer then
                local name = p.DisplayName == p.Name and p.Name or (p.DisplayName .. " (@" .. p.Name .. ")")
                Entry(out, name, p.Character, nil, p)
            end
        end
        return Sorted(out)
    end

    -- remember where players were last seen, for when they stream out
    task.spawn(function()
        while Alive do
            for _, p in ipairs(Players:GetPlayers()) do pcall(PlayerPosition, p) end
            task.wait(1)
        end
    end)

    local creatures = {}
    for _, cat in ipairs(Categories) do
        if cat.group == "Creatures" then creatures[#creatures + 1] = cat.id end
    end

    local T = AddTab("Teleport", "", 5)
    T:Section("Quick")
    T:Button("Back to previous spot", TeleportBack)
    T:Section("Destinations")
    T:Picker("Camp", Camp, Go)
    T:Picker("Players", PlayerList, Go)
    T:Picker("Special places", Special, Go)
    T:Picker("Structures", function()
        return FromCategories({ "CraftedBuildings", "Buildings", "EarthGolemSpots", "SanctuaryZones", "VoidSpawners" })
    end, Go)
    T:Picker("Chests", function() return FromCategories({ "Chests" }) end, Go)
    T:Picker("Items", function() return FromCategories({ "LooseItems", "WoodDrops", "ScrapPiles", "WildCarrots" }) end, Go)
    T:Picker("Creatures", function() return FromCategories(creatures) end, Go)
    T:Picker("NPCs", function() return FromCategories({ "Refuge", "SpecialNPC" }) end, Go)

    T:Section("Search anything")
    local filter, found = "", {}
    T:TextBox("Name", "at least 2 letters", function() return filter end, function(v)
        filter, found = v:lower(), {}
        if #filter < 2 then return end
        for _, d in ipairs(Workspace:GetDescendants()) do
            if (d:IsA("Model") or d:IsA("BasePart")) and d.Name:lower():find(filter, 1, true) and PositionOf(d) then
                Entry(found, d.Name, d)
                if #found >= 200 then break end
            end
        end
        Sorted(found)
        Toast("Search", #found .. " match(es), open Results", Theme.accent, true)
    end)
    T:Picker("Results", function() return found end, Go)
end)()

for order, text in pairs({ [0] = "FARM", [10] = "ESP", [29] = "OTHER" }) do
    New("TextLabel", {
        LayoutOrder = order, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left, Text = "   " .. text, Parent = Sidebar,
    })
end
SelectTab("Combat")

-- ═══ window behaviour ═══
local function ToggleMenu(state)
    if state == nil then state = not Window.Visible end
    Window.Visible = state
end

Connect(MinBtn.MouseButton1Click, function() ToggleMenu(false) end)
local closeArmed = false
Connect(CloseBtn.MouseButton1Click, function()
    if not closeArmed then
        closeArmed = true
        CloseBtn.Text = "?"
        Toast("Close?", "Click ✕ again to unload everything", Theme.danger, true)
        task.delay(2.5, function() closeArmed = false; if CloseBtn.Parent then CloseBtn.Text = "✕" end end)
        return
    end
    if ENV[INSTANCE_KEY] then ENV[INSTANCE_KEY].Destroy() end
end)

local MenuBtn = New("TextButton", {
    Name = "MenuButton", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0),
    Size = UDim2.fromOffset(42, 42), BackgroundColor3 = Theme.bg, AutoButtonColor = false,
    Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = Theme.accent, Text = "K", BorderSizePixel = 0,
    ZIndex = 6, Parent = UIRoot,
})
Corner(MenuBtn, 21)
Stroke(MenuBtn, Theme.accent, 1.5, 0.25)
MakeDraggable(MenuBtn, MenuBtn, function() ToggleMenu() end)

-- ═══ QUICK ACCESS PANEL ═══
local Quick = New("Frame", {
    Name = "Quick", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 40),
    Size = UDim2.new(0, 214, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.bg,
    BackgroundTransparency = 0.06, BorderSizePixel = 0, ZIndex = 4, Parent = UIRoot,
})
Corner(Quick, 10)
Stroke(Quick, Theme.stroke, 1, 0.25)
New("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
                   PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = Quick })
New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = Quick })

local QHeader = New("Frame", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Parent = Quick })
local QTitle = New("TextLabel", {
    BackgroundTransparency = 1, Size = UDim2.new(1, -28, 1, 0), Font = Enum.Font.GothamBlack, TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.new(1, 1, 1), Text = "QUICK ACCESS", Parent = QHeader,
})
New("UIGradient", { Color = ColorSequence.new(Theme.accent, Theme.accent2), Parent = QTitle })
local QCollapse = New("TextButton", {
    AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(22, 22),
    BackgroundColor3 = Theme.elem, AutoButtonColor = false, Font = Enum.Font.GothamBold, TextSize = 13,
    TextColor3 = Theme.sub, Text = "–", BorderSizePixel = 0, Parent = QHeader,
})
Corner(QCollapse, 6)
MakeDraggable(Quick, QTitle)

do
    local homes = { [HUD] = HUD.Position, [Window] = Window.Position, [MenuBtn] = MenuBtn.Position, [Quick] = Quick.Position }
    ResetUIPositions = function()
        for frame, pos in pairs(homes) do frame.Position = pos end
    end
end

local QBody = New("Frame", {
    LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
    BackgroundTransparency = 1, Parent = Quick,
})
New("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = QBody })

local qOrder = 0
local function QSection(text)
    qOrder = qOrder + 1
    New("TextLabel", {
        LayoutOrder = qOrder, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
        TextSize = 10, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left,
        Text = string.upper(text), Parent = QBody,
    })
end
local function QGrid()
    qOrder = qOrder + 1
    local g = New("Frame", {
        LayoutOrder = qOrder, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1, Parent = QBody,
    })
    New("UIGridLayout", {
        CellSize = UDim2.new(0.5, -3, 0, 28), CellPadding = UDim2.fromOffset(6, 6),
        SortOrder = Enum.SortOrder.LayoutOrder, Parent = g,
    })
    return g
end
local function Pill(parent, text, get, set)
    local b = New("TextButton", {
        BackgroundColor3 = Theme.elem, AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 11,
        TextColor3 = Theme.sub, Text = text, BorderSizePixel = 0, TextTruncate = Enum.TextTruncate.AtEnd, Parent = parent,
    })
    Corner(b, 7)
    local st = Stroke(b, Theme.stroke, 1, 0.5)
    local function render()
        local on = get()
        Tween(b, 0.12, { BackgroundColor3 = on and Theme.onFill or Theme.elem, TextColor3 = on and Theme.text or Theme.sub })
        st.Color = on and Theme.accent or Theme.stroke
    end
    Connect(b.MouseButton1Click, function() set(not get()); render() end)
    render()
    RefreshFns[#RefreshFns + 1] = render
    return b
end
local function ActionPill(parent, text, fn)
    local b = New("TextButton", {
        BackgroundColor3 = Theme.elem, AutoButtonColor = false, Font = Enum.Font.GothamMedium, TextSize = 11,
        TextColor3 = Theme.text, Text = text, BorderSizePixel = 0, TextTruncate = Enum.TextTruncate.AtEnd, Parent = parent,
    })
    Corner(b, 7)
    Stroke(b, Theme.stroke, 1, 0.5)
    Connect(b.MouseEnter, function() Tween(b, 0.1, { BackgroundColor3 = Theme.elemHover }) end)
    Connect(b.MouseLeave, function() Tween(b, 0.1, { BackgroundColor3 = Theme.elem }) end)
    Connect(b.MouseButton1Click, fn)
    return b
end

QSection("ESP")
do
    local g = QGrid()
    Pill(g, "ESP", function() return cfg.Enabled end, function(v) cfg.Enabled = v; Changed(true); RefreshControls() end)
    for _, grp in ipairs(Groups) do
        Pill(g, grp, function() return GroupAny(grp) end, function(v) SetGroup(grp, v) end)
    end
end
QSection("Misc")
do
    local g = QGrid()
    Pill(g, "Speed", function() return cfg.WalkSpeedOn end,
        function(v) cfg.WalkSpeedOn = v; if not v then ApplyWalkSpeed(false) end; Changed(); RefreshControls() end)
    Pill(g, "Bright", function() return cfg.FullbrightOn end,
        function(v) cfg.FullbrightOn = v; if not v then ApplyFullbright(false) end; Changed(); RefreshControls() end)
    Pill(g, "No Fog", function() return cfg.NoFogOn end,
        function(v) cfg.NoFogOn = v; if not v then ApplyNoFog(false) end; Changed(); RefreshControls() end)
    Pill(g, "No Tex", function() return cfg.RemoveTexOn end,
        function(v) cfg.RemoveTexOn = v; ApplyTextures(v); Changed(); RefreshControls() end)
end
QSection("Farm")
do
    local g = QGrid()
    for _, it in ipairs({ { "Attack", "AutoAttack" }, { "Chop", "AutoChop" },
                          { "Wood", "AutoWood" }, { "Scrap", "AutoScrap" },
                          { "Gear", "AutoGear" }, { "Food", "AutoFood" },
                          { "Other", "AutoDrops" } }) do
        Pill(g, it[1], function() return cfg[it[2]] end, function(v) cfg[it[2]] = v; RefreshControls() end)
    end
end
QSection("Navigate")
do
    qOrder = qOrder + 1
    local navPill = New("TextButton", {
        LayoutOrder = qOrder, Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = Theme.elem, AutoButtonColor = false,
        Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = Theme.text, Text = "Nav: Off",
        TextTruncate = Enum.TextTruncate.AtEnd, BorderSizePixel = 0, Parent = QBody,
    })
    Corner(navPill, 7)
    Stroke(navPill, Theme.stroke, 1, 0.5)
    Connect(navPill.MouseEnter, function() Tween(navPill, 0.1, { BackgroundColor3 = Theme.elemHover }) end)
    Connect(navPill.MouseLeave, function() Tween(navPill, 0.1, { BackgroundColor3 = Theme.elem }) end)
    Connect(navPill.MouseButton1Click, function() CycleNav(); RefreshControls(); Changed() end)
    NavPillText = navPill

    qOrder = qOrder + 1
    NavLine = New("TextLabel", {
        LayoutOrder = qOrder, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1, Font = Enum.Font.Gotham,
        TextSize = 10, TextColor3 = Theme.sub, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Parent = QBody,
    })
    local g = QGrid()
    ActionPill(g, "Teleport", TeleportToNav)
    ActionPill(g, "Back", TeleportBack)
    ActionPill(g, "Base", function() if GoBaseAction then GoBaseAction() end end)
end

ApplyQuickCollapse = function()
    QBody.Visible = not cfg.QuickCollapsed
    QCollapse.Text = cfg.QuickCollapsed and "+" or "–"
end
Connect(QCollapse.MouseButton1Click, function()
    cfg.QuickCollapsed = not cfg.QuickCollapsed
    ApplyQuickCollapse()
    Changed()
end)
ApplyQuickCollapse()

-- ═══ NAVIGATOR ARROW (screen edge) ═══
local NavGui = New("Frame", {
    Name = "NavArrow", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(110, 52),
    BackgroundTransparency = 1, Visible = false, ZIndex = 3, Parent = UIRoot,
})
local NavArrow = New("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(32, 32),
    BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 28, TextColor3 = Theme.accent,
    TextStrokeTransparency = 0.5, Text = "▲", Parent = NavGui,
})
local NavText = New("TextLabel", {
    AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Theme.text,
    TextStrokeTransparency = 0.4, Text = "", Parent = NavGui,
})

Connect(RunService.RenderStepped, function()
    local e = NavNearest
    local cam = Workspace.CurrentCamera
    if not (cfg.Enabled and cfg.NavTarget ~= "Off" and e and e.part and e.part.Parent and cam) then
        NavGui.Visible = false
        return
    end
    local vp = cam.ViewportSize
    local p = cam:WorldToViewportPoint(e.part.Position)
    local margin = 56
    local onScreen = p.Z > 0 and p.X >= margin and p.X <= vp.X - margin and p.Y >= margin and p.Y <= vp.Y - margin
    if onScreen then
        NavGui.Visible = false   -- the label itself is already visible
        return
    end
    local center = vp / 2
    local screen = Vector2.new(p.X, p.Y)
    if p.Z < 0 then screen = center - (screen - center) end   -- target is behind us: mirror
    local dir = screen - center
    if dir.Magnitude < 1 then dir = Vector2.new(0, -1) end
    local unit = dir.Unit
    local rx, ry = vp.X / 2 - 70, vp.Y / 2 - 70
    local scale = math.min(rx / math.max(math.abs(unit.X), 1e-3), ry / math.max(math.abs(unit.Y), 1e-3))
    local pos = center + unit * scale
    NavGui.Position = UDim2.fromOffset(pos.X, pos.Y)
    NavArrow.Rotation = math.deg(math.atan2(unit.Y, unit.X)) + 90
    NavArrow.TextColor3 = e.color
    NavText.Text = string.format("%s · %dm", e.displayName, math.floor(e.dist + 0.5))
    NavGui.Visible = true
end)

-- ═══ HOTKEYS ═══
Connect(UserInputService.InputBegan, function(input, gp)
    if ListeningKeybind then
        if input.UserInputType == Enum.UserInputType.Keyboard then
            if input.KeyCode ~= Enum.KeyCode.Escape then ListeningKeybind.apply(input.KeyCode.Name) end
            ListeningKeybind.finish()
            ListeningKeybind = nil
        end
        return
    end
    if gp or UserInputService:GetFocusedTextBox() then return end
    if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
    local n = input.KeyCode.Name
    if n == cfg.MenuKey then
        ToggleMenu()
    elseif n == cfg.MasterKey then
        cfg.Enabled = not cfg.Enabled
        RefreshControls(); Changed(true)
        Toast("ESP " .. (cfg.Enabled and "enabled" or "disabled"), "Hotkey: " .. cfg.MasterKey,
            cfg.Enabled and Theme.good or Theme.danger)
    end
end)

-- ═══════════════════════════════════════════════════════════════
-- 9. LOOPS + UNLOAD
-- ═══════════════════════════════════════════════════════════════
local function Loop(interval, fn, label)
    task.spawn(function()
        local lastWarn = 0
        while Alive do
            local ok, err = pcall(fn)
            if not ok and os.clock() - lastWarn > 3 then
                lastWarn = os.clock()
                warn("[KissoForest] " .. label .. " error: " .. tostring(err))
            end
            local w = interval
            if type(w) == "function" then w = w() end
            task.wait(w)
        end
    end)
end

local function UpdateQuickVisibility()
    Quick.Visible = cfg.QuickPanel and cfg.FloatingUI
end

Loop(function() return cfg.RefreshRate end, Scan, "scan")
Loop(0.1, UpdateEntries, "update")
Loop(0.25, function() UpdateHUD(); UpdateQuickVisibility() end, "hud")
local function HoldEnvironment()
    if not Alive then return end
    if cfg.FullbrightOn then ApplyFullbright(true) end
    if cfg.NoFogOn then ApplyNoFog(true) end
end
RunService:BindToRenderStep("KissoForest_Env", Enum.RenderPriority.Last.Value, HoldEnvironment)
Connect(Lighting.Changed, HoldEnvironment)

-- glass floating panels and optional background blur
;(function()
    for _, frame in ipairs({ Quick, HUD, MenuBtn }) do
        frame.BackgroundTransparency = 0.22
        local edge = frame:FindFirstChildOfClass("UIStroke")
        if edge then edge.Color, edge.Transparency = Color3.new(1, 1, 1), 0.72 end
    end
    local Lighting = game:GetService("Lighting")
    local stale = Lighting:FindFirstChild("KissoBlur")
    if stale then stale:Destroy() end
    local blur = New("BlurEffect", { Name = "KissoBlur", Size = 16, Enabled = false, Parent = Lighting })
    task.spawn(function()
        while Alive do
            blur.Enabled = cfg.Blur and Window.Visible
            task.wait(0.15)
        end
        blur:Destroy()
    end)
end)()

local function Unload()
    if not Alive then return end
    Alive = false
    pcall(function() RunService:UnbindFromRenderStep("KissoForest_Env") end)
    RestoreMisc(true)   -- put the world and the character back exactly as they were
    for _, c in ipairs(Connections) do pcall(function() c:Disconnect() end) end
    local keys = {}
    for inst in pairs(Tracked) do keys[#keys + 1] = inst end
    for _, inst in ipairs(keys) do RemoveEntry(inst) end
    pcall(function() UIRoot:Destroy() end)
    pcall(function() WorldFolder:Destroy() end)
    if ENV[INSTANCE_KEY] and ENV[INSTANCE_KEY].Token == Unload then ENV[INSTANCE_KEY] = nil end
end

ENV[INSTANCE_KEY] = { Destroy = Unload, Token = Unload, Version = VERSION }

-- apply saved Misc state once everything is built
if cfg.RemoveTexOn then ApplyTextures(true) end

RequestScan()
Toast("KissoForest loaded", "Menu: " .. cfg.MenuKey .. "  ·  ESP: " .. cfg.MasterKey, Theme.accent, true)
