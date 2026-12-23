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
    consecration = { "Consecration", "Consécration" },
    judgement = { "Judgement", "Jugement" },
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
            local s
            if key == "sor" then s = { base = NS.Parser.SealHit(lines) }
            elseif key == "consecration" then s = { tick = NS.Parser.Consecration(lines) }
            elseif key == "judgement" then s = {}
            else s = NS.Parser.Spell(lines) end
            s.cost, s.costPct = NS.Parser.Cost(lines)
            s.known, s.id, s.lines = true, id, lines
            out[key] = s
        else
            out[key] = { known = false }
        end
    end
    if not any then return nil end
    -- not having a Seal (or Judgement) doesn't turn anything off
    out.soc.known, out.sor.known, out.judgement.known = nil, nil, nil
    return out
end

---------------------------------------------------------------- stats

-- Main hand weapon DPS and speed from its tooltip (enchant stripped).
-- Also returns the weapon's own proc, if the model knows it (enchant procs
-- such as Crusader are not counted).
local function mainHand()
    local link = call(GetInventoryItemLink, "player", 16)
    if not link then return nil end
    local stats = NS.ItemStats.Get(link)
    local procs = {}
    local id = NS.ItemStats.ItemID(link)
    if id and NS.PROCS["proc" .. id] then procs["proc" .. id] = 1 end
    local loc = C.GetEquipLoc(link)
    local twoHand
    if loc then twoHand = loc == "INVTYPE_2HWEAPON" end
    return stats and stats.wdps, stats and stats.speed, procs, twoHand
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
    set("heal", call(GetSpellBonusHealing))              -- healing power (Holy rows)
    set("speed", (call(UnitAttackSpeed, "player")))
    -- We play a level 60, so the base skill is 300 whatever your level; only
    -- the bonus (gear, racial) is read.
    local skill, mod = call(UnitAttackBothHands, "player")
    set("wskill", skill and st.level * 5 + math.max(0, num(mod) or 0))

    -- Primary stats, mana and in-combat regen (the "casting" rate).
    for i, field in ipairs({ "str", "agi", "sta", "int", "spi" }) do
        local _, eff = call(UnitStat, "player", i)
        set(field, eff)
    end
    set("mana", call(UnitPowerMax, "player", 0))
    local notCasting, casting = call(GetManaRegen)
    set("regen", casting)
    -- Regen while not casting: tells the Holy rows how much Spirit regen the
    -- casting regen already holds (see HolyModel's Holy.State).
    st.regenBase = num(notCasting)
    -- Base mana: max mana less what Intellect gives (the first 20 give 1 each).
    local int = st.int or 0
    local base = (st.mana or 0) - math.min(int, 20) - 15 * math.max(0, int - 20)
    if base > 0 then st.baseMana = base end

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
    st.exp = exp + (NS.ItemStats.ActiveSetStats().exp or 0)

    local wdps, wspeed, procs, twoHand = mainHand()
    st.procs = procs or {}
    st.wspeed = wspeed
    st.twoHand = twoHand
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
        oath = fight.oath,     -- Holy: share of Holy Light / Flash of Light on the Oath target
        length = NS.Model.DEFAULT_FIGHT.length,
    }
    -- The mob: your own level unless you set one. Effective health uses its
    -- real level; the DPS model (always a level 60) keeps the level gap.
    st.charLevel = charLevel
    st.mobLevel = fight.target or charLevel
    st.target = math.max(1, st.level + (st.mobLevel - charLevel))
    return st, est
end

---------------------------------------------------------------- buffs

-- Stats of a buff from Data/Buffs.lua; the aura's own value wins for its
-- `point` stat when the game gives a sane one (a lower rank).
local function buffStats(b, aura)
    local s = {}
    for k, v in pairs(b.stats) do s[k] = v end
    local v = aura and aura.points and aura.points[1]
    if b.point and type(v) == "number" and v > 0 and v <= 3 * b.stats[b.point] then s[b.point] = v end
    return s
end
Character.BuffStats = buffStats

-- The buffs of Data/Buffs.lua you have now: list of { key, stats }. Only
-- those on the character sheet (they are taken off it).
function Character.ActiveBuffs()
    local auras = NS.Compat.GetPlayerBuffs()
    local out = {}
    for _, b in ipairs(NS.BUFFS) do
        if b.sheet ~= false then
            local names, ids = {}, {}
            for _, id in ipairs(b.ids) do
                ids[id] = true
                local n = C.GetSpellName(id)
                if n then names[n] = true end
            end
            for _, n in ipairs(b.names) do names[n] = true end
            for _, a in ipairs(auras) do
                if (a.spellId and ids[a.spellId]) or (a.name and names[a.name]) then
                    out[#out + 1] = { key = b.key, stats = buffStats(b, a) }
                    break
                end
            end
        end
    end
    return out
end
