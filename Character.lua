-- Character.lua
-- Reads the live character sheet through the Blizzard API (talents come from
-- the build in Data/Build.lua, not from the game) and
-- turns them into a Model state. Every call is guarded: a missing function or
-- a secret value (combat) falls back to the last good reading, then to the
-- model's defaults, and the field is listed as "estimated".

local _, NS = ...
local C = NS.Compat
local Character = {}
NS.Character = Character

local lastGood = {}

-- First return values of f(...), or nil if f is missing, errors or is secret.
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    for i = 2, #r do if C.IsSecret(r[i]) then return nil end end
    return unpack(r, 2)
end
local function num(v) v = tonumber(v); if v and v == v then return v end end

---------------------------------------------------------------- spells

-- Spells whose numbers we read from their tooltip (English and French names).
local SPELLS = {
    how = { "Hammer of Wrath", "Marteau de courroux" },
    holyStrike = { "Holy Strike", "Frappe sacrée" },
    soc = { "Seal of Command", "Sceau d'autorité" },
    sor = { "Seal of Righteousness", "Sceau de piété" },
}
Character.SPELLS = SPELLS

-- Returns { how = { known, id, base, weapon, cd, lines }, ... }, or nil when
-- none of them can be found (unknown locale or no spell API): then the model
-- uses its constants and the level rule for Hammer of Wrath.
function Character.ReadSpells()
    local out, any = {}, false
    for key, names in pairs(SPELLS) do
        local id
        for _, n in ipairs(names) do
            id = C.GetKnownSpellID(n)
            if id then break end
        end
        if id then
            any = true
            local lines = C.GetSpellLines(id)
            local s = key == "sor" and { base = NS.Parser.SealHit(lines) } or NS.Parser.Spell(lines)
            s.known, s.id, s.lines = true, id, lines
            out[key] = s
        else
            out[key] = { known = false }
        end
    end
    if not any then return nil end
    out.soc.known, out.sor.known = nil, nil   -- not having a Seal doesn't turn anything off
    return out
end

---------------------------------------------------------------- stats

-- Main hand weapon DPS and speed from its tooltip (enchant stripped).
local function mainHand()
    local link = call(GetInventoryItemLink, "player", 16)
    if not link then return nil end
    local stats = NS.ItemStats.Get(link)
    return stats and stats.wdps, stats and stats.speed
end

-- Reads every number the model needs. Returns state, list of estimated fields.
function Character.Read(fight, overrides)
    local st = NS.Model.DefaultState()
    local est = {}
    local function set(field, v)
        v = num(v)
        if v then
            st[field], lastGood[field] = v, v
        elseif lastGood[field] then
            st[field] = lastGood[field]
        else
            est[#est + 1] = field
        end
    end

    st.level = NS.BUILD.level   -- always computed as a level 60
    local base, pos, neg = call(UnitAttackPower, "player")
    set("ap", base and (num(base) or 0) + (num(pos) or 0) + (num(neg) or 0))
    set("crit", call(GetCritChance))
    set("hit", call(GetHitModifier) or (GetHitModifier and 0))
    set("spellhit", call(GetSpellHitModifier) or (GetSpellHitModifier and 0))
    set("spcrit", call(GetSpellCritChance, 2))           -- 2 = Holy
    set("sp", call(GetSpellBonusDamage, 2))
    set("speed", (call(UnitAttackSpeed, "player")))
    -- We play a level 60, so the base skill is 300 whatever your level; only
    -- the bonus (gear, racial) is read.
    local skill, mod = call(UnitAttackBothHands, "player")
    set("wskill", skill and st.level * 5 + math.max(0, num(mod) or 0))

    -- Effective health: max health and armor after buffs (UnitArmor's 2nd value).
    set("hp", call(UnitHealthMax, "player"))
    local _, armor = call(UnitArmor, "player")
    set("armor", armor)
    set("dodge", call(GetDodgeChance))
    set("parry", call(GetParryChance))
    local charLevel = num(call(UnitLevel, "player")) or 60
    st.defense = charLevel * 5   -- if unreadable: no defense from gear
    local defBase, defMod = call(UnitDefense, "player")
    set("defense", defBase and (num(defBase) or 0) + (num(defMod) or 0))

    -- Expertise: the character sheet has no field for it, so add up what the
    -- worn items state.
    local exp = 0
    for slot = 1, 19 do
        local link = call(GetInventoryItemLink, "player", slot)
        local s = link and NS.ItemStats.Get(link)
        exp = exp + (s and s.exp or 0)
    end
    st.exp = exp

    local wdps, wspeed = mainHand()
    if not wdps then
        -- No readable weapon: back out weapon DPS from the damage on the sheet.
        local lo, hi = call(UnitDamage, "player")
        if lo and hi and st.speed > 0 then wdps = (lo + hi) / 2 / st.speed - st.ap / 14 end
    end
    set("wdps", wdps and math.max(0, wdps))
    if wspeed and not num(call(UnitAttackSpeed, "player")) then st.speed = wspeed end

    st.spells = Character.ReadSpells()
    if not st.spells then est[#est + 1] = "spell tooltips" end

    local talents = { holyStrike = 1 }   -- baseline ability, in the rotation unless you say otherwise
    for k, v in pairs(NS.BUILD.talents) do talents[k] = v end
    for k, v in pairs(overrides or {}) do talents[k] = v end
    st.talents = talents

    fight = fight or {}
    st.fight = {
        judge = fight.judge,   -- nil: on cooldown (Improved Judgement)
        execute = fight.execute or NS.Model.DEFAULT_FIGHT.execute,
        uwStacks = fight.uwstacks or NS.Model.DEFAULT_FIGHT.uwStacks,
    }
    -- The mob: your own level unless you set one. Effective health uses its
    -- real level; the DPS model (always a level 60) keeps the level gap.
    st.charLevel = charLevel
    st.mobLevel = fight.target or charLevel
    st.target = math.max(1, st.level + (st.mobLevel - charLevel))
    return st, est
end
