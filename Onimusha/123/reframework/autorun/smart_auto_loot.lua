-- Onimusha Nearby Item Radar 1.3.8
-- Based on Smart Auto Loot 1.0.0 by william1205.
-- Read-only radar for Onimusha: Way of the Sword.
-- This script scans the game's own gimmick search lists and NEVER interacts with targets.

local NAME = "附近物品雷达"
local VERSION = "1.3.8"
local CONFIG = "smart_auto_loot.json"
local LOG_TAG = "[NearbyItemRadar] "

local RADIUS_MIN, RADIUS_MAX = 1.0, 50.0
local PRESETS = { 4.0, 8.0, 15.0, 30.0 }
local SCAN_INTERVAL = 0.25
local MAX_ROWS = 16

local DEFAULTS = {
    enabled = true,
    radius = 15.0,
    gather = true,
    hozuki = true,
    chests = true,
    on_screen = false,
    pause_in_combat = true
}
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

local function save_cfg()
    pcall(json.dump_file, CONFIG, cfg)
end

local function get(obj, name)
    if obj == nil then return nil end
    local ok, value = pcall(obj.get_field, obj, name)
    if ok then return value end
    return nil
end

local function call(obj, name, ...)
    if obj == nil then return nil end
    local ok, value = pcall(obj.call, obj, name, ...)
    if ok then return value end
    return nil
end

local function enum(type_name, field_name, fallback)
    local ok, value = pcall(function()
        local td = sdk.find_type_definition(type_name)
        local field = td and td:get_field(field_name)
        return field and field:get_data(nil)
    end)
    if ok and type(value) == "number" then return value end
    return fallback
end

-- Resolve the game's enum names; fallbacks match the original mod's known values.
local LIST_LOOKAT = enum("app.GimmickDef.SEARCH_TYPE", "GM_LOOKAT", 9)
local LIST_DROP = enum("app.GimmickDef.SEARCH_TYPE", "DROP_ITEM", 23)

local GATHER, HOZUKI, CHEST, SKIP = 1, 2, 3, 0
local KIND_NAMES = {
    [GATHER] = "采集物 / 地面物品",
    [HOZUKI] = "鬼灯",
    [CHEST] = "普通宝箱"
}

local KIND_COLORS = {
    [GATHER] = 0xFF62E58A,
    [HOZUKI] = 0xFF55CFFF,
    [CHEST] = 0xFFFFC85A
}
local kind_cache = {}

local function kind_of(g)
    local ok_td, td = pcall(g.get_type_definition, g)
    if not ok_td or td == nil then return SKIP end
    local ok_name, type_name = pcall(td.get_full_name, td)
    if not ok_name or type_name == nil then return SKIP end

    local cached = kind_cache[type_name]
    if cached ~= nil then return cached end

    local kind = SKIP
    local is_hozuki = type_name == "app.Gm002_007"
        or type_name:find("Gm002_007", 1, true) ~= nil
    if not is_hozuki then
        local ok, value = pcall(function() return td:is_a("app.Gm002_007") end)
        is_hozuki = ok and value == true
    end

    if is_hozuki then
        kind = HOZUKI
    elseif type_name == "app.Gm002_001" then
        kind = CHEST
    else
        local special = false
        pcall(function()
            special = td:is_a("app.GimmickTreasureBox") or type_name == "app.Gm002_009"
        end)
        if not special then
            local ok_base, is_gather = pcall(function() return td:is_a("app.Gm002") end)
            if ok_base and is_gather then kind = GATHER end
        end
    end

    kind_cache[type_name] = kind
    return kind
end

local function position(obj)
    local game_object = call(obj, "get_GameObject") or obj
    local transform = call(game_object, "get_Transform")
    return call(transform, "get_Position")
end

local function player_position()
    local manager = sdk.get_managed_singleton("app.PlayerManager")
    local info = call(manager, "getControllingPlayer")
    return position(call(info, "get_Object"))
end

local function in_game()
    local flow = sdk.get_managed_singleton("app.GameFlowManager")
    if call(flow, "get_IsNormalIngameStable") ~= true then return false end

    if cfg.pause_in_combat then
        local ok, battling = pcall(function()
            local td = sdk.find_type_definition("app.IngameHelper")
            local method = td and td:get_method("get_IsBattle")
            return method and method:call(nil)
        end)
        if ok and battling == true then return false end
    end
    return true
end

local function on_screen(p)
    local ok, screen_pos = pcall(draw.world_to_screen, p)
    if not ok or screen_pos == nil then return false end
    local ok_size, size = pcall(imgui.get_display_size)
    if not ok_size or size == nil then return false end
    return screen_pos.x >= 0 and screen_pos.y >= 0
        and screen_pos.x <= size.x and screen_pos.y <= size.y
end

-- The game supplies localized item names through its own item helper.
local item_helper = nil
local function get_item_helper()
    if item_helper ~= nil then return item_helper end

    local manager = sdk.get_managed_singleton("app.SaveDataManager")
    local helper = call(manager, "get_Helper") or get(manager, "_Helper")
    item_helper = call(helper, "get__Item") or get(helper, "_Item")

    if item_helper == nil then
        local save_helper = sdk.get_managed_singleton("app.SaveDataHelper")
        item_helper = call(save_helper, "get__Item") or get(save_helper, "_Item")
    end
    if item_helper == nil then
        item_helper = sdk.get_managed_singleton("app.SaveDataHelper_Item")
    end
    -- The save helpers may not exist during the first stable frame; retry
    -- on later scans instead of permanently caching an early nil result.
    return item_helper
end

local function clean_item_name(value)
    -- Depending on the RE Engine binding, a managed System.String may not
    -- arrive as a native Lua string. Convert it before applying name filters.
    if type(value) ~= "string" then
        local converted = call(value, "ToString")
        if type(converted) == "string" then
            value = converted
        else
            local ok, text_value = pcall(tostring, value)
            if ok and type(text_value) == "string"
                and not text_value:match("^userdata:")
                and not text_value:match("^table:") then
                value = text_value
            else
                return nil
            end
        end
    end

    local name = value:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or name == "設定されていません" then return nil end

    -- Remove only recognizable internal-key wrappers. Do not reject ordinary
    -- localized names merely because the actual item name contains digits.
    name = name:gsub("^%[%s*[%w_%-]+%s*%]%s*", "")
    name = name:gsub("^[Ii][Dd][：:%s_%-]*[%w_%-]+[%s:：%-]+", "")
    name = name:gsub("^[Ii][Tt][Ee][Mm][_%-%s]*[%w_%-]+[%s:：%-]+", "")
    name = name:gsub("^%d+[%s:：_%-]+", "")
    name = name:gsub("^%s+", ""):gsub("%s+$", "")

    if name == "" or name:match("^%d+$") or name:match("^0[xX][%da-fA-F]+$")
        or name:match("^[Ii][Tt][Ee][Mm][_%-%s]*[%w_%-]+$")
        or name:match("^[Ii][Dd][：:]?%s*[%w_%-]+$")
        or name:match("^[%w_%-]+$") and name:match("%d") then
        return nil
    end
    return name
end

local item_master = nil
local item_data_debugged = {}
local function get_item_master()
    if item_master ~= nil then return item_master end
    local ok, master = pcall(function()
        local ga = sdk.find_type_definition("app.GA")
        local method = ga and ga:get_method("get_VariousData")
        local various = method and method:call(nil)
        return call(various, "get_ItemData")
    end)
    if ok and master ~= nil then item_master = master end
    return item_master
end

local function debug_item_data(data, item_id)
    if data == nil then return end
    local ok_td, td = pcall(data.get_type_definition, data)
    if not ok_td or td == nil then
        log.info(LOG_TAG .. "ItemData inspect: item_id=" .. tostring(item_id) .. " type unavailable")
        return
    end
    local ok_name, type_name = pcall(td.get_full_name, td)
    type_name = ok_name and type_name or "unknown"
    if item_data_debugged[type_name] then return end
    item_data_debugged[type_name] = true

    log.info(LOG_TAG .. "ItemData type=" .. tostring(type_name) .. " item_id=" .. tostring(item_id))
    local ok_fields, fields = pcall(td.get_fields, td)
    if ok_fields and type(fields) == "table" then
        for _, field in ipairs(fields) do
            local ok_field_name, field_name = pcall(field.get_name, field)
            if ok_field_name and type(field_name) == "string"
                and field_name:lower():find("name", 1, true) then
                local value = get(data, field_name)
                log.info(LOG_TAG .. "ItemData field " .. field_name .. "=" .. tostring(value))
            end
        end
    else
        log.info(LOG_TAG .. "ItemData fields enumeration unavailable")
    end

    local ok_methods, methods = pcall(td.get_methods, td)
    if ok_methods and type(methods) == "table" then
        for _, method in ipairs(methods) do
            local ok_method_name, method_name = pcall(method.get_name, method)
            if ok_method_name and type(method_name) == "string"
                and method_name:lower():find("name", 1, true) then
                local ok_value, value = pcall(data.call, data, method_name)
                log.info(LOG_TAG .. "ItemData method " .. method_name .. " => "
                    .. (ok_value and tostring(value) or "call failed"))
            end
        end
    else
        log.info(LOG_TAG .. "ItemData methods enumeration unavailable")
    end
end

local function item_data_name(item_id)
    local master = get_item_master()
    if master == nil then return nil end
    local id = item_id & 0xFFFFFFFF
    local data = call(master, "getDataByFixedId", id)
    if data == nil then return nil end

    debug_item_data(data, id)

    -- Try only accessors that can be verified at runtime; inspect output type
    -- and keep nil/non-string engine wrappers out of the on-screen label.
    for _, accessor in ipairs({ "get_FullName", "get_Name", "getName", "getItemName",
        "get_NameText", "get_NameString", "get_DisplayName", "get_ItemName" }) do
        local value = call(data, accessor)
        local name = clean_item_name(value)
        if name ~= nil then return name end
    end
    for _, field in ipairs({ "_FullName", "_Name", "Name", "_NameText",
        "_NameString", "_DisplayName", "_ItemName" }) do
        local name = clean_item_name(get(data, field))
        if name ~= nil then return name end
    end
    return nil
end

local function item_name(item_id)
    if type(item_id) ~= "number" then return nil end

    -- Prefer the game's item master data (same database used by the original
    -- Smart Auto Loot for item categories), then try SaveDataHelper variants.
    local name = item_data_name(item_id)
    if name ~= nil then return name end

    local helper = get_item_helper()
    if helper == nil then return nil end
    name = clean_item_name(call(helper, "getItemFullName", item_id))
    if name ~= nil then return name end
    name = clean_item_name(call(helper, "getItemName", item_id))
    if name ~= nil then return name end
    return nil
end

local function display_item_name(value)
    local name = clean_item_name(value)
    if name == nil then return nil end

    -- The helper may prepend a target category to the actual localized item
    -- name. The world marker should contain only the item name.
    local prefixes = {
        "采集物 / 地面物品", "采集物/地面物品",
        "采集物", "地面物品", "收集物品", "收集物",
        "道具", "物品"
    }
    for _, prefix in ipairs(prefixes) do
        if name:sub(1, #prefix) == prefix then
            name = name:sub(#prefix + 1):gsub("^%s*[:：、%-]?%s*", "")
            break
        end
    end
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then return nil end
    return name
end

local function get_item_names(gimmick)
    local context = call(gimmick, "get_GimmickContext")
    local unique = get(context, "Unique")
    local pair_list = call(unique, "getIdAmountPairItemList")
    if pair_list == nil then return nil end

    -- Keep the original mod's proven get_size/get_element access first.
    -- Fall back to the managed-array layout only when that API is unavailable.
    local ok_count, legacy_count = pcall(function() return pair_list:get_size() end)
    local array, count, use_managed_array
    if ok_count and type(legacy_count) == "number" then
        count = legacy_count
        use_managed_array = false
    else
        array = get(pair_list, "_Array")
        count = get(pair_list, "_Count")
        use_managed_array = array ~= nil and type(count) == "number"
    end
    if not use_managed_array and (type(count) ~= "number" or count <= 0) then return nil end
    if type(count) ~= "number" or count <= 0 then return nil end

    local names, seen = {}, {}
    for i = 0, math.min(count - 1, 5) do
        local entry = nil
        if use_managed_array then
            entry = call(array, "GetValue", i)
        else
            local ok_entry, legacy_entry = pcall(function() return pair_list:get_element(i) end)
            if ok_entry then entry = legacy_entry end
        end
        if entry ~= nil then
            local id = get(entry, "_ItemID") or get(entry, "ItemID")
            if type(id) ~= "number" then
                id = id and (call(id, "get_Value") or get(id, "_Value") or get(id, "Value"))
            end
            if type(id) == "number" and not seen[id] then
                seen[id] = true
                local name = display_item_name(item_name(id))
                if name ~= nil then names[#names + 1] = name end
            end
        end
    end

    if #names > 0 then return table.concat(names, "、") end
    return nil
end

-- Keep the original mod's availability checks, but do not call any interaction method.
local function eligible(gimmick, kind)
    if get(gimmick, "_IsEventMode") == true then return false end

    local enabled = get(gimmick, "_IsEnabledItem")
    if enabled == false then return false end
    -- Hozuki does not consistently expose the same item/icon state as
    -- ordinary pickups. Do not hide it merely because those checks return nil.
    if kind ~= HOZUKI and enabled ~= true then return false end

    local can_open = call(gimmick, "onGmInteract_CheckOpenPopIcon")
    if kind ~= HOZUKI and can_open ~= true then return false end
    if call(gimmick, "onGmInteract_CheckDisablePopIcon") == true then return false end
    return true
end

local entries = {}
local status = "等待进入游戏"
local scan_count = 0
local next_scan = 0

local function scan()
    if not in_game() then
        entries = {}
        status = "暂停：载入界面、菜单或战斗中"
        return
    end

    local player = player_position()
    local manager = sdk.get_managed_singleton("app.GimmickManager")
    if player == nil or manager == nil then
        entries = {}
        status = "等待玩家对象"
        return
    end

    local radius_sq = cfg.radius * cfg.radius
    local seen, found = {}, {}

    for _, list_id in ipairs({ LIST_LOOKAT, LIST_DROP }) do
        local list = call(manager, "getSearchListEnable", list_id)
        local array = get(list, "_Array")
        local count = get(list, "_Count") or 0

        for i = 0, count - 1 do
            local gimmick = array and array:call("GetValue", i)
            if gimmick ~= nil then
                local ok_addr, address = pcall(gimmick.get_address, gimmick)
                if ok_addr and address ~= nil and not seen[address] then
                    seen[address] = true
                    local kind = kind_of(gimmick)
                    local wanted = (kind == GATHER and cfg.gather)
                        or (kind == HOZUKI and cfg.hozuki)
                        or (kind == CHEST and cfg.chests)

                    if wanted and eligible(gimmick, kind) then
                        local p = position(gimmick)
                        if p ~= nil then
                            local dx, dy, dz = p.x - player.x, p.y - player.y, p.z - player.z
                            local distance_sq = dx * dx + dy * dy + dz * dz
                            if distance_sq <= radius_sq and (not cfg.on_screen or on_screen(p)) then
                                local label = get_item_names(gimmick) or "名称读取失败"
                                found[#found + 1] = {
                                    name = label,
                                    kind = KIND_NAMES[kind] or "物品",
                                    kind_id = kind,
                                    distance = math.sqrt(distance_sq),
                                    position = p
                                }
                            end
                        end
                    end
                end
            end
        end
    end

    table.sort(found, function(a, b) return a.distance < b.distance end)
    entries = found
    scan_count = scan_count + 1
    status = "扫描正常"
end

re.on_frame(function()
    if not cfg.enabled then return end
    local now = os.clock()
    if now < next_scan then return end
    next_scan = now + SCAN_INTERVAL

    local ok, err = pcall(scan)
    if not ok then
        status = "扫描异常：" .. tostring(err)
        entries = {}
    end
end)

-- Draw labels in the actual game world. The REFramework menu list alone
-- does not render anything over the game scene.
re.on_frame(function()
    if not cfg.enabled then return end
    if type(draw) ~= "table" or type(draw.world_text) ~= "function" then return end

    for i = 1, math.min(#entries, MAX_ROWS) do
        local entry = entries[i]
        if entry.position ~= nil then
            local label = string.format("%s  %.1f米", entry.name, entry.distance)
            local color = KIND_COLORS[entry.kind_id] or 0xFFFFFFFF
            pcall(draw.world_text, label, entry.position, color)
        end
    end
end)

re.on_config_save(save_cfg)

local pending = false
re.on_draw_ui(function()
    if not imgui.tree_node(NAME .. "  v" .. VERSION) then return end

    imgui.text("状态：" .. (cfg.enabled and status or "已关闭"))
    imgui.text(string.format("扫描半径：%.1f 米  |  当前目标：%d", cfg.radius, #entries))

    local changed, value
    changed, value = imgui.checkbox("启用雷达", cfg.enabled)
    if changed then cfg.enabled = value; pending = true end

    changed, value = imgui.drag_float("扫描半径", cfg.radius, 0.5, RADIUS_MIN, RADIUS_MAX, "%.1f m")
    if changed then cfg.radius = clamp_radius(value); pending = true end

    for i, preset in ipairs(PRESETS) do
        if i > 1 then imgui.same_line() end
        if imgui.button(string.format("%g 米", preset)) then cfg.radius = preset; pending = true end
    end

    for _, option in ipairs({
        { "gather", "显示采集物和地面物品" },
        { "hozuki", "显示鬼灯" },
        { "chests", "显示普通宝箱" },
        { "on_screen", "只显示屏幕内目标" },
        { "pause_in_combat", "战斗中暂停扫描" }
    }) do
        changed, value = imgui.checkbox(option[2], cfg[option[1]])
        if changed then cfg[option[1]] = value; pending = true end
    end

    imgui.separator()
    imgui.text("附近目标（按距离排序，最多显示 " .. MAX_ROWS .. " 项）")
    imgui.text_colored("绿色：采集物 / 地面物品", 0xFF62E58A)
    imgui.same_line()
    imgui.text_colored("蓝色：鬼灯", 0xFF55CFFF)
    imgui.same_line()
    imgui.text_colored("橙色：普通宝箱", 0xFFFFC85A)
    if #entries == 0 then
        imgui.text("当前扫描范围内没有可识别目标")
    else
        for i = 1, math.min(#entries, MAX_ROWS) do
            local entry = entries[i]
            imgui.text(string.format("%s  |  %.1f 米", entry.name, entry.distance))
        end
    end

    imgui.separator()
    imgui.text("只读模式：不会拾取物品、开启宝箱或触发交互。")

    local dragging = type(imgui.is_mouse_down) == "function" and imgui.is_mouse_down(0)
    if pending and not dragging then
        pending = false
        save_cfg()
    end
    imgui.tree_pop()
end)

log.info(LOG_TAG .. string.format("loaded v%s; READ ONLY; search lists=%d/%d",
    VERSION, LIST_LOOKAT, LIST_DROP))
