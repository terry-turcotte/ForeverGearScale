-- Tooltip.lua
-- The event from the sketch: an item tooltip is shown. We find what the player
-- wears in that slot, score both items on each row (Holy healing, Holy DPS,
-- Ret DPS own and raid buffs), and add the result to the tooltip.

local _, NS = ...
local C = NS.Compat
local ItemStats = NS.ItemStats
local Tooltip = {}
NS.Tooltip = Tooltip

local GOLD = "|cffe3bb5e"
local GREY = "|cff9b8f80"
local COLOR = {
    gain = { 0.47, 0.83, 0.54 },
    loss = { 1.00, 0.44, 0.44 },
    even = { 0.61, 0.56, 0.50 },
}
-- The game font has no arrows or symbols (they show as boxes): ASCII only.

-- equipLoc -> inventory slots it can go in
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 },
    INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 },
    INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
    INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
    INVTYPE_RELIC = { 18 },
}
local SLOT_NAME = {
    [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2",
    [16] = "Main hand", [17] = "Off hand",
}
local OFFHAND_WEAPON = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }

local function fmt(x, signed)
    local r = math.floor(x + 0.5)
    if signed and r > 0 then return "+" .. r end
    return tostring(r)
end
local function fmtStat(x)
    local r = math.floor(x * 100 + 0.5) / 100
    return (r > 0 and "+" or "") .. r
end

-- Every way the candidate could be worn: a list of { label, links }.
local function equippedOptions(equipLoc)
    local slots = SLOTS[equipLoc]
    if not slots then return nil end
    local opts = {}
    if equipLoc == "INVTYPE_2HWEAPON" then
        local links = {}
        for _, s in ipairs({ 16, 17 }) do
            local l = GetInventoryItemLink("player", s)
            if l then links[#links + 1] = l end
        end
        opts[1] = { label = "Main + Off hand", links = links }
        return opts
    end
    for _, s in ipairs(slots) do
        local l = GetInventoryItemLink("player", s)
        local skip = false
        -- A one-hander only competes with the off hand if you already dual-wield.
        if equipLoc == "INVTYPE_WEAPON" and s == 17 then
            skip = not (l and OFFHAND_WEAPON[C.GetEquipLoc(l)])
        end
        if not skip then
            local label = SLOT_NAME[s]
            if s == 16 and l and C.GetEquipLoc(l) == "INVTYPE_2HWEAPON" then label = "Two-hand" end
            opts[#opts + 1] = { label = label, slot = s, links = { l } }
        end
    end
    return opts
end

local function addSpacer(tt) tt:AddLine(" ") end

local DPS_COLOR = "|cfff0a04b"
local EH_COLOR = "|cff7fb2e5"

-- "+1.7%"
local function fmtDps(gain, dps)
    if not dps or dps <= 0 then return "" end
    local p = gain / dps * 100
    local r = math.floor(p * 10 + (p >= 0 and 0.5 or -0.5)) / 10
    return (r > 0 and "+" or "") .. string.format("%.1f%%", r)
end

-- "+140 EH (+1.8%)"
local function fmtEH(d, eh)
    local pct = (eh and eh > 0) and string.format(" (%s%.1f%%)", d >= 0 and "+" or "", d / eh * 100) or ""
    return fmt(d, true) .. " EH" .. pct
end

-- Effective health of a swap: item scores (raw EH per stat), exact change.
local function ehResult(profile, equipped, candidate, isEquipped)
    if not NS.db.showEH or not profile.ehWeights then return nil end
    local d = isEquipped and -profile.ehDelta(candidate, {}) or profile.ehDelta(equipped, candidate)
    local res = NS.Scoring.Compare(equipped, candidate, profile.ehWeights, d)
    if res.A == 0 and res.B == 0 and res.D == 0 then return nil end   -- nothing defensive on either side
    return res
end

local HEAL_COLOR = "|cff8fe38f"
local SPEC_NAME = { holy = "Holy", shock = "Shockadin", ret = "Ret" }

-- One line per row: Holy healing, Holy DPS, Shockadin DPS, Ret DPS own
-- buffs, Ret DPS raid buffs. rows[i] = { sc, res, gain, label }. The slot compared against is
-- named on the first row, and on any row whose best slot is another one.
local function dpsRows(tt, rows, isEquipped)
    local first = rows[1] and rows[1].label
    for i, r in ipairs(rows) do
        local sc = r.sc
        local kind = sc.kind == "heal" and (HEAL_COLOR .. "Heal|r") or (DPS_COLOR .. "DPS|r")
        local name = "  " .. kind .. " " .. (SPEC_NAME[sc.spec] or "") .. " " .. GREY .. sc.label .. "|r"
        if r.label and (i == 1 or r.label ~= first) then name = name .. GREY .. "  vs " .. r.label .. "|r" end
        local c = isEquipped and { 1, 1, 1 } or COLOR[r.res.status]
        tt:AddDoubleLine(name, fmtDps(r.gain, sc.value or sc.dps), 1, 1, 1, c[1], c[2], c[3])
    end
end

-- One line per set bonus the swap breaks or completes (on a worn item: the
-- ones it holds up). Their stats are in every row; procs and the like aren't.
local function setLines(tt, changes, isEquipped)
    for _, x in ipairs(changes or {}) do
        local what = x.change == "unknown" and "may change" or (isEquipped and "" or x.change)
        local left = "  " .. GOLD .. "Set bonus|r " .. (what ~= "" and (what .. " ") or "")
            .. GREY .. x.set .. (x.pieces and (" (" .. x.pieces .. ")") or "") .. "|r"
        local right = {}
        for _, s in ipairs(NS.STATS) do
            local v = x.stats and x.stats[s.id]
            if v then right[#right + 1] = fmtStat(v) .. " " .. s.name end
        end
        local c = COLOR.even
        if #right > 0 and not isEquipped then c = COLOR[x.change == "lost" and "loss" or "gain"] end
        tt:AddDoubleLine(left, #right > 0 and table.concat(right, ", ") or "not scored", 1, 1, 1, c[1], c[2], c[3])
    end
end

local function render(tt, profile, rows, missCount, isEquipped, eh, changes)
    addSpacer(tt)
    local header = GOLD .. "Gear Scale|r " .. GREY .. "· " .. (profile.specName or "?") .. "|r"
    local fight = string.format("%d sec fight", (profile.state.fight and profile.state.fight.length) or 120)
    if isEquipped then
        tt:AddDoubleLine(header, GREY .. "Equipped · " .. fight .. "|r")
        dpsRows(tt, rows, true)
        if eh then
            tt:AddDoubleLine("  " .. EH_COLOR .. "Effective health|r", fmtEH(eh.D, profile.eh), 1, 1, 1, 1, 1, 1)
        end
        setLines(tt, changes, true)
        return
    end

    tt:AddDoubleLine(header, GREY .. fight .. "|r")
    dpsRows(tt, rows, false)
    if eh then
        local ec = COLOR[eh.status]
        tt:AddDoubleLine("  " .. EH_COLOR .. "Effective health|r " .. GREY .. fmt(eh.A) .. " > " .. fmt(eh.B) .. "|r",
            fmtEH(eh.D, profile.eh), 1, 1, 1, ec[1], ec[2], ec[3])
    end
    setLines(tt, changes, false)

    if IsShiftKeyDown() then
        -- the stats that move the first row most that has any (Holy
        -- healing when shown, else the next rows)
        local res = rows[1].res
        for _, r in ipairs(rows) do
            if #r.res.swings > 0 then res = r.res; break end
        end
        for n = 1, math.min(4, #res.swings) do
            local s = res.swings[n]
            local sc = COLOR[s.c > 0 and "gain" or (s.c < 0 and "loss" or "even")]
            local name = (NS.STAT_BY_ID[s.id] and NS.STAT_BY_ID[s.id].name) or s.id
            tt:AddDoubleLine("    " .. name .. " " .. GREY .. fmtStat(s.dv) .. "|r", fmt(s.c, true),
                0.8, 0.8, 0.8, sc[1], sc[2], sc[3])
        end
        if eh then
            for n = 1, math.min(3, #eh.swings) do
                local s = eh.swings[n]
                local sc = COLOR[s.c > 0 and "gain" or "loss"]
                local name = (NS.STAT_BY_ID[s.id] and NS.STAT_BY_ID[s.id].name) or s.id
                tt:AddDoubleLine("    " .. EH_COLOR .. "EH|r " .. name .. " " .. GREY .. fmtStat(s.dv) .. "|r",
                    fmt(s.c, true) .. " EH", 0.8, 0.8, 0.8, sc[1], sc[2], sc[3])
            end
        end
        if missCount > 0 then
            tt:AddLine("    " .. GREY .. missCount .. " special effect(s) not scored|r")
        end
    end
end

-- Each scenario's verdict on swapping `eq` for `cand`.
local function scenarioRows(profile, eq, cand, isEquipped)
    local rows = {}
    for _, sc in ipairs(profile.scenarios or { profile }) do
        local pts, gain
        if isEquipped then
            pts, gain = sc.dpsDelta(cand, {})   -- what it adds over not wearing it
            pts, gain = -pts, -gain
            rows[#rows + 1] = { sc = sc, gain = gain, res = NS.Scoring.Compare({}, cand, sc.weights, pts) }
        else
            pts, gain = sc.dpsDelta(eq, cand)
            rows[#rows + 1] = { sc = sc, gain = gain, res = NS.Scoring.Compare(eq, cand, sc.weights, pts) }
        end
    end
    return rows
end

local function onItemTooltip(tt)
    if not NS.db or not NS.db.enabled then return end
    if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end   -- skip shopping/compare tooltips
    local link = C.GetTooltipItem(tt)
    if not link or C.IsSecret(link) then return end

    local equipLoc = C.GetEquipLoc(link)
    local opts = equipLoc and equippedOptions(equipLoc)
    if not opts or #opts == 0 then return end

    local profile = NS.Profile.Get()
    if not profile then return end

    local candidate, candMiss = ItemStats.Get(link)
    if not candidate then return end

    -- Hovering something you already wear: just show its scores, with the
    -- set bonuses you would lose without it.
    local key = ItemStats.Key(link)
    for _, o in ipairs(opts) do
        for _, l in ipairs(o.links) do
            if ItemStats.Key(l) == key then
                local lost, _, changes = ItemStats.SetChanges({ l })
                local worth = ItemStats.Plus(candidate, lost)
                render(tt, profile, scenarioRows(profile, nil, worth, true), 0, true,
                    ehResult(profile, {}, worth, true), changes)
                tt:Show()
                return
            end
        end
    end

    -- Otherwise compare against each slot it could replace; each row keeps
    -- its own best slot (a ring can be better for Holy in one slot and for
    -- Ret in the other). Effective health goes with the first row's slot.
    -- A tie (an item with nothing for that row) goes to the slot the rows
    -- gain most in, all together.
    -- Set bonuses the swap breaks count with the old item, those it
    -- completes with the new one.
    local best, firstEq, firstCand, firstChanges
    for _, o in ipairs(opts) do
        local eq = ItemStats.Sum(o.links)
        if eq then
            local lost, gained, changes = ItemStats.SetChanges(o.links, link)
            eq = ItemStats.Plus(eq, lost)
            local cand = ItemStats.Plus(candidate, gained)
            local rows = scenarioRows(profile, eq, cand, false)
            local total = 0
            for _, r in ipairs(rows) do
                local v = r.sc.value or r.sc.dps
                if v and v > 0 then total = total + r.gain / v end
            end
            best = best or {}
            for i, r in ipairs(rows) do
                r.label, r.total = o.label, total
                local b = best[i]
                if not b or r.res.D > b.res.D + 1e-9 or (math.abs(r.res.D - b.res.D) <= 1e-9 and total > b.total) then
                    best[i] = r
                    if i == 1 then firstEq, firstCand, firstChanges = eq, cand, changes end
                end
            end
        end
    end
    if not best then return end
    render(tt, profile, best, #candMiss, false, ehResult(profile, firstEq, firstCand, false), firstChanges)
    tt:Show()   -- resize to fit the new lines
end

function Tooltip.Init()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
            local ok, err = pcall(onItemTooltip, tt)
            if not ok and NS.db and NS.db.debug then print("|cffe3bb5eGearScale|r error: " .. tostring(err)) end
        end)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt and tt.HookScript then
                pcall(tt.HookScript, tt, "OnTooltipSetItem", function(self) pcall(onItemTooltip, self) end)
            end
        end
    end
end

-- Re-draw the tooltip when Shift is pressed/released.
function Tooltip.OnModifierChanged()
    if GameTooltip and GameTooltip:IsShown() and GameTooltip.RefreshData then
        pcall(GameTooltip.RefreshData, GameTooltip)
    end
end
