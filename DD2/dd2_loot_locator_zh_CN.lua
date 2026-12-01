------------------------------------------------------------
-- dd2_loot_locator.lua (STABLE VERSION - V1.3)
-- Standalone. Do NOT run alongside other loot overlay mods.
------------------------------------------------------------

local default_config = {
    enabled          = true,
    max_distance     = 45.0,
    scan_interval    = 40,
    max_markers      = 300,
    color            = 0xFFFFE000,
    show_names       = true,
    show_enemy_drops = true,
    show_unknown     = false,
    height_offset    = 0.5,
    show_rare_only   = false,
    color_rare       = 0xFF00FFFF,
    show_distance    = false,
    use_symbols      = false,
    show_edge_arrows = true,
    radar_radius     = 560.0,
    dev_mode         = false,
    -- Granular rare category filters (only relevant when show_rare_only = true)
    filter_tokens    = true,
    filter_beetles   = true,
    filter_chests    = true,
    filter_riftstones = true,
    filter_wakestones = true,
}

local config = json.load_file("loot_locator_config.json") or {}
for k, v in pairs(default_config) do
    if config[k] == nil then
        config[k] = v
    end
end

local function save_config()
    json.dump_file("loot_locator_config.json", config)
end

-- ── Name lookup: gimmick ID (lowercase) → display name ─────────────────────
local name_lookup = {
    ["gm80_001"]      = "宝箱",
    ["gm80_053"]      = "裂隙石",
    ["gm80_096"]      = "华丽宝箱",
    ["gm80_097"]      = "大型宝箱",
    ["gm80_096_10"]   = "华丽宝箱",
    ["gm82_018"]      = "月光花",
    ["gm80_211"]      = "龙之脉动碎片",
    ["gm82_000"]      = "战利品",
    ["gm82_001"]      = "绿草药",
    ["gm82_000_01"]   = "战利品",
    ["gm82_009_01"]   = "绿草药",
    ["gm82_009_05"]   = "糖浆草叶",
    ["gm82_009_10"]   = "绿草药",
    ["gm82_009_20"]   = "大瓣花",
    ["gm82_009"]      = "未知草药",
    ["gm82_012"]      = "葡萄",
    ["gm82_013"]      = "苹果",
    ["gm82_015"]      = "矿脉",
    ["gm82_014_01"]   = "无花果",
    ["gm82_016_10"]   = "兽骨",
    ["gm82_016"]      = "骨堆",
    ["gm82_020"]      = "哈斯薯",
    ["gm82_023"]      = "肉桂树皮",
    ["gm82_036"]      = "探求心之证",
    ["gm82_080"]      = "金色甲虫",
    ["gm161"]         = "黄金宝虫",
    ["gm167"]         = "探求心之证",
    ["gm82_017_10"]   = "木材堆",
    ["gm82_069"]      = "海岸鱼",
    ["gm82_010"]      = "太阳花",
    ["gm82_011"]      = "蓝莓",
    ["gm82_030"]      = "正午花",
    ["gm81_001"]      = "金色甲虫",
    ["gm81_002"]      = "金色甲虫",
    ["gm81"]          = "金色甲虫",
    ["gm82_009_04"]   = "晨潮草",
    ["gm82_009_02"]   = "大瓣花",
    ["gm82_021"]      = "山毛榉树皮",
    ["gm82_022"]      = "肉桂树皮",
    ["gm82_015"]      = "矿脉",
    ["gm82_015_01"]   = "矿脉",
    ["gm82_015_09"]   = "矿脉",
    ["gm82_015_11"]   = "矿脉",
    ["gm82_015_02"]   = "矿脉",
    ["gm82_024"]      = "山毛榉树皮",
    ["gm82_009_03"]   = "怜悯草",
    ["gm82_017_11"]   = "木材堆",
    ["gm82_016_11"]   = "骨堆",
}


-- Chinese localization for game-returned item names.
-- Native Chinese names from the game are kept unchanged.
local localized_display_names = {
    ["treasure chest"] = "宝箱",
    ["riftstone"] = "裂隙石",
    ["ornate chest"] = "华丽宝箱",
    ["grand chest"] = "大型宝箱",
    ["moonglow"] = "月光花",
    ["wakestone shard"] = "龙之脉动碎片",
    ["loot"] = "战利品",
    ["greenwarish"] = "绿草药",
    ["syrupwort leaf"] = "糖浆草叶",
    ["grandpetal"] = "大瓣花",
    ["mystery herb"] = "未知草药",
    ["grape"] = "葡萄",
    ["apple"] = "苹果",
    ["ore vein"] = "矿脉",
    ["fig"] = "无花果",
    ["beast bones"] = "兽骨",
    ["bone pile"] = "骨堆",
    ["harspud"] = "哈斯薯",
    ["cinnamon bark"] = "肉桂树皮",
    ["seeker's token"] = "探求心之证",
    ["golden beetle"] = "金色甲虫",
    ["golden trove beetle"] = "黄金宝虫",
    ["wood pile"] = "木材堆",
    ["shorefish"] = "海岸鱼",
    ["sunbloom"] = "太阳花",
    ["blueberry"] = "蓝莓",
    ["noonbloom"] = "正午花",
    ["hill beech bark"] = "山毛榉树皮",
    ["morningtide"] = "晨潮草",
    ["pitywort"] = "怜悯草",
    ["dropped loot"] = "掉落物",
    ["gatherable"] = "可采集物",
    ["corpse"] = "尸体",
}

local function localize_display_name(value)
    if value == nil then return "未识别物品" end
    local name = tostring(value)
    local translated = localized_display_names[name:lower()]
    if translated then return translated end
    -- Keep names already localized by the game; avoid displaying unknown English labels.
    if name:match("^[%w%s%p]+$") then return "未识别物品" end
    return name
end

-- ── Rare lookup: categorizing important items by category tag ─────────────────
local rare_lookup = {
    ["宝箱"]      = "chest",
    ["华丽宝箱"]        = "chest",
    ["大型宝箱"]         = "chest",
    ["裂隙石"]           = "riftstone",
    ["探求心之证"]      = "token",
    ["金色甲虫"]       = "beetle",
    ["黄金宝虫"] = "beetle",
    ["龙之脉动碎片"]     = "wakestone",
}

-- ── Ignore list: gimmick IDs to always skip ─────────────────────────────────
local ignore_list = {
    ["gm80_065"] = true, ["gm80_055"] = true, ["gm80_010"] = true,
    ["gm80_129_01"] = true, ["gm80_129_02"] = true, ["gm80_131"] = true,
    ["gm80_133"] = true, ["gm80_152"] = true, ["gm80_156"] = true,
    ["gm80_153"] = true, ["gm80_109"] = true, ["gm80_110"] = true,
    ["gm80_000"] = true, ["gm80_084"] = true, ["gm80_079"] = true,
    ["gm80_134_01"] = true, ["gm80_134_02"] = true, ["gm80_134_03"] = true,
    ["gm80_134_04"] = true, ["gm80_009"] = true, ["gm80_140"] = true,
    ["gm80_066"] = true, ["gm80_056"] = true, ["gm80_200"] = true,
    ["gm80_101_2"] = true, ["gm80_100_3"] = true, ["gm80_100_2"] = true,
    ["gm80_098_2"] = true, ["gm80_099_2"] = true,
    ["gm80_101_02"] = true, ["gm80_100_03"] = true, ["gm80_100_02"] = true,
    ["gm80_098_02"] = true, ["gm80_099_02"] = true,
    ["gm80_076"] = true, ["gm80_048"] = true, ["gm80_123"] = true,
    ["gm80_137"] = true, ["gm80_164"] = true, 
    ["gm80_248"] = true, ["gm80_249"] = true, 
    ["gm80_210"] = true, ["gm80_211"] = true, ["gm80_212"] = true,
    ["gm80_213"] = true, ["gm80_214"] = true, ["gm80_215"] = true,
    ["gm80_216"] = true, ["gm80_217"] = true, ["gm80_218"] = true,
    ["gm80_219"] = true, ["gm80_220"] = true, ["gm80_221"] = true,
    ["gm80_222"] = true, ["gm80_223"] = true, ["gm80_224"] = true,
    ["gm80_225"] = true, ["gm80_226"] = true, ["gm80_227"] = true,
    ["gm80_228"] = true, ["gm80_229"] = true, ["gm80_230"] = true,
    ["gm80_231"] = true, ["gm80_232"] = true, ["gm80_233"] = true,
    ["gm80_234"] = true, ["gm80_235"] = true, ["gm80_236"] = true,
    ["gm80_237"] = true, ["gm80_238"] = true, ["gm80_239"] = true,
    ["gm80_240"] = true, ["gm80_241"] = true, ["gm80_242"] = true,
    ["gm80_243"] = true, ["gm80_244"] = true, ["gm80_245"] = true,
    ["gm80_246"] = true, ["gm80_247"] = true, 
    ["gm82_008"] = true, ["gm81_136"] = true, 
    ["gmcamp"]   = true, ["gm81_083"] = true, 
    ["gm81_134"] = true, ["gm81_132"] = true, ["gm81_131"] = true, ["gm81_133"] = true, ["gm81_045"] = true, ["gm81_130"] = true,
}

-- ── State ───────────────────────────────────────────────────────────────────
local gm, im, getList, GID, all_ids
local frame       = 0
local cached_loot = {}

-- depleted_cache: uid → true once a gimmick is confirmed gone.
-- CLEARED on scene/area change so labels don't vanish after loading screens.
local depleted_cache = {}

-- live_corpses: SearchDeadBodyInteractController → true
-- Populated via sdk.hook; stale entries pruned each rescan.
local live_corpses = {}

-- ── ContextDB type definitions ──────────────────────
local gather_context_t  = sdk.find_type_definition("app.GatherContext")
local gather_context_rt = gather_context_t and gather_context_t:get_runtime_type()
local context_db_record_get_ctx = sdk.find_type_definition("app.ContextDatabaseRecord") and
    sdk.find_type_definition("app.ContextDatabaseRecord"):get_method("getContext(System.Type)")
local intptr_t   = sdk.find_type_definition("System.IntPtr")
local ptr_offset = intptr_t and intptr_t:get_field("_value"):get_offset_from_base()
-- scan_ptr_buf: scratch IntPtr for ContextDB TryGetValue.
-- Allocated ONCE per refresh_positions() call (every 40 frames), NOT per
-- gimmick. Per-gimmick allocation floods the managed GC and causes crashes.
local scan_ptr_buf = nil

-- ── Scene-change hook: reset all transient state ────────────────────────────
-- This is the root cause of labels disappearing after long play sessions:
-- gimmick UniqIDs get reused across area loads, but depleted_cache keeps
-- marking them as gone forever.
sdk.hook(
    sdk.find_type_definition("app.GuiManager"):get_method("OnChangeSceneType"),
    nil,
    function()
            depleted_cache  = {}
        live_corpses    = {}
        cached_loot     = {}
        -- Also clear manager refs so they get re-fetched fresh after the load.
        gm      = nil
        im      = nil
        getList = nil
        GID     = nil
        all_ids = nil
        log.info("[LootOverlay] Scene changed – all caches and manager refs cleared.")
    end
)

-- ── Corpse hook: app.SearchDeadBodyInteractController:setupInteractiveObject()
-- This fires whenever the game creates a lootable body.
-- Simply record the controller; the main scan draws labels above it while
-- get_IsEnablePickup() is true.
pcall(function()
    sdk.hook(
        sdk.find_type_definition("app.SearchDeadBodyInteractController"):get_method("setupInteractiveObject()"),
        function(args)
            local ctrl = sdk.to_managed_object(args[2])
            if ctrl and ctrl:get_IsEnablePickup() then
                live_corpses[ctrl] = true
                log.info("[LootOverlay] Registered lootable corpse.")
            end
        end,
        nil
    )
end)

-- ── Helpers ──────────────────────────────────────────────────────────────────
local function ensure_managers()
    gm = gm or sdk.get_managed_singleton("app.GimmickManager")
    im = im or sdk.get_managed_singleton("app.ItemManager")

    if not (getList and GID) then
        local t = sdk.find_type_definition("app.GimmickManager")
        getList = t and t:get_method("getGimmickList(app.GimmickID)")
        GID     = sdk.find_type_definition("app.GimmickID")

        if GID then
            all_ids = {}
            local fields = GID:get_fields()
            for _, f in ipairs(fields) do
                if f:is_static() then
                    local name  = f:get_name()
                    if name:find("^Gm") then
                        local n_low = name:lower()
                        local base  = n_low:match("^(%w+_%d+)") or n_low:match("^(%w+)")
                        local is_known = name_lookup[n_low] or (base and name_lookup[base])
                        -- Always include ALL gm82_*/gm161/gm167 regardless of whitelist.
                        -- gm80_* (world interactables) and gm81_* (notes/books) respect show_unknown,
                        -- EXCEPT for explicitly whitelisted ones like Golden Beetles in name_lookup.
                        local is_gatherable = n_low:find("^gm82") or n_low:find("^gm161") or n_low:find("^gm167")

                        if config.dev_mode or is_gatherable or config.show_unknown or is_known then
                            if config.dev_mode or (not ignore_list[n_low] and not (base and ignore_list[base])) then
                                table.insert(all_ids, { name = name, field = f })
                            end
                        end
                    end
                end
            end
        end
    end
    return gm ~= nil and im ~= nil and GID ~= nil
end

local function clean_name(raw)
    if not raw then return "战利品" end
    local raw_low = raw:lower()
    
    -- 1. Exact match (e.g. gm82_015_11)
    local clean = name_lookup[raw_low]
    
    -- 2. Base match (e.g. gm82_015)
    if not clean then
        local base = raw_low:match("^(%w+_%d+)")
        if base and name_lookup[base] then clean = name_lookup[base] end
    end
    
    -- 3. Core prefix match (e.g. gm82)
    if not clean then
        local prefix = raw_low:match("^(%w+)")
        if prefix and name_lookup[prefix] then clean = name_lookup[prefix] end
    end
    
    -- 4. Chinese fallback for IDs not yet in the translation table.
    if not clean then
        if raw_low:find("^gm82") then
            clean = "未知采集物"
        elseif raw_low:find("^gm80") then
            clean = "未知场景物品"
        elseif raw_low:find("^gm81") then
            clean = "未知书籍或记录"
        elseif raw_low:find("^gm161") then
            clean = "黄金宝虫"
        elseif raw_low:find("^gm167") then
            clean = "探求心之证"
        else
            clean = localized_display_names[raw_low] or "未知物品"
        end
    end
    clean = localize_display_name(clean)

    if config.dev_mode then
        return "[" .. raw_low .. "] " .. clean
    end
    return clean
end

-- ── is_active_scan: full check, only during rescan (every N frames) ──────────
local function is_active_scan(g)
    if not g then return false end

    local ok_uid, uid = pcall(function() return g:get_UniqId() end)
    if ok_uid and uid and depleted_cache[uid] then return false end

    -- Fast bit flags
    local ok_bit,  bit      = pcall(function() return g:get_IsGetFreeBit()    end)
    local ok_open, open_bit = pcall(function() return g:get_IsOpenedFreeBit() end)
    local ok_brk,  brk     = pcall(function() return g:get_IsBroken()         end)

    local collected_bit = (ok_bit and bit == true)
                       or (ok_open and open_bit == true)
                       or (ok_brk  and brk  == true)

    if collected_bit then
        -- Interactable override: item respawned / player hasn't taken it yet
        local ok_inter, inter = pcall(function() return g:call("get_IsInteractable") end)
        if ok_inter and inter == true then return true end
        return false
    end

    -- DrawSelf sanity check
    local ok_go, go = pcall(function() return g:call("get_GameObject") end)
    if ok_go and go then
        local ok_draw, draw_self = pcall(function() return go:call("get_DrawSelf") end)
        if ok_draw and draw_self == false then
            -- Do NOT add to depleted_cache here!
            -- DrawSelf is false when the object is visually culled (far away).
            -- If caching it, it never appears when you walk closer.
            return false
        end
    end

    -- <IsCollected>k__BackingField check (authoritative for gm82 / apple / plant types)
    local ok_ic, ic = pcall(function() return g["<IsCollected>k__BackingField"] end)
    if ok_ic and ic == true then
        if ok_uid and uid then depleted_cache[uid] = true end
        return false
    end
    local ok_col, col = pcall(function() return g["_Collected"] end)
    if ok_col and col == true then
        if ok_uid and uid then depleted_cache[uid] = true end
        return false
    end

    -- gm82/gm161: ContextDatabase depletion (gibbed method)
    local ok_t, tdef = pcall(function() return g:get_type_definition():get_name() end)
    local tdef_str   = (ok_t and type(tdef) == "string") and tdef:lower() or ""

    -- NOTE: gm161 (Golden Trove Beetle) is intentionally excluded from the
    -- ContextDB check.
    if tdef_str:find("gm82") then
        if gather_context_rt and context_db_record_get_ctx and intptr_t and ptr_offset then
            local ok_dbms, dbms = pcall(function() return sdk.get_managed_singleton("app.ContextDBMS") end)
            if ok_dbms and dbms then
                local ok_db, db = pcall(function() return dbms:get_CurrentDB() end)
                if ok_db and db then
                    local ok_uid2, uid2 = pcall(function() return g:get_UniqId() end)
                    if ok_uid2 and uid2 then
                        local ok_lock = pcall(function() db.Lock:readLock() end)
                        local is_depleted = false
                        pcall(function()
                            local ok_ic2, ic2 = pcall(function() return db.IndexCreator end)
                            if not ok_ic2 or not ic2 then return end
                            local ok_map, u2k = pcall(function() return ic2.UniqueID2Keys end)
                            if not ok_map or not u2k then return end

                            -- Use the per-scan scratch buffer (created once in
                            -- refresh_positions, not here per gimmick).
                            if not scan_ptr_buf then return end
                            scan_ptr_buf:write_qword(ptr_offset, 0)
                            if u2k:TryGetValue(uid2, scan_ptr_buf:get_address() + ptr_offset) == false then return end
                            local db_key_ptr = scan_ptr_buf:read_qword(ptr_offset)
                            if db_key_ptr == 0 then return end
                            local db_key = sdk.to_managed_object(db_key_ptr)
                            if not db_key or db_key:get_IsValid() == false then return end
                            local db_idx  = db_key.KeyForSystem
                            local records = db.Records
                            if db_idx >= records:get_Count() then return end
                            local rec = records[db_idx]:get_Record()
                            if not rec then return end
                            local ok_ctx, ctx = pcall(function()
                                return context_db_record_get_ctx(rec, gather_context_rt)
                            end)
                            if ok_ctx and ctx then
                                local ok_num, num = pcall(function() return ctx:get_Num() end)
                                if ok_num and type(num) == "number" and num <= 0 then
                                    is_depleted = true
                                end
                            end
                        end)
                        if ok_lock then pcall(function() db.Lock:readUnlock() end) end
                        if is_depleted then
                            -- ContextDB says Num<=0, but the game may override this:
                            -- respawned plants sometimes have stale Num=0 in the DB
                            -- while still being gatherable. Trust the game's own
                            -- interaction enable state as the final arbiter.
                            local io_overrides = false
                            pcall(function()
                                local io_obj = g.InteractiveObject
                                if io_obj then
                                    io_overrides = (io_obj:isInteractEnable(0) == true)
                                end
                            end)
                            if io_overrides then
                                is_depleted = false  -- game says gatherable → show label
                            end
                        end
                        if is_depleted then
                            -- Only cache when DB AND game both confirm depleted.
                            -- Prevents shared-UID poisoning from hiding cluster peers.
                            if ok_uid2 and uid2 then depleted_cache[uid2] = true end
                            return false
                        end
                    end
                end
            end
        end
    end

    -- gm80 (chests, riftstones, etc.): use InteractiveObject:isInteractEnable(0).
    -- The NowState/_State values are NOT reliable depletion indicators —
    -- a CLOSED chest can have state >= 3 (idle state varies by type).
    -- isInteractEnable(0) is the same check AutoLootBody and the clean mod use;
    -- it returns false only when the chest is already opened/unusable.
    if tdef_str:find("gm80") or tdef_str:find("treasure") then
        local ok_io, io_obj = pcall(function() return g.InteractiveObject end)
        if ok_io and io_obj then
            local ok_en, en = pcall(function() return io_obj:isInteractEnable(0) end)
            if ok_en and en == false then
                if ok_uid and uid then depleted_cache[uid] = true end
                return false
            end
        end
    end

    return true
end

-- ── is_active_realtime: fast per-frame check; NO memory alloc ───────────────
local function is_active_realtime(g)
    if not g then return false end

    local ok_uid, uid = pcall(function() return g:get_UniqId() end)
    if ok_uid and uid and depleted_cache[uid] then return false end

    local ok_bit,  bit      = pcall(function() return g:get_IsGetFreeBit()    end)
    local ok_open, open_bit = pcall(function() return g:get_IsOpenedFreeBit() end)
    local ok_brk,  brk     = pcall(function() return g:get_IsBroken()         end)

    local collected_bit = (ok_bit and bit == true)
                       or (ok_open and open_bit == true)
                       or (ok_brk  and brk  == true)

    if collected_bit then
        local ok_inter, inter = pcall(function() return g:call("get_IsInteractable") end)
        if ok_inter and inter == true then return true end
        return false
    end

    -- Quick collected-field check (avoids waiting for next rescan)
    local ok_ic, ic = pcall(function() return g["<IsCollected>k__BackingField"] end)
    if ok_ic and ic == true then
        if ok_uid and uid then depleted_cache[uid] = true end
        return false
    end
    local ok_col, col = pcall(function() return g["_Collected"] end)
    if ok_col and col == true then
        if ok_uid and uid then depleted_cache[uid] = true end
        return false
    end

    return true
end

-- ── refresh_positions: rebuilds cached_loot every scan_interval frames ───────
local function refresh_positions()
    if not ensure_managers() or not all_ids then return end

    -- (Re)create the ContextDB scratch buffer once per scan run.
    -- Doing this per-gimmick inside the loop causes GC pressure and crashes.
    scan_ptr_buf = nil
    if intptr_t and ptr_offset then
        local ok_alloc, buf = pcall(function()
            local b = intptr_t:create_instance()
            b:add_ref()
            return b
        end)
        if ok_alloc then scan_ptr_buf = buf end
    end
    local cm = sdk.get_managed_singleton("app.CharacterManager")
    local p  = cm and cm:call("get_ManualPlayer")
    if not p then return end

    local new_loot    = {}
    local seen        = {}
    local added       = 0

    -- 1. Static world gimmicks (gm80/gm82/gm81/gm161/gm167 etc.)
    for _, id_info in ipairs(all_ids) do
        local data = id_info.field:get_data(nil)
        local L    = getList:call(gm, data)
        if L then
            for i = 0, L:call("get_Count") - 1 do
                local ok_g, g = pcall(function() return L[i] end)
                if ok_g and g and is_active_scan(g) then
                    local ok_addr, addr = pcall(function() return g:get_address() end)
                    if ok_addr and addr and not seen[addr] then
                        seen[addr] = true
                        local ok_go, go = pcall(function() return g:call("get_GameObject") end)
                        if ok_go and go then
                            local ok_pos, pos = pcall(function() return go:get_Transform():call("get_Position") end)
                            if ok_pos and pos then
                                table.insert(new_loot, {
                                    pos     = pos,
                                    name    = clean_name(id_info.name),
                                    gimmick = g,
                                    color   = config.color,
                                })
                                added = added + 1
                            end
                        end
                    end
                end
                if added >= config.max_markers then break end
            end
        end
        if added >= config.max_markers then break end
    end

    -- 2. Dropped items (enemy loot bags on the ground)
    if config.show_enemy_drops and im then
        local drop_list = im:call("get_DropItemList")
        if drop_list then
            for i = 0, drop_list:call("get_Count") - 1 do
                local drop = drop_list[i]
                if drop then
                    local ok_addr, addr = pcall(function() return drop:get_address() end)
                    if ok_addr and addr and not seen[addr] then
                        seen[addr] = true
                        local ok_go, go = pcall(function() return drop:call("get_GameObject") end)
                        if ok_go and go then
                            local ok_draw, draw_self = pcall(function() return go:call("get_DrawSelf") end)
                            if ok_draw and draw_self then
                                local name = "掉落物"
                                local ok_p, ip = pcall(function() return drop:call("get_ItemParam") end)
                                if ok_p and ip then
                                    local ok_n, iname = pcall(function() return ip:call("get_Name") end)
                                    if ok_n and iname then name = localize_display_name(iname) end
                                end
                                local ok_pos, pos = pcall(function() return go:get_Transform():call("get_Position") end)
                                if ok_pos and pos then
                                    table.insert(new_loot, {
                                        pos     = pos,
                                        name    = name,
                                        gimmick = drop,
                                        color   = config.color,
                                    })
                                    added = added + 1
                                end
                            end
                        end
                    end
                end
                if added >= config.max_markers then break end
            end
        end
    end

    -- 3. Dynamic/collection gimmicks (dynamically spawned gather spots)
    if gm then
        for _, method_name in ipairs({"get_CollectionGimmicks", "get_DropItemGimmicks"}) do
            local ok_list, list = pcall(function() return gm:call(method_name) end)
            if ok_list and list then
                local count = 0
                local ok_ct = pcall(function() count = list:call("get_Count") end)
                if ok_ct and count > 0 then
                    for i = 0, count - 1 do
                        local ok_g, g = pcall(function() return list[i] end)
                        if ok_g and g and is_active_scan(g) then
                            local ok_addr, addr = pcall(function() return g:get_address() end)
                            if ok_addr and addr and not seen[addr] then
                                seen[addr] = true
                                local ok_go, go = pcall(function() return g:call("get_GameObject") end)
                                if ok_go and go then
                                    local ok_pos, pos = pcall(function() return go:get_Transform():call("get_Position") end)
                                    if ok_pos and pos then
                                        local nm = "可采集物"
                                        local ok_n, n = pcall(function() return go:call("get_Name") end)
                                        if ok_n and n then nm = clean_name(n) end
                                        table.insert(new_loot, {
                                            pos     = pos,
                                            name    = nm,
                                            gimmick = g,
                                            color   = config.color,
                                        })
                                        added = added + 1
                                    end
                                end
                            end
                        end
                        if added >= config.max_markers then break end
                    end
                end
            end
            if added >= config.max_markers then break end
        end
    end

    -- 4. Lootable corpses (tracked via SearchDeadBodyInteractController hook)
    if config.show_enemy_drops then
        local stale = {}
        for ctrl, _ in pairs(live_corpses) do
            local valid = false
            pcall(function()
                if not sdk.is_managed_object(ctrl) then return end
                if not ctrl:get_IsEnablePickup()   then return end
                if not ctrl:isInteractEnable(0)     then return end

                -- Get position from the character the controller belongs to
                local chara = ctrl.Chara
                if not chara then return end
                local go = chara:get_GameObject()
                if not go then return end
                local pos = go:get_Transform():get_Position()
                if not pos then return end

                local nm = "尸体"

                local addr_ok, addr = pcall(function() return ctrl:get_address() end)
                if addr_ok and addr and not seen[addr] then
                    seen[addr] = true
                    table.insert(new_loot, {
                        pos     = pos,
                        name    = nm,
                        gimmick = nil,
                        ctrl    = ctrl,
                        color   = config.color,
                    })
                    added = added + 1
                    valid = true
                else
                    valid = true  -- already in seen, don't prune
                end
            end)
            if not valid then stale[ctrl] = true end
        end
        for ctrl, _ in pairs(stale) do
            live_corpses[ctrl] = nil
        end
    end

    cached_loot = new_loot
    log.info(string.format("[LootOverlay] Cached %d markers.", added))
end

-- ── REFramework UI (re.on_draw_ui) ──────────────────────────────────────────
re.on_draw_ui(function()
    if imgui.tree_node("物品雷达") then
        local c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12
        c1, config.enabled          = imgui.checkbox("启用",              config.enabled)
        c2, config.show_names       = imgui.checkbox("显示名称",           config.show_names)
        c3, config.show_enemy_drops = imgui.checkbox("敌人掉落物与尸体",config.show_enemy_drops)
        c7, config.show_rare_only   = imgui.checkbox("仅显示稀有物品",      config.show_rare_only)
        if config.show_rare_only then
            imgui.indent()
            local cf1, cf2, cf3, cf4, cf5 = false, false, false, false, false
            cf1, config.filter_tokens     = imgui.checkbox("探求心之证",  config.filter_tokens)
            cf2, config.filter_beetles    = imgui.checkbox("金色甲虫",   config.filter_beetles)
            cf3, config.filter_chests     = imgui.checkbox("宝箱",           config.filter_chests)
            cf4, config.filter_riftstones = imgui.checkbox("裂隙石",       config.filter_riftstones)
            cf5, config.filter_wakestones = imgui.checkbox("龙之脉动碎片", config.filter_wakestones)
            imgui.unindent()
            if cf1 or cf2 or cf3 or cf4 or cf5 then save_config() end
        end
        c8, config.use_symbols      = imgui.checkbox("使用符号（◈）",      config.use_symbols)
        if config.use_symbols then
            imgui.begin_disabled()
            imgui.checkbox("显示距离［已禁用］", false)
            imgui.end_disabled()
        else
            c9, config.show_distance    = imgui.checkbox("显示距离",        config.show_distance)
        end
        c11, config.show_edge_arrows = imgui.checkbox("显示环形雷达", config.show_edge_arrows)
        local c13 = false
        if config.show_edge_arrows then
            c13, config.radar_radius = imgui.slider_float("雷达半径", config.radar_radius, 100.0, 1000.0)
        end
        c4, config.max_distance     = imgui.slider_float("显示范围",      config.max_distance, 5.0, 200.0)
        c5, config.height_offset    = imgui.slider_float("名称高度",config.height_offset, 0.0, 3.0)
        c6, config.color            = imgui.color_edit_argb("普通物品颜色", config.color)
        c10, config.color_rare      = imgui.color_edit_argb("稀有物品颜色",   config.color_rare)
        
        imgui.spacing()
        imgui.begin_disabled()
        c12, config.dev_mode        = imgui.checkbox("开发者模式（开发中）", config.dev_mode)
        imgui.end_disabled()

        if c1 or c2 or c3 or c4 or c5 or c6 or c7 or c8 or c9 or c10 or c11 or c12 or c13 then
            if c12 then 
                all_ids = nil 
                GID = nil
            end
            save_config()
        end


        imgui.tree_pop()
    end
end)

-- ── Main frame loop ──────────────────────────────────────────────────────────
re.on_frame(function()
    if not config.enabled then return end
    if not ensure_managers() then return end

    frame = frame + 1
    if frame % config.scan_interval == 0 then refresh_positions() end

    local cm = sdk.get_managed_singleton("app.CharacterManager")
    if not cm then return end
    
    local p, p_go, ppos
    local ok_player = pcall(function()
        p = cm:call("get_ManualPlayer")
        if p then p_go = p:call("get_GameObject") end
        if p_go then ppos = p_go:get_Transform():call("get_Position") end
    end)
    
    if not ok_player or not ppos then return end
    
    local d2max = config.max_distance * config.max_distance
    
    local screen_size = imgui.get_display_size()
    local sw, sh = screen_size.x, screen_size.y

    for _, data in ipairs(cached_loot) do
        -- Liveness check: corpse entries use ctrl, gimmick entries use gimmick
        if data.ctrl then
            -- Corpse: still lootable?
            -- Only check IsEnablePickup — isInteractEnable(0) is distance/
            -- state-gated and returns false when the corpse is being carried,
            -- which would falsely hide the label on a misclick-grab.
            local alive = false
            pcall(function()
                alive = sdk.is_managed_object(data.ctrl)
                    and data.ctrl:get_IsEnablePickup()
            end)
            if not alive then goto continue end
        elseif data.gimmick then
            if not is_active_realtime(data.gimmick) then goto continue end
        end

        local pos = data.pos
        local dx, dy, dz = pos.x - ppos.x, pos.y - ppos.y, pos.z - ppos.z
        local dist_sq = dx*dx + dy*dy + dz*dz
        if dist_sq < d2max then
            local category = rare_lookup[data.name]
            local is_rare  = category ~= nil

            -- Filter logic: if rare_only mode is on, check both the master toggle
            -- and the per-category toggle.
            if config.show_rare_only then
                if not is_rare then goto continue end
                if category == "token"     and not config.filter_tokens    then goto continue end
                if category == "beetle"    and not config.filter_beetles   then goto continue end
                if category == "chest"     and not config.filter_chests    then goto continue end
                if category == "riftstone" and not config.filter_riftstones then goto continue end
                if category == "wakestone" and not config.filter_wakestones then goto continue end
            end

            -- Label formatting
            local base_name = data.name
            if config.use_symbols then
                base_name = "◈"
            end
            local label = config.show_names and base_name or "●"

            -- Distance calculation
            if config.show_distance and not config.use_symbols and config.show_names then
                local dist_m = math.floor(math.sqrt(dist_sq) + 0.5)
                label = label .. " [" .. dist_m .. "m]"
            end

            local col = is_rare and config.color_rare or (data.color or config.color)
            local draw_pos = Vector3f.new(pos.x, pos.y + config.height_offset, pos.z)

            -- 360 Edge Indicator / Radar Logic
            local is_offscreen = false
            local sx, sy = -1, -1
            
            local screen_pos = draw.world_to_screen(draw_pos)
            if screen_pos then
                sx, sy = screen_pos.x, screen_pos.y
                if sx < 0 or sx > sw or sy < 0 or sy > sh then
                    is_offscreen = true
                end
            else
                -- Returns nil if it specifically falls behind the camera's near clipping plane
                is_offscreen = true
            end

            if is_offscreen and config.show_edge_arrows then
                local cx, cy = sw / 2, sh / 2
                
                -- Calculate 3D Offset from Player Center
                local dx = draw_pos.x - ppos.x
                local dy = draw_pos.y - ppos.y
                local dz = draw_pos.z - ppos.z
                
                -- Grab active camera rotation to do a true FPS style HUD
                local camera = sdk.get_primary_camera()
                local x, y, z, w = 0, 0, 0, 1
                if camera then
                    local rot = camera:get_GameObject():get_Transform():get_Rotation()
                    if rot then x, y, z, w = rot.x, rot.y, rot.z, rot.w end
                end
                
                -- Construct Right and Forward vectors manually from the Quaternion
                local r_x = 1 - 2 * (y*y + z*z)
                local r_z = 2 * (x*z - w*y)
                
                local f_x = 2 * (x*z + w*y)
                local f_z = 1 - 2 * (x*x + y*y)
                
                -- Project our 3D vector onto your camera's X/Z tracking plane
                local proj_right = dx * r_x + dz * r_z
                local proj_fwd   = dx * f_x + dz * f_z
                
                -- Convert to Screen Angle (Screen Y is inverted to Radar Forward)
                local atan2 = math.atan2 or math.atan
                -- Flipped proj_fwd sign: REEngine actually uses -Z forward (or equivalent inversion relative to standard matrix columns)
                local angle = atan2(proj_fwd, proj_right)
                
                local radius = config.radar_radius
                local ax = cx + math.cos(angle) * radius
                local ay = cy + math.sin(angle) * radius
                
                -- Pick an arrow based on 8-way angle
                local pi = math.pi
                local a = angle
                if a < 0 then a = a + 2 * pi end
                local slice = (a + pi/8) / (pi/4)
                local idx = math.floor(slice) % 8 + 1
                local arrows = {"▶", "◢", "▼", "◣", "◀", "◤", "▲", "◥"}
                
                draw.text(arrows[idx], ax, ay, col)
                goto continue
            end

            if screen_pos and not is_offscreen then
                draw.world_text(label, draw_pos, col)
            end
        end

        ::continue::
    end
end)

log.info("[LootLocator] dd2_loot_locator loaded.")