-- Compat.lua
-- Thin wrappers over the Blizzard API. WoW Forever (Interface 16001) runs the
-- modern addon API (C_Item, C_TooltipInfo, TooltipDataProcessor), but we keep
-- fallbacks to the older globals so the addon degrades instead of erroring.

local _, NS = ...
local C = {}
NS.Compat = C

-- Midnight-era clients can hand addons "secret" values during combat.
function C.IsSecret(v)
    return issecretvalue ~= nil and issecretvalue(v) or false
end

function C.GetItemInfoInstant(item)
    if C_Item and C_Item.GetItemInfoInstant then
        return C_Item.GetItemInfoInstant(item)
    elseif GetItemInfoInstant then
        return GetItemInfoInstant(item)
    end
end

function C.GetEquipLoc(link)
    local _, _, _, equipLoc = C.GetItemInfoInstant(link)
    return equipLoc
end

-- Item set id of an item link (Data/Sets.lua's key); nil if none or unknown.
function C.GetSetID(link)
    local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not f then return nil end
    local ok, id = pcall(function() return (select(16, f(link))) end)
    if ok and type(id) == "number" and not C.IsSecret(id) then return id end
end

-- Item currently shown in a tooltip.
function C.GetTooltipItem(tooltip)
    if TooltipUtil and TooltipUtil.GetDisplayedItem then
        local _, link = TooltipUtil.GetDisplayedItem(tooltip)
        if link then return link end
    end
    if tooltip.GetItem then
        local _, link = tooltip:GetItem()
        return link
    end
end

local function cleanText(t)
    if not t then return nil end
    t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return t
end
C.CleanText = cleanText

-- Weapon speed sits in the right-hand text of the damage line; that's the only
-- right-hand text we keep ("Speed 3.60", "Vitesse 3,60").
local function isSpeed(t)
    return type(t) == "string" and not C.IsSecret(t) and t:find("%d[%.,]%d%d") ~= nil
        and (t:find("Speed", 1, true) or t:find("Vitesse", 1, true)) ~= nil
end

-- Legacy path: render the link into a hidden tooltip and read its font strings.
local scanTip
local function linesFromScanTooltip(link)
    if not CreateFrame then return nil end
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "ForeverGearScaleScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetHyperlink(link)
    local out = {}
    for i = 1, scanTip:NumLines() do
        local fs = _G["ForeverGearScaleScanTipTextLeft" .. i]
        local t = fs and fs:GetText()
        if t then out[#out + 1] = cleanText(t) end
        local r = _G["ForeverGearScaleScanTipTextRight" .. i]
        r = r and r:GetText()
        if isSpeed(r) then out[#out + 1] = cleanText(r) end
    end
    scanTip:Hide()
    return out
end

-- Returns the left-hand text of every tooltip line for an item link.
function C.GetTooltipLines(link)
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = C_TooltipInfo.GetHyperlink(link)
        if data and data.lines then
            local out = {}
            for _, line in ipairs(data.lines) do
                if line.leftText == nil and TooltipUtil and TooltipUtil.SurfaceArgs then
                    TooltipUtil.SurfaceArgs(line)
                end
                if line.leftText then out[#out + 1] = cleanText(line.leftText) end
                if isSpeed(line.rightText) then out[#out + 1] = cleanText(line.rightText) end
            end
            return out
        end
    end
    return linesFromScanTooltip(link)
end

-- Registering an event the client doesn't know raises an error on modern
-- clients, so do it under pcall.
function C.SafeRegister(frame, event)
    return pcall(frame.RegisterEvent, frame, event)
end

-- Every text of a spell's tooltip (left and right), or its description.
function C.GetSpellLines(spellID)
    local out = {}
    if C_TooltipInfo and C_TooltipInfo.GetSpellByID then
        local ok, data = pcall(C_TooltipInfo.GetSpellByID, spellID)
        if ok and type(data) == "table" and data.lines then
            for _, line in ipairs(data.lines) do
                if line.leftText == nil and TooltipUtil and TooltipUtil.SurfaceArgs then
                    pcall(TooltipUtil.SurfaceArgs, line)
                end
                for _, t in ipairs({ line.leftText, line.rightText }) do
                    if type(t) == "string" and not C.IsSecret(t) then out[#out + 1] = cleanText(t) end
                end
            end
        end
    end
    if #out == 0 then
        local f = (C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription
        if f then
            local ok, d = pcall(f, spellID)
            if ok and type(d) == "string" and d ~= "" and not C.IsSecret(d) then out[1] = cleanText(d) end
        end
    end
    return out
end

-- Spell id of a spell in your spellbook, by name; nil if you don't know it.
function C.GetKnownSpellID(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and type(info) == "table" and info.spellID then return info.spellID end
    end
    if GetSpellInfo then
        local r = { pcall(GetSpellInfo, name) }
        if r[1] and r[2] then return r[8] end   -- name, rank, icon, castTime, minRange, maxRange, spellID
    end
end

-- Name of a spell by id, in the client's language; nil if unknown.
function C.GetSpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, spellID)
        if ok and type(n) == "string" and not C.IsSecret(n) then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, spellID)
        if ok and type(n) == "string" and not C.IsSecret(n) then return n end
    end
end

-- The player's buffs: a list of { name, spellId, points } (points: the
-- aura's values when the client gives them). Secret values are skipped.
function C.GetPlayerBuffs()
    local out = {}
    for i = 1, 40 do
        local name, spellId, points
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or type(a) ~= "table" then break end
            name, spellId, points = a.name, a.spellId, a.points
        elseif UnitBuff then
            local r = { pcall(UnitBuff, "player", i) }
            if not r[1] or not r[2] then break end
            name, spellId = r[2], r[11]
        else
            break
        end
        if not C.IsSecret(name) and not C.IsSecret(spellId) then
            local pts = {}
            if type(points) == "table" then
                for j, v in ipairs(points) do
                    if type(v) == "number" and not C.IsSecret(v) then pts[j] = v end
                end
            end
            out[#out + 1] = { name = name, spellId = spellId, points = pts }
        end
    end
    return out
end
