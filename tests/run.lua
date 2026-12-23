-- Offline tests: run from the addon folder with  lua5.1 tests/run.lua
-- Stubs just enough of the WoW API to load every addon file in TOC order and
-- drive a full tooltip comparison.

local ROOT = (arg and arg[0] or ""):match("^(.*)tests[/\\]run%.lua$") or "./"

---------------------------------------------------------------- tiny runner
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; (print_real or print)("FAIL " .. name .. "\n     " .. tostring(err)) end
end
local function eq(a, b, msg)
    if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
local function near(a, b, msg)
    if math.abs(a - b) > 1e-6 then error((msg or "") .. " expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end

---------------------------------------------------------------- fake game
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
SlashCmdList = {}
local printed = {}
print_real = print
print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end

local ITEMS = {}       -- link -> { equipLoc = ..., lines = {...} }
local EQUIPPED = {}    -- slot -> link
local PLAYER = { class = "PALADIN" }
local SHIFT = false

C_Item = { GetItemInfoInstant = function(link)
    local it = ITEMS[(link:gsub("(item:%-?%d+):[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*", "%1:::::"))] or ITEMS[link]
    if it then return 1, "Armor", "Plate", it.equipLoc end
end }
C_TooltipInfo = { GetSpellByID = function(id)
    local t = BY_ID[id]
    if not t then return nil end
    local lines = {}
    for i, x in ipairs(t) do lines[i] = { leftText = x } end
    return { lines = lines }
end, GetHyperlink = function(link)
    local it = ITEMS[link]
    if not it then return nil end
    local lines = {}
    for i, t in ipairs(it.lines) do lines[i] = { leftText = t } end
    return { lines = lines }
end }
function UnitClass() return "Paladin", PLAYER.class end
-- Spellbook: name -> { id, tooltip lines }
local SPELLBOOK = {
    ["Hammer of Wrath"] = { 24239, { "Hammer of Wrath", "Rank 3", "425 Mana", "30 yd range", "1 sec cast",
        "6 sec cooldown", "Hurls a hammer that strikes an enemy for 316 to 348 Holy damage. Only usable on enemies that have 20% or less health." } },
    ["Holy Strike"] = { 900008, { "Holy Strike", "Melee Range", "10 sec cooldown",
        "An instant strike that causes 50% of weapon damage plus 40 Holy damage." } },
    ["Seal of Righteousness"] = { 20293, { "Seal of Righteousness", "Fills the Paladin with holy spirit for 30 sec, granting each melee attack 33 additional Holy damage. Unleashing this Seal's energy will judge an enemy, instantly causing 90 to 100 Holy damage." } },
    ["Consecration"] = { 20924, { "Consecration", "Rank 5", "565 Mana", "8 sec cooldown",
        "Consecrates the land beneath the Paladin, doing 384 Holy damage over 8 sec to enemies who enter the area." } },
    ["Judgement"] = { 20271, { "Judgement", "6% of base mana", "10 yd range", "10 sec cooldown",
        "Unleashes the energy of a Seal spell upon an enemy." } },
    ["Seal of Command"] = { 20920, { "Seal of Command", "Gives the Paladin a chance to deal additional Holy damage equal to 70% of normal weapon damage. Lasts 30 sec. Unleashing this Seal's energy will judge an enemy, instantly causing 68.5 to 73.5 Holy damage, 137 to 147 if the target is stunned or incapacitated." } },
}
BY_ID = {}   -- global: the C_TooltipInfo stub above reads it
for _, v in pairs(SPELLBOOK) do BY_ID[v[1]] = v[2] end
C_Spell = { GetSpellInfo = function(name)
    local s = SPELLBOOK[name]
    if s then return { name = name, spellID = s[1] } end
end }
-- Character sheet: a geared level 60 Ret.
local SHEET = { level = 60, ap = 1200, crit = 20, hit = 2, spellhit = 0, spcrit = 9, sp = 80,
    speed = 3.6, skill = 300, heal = 90, hp = 5000, armor = 5500, dodge = 0, parry = 0, def = 300,
    str = 300, agi = 100, sta = 250, int = 150, spi = 80, mana = 4000, regen = 10 }
local STAT_ORDER = { "str", "agi", "sta", "int", "spi" }
function UnitStat(_, i) local v = SHEET[STAT_ORDER[i]]; return v, v, 0, 0 end
function UnitPowerMax() return SHEET.mana end
function GetManaRegen() return 0, SHEET.regen end
-- Player buffs: list of { name, spellId, points }
local AURAS = {}
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return AURAS[i] end }
function UnitLevel() return SHEET.level end
function UnitAttackPower() return SHEET.ap - 200, 200, 0 end
function GetCritChance() return SHEET.crit end
function GetHitModifier() return SHEET.hit end
function GetSpellHitModifier() return SHEET.spellhit end
function GetSpellCritChance() return SHEET.spcrit end
function GetSpellBonusDamage() return SHEET.sp end
function GetSpellBonusHealing() return SHEET.heal end
function UnitAttackSpeed() return SHEET.speed end
function UnitHealthMax() return SHEET.hp end
function GetDodgeChance() return SHEET.dodge end
function GetParryChance() return SHEET.parry end
function UnitDefense() return SHEET.level * 5, SHEET.def - SHEET.level * 5 end
function UnitArmor() return SHEET.armor - 500, SHEET.armor, SHEET.armor, 0, 0 end
function UnitAttackBothHands() return SHEET.skill, 0 end
function UnitDamage()   -- 60 weapon DPS at 3.6 speed, AP included
    local avg = (60 + SHEET.ap / 14) * SHEET.speed
    return avg - 20, avg + 20
end
-- Talents: Retribution tree like the screenshots (names, ranks).
local TALENTS = {
    { { "Divine Strength", 0, 5 }, { "Holy Shock", 0, 1 } },
    { { "Redoubt", 0, 5 } },
    { { "Benediction", 5, 5 }, { "Conviction", 1, 5 }, { "Vengeance", 3, 3 }, { "Champion of the Light", 5, 5 },
        { "Sacred Arbiter", 1, 1 }, { "Unsealed Wrath", 1, 1 } },
}
function GetNumTalentTabs() return 3 end
function GetNumTalents(tab) return #TALENTS[tab] end
function GetTalentInfo(tab, i)
    local t = TALENTS[tab][i]
    if t then return t[1], "icon", 1, i, t[2], t[3] end
end
function GetInventoryItemLink(_, slot) return EQUIPPED[slot] end
function IsShiftKeyDown() return SHIFT end

-- Fake tooltip that records added lines.
local function newTooltip()
    local tt = { lines = {}, item = nil }
    function tt:AddLine(t) self.lines[#self.lines + 1] = t end
    function tt:AddDoubleLine(l, r) self.lines[#self.lines + 1] = l .. " || " .. r end
    function tt:Show() end
    function tt:GetItem() return "name", self.item end
    return tt
end
GameTooltip = newTooltip()
ItemRefTooltip = newTooltip()

local postCall
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) postCall = fn end }
Enum = { TooltipDataType = { Item = 0 } }

local events = {}
function CreateFrame()
    local f = { registered = {} }
    function f:RegisterEvent(e) self.registered[e] = true end
    function f:SetScript(_, fn) events.handler = fn; events.frame = self end
    return f
end

---------------------------------------------------------------- load addon
local NS = {}
local toc = io.open(ROOT .. "ForeverGearScale.toc"):read("*a")
for file in toc:gmatch("[^\r\n]+") do
    if not file:match("^##") and file:match("%S") then
        local path = ROOT .. file:gsub("\\", "/")
        local chunk = assert(loadfile(path))
        chunk("ForeverGearScale", NS)
    end
end
events.handler(events.frame, "ADDON_LOADED", "ForeverGearScale")
events.handler(events.frame, "PLAYER_LOGIN")

local function item(id, equipLoc, lines)
    local link = "|cffa335ee|Hitem:" .. id .. ":::::|h[" .. lines[1] .. "]|h|r"
    ITEMS[link] = { equipLoc = equipLoc, lines = lines }
    return link
end
local function hover(link, tt)
    tt = tt or GameTooltip
    tt.lines, tt.item = {}, link
    postCall(tt)
    return table.concat(tt.lines, "\n")
end

---------------------------------------------------------------- parser
test("parser: English vanilla tooltip", function()
    local s, miss = NS.Parser.Parse({
        "Lionheart Helm", "Binds when picked up", "Head  Plate", "565 Armor",
        "+18 Strength", "Durability 100 / 100", "Requires Level 60",
        "Equip: Improves your chance to get a critical strike by 2%.",
        "Equip: Improves your chance to hit by 2%.",
        "Equip: Restores 4 mana per 5 sec.",
        "Use: Increases your Strength by 50 for 20 sec.",
        "Chance on hit: Increases your attack power by 100 for 10 sec.",
        "(3) Set: +40 Attack Power.",
        "\"A helm forged for kings.\"",
    })
    eq(s.str, 18, "str"); eq(s.armor, 565, "armor"); eq(s.crit, 2, "crit"); eq(s.hit, 2, "hit"); eq(s.mp5, 4, "mp5")
    eq(s.ap, nil, "proc/set AP must not count")
    eq(#miss, 2, "use + chance on hit reported")
end)

test("parser: French tooltip", function()
    local s = NS.Parser.Parse({
        "Heaume de cœur-de-lion", "Tête  Plaques", "565 Armure", "+18 Force", "+10 Endurance",
        "Équipé : Augmente vos chances d'infliger un coup critique de 2%.",
        "Équipé : Augmente vos chances de toucher de 1%.",
        "Équipé : Rend 4 points de mana toutes les 5 sec.",
        "Équipé : +30 à la puissance d'attaque.",
    })
    eq(s.str, 18); eq(s.sta, 10); eq(s.armor, 565); eq(s.crit, 2); eq(s.hit, 1); eq(s.mp5, 4); eq(s.ap, 30)
end)

test("parser: caster, weapon and defense lines", function()
    local s = NS.Parser.Parse({
        "Some Staff", "Two-Hand  Staff", "(54.3 damage per second)", "+10 Intellect +12 Stamina",
        "+10 Fire Resistance",
        "Equip: Increases damage and healing done by magical spells and effects by up to 23.",
        "Equip: Improves your chance to get a critical strike with spells by 1%.",
        "Equip: Increases healing done by spells and effects by up to 22.",
        "Equip: Increased Defense +7.",
        "Equip: Increased Swords +5.",
        "Equip: +24 Ranged Attack Power.",
        "Equip: +36 Attack Power when fighting Undead.",
    })
    near(s.wdps, 54.3); eq(s.int, 10); eq(s.sta, 12); eq(s.res, 10); eq(s.spboth, 23)
    eq(s.spcrit, 1); eq(s.heal, 22); eq(s.def, 7); eq(s.wskill, 5); eq(s.rap, 24); eq(s.ap, nil)
end)

test("parser: spell damage of another school is worth nothing to a paladin", function()
    for _, l in ipairs({
        "Equip: Increases damage done by Arcane spells and effects by up to 21.",
        "Equip: Increases damage done by Fire spells and effects by up to 21.",
        "Equip: Increases damage done by Frost spells and effects by up to 21.",
        "Equip: Increases damage done by Nature spells and effects by up to 21.",
        "Equip: Increases damage done by Shadow spells and effects by up to 21.",
        "Équipé : Augmente de 21 au maximum les dégâts infligés par les sorts et effets des Arcanes.",
        "Équipé : Augmente de 21 au maximum les dégâts infligés par les sorts et effets d'Ombre.",
    }) do
        local s, miss = NS.Parser.Parse({ "Cape", l })
        eq(next(s), nil, l); eq(#miss, 0, l)
    end
    for _, l in ipairs({
        "Equip: Increases damage done by Holy spells and effects by up to 21.",
        "Equip: Increases damage done by magical spells and effects by up to 21.",
        "Équipé : Augmente de 21 au maximum les dégâts infligés par les sorts et effets du Sacré.",
    }) do
        eq(NS.Parser.Parse({ "Cape", l }).spdmg, 21, l)
    end
end)

test("tooltip: an Arcane damage cape is a DPS loss against Strength and Agility", function()
    local gargoyle = item(13397, "INVTYPE_CLOAK", { "Stoneskin Gargoyle Cape", "Back", "44 Armor", "+7 Strength",
        "+8 Agility", "+14 Stamina", "+50 Armor" })
    local archivist = item(13386, "INVTYPE_CLOAK", { "Archivist Cape of Arcane Wrath", "Back", "43 Armor",
        "Equip: Restores 4 Mana per 5 sec.",
        "Equip: Increases damage done by Arcane spells and effects by up to 21." })
    local old = EQUIPPED[15]
    EQUIPPED[15] = gargoyle
    NS.Profile.Invalidate()
    local out = hover(archivist)
    if os.getenv("SHOW") then print_real(out) end
    EQUIPPED[15] = old
    NS.Profile.Invalidate()
    local _, n = out:gsub("DPS|r[^\n]* || %-%d+%.%d%%", "")
    eq(n, 4, "every DPS row loses:\n" .. out)
end)

test("parser: expertise (Soulforge) is not dodge", function()
    local s = NS.Parser.Parse({
        "Soulforge Spaulders", "+10 Strength", "+11 Stamina", "+11 Intellect",
        "Equip: Reduces chance to be Dodged or Parried by 1.0%.",
        "Equip: Increases your chance to dodge an attack by 1%.",
    })
    near(s.exp, 1); near(s.dodge, 1); eq(s.str, 10)
end)

---------------------------------------------------------------- data
test("parser: weapon speed from the right-hand text", function()
    local s = NS.Parser.Parse({ "Axe", "Two-Hand  Axe", "Speed 3.80", "(60.5 damage per second)" })
    near(s.speed, 3.8); near(s.wdps, 60.5)
    eq(NS.Parser.Parse({ "Hache", "Vitesse 3,60" }).speed, 3.6)
end)

test("weights: Retribution DPS table only, known stats", function()
    eq(NS.PRESETS, nil, "the other classes are gone")
    for id, w in pairs(NS.RET.weights) do
        assert(NS.STAT_BY_ID[id], "unknown stat " .. id); eq(type(w), "number", id)
    end
    eq(NS.RET.weights.sta, nil, "DPS only: no Defense or Sustain")
end)

test("parser: spell tooltips (damage, weapon %, cooldown), English and French", function()
    local h = NS.Parser.Spell(BY_ID[24239])
    near(h.base, 332); near(h.cd, 6); eq(h.weapon, nil)
    local j = NS.Parser.Spell(BY_ID[20920])
    near(j.base, 71, "normal Judgement, not the stunned one"); near(j.weapon, 0.7)
    local hs = NS.Parser.Spell(BY_ID[900008])
    near(hs.base, 40); near(hs.weapon, 0.5); near(hs.cd, 10)
    local fr = NS.Parser.Spell({ "Marteau de courroux", "Recharge 6 sec.",
        "Lance un marteau qui inflige 316 à 348 points de dégâts du Sacré." })
    near(fr.base, 332); near(fr.cd, 6)
    eq(NS.Parser.SealHit(BY_ID[20293]), 33, "per-hit, not the Judgement")
    eq(NS.Parser.SealHit({ "Chaque attaque en mêlée inflige 33 points de dégâts du Sacré supplémentaires." }), 33)
    local frj = NS.Parser.Spell({ "Libérer l'énergie de ce sceau pour un jugement inflige 68,5 à 73,5 points de dégâts." })
    near(frj.base, 71)
end)

---------------------------------------------------------------- model
local M = NS.Model
local function state(over)
    local st = M.DefaultState()
    st.target = 63   -- the mechanics tests run against a boss (hit cap 9%)
    st.talents = { vengeance = 3, champion = 5, sacredArbiter = 1, holyStrike = 1 }
    st.regen = 200   -- the mechanics tests never run out of mana
    for k, v in pairs(over or {}) do st[k] = v end
    return st
end

test("model: Vengeance stacks, exact chain", function()
    eq(M.VengeanceStacks(0, 15), 0); eq(M.VengeanceStacks(1, 15), 5)
    -- one event per window: every non-crit drops the buff
    -- p = 0.5, n = 1: stays at s with prob 1/2 per step -> simple check against a simulation
    local a, b, c = M.VengeanceStacks(0.1, 15), M.VengeanceStacks(0.2, 15), M.VengeanceStacks(0.3, 15)
    assert(a < b and b < c and c < 5, "more crit, more stacks")
    assert((b - a) > (c - b), "diminishing returns")
    -- Monte Carlo cross-check
    math.randomseed(7)
    local stacks, gap, sum, N = 0, 0, 0, 200000
    for _ = 1, N do
        sum = sum + stacks
        if math.random() < 0.2 then stacks, gap = math.min(5, stacks + 1), 0
        else gap = gap + 1; if gap >= 15 then stacks, gap = 0, 0 end end
    end
    assert(math.abs(sum / N - b) < 0.05, "sim " .. sum / N .. " vs " .. b)
end)

test("model: Vengeance takes a fractional number of hits (no rounding bumps)", function()
    -- between two whole counts, the stacks move smoothly
    local a, b, c = M.VengeanceStacks(0.2, 15), M.VengeanceStacks(0.2, 15.5), M.VengeanceStacks(0.2, 16)
    assert(a < b and b < c, "smooth in the number of hits")
    -- hit weight below the cap: goes down a little with every % (fewer misses left), never jumps
    local prev
    for h = 0, 7, 0.5 do   -- (weights are measured with +1%: stop before the 8% cap)
        local w = M.Weights(state({ hit = h })).hit
        if prev then assert(w <= prev + 1e-6 and w > prev * 0.97, "hit " .. h .. ": " .. prev .. " -> " .. w) end
        prev = w
    end
end)

test("model: hit is worth nothing past the cap", function()
    assert(M.Weights(state({ hit = 5 })).hit > 50)
    near(M.Weights(state({ hit = 9 })).hit, 0)
    near(M.Weights(state({ hit = 12 })).hit, 0)
    local sh = M.Weights(state({ spellhit = 16 }))
    near(sh.spellhit, 0)
end)

test("model: expertise takes dodge off, worth nothing past 6.5% vs +3", function()
    assert(M.Weights(state({ exp = 0 })).exp > 50)
    near(M.Weights(state({ exp = 6.5 })).exp, 0)
end)

test("model: crit loses value as Vengeance saturates; no Vengeance, flatter", function()
    local lo, hi = M.Weights(state({ crit = 10 })).crit, M.Weights(state({ crit = 30 })).crit
    assert(lo > hi * 1.5, lo .. " vs " .. hi)
    local nv = state({ crit = 10 }); nv.talents = { vengeance = 0, champion = 5, sacredArbiter = 1, holyStrike = 1 }
    assert(M.Weights(nv).crit < lo)
end)

test("model: Champion of the Light turns Intellect into spell damage", function()
    local w5 = M.Weights(state())
    local s0 = state(); s0.talents = { vengeance = 3, champion = 0, sacredArbiter = 1, holyStrike = 1 }
    local w0 = M.Weights(s0)
    assert(math.abs((w5.int - w0.int) - 0.6 * w5.spdmg) < 0.01, "60% of Int as spell damage")
    near(w5.str, 10, "1 Str = 2 AP = 10 pts"); near(w5.ap, 5); assert(math.abs(w5.wdps - 70) < 3, "1 weapon DPS ~ 14 AP (Holy Strike is normalized)")
end)

test("model: Holy Strike on cooldown, Sacred Arbiter +20%", function()
    local st = state()
    local _, a = M.Dps(st)
    st.talents = { vengeance = 3, champion = 5, sacredArbiter = 0, holyStrike = 1 }
    local _, b = M.Dps(st)
    near(a.holyStrike, b.holyStrike * 1.2)
    st.talents.holyStrike = 0
    local _, c = M.Dps(st)
    eq(c.holyStrike, 0)
    -- it's a melee strike: hit counts for it, spell hit doesn't
    local s1 = state({ hit = 5 })
    local _, x = M.Dps(s1); local _, y = M.Dps(M.Apply(s1, { hit = 1 }))
    assert(y.holyStrike > x.holyStrike)
end)

test("model: Hammer of Wrath only from level 44 and when known", function()
    local _, a = M.Dps(state({ level = 60, target = 63 }))
    assert(a.how > 0)
    local _, b = M.Dps(state({ level = 43, target = 46 }))
    eq(b.how, 0, "not learned yet")
    local st = state(); st.spells = { how = { known = false } }
    local _, c = M.Dps(st)
    eq(c.how, 0, "not in the spellbook")
    st.spells = { how = { known = true, base = 332, cd = 6 } }
    local _, d = M.Dps(st)
    near(d.how, a.how * (332 + 0.429 * st.sp) / (513.5 + 0.429 * st.sp), "tooltip damage used")
end)

test("model: spell numbers from tooltips replace the constants", function()
    local st = state()
    local _, a = M.Dps(st)
    st.spells = { soc = { base = 300 } }
    local _, b = M.Dps(st)
    assert(b.joc > a.joc)
    st.spells = { holyStrike = { known = true, weapon = 0.25, cd = 10 } }
    local _, c = M.Dps(st)
    assert(c.holyStrike < a.holyStrike)
end)

test("model: Unsealed Wrath releases banked Seal of Command procs", function()
    local st = state()
    st.talents = { vengeance = 3, champion = 5, sacredArbiter = 1, unsealedWrath = 0, holyStrike = 1 }
    local d0, a = M.Dps(st)
    eq(a.sor, 0)
    st.talents.unsealedWrath = 1
    st.fight = { judge = 9, execute = 0.2, uwStacks = 3 }
    local d3, b = M.Dps(st)
    assert(b.soc > a.soc * 1.3, "more Command procs"); assert(b.sor > 0, "Righteousness swing")
    assert(d3 > d0)
    st.fight = { judge = 9, execute = 0.2, uwStacks = 2 }
    local d2, c = M.Dps(st)
    assert(c.soc < b.soc and c.sor > b.sor, "2 stacks: fewer banked procs, more Righteousness swings")
    assert(d3 > d2, "3 stacks is better with the default numbers")
end)

test("model: swap delta is exact across the hit cap", function()
    local st = state({ hit = 8 })
    -- +3% hit only gives 1% before the cap
    local d = M.Delta(st, {}, { hit = 3 })
    near(d, M.Delta(st, {}, { hit = 1 }))
    -- a slower weapon with the same DPS is better (Seal of Command scales with swing damage)
    assert(M.Delta(st, { wdps = 60, speed = 3.6 }, { wdps = 60, speed = 3.9 }) > 0)
end)

test("parser: mana costs and Consecration ticks", function()
    eq(NS.Parser.Cost({ "Hammer of Wrath", "Rank 3", "425 Mana", "30 yd range" }), 425)
    local c, pct = NS.Parser.Cost({ "Judgement", "6% of base mana", "10 sec cooldown" })
    eq(c, nil); near(pct, 0.06)
    local _, fr = NS.Parser.Cost({ "Jugement", "6 % de la mana de base" })
    near(fr, 0.06)
    eq(NS.Parser.Cost({ "Holy Strike", "gives 59 mana to the attacker" }), nil, "only a cost line")
    near(NS.Parser.Consecration({ "Consecrates the land beneath the Paladin, doing 384 Holy damage over 8 sec to enemies who enter the area." }), 48)
    near(NS.Parser.Consecration({ "inflige 384 points de dégâts du Sacré en 8 sec" }), 48)
end)

test("model: buffs on and off are a round trip (Kings multiplies the others)", function()
    local st = state({ str = 300, agi = 100, int = 150, spi = 80, sta = 250, mana = 4000, regen = 10 })
    st.talents.divineStrength, st.talents.divineIntellect = 5, 5
    local list = {}
    for _, b in ipairs(NS.BUFFS) do list[#list + 1] = b.stats end
    local on = M.AddBuffs(st, list)
    -- Strength of Earth 42 + Mark 16, x1.1 (Divine Strength), then x1.1 (Kings)
    near(on.str, (300 + 58 * 1.1) * 1.1)
    near(on.ap, st.ap + 112 + 115 + 2 * (on.str - 300))
    near(on.regen, 10 + (36 + 25) / 5)
    local off = M.RemoveBuffs(on, list)
    for _, k in ipairs({ "str", "agi", "int", "ap", "crit", "sp", "spcrit", "mana", "regen" }) do
        assert(math.abs(off[k] - st[k]) < 1e-6, k .. ": " .. st[k] .. " -> " .. off[k])
    end
end)

test("model: mana shares and Consecration", function()
    local rich = state()
    local d1, a = M.Dps(rich)
    near(a.shares.cons, 1); near(a.shares.seals, 1)
    assert(a.consecration > 0, "Consecration on cooldown")
    -- out of mana: Consecration goes first, then the seal twist
    local poor = state({ regen = 1, mana = 2500 })
    local d2, b = M.Dps(poor)
    assert(b.shares.cons < 0.6 and b.shares.seals < 1 and b.shares.judge > b.shares.seals, "priority when dry")
    assert(d2 < d1)
    -- so Intellect and mp5 are worth more when mana runs dry
    local wr, wp = M.Weights(rich), M.Weights(poor)
    assert(wp.int > wr.int * 1.5, wr.int .. " vs " .. wp.int); assert(wp.mp5 > 0); near(wr.mp5, 0)
    -- Consecration: off when not known, spell crit helps it
    local st = state(); st.spells = { consecration = { known = false } }
    local _, c = M.Dps(st)
    eq(c.consecration, 0)
    local _, e = M.Dps(state({ spcrit = 30 }))
    assert(e.consecration > a.consecration)
    -- a tooltip cost replaces the constant: a cheaper Consecration lasts longer
    local cheap = state({ regen = 1, mana = 2500 }); cheap.spells = { consecration = { known = true, cost = 100 } }
    local _, f = M.Dps(cheap)
    assert(f.shares.cons > b.shares.cons)
end)

test("model: raid scenario adds Windfury, Judgement of Wisdom and boss armor", function()
    local st = state({ regen = 1, mana = 2500 })
    local _, a = M.Dps(st)
    eq(a.windfury, 0)
    st.windfuryAP, st.jowMana = 246, 59
    local _, b = M.Dps(st)
    assert(b.windfury > 0 and b.soc > a.soc, "Windfury hits proc Seal of Command")
    assert(b.shares.cons > a.shares.cons, "Judgement of Wisdom pays for Consecration")
    st.targetArmor = 3731
    local _, c = M.Dps(st)
    near(c.white / b.white, 1 - 3731 / (3731 + 400 + 85 * 60))
    near(c.consecration, b.consecration, "armor doesn't touch Holy damage")
end)

---------------------------------------------------------------- holy
test("parser: Forever's split healing / damage line (English and French)", function()
    local s = NS.Parser.Parse({ "Whitesoul Helm", "509 Armor", "+15 Intellect", "+15 Spirit",
        "Equip: Increases healing done by up to 35 and damage done by up to 12 for all magical spells and effects." })
    eq(s.heal, 35); eq(s.spdmg, 12); eq(s.spboth, nil); eq(s.int, 15); eq(s.spi, 15)
    local f = NS.Parser.Parse({ "Heaume", "Équipé : Augmente les dégâts infligés de 12 au maximum et les soins prodigués de 35 au maximum par les sorts et effets magiques." })
    eq(f.heal, 35); eq(f.spdmg, 12)
end)

local H = NS.Holy
local function holyState(over)
    local st = M.DefaultState()
    st.heal, st.int, st.spi, st.mana, st.spcrit, st.regen, st.baseMana = 370, 301, 195, 5747, 10, 15, 1512
    st.fight = { length = 120, execute = 0.2 }
    for k, v in pairs(over or {}) do st[k] = v end
    return H.State(st)
end

test("holy: build 35/16/0 and the state it makes", function()
    local B = NS.BUILD_HOLY
    local n = 0
    for _, v in pairs(B.talents) do n = n + v end
    eq(n, 51, "35 Holy + 16 Protection")
    for k in pairs(B.talents) do assert(B.maxRank[k] and B.talents[k] <= B.maxRank[k], k) end
    local st = holyState()
    near(st.spiritCast, 0.30, "Reverence 2/2")
    near(st.regen, 15 + 0.30 * M.SpiritRegen(195), "no Spirit regen in the sheet's casting regen yet")
    near(st.spellhit, 8, "Divine Precision 2/2")
    eq(st.talents.champion, nil, "Ret talents are gone: Intellect gives no spell damage")
    -- the sheet already holds 30% of Spirit regen while casting: not counted twice
    local S = M.SpiritRegen(195)
    local had = H.State((function() local x = M.DefaultState(); x.spi = 195; x.regen = 10 + 0.3 * S; x.regenBase = 10 + S; return x end)())
    near(had.regen, 10 + 0.3 * S)
    near(M.SpiritRegen(40), 10); near(M.SpiritRegen(130), 12.5 + 10)
end)

test("holy: healing rotation, Oath of Light, crit and mana", function()
    local st = holyState()
    local hps, b = H.Heal(st)
    assert(hps > 200 and hps < 700, hps)
    local sum = 0
    for _, v in pairs(b.parts) do sum = sum + v end
    near(sum, hps, "parts add up")
    near(b.time[1] + b.time[2] + b.time[3] + b.time[4], 1, "time shares add up")
    assert(b.parts.holyShock > 0 and b.parts.lightsVigil > 0 and b.parts.flash > 0 and b.parts.holyLight > 0)
    -- more healing power, crit, mana and regen all heal more
    for _, over in ipairs({ { heal = 470 }, { spcrit = 20 }, { mana = 7000 }, { regen = 40 } }) do
        assert(H.Heal(holyState(over)) > hps, next(over))
    end
    -- Oath of Light on the target of every Holy Light / Flash
    local tank = holyState(); tank.fight.oath = 1
    assert(H.Heal(tank) > hps)
    -- plenty of mana: Holy Light the whole fight, never out of mana
    local rich = holyState({ regen = 500 })
    local _, r = H.Heal(rich)
    near(r.time[1], 1); eq(r.parts.flash, 0)
    -- no mana at all: what the regen pays for
    local dry = holyState({ mana = 1, regen = 5 })
    local d, e = H.Heal(dry)
    assert(d > 0 and d < hps); assert(e.time[4] > 0.9, e.time[4])
end)

test("holy: healing weights (1 healing power = 1)", function()
    local w = H.Weights("heal", holyState())
    near(w.heal, 1); near(w.spboth, 1, "damage and healing counts as healing")
    assert(w.int > 0.5 and w.mp5 > 1 and w.spcrit > 5 and w.spi > 0 and w.mana > 0, "Int, mp5, crit, Spirit, mana")
    -- Spirit only through Reverence
    local st = holyState(); st.spiritCast = 0
    near(H.Weights("heal", st).spi, 0)
    -- Intellect and mp5 are worth more when mana runs short
    local dry = H.Weights("heal", holyState({ mana = 3000, regen = 5 }))
    assert(dry.mp5 > w.mp5 and dry.int > w.int)
    -- swaps: healing power up, the exact model
    local pts, gain = H.Delta("heal", holyState(), { heal = 10 }, { heal = 40 })
    near(pts, 30, "30 healing power"); assert(gain > 0)
end)

test("holy: DPS rotation and weights (1 spell damage = 1)", function()
    local st = holyState({ target = 63, targetArmor = 976, ap = 600, crit = 8, hit = 3, wdps = 40, speed = 2.5, sp = 120, regen = 60 })
    st.twoHand = false
    local dps, b = H.Dps(st)
    assert(dps > 0)
    for _, k in ipairs({ "white", "sor", "jor", "holyStrike", "holyShock", "consecration", "how" }) do
        assert(b[k] > 0, k)
    end
    near(b.spellMiss, 0.09, "17% vs a boss, less Divine Precision's 8%")
    local w = H.Weights("dps", st)
    near(w.spdmg, 1); near(w.spboth, 1)
    assert(w.str > 0 and w.crit > 0 and w.hit > 0 and w.wdps > 0 and w.spellhit > 0 and w.int > 0)
    eq(w.heal, nil, "healing power doesn't deal damage")
    -- Holy Shock is a talent: without it, no Holy Shock damage
    st.talents.holyShock = 0
    local _, c = H.Dps(st)
    eq(c.holyShock, 0)
end)

test("profile + tooltip: Holy rows", function()
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    eq(#p.scenarios, 5)
    eq(p.scenarios[1].kind, "heal"); eq(p.scenarios[2].spec, "holy"); eq(p.scenarios[3], p.shock)
    eq(p.scenarios[4], p.own); eq(p.scenarios[5], p.raid)
    assert(p.holyHeal.value > 0 and p.holyDps.value > 0)
    eq(p.holyHeal.state.heal, 90 + 0, "healing power from the sheet")
    near(p.holyHeal.weights.heal, 1)
    eq(p.holyHeal.state.talents.lightsVigil, 1)
    eq(p.holyHeal.state.target, 63, "raid buffs vs a boss")
    eq(p.own.state.talents.unsealedWrath, 1, "Ret rows keep their build")
    -- a healing item: the healing row goes up, the Ret rows don't move
    local libram = item(5001, "INVTYPE_HEAD", { "Holy Helm", "Head  Plate", "400 Armor", "+10 Strength", "+10 Stamina",
        "Equip: Increases healing done by up to 44 and damage done by up to 15 for all magical spells and effects." })
    local out = hover(libram)
    local hp = out:match("Heal|r Holy [^\n]-|| %+(%d+%.%d)%%")
    assert(hp and tonumber(hp) > 0, out)
    NS.Commands.Run("status"); NS.Commands.Run("weights"); NS.Commands.Run("build")
    NS.Commands.Run("set oath 1")
    assert(NS.Profile.Get().holyHeal.value > p.holyHeal.value, "Oath target gets every Holy Light / Flash")
    NS.Commands.Run("set oath auto")
    NS.Commands.Run("holy off")
    eq(#NS.Profile.Get().scenarios, 3)
    assert(not hover(libram):find("Holy", 1, true))
    NS.Commands.Run("holy on")
    eq(#NS.Profile.Get().scenarios, 5)
end)


test("shockadin: 21/0/30 build on the Ret model, Holy Shock and its weights", function()
    local B = NS.BUILD_SHOCK
    local n, holy = 0, 0
    for k, v in pairs(B.talents) do
        n = n + v
        assert(B.maxRank[k] and v <= B.maxRank[k], k)
    end
    eq(n, 51, "21 Holy + 30 Retribution")
    eq(B.talents.unsealedWrath, nil); eq(B.talents.holyShock, 1); eq(B.talents.vengeance, 3)
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    local sc = p.shock
    eq(sc.spec, "shock"); eq(sc.state.target, 63); eq(sc.state.talents.champion, 5)
    eq(sc.state.talents.unsealedWrath, nil, "Seal of Command on every swing, no twist")
    near(sc.state.spellhit, p.live.spellhit + 8, "Divine Precision 2/2")
    assert(sc.parts.holyShock > 0 and sc.parts.soc > 0 and sc.parts.sor == 0, "Holy Shock, Seal of Command, no Righteousness")
    near(sc.weights.ap, 5, "Ret scale: 1 AP = 5")
    assert(sc.weights.spdmg > p.raid.weights.spdmg, "spell damage is worth more with Holy Shock")
    assert(sc.weights.spellhit > p.raid.weights.spellhit, "spell hit too")
    -- Holy Shock, Divine Favor: on the Ret model, off for the Ret rows
    eq(p.raid.parts.holyShock, 0)
    local st = sc.state
    local d0, b0 = M.Dps(st)
    local t = {}
    for k, v in pairs(st.talents) do t[k] = v end
    t.divineFavor = 0
    local x = {}
    for k, v in pairs(st) do x[k] = v end
    x.talents = t
    local _, b1 = M.Dps(x)
    assert(b1.holyShock < b0.holyShock, "Divine Favor: one sure crit every 2 min")
    NS.Commands.Run("shock off")
    eq(NS.Profile.Get().shock, nil); eq(#NS.Profile.Get().scenarios, 4)
    NS.Commands.Run("shock on")
    eq(#NS.Profile.Get().scenarios, 5)
end)

---------------------------------------------------------------- scoring
test("scoring: verdicts on DPS only", function()
    local w = NS.RET.weights
    eq(NS.Scoring.Compare({ str = 10 }, { str = 20 }, w).verdict, "upgrade")
    eq(NS.Scoring.Compare({ str = 20 }, { str = 10 }, w).verdict, "downgrade")
    eq(NS.Scoring.Compare({ str = 20 }, { str = 20 }, w).verdict, "sidegrade")
    local r = NS.Scoring.Compare({ sta = 40 }, { str = 20 }, w)
    eq(r.verdict, "upgrade", "Stamina no longer counts")
    near(r.D, 200); eq(r.swings[1].id, "str"); eq(#r.swings, 1)
    near(NS.Scoring.Compare({}, { hit = 2 }, w, 33).D, 33, "model delta overrides the linear one")
end)

---------------------------------------------------------------- profile
test("profile: reads the sheet and talents, live weights", function()
    local p = NS.Profile.Get()
    eq(p.specName, "Paladin")
    eq(p.live.ap, 1200); eq(p.live.crit, 20); eq(p.live.hit, 2); eq(p.live.sp, 80)
    eq(p.state.ap, 1312, "own buffs: + Blessing of Might"); eq(p.state.mana, 4000); eq(p.state.regen, 10)
    eq(p.state.baseMana, 4000 - 20 - 15 * 130)
    eq(p.state.target, 60, "a mob of your level"); eq(p.state.mobLevel, 60)
    eq(p.state.talents.vengeance, 3); eq(p.state.talents.champion, 5); eq(p.state.talents.sacredArbiter, 1)
    eq(p.state.talents.holyStrike, 1); eq(p.state.talents.unsealedWrath, 1)
    eq(p.state.spells.sor.base, 33)
    assert(p.parts.sor > 0)
    eq(#p.estimated, 0, table.concat(p.estimated, ","))
    near(p.state.wdps, 60, "weapon DPS backed out of the sheet damage")
    near(p.state.spells.how.base, 332, "Hammer of Wrath read from its tooltip")
    near(p.state.spells.soc.base, 71); near(p.state.spells.holyStrike.base, 40)
    near(p.state.spells.consecration.tick, 48); eq(p.state.spells.consecration.cost, 565)
    near(p.state.spells.judgement.costPct, 0.06); eq(p.state.spells.how.cost, 425)
    assert(p.parts.consecration > 0, "Consecration in the rotation")
    eq(p.parts.how, 0, "own buffs: out of mana by the execute phase (as in the simulator)")
    assert(p.raid.parts.how > 0)
    local saved = SPELLBOOK["Hammer of Wrath"]
    SPELLBOOK["Hammer of Wrath"] = nil; NS.Profile.Invalidate()
    eq(NS.Profile.Get().raid.parts.how, 0, "not in the spellbook")
    SPELLBOOK["Hammer of Wrath"] = saved
    SHEET.level = 43; SHEET.skill = 215; NS.Profile.Invalidate()
    eq(NS.Profile.Get().state.level, 60, "always computed as a level 60")
    eq(NS.Profile.Get().state.wskill, 300, "a level 60's weapon skill, not a leveling one")
    assert(NS.Profile.Get().raid.parts.how > 0)
    SHEET.level = 60; SHEET.skill = 300; NS.Profile.Invalidate()
    NS.Commands.Run("spells")
    near(p.weights.str, 11, "Divine Strength 5/5: 1 Str = 1.1 Str = 2.2 AP"); assert(p.weights.hit > 50); eq(p.weights.sta, nil)
    SHEET.hit = 10; NS.Profile.Invalidate()
    near(NS.Profile.Get().weights.hit, 0, "capped")
    SHEET.hit = 5; NS.Profile.Invalidate()
    near(NS.Profile.Get().weights.hit, 0, "5% is the cap vs a mob of your level")
    SHEET.hit = 2; NS.Profile.Invalidate()
end)

test("model: effective health = health x (1 + armor / (400 + 85 x mob level)) / damage per swing", function()
    -- armor = 5755 = K vs a level 63 mob: 50% reduction. No dodge or parry,
    -- same level: 5% miss, 5% crit (x2), 90% hits = exactly 1 hit per swing
    local st = state({ hp = 5000, armor = 5755, charLevel = 63, mobLevel = 63, defense = 315, dodge = 0, parry = 0 })
    local eh, x = M.EH(st)
    near(eh, 10000); near(x.reduction, 0.5)
    local w = M.EHWeights(st)
    near(w.sta, 30, "15 health x 2"); near(w.hp, 2); near(w.armor, 5000 / 5755)
    -- 1% dodge removes 1% of hits: 1 / 0.99
    near(w.dodge, 10000 / 0.99 - 10000); near(w.parry, w.dodge)
    -- Agility: 2 armor and 1/20 % dodge
    near(w.agi, (5000 * (1 + 5775 / 5755) / 0.995 - 10000) / 10)
    -- 10 defense: +0.4% miss, dodge, parry, -0.4% crit = 1.6% less per swing
    near(M.EH(M.ApplyEH(st, { def = 10 })), 10000 / 0.984)
    -- 75% armor cap
    near((select(2, M.EH(state({ hp = 1000, armor = 100000 })))).reduction, 0.75)
    -- a mob 3 levels above: armor counts less, it misses less, crits more and crushes 15%
    local up = M.ApplyEH(st, {}); up.charLevel, up.defense = 60, 300
    local _, x = M.EH(up)
    near(x.table.miss, 0.044); near(x.table.crit, 0.056); near(x.table.crush, 0.15)
    -- exact swap, cross term included: +10 Sta and +100 armor
    local d = M.DeltaEH(st, { sta = 5 }, { sta = 15, armor = 100 })
    near(d, 5150 * (1 + 5855 / 5755) - 10000)
end)

test("profile: own buffs vs raid buffs, active buffs taken off first", function()
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    eq(p.own.label, "own buffs"); eq(p.raid.label, "raid buffs")
    eq(p.own.state.target, 60, "a mob of your level"); eq(p.own.state.targetArmor, NS.MobArmor(60))
    eq(p.raid.state.target, 63); eq(p.raid.state.targetArmor, 976)
    eq(p.raid.state.windfuryAP, 246); eq(p.own.state.windfuryAP, 0); eq(p.own.state.jotc, 161)
    assert(p.raid.dps > p.own.dps * 1.3, p.own.dps .. " / " .. p.raid.dps)
    -- a low rank of Might and Kings on you now: taken off, then the scenario's put on
    AURAS = { { name = "Blessing of Might", spellId = 19835, points = { 55 } },
              { name = "Blessing of Kings", spellId = 20217, points = { 10 } } }
    NS.Profile.Invalidate()
    local q = NS.Profile.Get()
    eq(#q.activeBuffs, 2)
    local un = 300 / 1.1   -- Strength without Kings
    near(q.own.state.str, un); near(q.own.state.ap, 1200 - 55 - 2 * (300 - un) + 112)
    -- raid over own: the raid's Kings multiplies a smaller Strength now
    near(q.raid.state.ap - q.own.state.ap, p.raid.state.ap - p.own.state.ap - 2 * 0.1 * (300 - un))
    -- an aura value out of range falls back to the table
    AURAS = { { name = "Battle Shout", spellId = 6673, points = { 9999 } } }
    NS.Profile.Invalidate()
    near(NS.Profile.Get().own.state.ap, 1200 - 115 + 112)
    AURAS = {}
    NS.Profile.Invalidate()
end)

test("profile + tooltip: effective health dimension", function()
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    near(p.eh, 10000, "from UnitHealthMax and UnitArmor, vs a level 60 mob"); near(p.ehWeights.sta, 30)
    assert(p.ehWeights.dodge > 100 and p.ehWeights.def > 0, "avoidance counts")
    eq(p.weights.sta, nil, "Stamina still has no DPS weight")
    NS.Commands.Run("status")
    local found = false
    for _, l in ipairs(printed) do if l:find("Effective health 10000", 1, true) then found = true end end
    assert(found, "status shows EH")
    NS.Commands.Run("eh off"); eq(NS.db.showEH, false); NS.Commands.Run("eh on"); eq(NS.db.showEH, true)
end)

test("profile: other classes get nothing", function()
    PLAYER.class = "WARRIOR"; NS.Profile.Invalidate()
    eq(NS.Profile.Get(), nil)
    NS.Commands.Run("status")
    assert(printed[#printed]:find("Paladins", 1, true))
    PLAYER.class = "PALADIN"; NS.Profile.Invalidate()
end)

test("profile: missing API falls back to defaults, talents can be set by hand", function()
    local old = GetCritChance
    GetCritChance = nil
    local oldTI = GetTalentInfo
    GetTalentInfo = nil
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    eq(p.state.crit, 20, "last good reading is kept")
    eq(p.state.talents.vengeance, 3, "from the build")
    NS.Commands.Run("set vengeance 0"); eq(NS.Profile.Get().state.talents.vengeance, 0)
    NS.Commands.Run("set vengeance 3"); NS.Commands.Run("set target 62")
    p = NS.Profile.Get()
    eq(p.state.talents.vengeance, 3); eq(p.state.target, 62)
    NS.Commands.Run("set uwstacks 2"); eq(NS.Profile.Get().state.fight.uwStacks, 2)
    NS.Commands.Run("set uwstacks auto")
    NS.Commands.Run("set vengeance auto"); NS.Commands.Run("set target auto")
    GetCritChance, GetTalentInfo = old, oldTI
    NS.Profile.Invalidate()
end)

test("profile: unknown spellbook (other language) falls back to the constants", function()
    local old = C_Spell
    C_Spell = nil
    SHEET.regen = 100   -- Consecration is assumed known: keep mana out of it
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    eq(p.state.spells, nil); assert(p.parts.how > 0, "level rule only")
    assert(p.parts.consecration > 0, "Consecration assumed known")
    C_Spell = old; SHEET.regen = 10
    NS.Profile.Invalidate()
end)

test("build: 12/8/31 ranks, no talent API needed, every talent can be changed", function()
    local g = GetTalentInfo
    GetTalentInfo = function() error("talent API must not be called") end
    NS.Profile.Invalidate()
    local t = NS.Profile.Get().state.talents
    eq(t.divineStrength, 5); eq(t.divineIntellect, 5); eq(t.improvedSeals, 5); eq(t.precision, 3)
    eq(t.vengeance, 3); eq(t.champion, 5); eq(t.sacredArbiter, 1); eq(t.unsealedWrath, 1)
    NS.Commands.Run("set improvedseals 0"); eq(NS.Profile.Get().state.talents.improvedSeals, 0)
    NS.Commands.Run("set precision 4"); eq(NS.Profile.Get().state.talents.precision, 3, "max rank 3")
    NS.Commands.Run("set improvedseals auto"); eq(NS.Profile.Get().state.talents.improvedSeals, 5)
    NS.Commands.Run("build"); NS.Commands.Run("talents")
    GetTalentInfo = g
    NS.Profile.Invalidate()
end)

test("model: Divine Strength, Divine Intellect and Improved Seals", function()
    local st = state()
    st.talents = { vengeance = 3, champion = 5, sacredArbiter = 1, holyStrike = 1 }
    local w0 = M.Weights(st)
    st.talents.divineStrength, st.talents.divineIntellect = 5, 5
    local w1 = M.Weights(st)
    near(w1.str, w0.str * 1.1); assert(math.abs(w1.int - w0.int * 1.1) < 0.01)
    near(w1.ap, w0.ap); near(w1.agi, w0.agi)
    local _, a = M.Dps(st)
    st.talents.improvedSeals = 5
    local _, b = M.Dps(st)
    assert(math.abs(b.soc / a.soc - 1.15) < 1e-6 and math.abs(b.joc / a.joc - 1.15) < 1e-6, "Seals +15%")
    near(b.holyStrike, a.holyStrike * (1 + b.vengeance) / (1 + a.vengeance), "Holy Strike isn't a seal")
end)

test("profile: secret values in combat keep the last reading", function()
    issecretvalue = function(v) return v == 1200 - 200 end
    NS.Profile.Invalidate()
    eq(NS.Profile.Get().live.ap, 1200)
    issecretvalue = nil
    NS.Profile.Invalidate()
end)

test("tooltip text is plain ASCII (the game font shows boxes otherwise)", function()
    local src = io.open(ROOT .. "Tooltip.lua"):read("*a"):gsub("\194\183", "")  -- middle dot renders fine
    assert(not src:find("[\128-\255]"), "non-ASCII character in Tooltip.lua")
end)

test("commands: pin / unpin / export / import round trip", function()
    NS.Commands.Run("weight hit 0")
    local p = NS.Profile.Get()
    eq(p.weights.hit, 0); assert(p.overridden); assert(p.pinned.hit)
    local s = NS.Commands.Export(p)
    assert(s:find("hit=0", 1, true) and s:find("str=11", 1, true), s)
    assert(not s:find("/", 1, true) and not s:find("prio", 1, true), s)
    NS.Commands.Run("unpin hit")
    assert(NS.Profile.Get().weights.hit > 50)
    NS.Commands.Run("import hit=0;crit=50")
    p = NS.Profile.Get()
    eq(p.weights.hit, 0); eq(p.weights.crit, 50)
    NS.Commands.Run("reset")
    NS.Commands.Run("import hit=0/0/0|prio=100/50/10")   -- old 3-axis string: DPS number kept
    eq(NS.Profile.Get().weights.hit, 0)
    NS.Commands.Run("reset")
    local w, err = NS.Commands.ParseImport("garbage")
    eq(w, nil); eq(err, "nothing recognised")
    NS.Commands.Run("weights"); NS.Commands.Run("talents"); NS.Commands.Run("status")
end)

test("saved variables from 0.1.x are migrated", function()
    ForeverGearScaleDB = { weights = { ["PALADIN:3"] = { hit = { 0, 0, 0 }, crit = { 50, 0, 0 } }, ["WARRIOR:2"] = {} },
        prio = { ["PALADIN:3"] = { 100, 10, 10 } }, specOverride = { PALADIN = 3 } }
    events.handler(events.frame, "ADDON_LOADED", "ForeverGearScale")
    eq(NS.db.pins.hit, 0); eq(NS.db.pins.crit, 50)
    eq(NS.db.prio, nil); eq(NS.db.weights, nil); eq(NS.db.specOverride, nil)
    NS.Profile.Invalidate()
    eq(NS.Profile.Get().weights.crit, 50)
    NS.Commands.Run("reset")
end)

---------------------------------------------------------------- tooltip flow
local equippedHelm = item(1001, "INVTYPE_HEAD", { "Old Helm", "Head  Plate", "400 Armor", "+10 Strength", "+10 Stamina" })
local newHelm = item(1002, "INVTYPE_HEAD", { "New Helm", "Head  Plate", "565 Armor", "+18 Strength",
    "Equip: Improves your chance to hit by 1%.", "Use: Something fun." })
EQUIPPED[1] = equippedHelm

test("tooltip: upgrade lines added", function()
    local out = hover(newHelm)
    assert(out:find("Gear Scale", 1, true), out)
    assert(out:find("Paladin", 1, true), out)
    local heal, holy, own = out:find("Heal|r Holy", 1, true), out:find("DPS|r Holy", 1, true), out:find("DPS|r Ret", 1, true)
    assert(heal and holy and own and heal < holy and holy < own, "rows: Holy healing, Holy DPS, then Ret\n" .. out)
    assert(out:find("Heal|r Holy |cff9b8f80raid buffs|r || 0.0%", 1, true), "no healing stat: no healing change\n" .. out)
    assert(not out:find("Upgrade", 1, true) and not out:find("grade", 1, true), "no verdict text\n" .. out)
    assert(not out:find("DPS score", 1, true) and not out:find("Shift", 1, true), out)
    assert(not out:find("Defense", 1, true) and not out:find("Sustain", 1, true), out)
    local d, gain = NS.Profile.Get().dpsDelta(NS.ItemStats.Get(equippedHelm), NS.ItemStats.Get(newHelm))
    assert(d > 80, d)   -- 8 Str (80 pts) + 1% hit under the cap
    local pct = string.format("+%.1f%%", math.floor(gain / NS.Profile.Get().dps * 1000 + 0.5) / 10)
    assert(out:find("own buffs|r || " .. pct, 1, true), "DPS change as % of current DPS, " .. pct .. "\n" .. out)
    local _, rgain = NS.Profile.Get().raid.dpsDelta(NS.ItemStats.Get(equippedHelm), NS.ItemStats.Get(newHelm))
    local rpct = string.format("+%.1f%%", math.floor(rgain / NS.Profile.Get().raid.dps * 1000 + 0.5) / 10)
    assert(out:find("raid buffs|r || " .. rpct, 1, true), "raid row, " .. rpct .. "\n" .. out)
    assert(out:find("120 sec fight", 1, true), out)
    -- EH: +165 armor, -10 Stamina (-150 health): exact change from the model
    local e = NS.Profile.Get().ehDelta(NS.ItemStats.Get(equippedHelm), NS.ItemStats.Get(newHelm))
    assert(e < 0, "losing 150 health costs more than 165 armor gives: " .. e)
    assert(out:find("Effective health", 1, true) and out:find(math.floor(e + 0.5) .. " EH", 1, true), out)
    NS.Commands.Run("eh off")
    assert(not hover(newHelm):find("Effective health", 1, true))
    NS.Commands.Run("eh on")
end)

test("tooltip: hovering the equipped item shows its own scores", function()
    local out = hover(equippedHelm)
    assert(out:find("Equipped", 1, true) and out:find("own buffs|r || %+%d+%.%d%%"), out)
    assert(out:find("Effective health", 1, true) and out:find("+%d+ EH"), out)
end)

test("tooltip: shift shows stat swings and unscored effects", function()
    SHIFT = true
    local out = hover(newHelm)
    SHIFT = false
    assert(out:find("Strength", 1, true) and out:find("Hit %", 1, true), out)
    assert(out:find("1 special effect", 1, true), out)
    assert(out:find("EH|r Stamina", 1, true) and out:find("EH|r Armor", 1, true), out)
end)

test("tooltip: rings pick the weaker equipped ring", function()
    EQUIPPED[11] = item(2001, "INVTYPE_FINGER", { "Good Ring", "Finger", "+20 Strength" })
    EQUIPPED[12] = item(2002, "INVTYPE_FINGER", { "Bad Ring", "Finger", "+5 Strength" })
    local cand = item(2003, "INVTYPE_FINGER", { "New Ring", "Finger", "+12 Strength" })
    local out = hover(cand)
    assert(out:find("vs Ring 2", 1, true), out)
    assert(out:find("|| %+%d+%.%d%%"), out)
end)

test("tooltip: two-hander compares against main + off hand", function()
    EQUIPPED[16] = item(3001, "INVTYPE_WEAPONMAINHAND", { "Sword", "Main Hand  Sword", "(40.0 damage per second)", "+5 Strength" })
    EQUIPPED[17] = item(3002, "INVTYPE_SHIELD", { "Shield", "Off Hand  Shield", "2000 Armor", "+10 Stamina" })
    local cand = item(3003, "INVTYPE_2HWEAPON", { "Big Axe", "Two-Hand  Axe", "(60.0 damage per second)", "+25 Strength" })
    local out = hover(cand)
    assert(out:find("Main + Off hand", 1, true), out)
    NS.Profile.Invalidate()
    near(NS.Profile.Get().state.wdps, 40, "weapon DPS read from the main hand tooltip")
end)

test("tooltip: empty slot is a pure upgrade, non-gear is ignored", function()
    local cloak = item(4001, "INVTYPE_CLOAK", { "Cloak", "Back", "40 Armor", "+5 Agility" })
    local out = hover(cloak)
    assert(out:find("own buffs|r || %+%d+%.%d%%"), out)
    local ring = item(4003, "INVTYPE_FINGER", { "Hit Ring", "Finger", "Equip: Improves your chance to hit by 1%." })
    assert(not hover(ring):find("Effective health", 1, true), "no defensive stat: no EH line")
    local potion = item(4002, "", { "Potion", "Use: Restores 500 health." })
    eq(hover(potion), "")
end)

test("tooltip: shopping tooltips and disabled addon are skipped", function()
    local other = newTooltip()
    eq(hover(newHelm, other), "")
    NS.Commands.Run("off")
    eq(hover(newHelm), "")
    NS.Commands.Run("on")
end)

---------------------------------------------------------------- weapon procs
test("model: proc uptime over a fight from the pull", function()
    eq(M.ProcUptime(0, 12, 120), 0)
    -- a long fight tends to 1 - e^(-rate x duration)
    near(M.ProcUptime(0.05, 12, 1e9), 1 - math.exp(-0.6))
    -- shorter fight: the first seconds before the first proc weigh more
    assert(M.ProcUptime(0.05, 12, 120) < 1 - math.exp(-0.6))
    -- Monte Carlo cross-check, 1 sec steps
    math.randomseed(3)
    local up, N = 0, 4000
    for _ = 1, N do
        local left = 0
        for _ = 1, 120 do
            if math.random() < 0.05 then left = 12 end
            if left > 0 then up = up + 1; left = left - 1 end
        end
    end
    assert(math.abs(up / N / 120 - M.ProcUptime(0.05, 12, 120)) < 0.02, up / N / 120)
end)

test("model: Destiny, at the simulator's uptime", function()
    local st = state({ speed = 3.6, wspeed = 3.6 })
    local d0 = M.Dps(st)
    st.procs = { proc647 = 1 }
    local d1, b = M.Dps(st)
    assert(d1 > d0 * 1.03, d0 .. " -> " .. d1)
    eq(#b.procs, 1)
    assert(b.procs[1].uptime > 0.3 and b.procs[1].uptime < 0.6, b.procs[1].uptime)
    near(b.procStats.str, 200 * b.procs[1].uptime)
    -- swapping Destiny for the same weapon without its proc loses it
    local destiny = { wdps = 54, speed = 3.6, str = 10, proc647 = 1 }
    local plain = { wdps = 54, speed = 3.6, str = 10 }
    local pts, gain = M.Delta(st, destiny, plain)
    assert(gain < 0 and pts < -100, "the proc is worth " .. -pts .. " pts")
    near(M.Delta(st, plain, plain), 0)
    -- Kings makes the proc's Strength worth 10% more
    local list = { { kings = 0.1 } }
    local k = M.AddBuffs(st, list)
    local _, bk = M.Dps(k)
    assert(math.abs(bk.procStats.str - b.procStats.str) < 20, "same uptime, roughly")
    eq(k.statMult, 1.1)
end)

test("profile + tooltip: the weapon's proc is read and scored", function()
    local destiny = item(647, "INVTYPE_2HWEAPON", { "Destiny", "Two-Hand  Sword", "155 - 233 Damage", "Speed 3.60",
        "(53.9 damage per second)", "+10 Strength", "Chance on hit: Increases Strength by 200 for 12 sec." })
    local st, miss = NS.ItemStats.Get(destiny)
    eq(st.proc647, 1); eq(#miss, 0, "a known proc isn't listed as not scored")
    local twin = item(648, "INVTYPE_2HWEAPON", { "Plain Sword", "Two-Hand  Sword", "155 - 233 Damage", "Speed 3.60",
        "(53.9 damage per second)", "+10 Strength", "Chance on hit: Something we don't know." })
    local _, miss2 = NS.ItemStats.Get(twin)
    eq(#miss2, 1)
    -- wearing a plain sword with Crusader: enchants are not counted
    local oldMH, oldOH = EQUIPPED[16], EQUIPPED[17]
    EQUIPPED[16] = (twin:gsub("item:648::", "item:648:1900:")); EQUIPPED[17] = nil
    ITEMS[EQUIPPED[16]] = ITEMS[twin]
    NS.Profile.Invalidate()
    local p = NS.Profile.Get()
    eq(next(p.state.procs), nil, "no proc from the enchant")
    eq(p.parts.procs, nil)
    -- hovering Destiny: an upgrade over the same sword without the proc, on both rows
    local out = hover(destiny)
    local _, n = out:gsub("buffs|r[^\n]* || %+%d+%.%d%%", "")
    eq(n, 3, "the Ret rows and the Shockadin row gain:\n" .. out)
    assert(out:find("Shockadin |cff9b8f80raid buffs|r || %+%d"), out)
    EQUIPPED[16], EQUIPPED[17] = oldMH, oldOH
    NS.Profile.Invalidate()
end)

---------------------------------------------------------------- set bonuses
local function lightforge(have, own)   -- the tooltip as the game shows it with `have` pieces worn
    local L = {}
    for _, l in ipairs(own) do L[#L + 1] = l end
    L[#L + 1] = "Lightforge Armor (" .. have .. "/8)"
    L[#L + 1] = "  Lightforge Belt"
    for _, b in ipairs({ { 2, "+8 All Resistances." },
        { 3, "Increases damage and healing done by magical spells and effects by up to 18." },
        { 4, "When struck by a harmful spell, has a 7% chance of Silencing the caster for 3 sec." },
        { 5, "Chance on melee autoattack and spellcast to increase your damage and healing done by magical spells and effects by up to 65 for 10 sec." },
        { 6, "Restores 8 mana per 5 sec." } }) do
        L[#L + 1] = (have >= b[1] and "" or "(" .. b[1] .. ") ") .. "Set: " .. b[2]
    end
    return L
end
local GAUNTLETS = { "Lightforge Gauntlets", "Hands", "386 Armor", "+14 Strength", "+9 Stamina", "+5 Intellect", "+14 Spirit" }

-- Wear `n` Lightforge pieces (gauntlets first), run fn, put everything back.
local function wearing(n, setID, fn)
    local old, oldInfo = {}, C_Item.GetItemInfo
    for i = 1, 19 do old[i], EQUIPPED[i] = EQUIPPED[i], nil end
    NS.db.sets = {}
    NS.ItemStats.ClearCache()
    C_Item.GetItemInfo = function(link)
        if link:find("item:167") and setID then return "x", nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, setID end
    end
    local slots = { { 10, 16724, "INVTYPE_HAND" }, { 6, 16723, "INVTYPE_WAIST" }, { 3, 16729, "INVTYPE_SHOULDER" }, { 9, 16722, "INVTYPE_WRIST" } }
    for i = 1, n do
        local s = slots[i]
        EQUIPPED[s[1]] = item(s[2], s[3], lightforge(n, i == 1 and GAUNTLETS or { "Lightforge piece " .. i, "+1 Strength" }))
    end
    NS.Profile.Invalidate()
    local ok, err = pcall(fn)
    for i = 1, 19 do EQUIPPED[i] = old[i] end
    C_Item.GetItemInfo = oldInfo
    NS.db.sets = {}
    NS.ItemStats.ClearCache(); NS.Profile.Invalidate()
    if not ok then error(err, 0) end
end
local GRIPS = { "Death Grips", "Hands", "404 Armor", "+22 Strength", "Equip: Improves your chance to hit by 0.5%." }

test("parser: the set name and bonuses are not the item's stats", function()
    local s = NS.Parser.Parse(lightforge(3, GAUNTLETS))
    eq(s.armor, 386, "'Lightforge Armor (3/8)' is not 3 armor"); eq(s.spboth, nil); eq(s.allres, nil)
    local set = NS.Parser.Set(lightforge(3, GAUNTLETS))
    eq(set.name, "Lightforge Armor"); eq(#set.bonuses, 5)
    eq(set.bonuses[2].pieces, nil); eq(set.bonuses[2].stats.spboth, 18)
    eq(set.bonuses[4].pieces, 5); eq(set.bonuses[4].stats, nil, "a proc is not +65 spell damage")
    eq(set.bonuses[5].stats.mp5, 8)
    eq(NS.Parser.Set(GRIPS), nil)
end)

test("parser: only plain stats count as a set bonus", function()
    local function one(text, want)
        local s = NS.Parser.SetBonus(text)
        assert(s, "not read: " .. text)
        for k, v in pairs(want) do near(s[k] or 0, v, text .. " " .. k) end
        for k in pairs(s) do assert(want[k], text .. ": extra " .. k) end
    end
    one("+40 Attack Power.", { ap = 40 })
    one("+200 Armor.", { armor = 200 })
    one("Improves your chance to get a critical strike with melee attacks by 1.0%.", { crit = 1 })
    one("Improves your chance to get a critical strike with spells by 1.0%.", { spcrit = 1 })
    one("Reduces the chance for your attacks to be dodged or parried by 2%.", { exp = 2 })
    one("Increases your chance to hit with spells and attacks by 3%.", { hit = 3, spellhit = 3 })
    one("Increases healing done by up to 44 and damage done by up to 15 for all magical spells and effects.", { heal = 44, spdmg = 15 })
    one("+40 Attack Power, up to 23 increased damage from spells, and up to 44 increased healing from spells.", { ap = 40, spdmg = 23, heal = 44 })
    one("Increased Defense +15.", { def = 15 })
    one("+8 à toutes les résistances.", { allres = 8 })
    one("+40 à la puissance d’attaque.", { ap = 40 })
    one("Améliore vos chances d’infliger un coup critique de 1.5 %.", { crit = 1.5 })
    one("Augmente vos chances d’infliger un coup critique avec vos sorts de 1,0 %.", { spcrit = 1 })
    one("Augmente les dégâts et les soins produits par les sorts et effets magiques de 47 au maximum.", { spboth = 47 })
    one("Augmente les soins prodigués d’un maximum de 44 et les dégâts d’un maximum de 15 pour tous les sorts et effets magiques.", { heal = 44, spdmg = 15 })
    one("Réduit les chances que vos attaques soient esquivées ou parées de 2 %.", { exp = 2 })
    one("Rend 8 points de mana toutes les 5 secondes.", { mp5 = 8 })
    one("Défense augmentée de 15.", { def = 15 })
    for _, t in ipairs({
        "Chance on melee attack to increase your damage and healing done by magical spells and effects by up to 65 for 10 sec.",
        "+30 Attack Power against Humanoids.", "Increases the critical strike chance of Holy Shock by 5%.",
        "Increases the chance of triggering a Judgement of Light heal by 10%.",
        "Your Hand of Reckoning ability never misses, and your chance to be Dodged or Parried is reduced by 2%.",
        "Increases damage done to Dragonkin by magical spells and effects by up to 53.",
        "4% chance to parry the next attack after a block.",
        "+30 de puissance d’attaque contre les morts-vivants.",
        "Augmente de 10% les chances de déclencher un Jugement de lumière.",
    }) do eq(NS.Parser.SetBonus(t), nil, t) end
end)

test("tooltip: breaking 3/8 Lightforge costs its 18 spell damage and healing", function()
    wearing(3, 188, function()
        local grips = item(18722, "INVTYPE_HAND", GRIPS)
        local lost, gained, list = NS.ItemStats.SetChanges({ EQUIPPED[10] }, grips)
        eq(lost.spboth, 18); eq(lost.allres, nil, "still 2 pieces"); eq(next(gained), nil); eq(#list, 1)
        local out = hover(grips)
        if os.getenv("SHOW") then print_real(out) end
        assert(out:find("Set bonus|r lost |cff9b8f80Lightforge Armor (3)|r || +18 Spell dmg + healing", 1, true), out)
        -- the row is the model's swap with the 18 in it
        local sc = NS.Profile.Get().holyHeal
        local g, c = NS.ItemStats.Get(EQUIPPED[10]), NS.ItemStats.Get(grips)
        eq(g.spboth, nil, "the cached item stats are untouched")
        local _, plain = sc.dpsDelta(g, c)
        local _, full = sc.dpsDelta(NS.ItemStats.Plus(g, { spboth = 18 }), c)
        assert(full < plain, "worse with the bonus lost")
        local shown = tonumber(out:match("Heal|r Holy [^\n]* || (%-?[%d%.]+)%%"))
        assert(math.abs(shown - full / sc.value * 100) < 0.15, "row " .. shown .. " vs " .. full / sc.value * 100)
        -- hovering the worn gauntlets shows the bonus they hold up
        out = hover(EQUIPPED[10])
        assert(out:find("Set bonus|r |cff9b8f80Lightforge Armor (3)|r || +18", 1, true), out)
    end)
end)

test("sets: completing, swapping inside a set, procs, same item twice", function()
    wearing(2, 188, function()
        local bracers = item(16722, "INVTYPE_WRIST", lightforge(2, { "Lightforge Bracers", "+7 Strength" }))
        local lost, gained = NS.ItemStats.SetChanges({}, bracers)
        eq(gained.spboth, 18); eq(next(lost), nil)
        local other = item(16799, "INVTYPE_HAND", lightforge(2, { "Other Lightforge Gauntlets", "+7 Strength" }))
        local _, _, list = NS.ItemStats.SetChanges({ EQUIPPED[10] }, other)
        eq(#list, 0, "one piece for another")
        _, gained = NS.ItemStats.SetChanges({}, EQUIPPED[10])
        eq(next(gained), nil, "the same item twice is one piece")
    end)
    wearing(4, 188, function()
        local lost, _, list = NS.ItemStats.SetChanges({ EQUIPPED[10] })
        eq(next(lost), nil); eq(list[1].pieces, 4); eq(list[1].stats, nil)
        assert(hover(item(18722, "INVTYPE_HAND", GRIPS)):find("Lightforge Armor (4)|r || not scored", 1, true))
    end)
end)

test("sets: without the set id, pieces are learned from numbered lines", function()
    wearing(3, nil, function()
        local grips = item(18722, "INVTYPE_HAND", GRIPS)
        assert(hover(grips):find("Set bonus|r may change", 1, true), "unknown: says so")
        -- seen once with nothing worn: all numbered
        NS.ItemStats.Get(item(16725, "INVTYPE_FEET", lightforge(0, { "Lightforge Boots", "+8 Strength" })))
        eq(table.concat(NS.db.sets["Lightforge Armor"], ","), "2,3,4,5,6")
        eq(NS.ItemStats.SetChanges({ EQUIPPED[10] }, grips).spboth, 18)
    end)
end)

test("character: expertise from an active set bonus is counted", function()
    wearing(2, 188, function()
        for _, slot in ipairs({ 10, 6 }) do
            local l = ITEMS[EQUIPPED[slot]].lines
            for i, t in ipairs(l) do
                if t:find("All Resistances") then l[i] = "Set: Reduces the chance for your attacks to be dodged or parried by 2%." end
            end
        end
        NS.ItemStats.ClearCache(); NS.Profile.Invalidate()
        near(NS.Profile.Get().live.exp, 2)
    end)
end)

test("data: set pieces go up in order", function()
    eq(table.concat(NS.SET_PIECES[188], ","), "2,3,4,5,6"); eq(table.concat(NS.SET_PIECES[516], ","), "2,4,6,8")
    for id, p in pairs(NS.SET_PIECES) do
        for i = 2, #p do assert(p[i] >= p[i - 1], "set " .. id) end
    end
end)

print_real(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
