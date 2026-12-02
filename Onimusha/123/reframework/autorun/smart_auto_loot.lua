-- Smart Auto Loot - Automatic Item Collection
-- Onimusha: Way of the Sword, REFramework Lua autorun. Made on Steam build 24769601.
--
-- Picks up gathering spots, loose items, Hozuki plants and plain treasure chests around the player.
-- No hooks: a few times a second the script reads the game's own gimmick search lists
-- (app.GimmickManager.getSearchListEnable, the look-at and drop-item lists), keeps what is inside the
-- chosen radius and ready to be taken, and takes it through the same calls as the interact button,
-- so item-get messages, events and save flags stay the game's.
--
-- Safety: only gimmicks whose items are all ordinary pickups (equipment, growth material, tribute,
-- medicine-bag material, appearance items) are taken; key items, scrolls, unknown or empty item lists,
-- special chests, event-mode gimmicks and anything during combat (optional) are left alone.

local NAME = "Smart Auto Loot"
local VERSION = "1.0.0"
local CONFIG = "smart_auto_loot.json"
local LOG_TAG = "[SmartAutoLoot] "

local RADIUS_MIN, RADIUS_MAX = 1.0, 50.0
local PRESETS = { 4.0, 8.0, 15.0, 30.0 }
local SCAN_INTERVAL = 0.25   -- seconds between scans
local RETRY_AFTER = 2.0      -- seconds before a refused gimmick is looked at again

local DEFAULTS = { enabled = true, radius = 8.0, gather = true, hozuki = true, chests = true,
                   on_screen = true, pause_in_combat = true }
local cfg = {}
for k, v in pairs(DEFAULTS) do cfg[k] = v end
local function clamp_radius(r)
    if type(r) ~= "number" or r ~= r then return DEFAULTS.radius end
    return math.max(RADIUS_MIN, math.min(RADIUS_MAX, math.floor(r * 2 + 0.5) / 2))
end
do
    local ok, saved = pcall(json.load_file, CONFIG)
    if ok and type(saved) == "table" then
        for k, v in pairs(DEFAULTS) do
            if type(saved[k]) == type(v) then cfg[k] = saved[k] end
        end
    else
        pcall(json.dump_file, CONFIG, cfg)
    end
    cfg.radius = clamp_radius(cfg.radius)
end
local function save_cfg() pcall(json.dump_file, CONFIG, cfg) end

local function get(obj, name)
    if obj == nil then return nil end
    local ok, v = pcall(obj.get_field, obj, name)
    if ok then return v end
    return nil
end
local function call(obj, name, ...)
    if obj == nil then return nil end
    local ok, v = pcall(obj.call, obj, name, ...)
    if ok then return v end
    return nil
end
local function enum(tn, name, fallback)
    local td = sdk.find_type_definition(tn)
    local f = td and td:get_field(name)
    local ok, v = pcall(function() return f:get_data(nil) end)
    if ok and type(v) == "number" then return v end
    return fallback
end

-- Game enums read by name.
local LIST_LOOKAT = enum("app.GimmickDef.SEARCH_TYPE", "GM_LOOKAT", 9)
local LIST_DROP = enum("app.GimmickDef.SEARCH_TYPE", "DROP_ITEM", 23)
local CHEST_IDLE = enum("app.GimmickTreasureBox.STATE", "IDLE", 1)
local ALLOWED = {}
for _, n in ipairs({ "EQUIPABLE", "GROWTH_MATERIAL", "TRIBUTE", "MEDICINE_BAG_MATERIAL", "APPEARANCE_CHANGE" }) do
    local v = enum("app.ItemEnum.CATEGORY_Fixed", n, nil)   -- item data stores the Fixed values
    if v then ALLOWED[v & 0xFFFFFFFF] = true end
end

-- What a gimmick class is, cached per class.
local GATHER, HOZUKI, CHEST, SKIP = 1, 2, 3, 0
local kind_cache = {}
local function kind_of(g)
    local td = g:get_type_definition()
    local n = td and td:get_full_name()
    if n == nil then return SKIP end
    local k = kind_cache[n]
    if k ~= nil then return k end
    if n == "app.Gm002_007" then k = HOZUKI
    elseif n == "app.Gm002_001" then k = CHEST              -- the plain chest; other chest classes are special
    elseif td:is_a("app.GimmickTreasureBox") or n == "app.Gm002_009" then k = SKIP
    elseif td:is_a("app.Gm002") then k = GATHER
    else k = SKIP end
    kind_cache[n] = k
    return k
end

-- Item category, cached per item id.
local item_master = nil
local category_cache = {}
local function category_allowed(id)
    id = id & 0xFFFFFFFF
    local c = category_cache[id]
    if c ~= nil then return c end
    if item_master == nil then
        local ga = sdk.find_type_definition("app.GA")
        local ok, various = pcall(function() return ga:get_method("get_VariousData"):call(nil) end)
        item_master = ok and call(various, "get_ItemData") or nil
        if item_master == nil then return false end
    end
    local data = call(item_master, "getDataByFixedId", id)
    local cat = get(data, "_Category")
    local v = cat and (call(cat, "get_Value") or get(cat, "_Value"))
    if type(v) ~= "number" then return false end      -- not cached: the master may still be loading
    c = ALLOWED[v & 0xFFFFFFFF] == true
    category_cache[id] = c
    return c
end

-- True when every item the gimmick gives is an ordinary pickup.
local function items_ok(g)
    local ctx = call(g, "get_GimmickContext")
    local unique = get(ctx, "Unique")
    local pairs_ = call(unique, "getIdAmountPairItemList")
    if pairs_ == nil then return false end
    local ok, n = pcall(pairs_.get_size, pairs_)
    if not ok or type(n) ~= "number" or n <= 0 then return false end
    for i = 0, n - 1 do
        local e = pairs_:get_element(i)
        local id = get(e, "_ItemID")
        id = type(id) == "number" and id or (id and (call(id, "get_Value") or get(id, "_Value")))
        if type(id) ~= "number" or not category_allowed(id) then return false end
    end
    return true
end

local function position(obj)
    local go = call(obj, "get_GameObject") or obj
    local tf = call(go, "get_Transform")
    return call(tf, "get_Position")
end

local function in_game()
    local gfm = sdk.get_managed_singleton("app.GameFlowManager")
    if call(gfm, "get_IsNormalIngameStable") ~= true then return false end
    if cfg.pause_in_combat then
        local td = sdk.find_type_definition("app.IngameHelper")
        local m = td and td:get_method("get_IsBattle")
        local ok, b = pcall(function() return m:call(nil) end)
        if ok and b == true then return false end
    end
    return true
end

local function player_position()
    local pm = sdk.get_managed_singleton("app.PlayerManager")
    local info = call(pm, "getControllingPlayer")
    return position(call(info, "get_Object"))
end

local function on_screen(p)
    local sp = draw.world_to_screen(p)
    if sp == nil then return false end
    local size = imgui.get_display_size()
    return sp.x >= 0 and sp.y >= 0 and sp.x <= size.x and sp.y <= size.y
end

local refused = {}             -- address -> time of the last refusal
local stats = { gather = 0, hozuki = 0, chests = 0, scans = 0, in_reach = 0 }
local status = "Waiting for the player"

-- Returns true when something was taken (one pickup per scan keeps the game's item flow orderly).
local function try_take(g, kind, now)
    local a = g:get_address()
    local t = refused[a]
    if t and now - t < RETRY_AFTER then return false end
    if get(g, "_IsEnabledItem") ~= true or get(g, "_IsEventMode") == true then return false end
    if call(g, "onGmInteract_CheckOpenPopIcon") ~= true or call(g, "onGmInteract_CheckDisablePopIcon") == true then
        return false
    end
    if kind ~= HOZUKI and not items_ok(g) then refused[a] = now; return false end
    if kind == CHEST then
        local st = get(g, "_State")
        st = type(st) == "number" and st or (st and get(st, "value__"))
        if type(st) ~= "number" or (st & 0xFFFFFFFF) ~= CHEST_IDLE or call(g, "checkEnableGetIAlltem") ~= true then
            refused[a] = now
            return false
        end
        if not pcall(g.call, g, "onInteract") then refused[a] = now; return false end
        stats.chests = stats.chests + 1
    else
        if not pcall(g.call, g, "onGmInteract_Success", nil) then refused[a] = now; return false end
        if kind == HOZUKI then stats.hozuki = stats.hozuki + 1 else stats.gather = stats.gather + 1 end
    end
    refused[a] = now
    return true
end

local function scan(now)
    if not in_game() then status = "Paused (loading, menu or combat)"; return end
    local pp = player_position()
    local gm = sdk.get_managed_singleton("app.GimmickManager")
    if pp == nil or gm == nil then status = "Waiting for the player"; return end
    local r2 = cfg.radius * cfg.radius
    local seen, reach, taken = {}, 0, false
    for _, list_id in ipairs({ LIST_LOOKAT, LIST_DROP }) do
        local list = call(gm, "getSearchListEnable", list_id)
        local arr, count = get(list, "_Array"), get(list, "_Count") or 0
        for i = 0, count - 1 do
            local g = arr and arr:call("GetValue", i)
            if g ~= nil then
                local a = g:get_address()
                if not seen[a] then
                    seen[a] = true
                    local kind = kind_of(g)
                    local wanted = (kind == GATHER and cfg.gather) or (kind == HOZUKI and cfg.hozuki)
                        or (kind == CHEST and cfg.chests)
                    if wanted then
                        local p = position(g)
                        if p then
                            local dx, dy, dz = p.x - pp.x, p.y - pp.y, p.z - pp.z
                            if dx * dx + dy * dy + dz * dz <= r2 and (not cfg.on_screen or on_screen(p)) then
                                reach = reach + 1
                                if not taken then taken = try_take(g, kind, now) end
                            end
                        end
                    end
                end
            end
        end
    end
    stats.scans, stats.in_reach = stats.scans + 1, reach
    status = "Active"
    if stats.scans % 400 == 0 then         -- forget refusals of gimmicks no longer listed
        for a in pairs(refused) do if not seen[a] then refused[a] = nil end end
    end
end

local next_scan = 0
re.on_frame(function()
    if not cfg.enabled then return end
    local now = os.clock()
    if now < next_scan then return end
    next_scan = now + SCAN_INTERVAL
    local ok, e = pcall(scan, now)
    if not ok then status = "Error: " .. tostring(e) end
end)

re.on_config_save(save_cfg)

local pending = false
re.on_draw_ui(function()
    if not imgui.tree_node(NAME) then return end
    imgui.text(string.format("Version %s | %s | in reach: %d | taken: %d items, %d Hozuki, %d chests",
        VERSION, cfg.enabled and status or "Off", stats.in_reach, stats.gather, stats.hozuki, stats.chests))
    local changed, v
    changed, v = imgui.checkbox("Enabled", cfg.enabled)
    if changed then cfg.enabled = v; pending = true end
    changed, v = imgui.drag_float("Pickup radius", cfg.radius, 0.5, RADIUS_MIN, RADIUS_MAX, "%.1f m")
    if imgui.is_item_hovered() then imgui.set_tooltip("Drag, or Ctrl+click to type a value (1 m to 50 m).") end
    if changed then cfg.radius = clamp_radius(v); pending = true end
    for i, p in ipairs(PRESETS) do
        if i > 1 then imgui.same_line() end
        if imgui.button(string.format("%g m", p)) then cfg.radius = p; pending = true end
    end
    for _, o in ipairs({ { "gather", "Gathering spots and loose items" }, { "hozuki", "Hozuki plants" },
                         { "chests", "Plain treasure chests" },
                         { "on_screen", "Only things on screen" }, { "pause_in_combat", "Pause during combat" } }) do
        changed, v = imgui.checkbox(o[2], cfg[o[1]])
        if changed then cfg[o[1]] = v; pending = true end
    end
    local dragging = type(imgui.is_mouse_down) == "function" and imgui.is_mouse_down(0)
    if pending and not dragging then pending = false; save_cfg() end
    imgui.tree_pop()
end)

log.info(LOG_TAG .. string.format("loaded %s radius=%.1f lists=%d/%d categories=%d", VERSION, cfg.radius,
    LIST_LOOKAT, LIST_DROP, (function() local n = 0 for _ in pairs(ALLOWED) do n = n + 1 end return n end)()))
