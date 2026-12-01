--[[
    KamiBuild - Grounded 2 (UE4SS Lua)
    Chests further away supply building, crafting and stations: x2 to x16 or infinite, set from the
    KamiHub menu (or config.ini). Nothing in the game files is replaced: the mod changes the storage radius
    of your character's ProximityInventoryComponent and puts the game's value back when turned off.
    Also: F9 builds the unfinished blueprints around you, and an experimental
    "build anywhere".
--]]

-- Loops run on the game thread. A LoopAsync thread runs this mod's Lua at the same time as the game
-- thread runs its callbacks (new objects, hooks), which can corrupt the mod's Lua state and crash the game.
local LoopAsync = function(ms, fn)
    if LoopInGameThreadWithDelay then return LoopInGameThreadWithDelay(ms, function() fn() end) end
    return _G.LoopAsync(ms, fn)
end


local VERSION = "1.0.0"
local VERBOSE = false
local INFINITE = 100000 -- cm (1 km)

local function log(fmt, ...)
    print(string.format("[KamiBuild] " .. fmt .. "\n", ...))
end

local MOD_DIR
do
    local ok, src = pcall(function() return debug.getinfo(1, "S").source end)
    if ok and src then MOD_DIR = src:gsub("^@", ""):match("^(.*[\\/])Scripts[\\/][^\\/]*$") end
    MOD_DIR = MOD_DIR or "ue4ss\\Mods\\KamiBuild\\"
end
local CONFIG_FILE = MOD_DIR .. "config.ini"

local DEFAULTS = { Enabled = true, Range = "8", OneSwing = true, SwingRadius = "35", Anywhere = false }
do
    local chunk = loadfile(MOD_DIR .. "menu.lua", "t", {})
    local ok, def = pcall(chunk or error)
    if ok and type(def) == "table" then
        for _, item in ipairs(def.items) do if item.key then DEFAULTS[item.key] = item.default end end
    end
end

local Config, lastText = {}, nil
local function readConfig()
    local f = io.open(CONFIG_FILE, "r")
    if not f then return false end
    local text = f:read("a")
    f:close()
    if text == lastText then return true end
    lastText = text
    for k, v in pairs(DEFAULTS) do Config[k] = v end
    for line in text:gmatch("[^\r\n]+") do
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
        if k and DEFAULTS[k] ~= nil and not line:match("^%s*;") then
            if type(DEFAULTS[k]) == "boolean" then Config[k] = (v == "true" or v == "1") else Config[k] = v end
        end
    end
    log("settings loaded")
    return true
end
if not readConfig() then
    local f = io.open(CONFIG_FILE, "w")
    if f then
        f:write("; KamiBuild settings - change them in the KamiHub menu or here\n")
        f:write("Enabled = true\nRange = " .. DEFAULTS.Range .. "\n")
        f:close()
    end
    readConfig()
end

local function valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function addr(o)
    local ok, a = pcall(function() return o:GetAddress() end)
    return ok and tostring(a) or nil
end

local Track = {}
local function same(a, b) return math.abs(a - b) < 0.01 end
local function apply(obj, prop, want)
    if not valid(obj) then return end
    local key = (addr(obj) or "?") .. "." .. prop
    local ok, cur = pcall(function() return obj[prop] end)
    if not ok or type(cur) ~= "number" then return end
    local t = Track[key]
    if t and not same(cur, t.written) then t.game = cur
    elseif not t then t = { game = cur } end
    local target = want(t.game)
    if target == nil then
        if Track[key] then
            if not same(cur, t.game) then pcall(function() obj[prop] = t.game end) end
            Track[key] = nil
        end
        return
    end
    t.written = target
    Track[key] = t
    if not same(cur, target) then
        pcall(function() obj[prop] = target end)
        if VERBOSE then log("%s %.0f -> %.0f", prop, t.game, target) end
    end
end

local function scale(game)
    if not Config.Enabled or Config.Range == "1" then return nil end
    if Config.Range == "inf" then return math.max(game, INFINITE) end
    local m = tonumber(Config.Range)
    if not m then return nil end
    return game * m
end

local Reported = {}
local function report(name, obj, props)
    local key = addr(obj)
    if not key or Reported[key] then return end
    Reported[key] = true
    local parts = {}
    for _, p in ipairs(props) do
        local ok, v = pcall(function() return obj[p] end)
        if ok and type(v) == "number" then parts[#parts + 1] = string.format("%s=%.0f", p, v) end
    end
    log("game values (%s): %s", name, table.concat(parts, " "))
end

local RADII = { "StorageRadius", "TypeRestrictedStorageRadius" }
local S = { pc = nil, pawn = nil }

local function tick()
    readConfig()
    S.pc, S.pawn = nil, nil
    for _, pc in ipairs(FindAllOf("PlayerController") or {}) do
        local ok, isLocal = pcall(function() return pc:IsLocalController() end)
        if ok and isLocal then
            S.pc, S.pawn = pc, pc.Pawn
            local okP, prox = pcall(function() return S.pawn.ProximityInventoryComponent end)
            if okP and valid(prox) then
                report("chest range", prox, RADII)
                for _, p in ipairs(RADII) do apply(prox, p, scale) end
            end
        end
    end
end

---------------------------------------------------------------------------
-- One swing: holding Interact on one unfinished building does the same on the unfinished buildings
-- around it (the game's own action, ServerHandleHoldInteractActor, so materials are taken as usual)
---------------------------------------------------------------------------
local UNDER_CONSTRUCTION = 4 -- EBuildingState
local Swing = { queue = {}, forwarding = false, lastAt = -100, loops = 0 }

local function location(a)
    local ok, v = pcall(function() return a:K2_GetActorLocation() end)
    return ok and v or nil
end

local function unfinished(b)
    local ok, st = pcall(function() return b.BuildingState end)
    return ok and st == UNDER_CONSTRUCTION
end

-- F9: every unfinished blueprint around you gets the game's own "hold Interact" action.
-- (An earlier version reacted to your own hold-Interact through a hook on that RPC; calling the same
-- RPC from inside its hook crashed the game, so it is a key now and no hook is used.)
-- Everything happens inside one call, on fresh objects: nothing is kept for later, because a blueprint
-- that gets finished is replaced by the game and an object kept from before can crash it.
local SWING_MAX = 64
local function swingAround()
    if not (Config.Enabled and Config.OneSwing) then return end
    if Swing.loops - Swing.lastAt < 30 then return end -- one press every 3 s at most
    Swing.lastAt = Swing.loops
    tick()
    if not valid(S.pawn) or not valid(S.pc) then return end
    local center = location(S.pawn)
    if not center then return end
    local r2 = ((tonumber(Config.SwingRadius) or 35) * 100) ^ 2
    local list = {}
    for _, b in ipairs(FindAllOf("Building") or {}) do
        if valid(b) and unfinished(b) then
            local at = location(b)
            if at then
                local dx, dy, dz = at.X - center.X, at.Y - center.Y, at.Z - center.Z
                local d = dx * dx + dy * dy + dz * dz
                if d <= r2 then list[#list + 1] = { b = b, d = d } end
            end
        end
    end
    table.sort(list, function(x, y) return x.d < y.d end)
    local done = 0
    for i = 1, math.min(#list, SWING_MAX) do
        local b = list[i].b
        if valid(b) and unfinished(b) and valid(S.pc) then
            if pcall(function() S.pc:ServerHandleHoldInteractActor(b) end) then done = done + 1 end
        end
    end
    log("F9: %d unfinished blueprint(s) within %s m, materials sent to %d", #list, tostring(Config.SwingRadius), done)
end

---------------------------------------------------------------------------
-- Build anywhere (experimental): the piece you are placing is kept marked as valid
---------------------------------------------------------------------------
local BEING_PLACED, BEING_PLACED_INVALID = 2, 3
local Anywhere = { reported = false }

local function keepValid()
    if not (Config.Enabled and Config.Anywhere) or not valid(S.pc) then return end
    local okB, bpc = pcall(function() return S.pc.BuildingPlacementComponent end)
    if not okB or not valid(bpc) then return end
    local okA, pending = pcall(function() return bpc:GetPendingActor() end)
    if not okA or not valid(pending) then return end
    pcall(function()
        if pending.BuildingState == BEING_PLACED_INVALID then pending.BuildingState = BEING_PLACED end
    end)
    pcall(function() pending:SetPlacementValid(true) end)
end

RegisterKeyBind(Key.F9, function()
    ExecuteInGameThread(function()
        local ok, err = pcall(swingAround)
        if not ok then log("F9 error: %s", tostring(err)) end
    end)
end)

local busy, loops = false, 0
LoopAsync(100, function()
    loops = loops + 1
    Swing.loops = loops
    if busy then return false end
    busy = true
    ExecuteInGameThread(function()
        local ok, err = pcall(function()
            if loops % 10 == 0 or not S.pc then tick() end
            keepValid()
        end)
        if not ok then log("error: %s", tostring(err)) end
        busy = false
    end)
    return false
end)

log("v%s loaded - settings %s", VERSION, CONFIG_FILE)
