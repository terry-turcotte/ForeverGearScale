-- Model.lua
-- A small Retribution Paladin damage model (Seal of Command rotation). Pure
-- Lua, no game API, so it runs in the offline tests.
--
-- The DPS axis comes from here: weights are the marginal DPS of each stat at
-- your *current* character sheet, so they move as you gear (hit is worth 0
-- once capped, crit is worth less once Vengeance never drops).
--
-- Rotation modelled:
--   white swings (2H) + Seal of Command procs (7 PPM, 70% weapon damage)
--   (+ the Unsealed Wrath seal twist: bank Command stacks, release them with
--   one Seal of Righteousness swing)
--   + Holy Strike on cooldown (10 sec) + Judgement of Command every `judge`
--   sec + Hammer of Wrath during the last `execute` part of the fight, all
--   multiplied by the average Vengeance bonus.
--
-- Spell numbers (base damage, weapon %, cooldown) are read in game from your
-- own spell tooltips when possible (st.spells, see Character.lua); the
-- constants below are the fallback: vanilla level-60 / pre-launch values.

local _, NS = ...
local Model = {}
NS.Model = Model

Model.CONST = {
    apPerStr = 2,           -- paladins: 1 Strength = 2 Attack Power
    agiPerCrit = 20,        -- 20 Agility = 1% melee crit
    intPerSpellCrit = 54,   -- 54 Intellect = 1% spell crit
    championPerRank = 0.12, -- Champion of the Light: 12% of Intellect as spell damage per rank (60% at 5/5)
    vengeancePerRank = 1,   -- Vengeance: +1% damage per rank per stack (3% at 3/3)
    vengeanceStacks = 5,
    divineStrengthPerRank = 0.02,  -- Divine Strength: +2% Strength per rank
    divineIntellectPerRank = 0.02, -- Divine Intellect: +2% Intellect per rank
    improvedSealsPerRank = 0.03,   -- Improved Seals: +3% Seal and Judgement damage per rank
    judgementCD = 10, improvedJudgementPerRank = 1, -- Improved Judgement: -1 sec per rank
    twoHandSpecPerRank = 0.02,     -- Two-Handed Weapon Specialization: +2% Physical and Holy damage per rank
    vengeanceDuration = 30,
    socPPM = 7, socWeapon = 0.7, socCoef = 0.2,
    -- Numbers below are Forever's, from the game files as WoWSims Forever
    -- reads them.
    -- Judgement of Command, rank 5: 194 to 211 Holy damage (double only on a
    -- stunned target, which bosses never are), +42.9% of spell damage. It
    -- rolls on the melee table (melee hit and crit, never dodged or parried).
    jocBase = 202.5, jocCoef = 0.429,
    -- Holy Strike (rank 8): 50% of (normalized weapon damage + 97 to 121 +
    -- 42.9% of spell damage): the percent scales the flat part and the spell
    -- damage too. Normalized: a two-hander counts as a 3.3 speed weapon.
    -- Melee hit and crit. Sacred Arbiter: +20%.
    holyStrikeWeapon = 0.5, holyStrikeBase = 109, holyStrikeCoef = 0.429, holyStrikeCD = 10,
    normalizedSpeed = 3.3,
    sacredArbiterBonus = 0.2,
    -- Unsealed Wrath (Ret capstone): each landed hit with a seal stores a copy
    -- (max 3, 15 sec); the first landed hit with another seal releases them,
    -- each with the seal's normal proc chance.
    uwMaxStacks = 3,
    -- Seal of Righteousness, Holy damage added to each swing (read from its
    -- tooltip when possible): rank 8 is 18.8 x weapon speed, x1.2 with a
    -- two-hander, +12% of spell damage. Does not crit. Under Unsealed Wrath
    -- its own copy is stored too and fires on the next Seal of Command
    -- swing, so each twist deals it twice.
    sorPerSpeed = 18.8 * 1.2, sorCoef = 0.12,
    -- Hammer of Wrath: learned at 44 in Forever (ranks at 44 / 52 / 60), 6 sec
    -- cooldown, 1 sec cast (instant with Champion of the Light 5/5).
    -- 489 to 538 Holy damage +42.9% of spell damage, ranged hit and crit.
    howBase = 513.5, howCoef = 0.429, howCD = 6, howLevel = 44,
}
local K = Model.CONST

-- judge = nil: Judgement on cooldown (10 sec, -1 per Improved Judgement rank).
Model.DEFAULT_FIGHT = { execute = 0.2, uwStacks = 3 }

-- A level-60 Ret with blues/epics, used when the client gives us nothing.
function Model.DefaultState()
    return {
        level = 60, target = 60, charLevel = 60, mobLevel = 60,
        ap = 1100, crit = 18, hit = 3, wskill = 300, wdps = 60, speed = 3.6,
        sp = 60, spcrit = 8, spellhit = 0,
        hp = 4500, armor = 4500, defense = 300, dodge = 5, parry = 5,
        talents = { vengeance = 0, champion = 0, sacredArbiter = 0, unsealedWrath = 0, holyStrike = 1 },
        fight = { execute = 0.2, uwStacks = 3 },
    }
end

local function clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end

-- Average number of Vengeance stacks over the events that can benefit from it.
-- p = chance an event is a crit, n = events per buff duration (the buff drops
-- after n non-crits in a row). Exact solution of the stack chain:
--   at 0 stacks you wait 1/p events for a crit;
--   at s >= 1 you spend (1 - q^n)/p events, then go up (prob a = 1 - q^n) or
--   drop to 0.
function Model.VengeanceStacks(p, n, maxStacks)
    maxStacks = maxStacks or K.vengeanceStacks
    if p <= 0 or n <= 0 then return 0 end
    if p >= 1 then return maxStacks end
    local q = 1 - p
    local a = 1 - q ^ n
    if a >= 1 - 1e-12 then return maxStacks end
    -- embedded chain weights (pi), time spent per visit (T)
    local pi = { [0] = 1, 1 }
    for s = 2, maxStacks - 1 do pi[s] = pi[s - 1] * a end
    pi[maxStacks] = (maxStacks > 1 and pi[maxStacks - 1] or 1) * a / (1 - a)
    local num, den = 0, pi[0] / p
    for s = 1, maxStacks do
        local t = pi[s] * a / p
        num, den = num + s * t, den + t
    end
    return num / den
end

-- Returns total DPS and a breakdown.
function Model.Dps(st)
    local f = st.fight or Model.DEFAULT_FIGHT
    local t = st.talents or {}
    local level = st.level or 60
    local target = st.target or level
    local skill = st.wskill or level * 5

    -- Melee attack table (vanilla rules).
    local d = math.max(0, target * 5 - skill)
    -- 8% vs a level 63 boss: Forever's hit cap is 8% (no hidden extra 1%).
    local miss = 5 + d * (d > 10 and 0.2 or 0.1)
    miss = math.max(0, miss - (st.hit or 0)) / 100
    -- Expertise ("chance to be Dodged or Parried" -x%) takes dodge off; we
    -- attack from behind, so parry never shows up.
    local dodge = math.max(0, 5 + d * 0.1 - (st.exp or 0)) / 100
    local glance = clamp(10 + (target * 5 - math.min(skill, level * 5)) * 2, 0, 60) / 100
    if target < level then glance = 0 end
    local glanceLow = clamp(1.3 - 0.05 * d, 0.01, 0.91)
    local glanceHigh = clamp(1.2 - 0.03 * d, 0.2, 0.99)
    local glanceMult = (glanceLow + glanceHigh) / 2
    local crit = math.max(0, (st.crit or 0) - (d > 10 and 0.2 * d or 0.04 * d)) / 100

    local landed = math.max(0, 1 - miss - dodge)
    local whiteCrit = math.min(crit, math.max(0, landed - glance))
    local specialCrit = math.min(crit, landed)

    local speed = (st.speed and st.speed > 0) and st.speed or 3.6
    local swing = ((st.wdps or 0) + (st.ap or 0) / 14) * speed
    local white = swing / speed * (glance * glanceMult + whiteCrit * 2 + (landed - glance - whiteCrit))

    -- Seal of Command: 7 procs per minute on landed swings, own melee roll.
    -- Spell numbers read from the tooltips win over the constants.
    local S = st.spells or {}
    local function val(key, field, default)
        local v = S[key] and S[key][field]
        return type(v) == "number" and v or default
    end
    local function known(key) return not (S[key] and S[key].known == false) end

    local sp = st.sp or 0
    -- Unsealed Wrath cycle: `uwStacks` landed swings with Command (one stored
    -- copy each), then one landed swing with Righteousness releases them all.
    local uwShare, storedPerSec, sorPerSec = 1, 0, 0
    if (t.unsealedWrath or 0) > 0 and landed > 0 then
        local stacks = clamp(math.floor(f.uwStacks or 3), 1, K.uwMaxStacks)
        local socSwings = stacks / landed            -- swings needed to land `stacks` hits
        local cycleSec = (socSwings + 1 / landed) * speed
        uwShare = socSwings / (socSwings + 1 / landed)
        local procChance = math.min(1, K.socPPM * speed / 60)
        storedPerSec = stacks * procChance / cycleSec
        sorPerSec = 1 / cycleSec
    end
    local socPerSec = K.socPPM / 60 * landed * uwShare + storedPerSec
    local seals = 1 + (t.improvedSeals or 0) * K.improvedSealsPerRank
    local soc = socPerSec * (val("soc", "weapon", K.socWeapon) * swing + K.socCoef * sp) * (landed + specialCrit) * seals
    local sor = 2 * sorPerSec * (val("sor", "base", K.sorPerSpeed * speed) + K.sorCoef * sp) * seals

    -- Spell hit table: kept for spells that use it (none of the rotation's
    -- damage does in Forever: Judgement is melee, Hammer of Wrath ranged).
    local spellMissBase = ({ [0] = 4, 5, 6, 17 })[clamp(target - level, 0, 3)]
        + math.max(0, target - level - 3) * 11
    local sHit = 1 - math.max(1, spellMissBase - (st.spellhit or 0)) / 100
    local spcrit = math.max(0, st.spcrit or 0) / 100
    local judge = math.max(1, f.judge or (K.judgementCD - (t.improvedJudgement or 0) * K.improvedJudgementPerRank))
    -- Judgement of Command: melee table, never dodged (no active defense).
    local jHit = 1 - miss
    local joc = (val("soc", "base", K.jocBase) + K.jocCoef * sp) * jHit * (1 + crit) / judge * seals
    -- Holy Strike: a melee special (miss/dodge, melee crit x2), on cooldown.
    -- Weapon percent x (normalized weapon damage + flat + spell damage share).
    local useHS = (t.holyStrike or 1) > 0 and known("holyStrike")
    local hsCD = math.max(1, val("holyStrike", "cd", K.holyStrikeCD))
    local hs = 0
    if useHS then
        local normSwing = (st.wdps or 0) * speed + (st.ap or 0) / 14 * K.normalizedSpeed
        hs = val("holyStrike", "weapon", K.holyStrikeWeapon)
            * (normSwing + val("holyStrike", "base", K.holyStrikeBase) + K.holyStrikeCoef * sp)
            * (1 + (t.sacredArbiter or 0) * K.sacredArbiterBonus)
            * (landed + specialCrit) / hsCD
    end
    -- Hammer of Wrath: only once learned (level 44), only in the execute phase.
    local useHoW = known("how") and level >= K.howLevel
    local exec = useHoW and clamp(f.execute or 0, 0, 1) or 0
    local howCD = math.max(1, val("how", "cd", K.howCD))
    local how = exec * (val("how", "base", K.howBase) + K.howCoef * sp) * (1 - miss) * (1 + crit) / howCD

    -- Vengeance: every non-periodic hit above can crit and refresh the buff.
    local dur = K.vengeanceDuration
    local events = {
        { dur / speed, whiteCrit },
        { dur * socPerSec, specialCrit },
        { 2 * dur * sorPerSec, 0 },
        { dur / judge, jHit * crit },
        { useHS and dur / hsCD or 0, specialCrit },
        { exec * dur / howCD, (1 - miss) * crit },
    }
    local n, pc = 0, 0
    for _, e in ipairs(events) do n, pc = n + e[1], pc + e[1] * e[2] end
    local stacks = n > 0 and Model.VengeanceStacks(pc / n, n) or 0
    local veng = (t.vengeance or 0) * K.vengeancePerRank / 100 * stacks

    local raw = white + soc + sor + joc + hs + how
    -- Two-Handed Weapon Specialization: every hit above is Physical or Holy.
    local twoHand = 1 + (t.twoHandSpec or 0) * K.twoHandSpecPerRank
    return raw * (1 + veng) * twoHand, {
        white = white, soc = soc, sor = sor, joc = joc, holyStrike = hs, how = how,
        vengeance = veng, stacks = stacks, miss = miss, spellMiss = 1 - sHit,
    }
end

-- Stats the model understands, and the step used to measure each one.
Model.STEP = {
    str = 10, agi = 10, int = 10, ap = 10, crit = 1, hit = 1, exp = 1, wskill = 1, wdps = 1,
    spdmg = 10, spboth = 10, spcrit = 1, spellhit = 1,
}

-- New state with item stats `d` added (sign = -1 removes them).
function Model.Apply(st, d, sign)
    sign = sign or 1
    local t = st.talents or {}
    local n = {}
    for k, v in pairs(st) do n[k] = v end
    local function g(id) return (d[id] or 0) * sign end
    local champ = (t.champion or 0) * K.championPerRank
    -- % talents scale the Strength and Intellect an item adds (your sheet
    -- already has them on what you wear).
    local str = g("str") * (1 + (t.divineStrength or 0) * K.divineStrengthPerRank)
    local int = g("int") * (1 + (t.divineIntellect or 0) * K.divineIntellectPerRank)
    n.ap = (st.ap or 0) + g("ap") + str * K.apPerStr
    n.crit = (st.crit or 0) + g("crit") + g("agi") / K.agiPerCrit
    n.hit = (st.hit or 0) + g("hit")
    n.exp = (st.exp or 0) + g("exp")
    n.wskill = (st.wskill or 300) + g("wskill")
    n.wdps = (st.wdps or 0) + g("wdps")
    n.sp = (st.sp or 0) + g("spdmg") + g("spboth") + int * champ
    n.spcrit = (st.spcrit or 0) + g("spcrit") + int / K.intPerSpellCrit
    n.spellhit = (st.spellhit or 0) + g("spellhit")
    return n
end

-- DPS gained per Attack Power: the anchor of the scale (1 AP = 5 pts).
local function perAP(st, base)
    local up = Model.Dps(Model.Apply(st, { ap = 10 }))
    local v = (up - base) / 10
    return v > 0 and v or nil
end

-- Points per 1 stat on the DPS axis, at the current state.
function Model.Weights(st)
    local base = Model.Dps(st)
    local ap = perAP(st, base)
    local w = {}
    if not ap then return w end
    for id, step in pairs(Model.STEP) do
        local up = Model.Dps(Model.Apply(st, { [id] = step }))
        w[id] = 5 * (up - base) / step / ap
    end
    return w
end

-- Points gained by swapping `equipped` for `candidate`, computed on the full
-- model (not linear), so crossing the hit cap is counted right. Also returns
-- the raw DPS change and the current DPS. Stats in `skip` are left out (the
-- player pinned their weight).
function Model.Delta(st, equipped, candidate, skip)
    local base = Model.Dps(st)
    local ap = perAP(st, base)
    if not ap then return 0, 0, base end
    local d = {}
    for id in pairs(Model.STEP) do
        if not (skip and skip[id]) then
            d[id] = (candidate[id] or 0) - (equipped[id] or 0)
        end
    end
    local n = Model.Apply(st, d)
    -- Weapon swap: the new weapon's speed replaces the old one.
    if candidate.speed and candidate.speed > 0 then n.speed = candidate.speed end
    local gain = Model.Dps(n) - base
    return 5 * gain / ap, gain, base
end

-- Points per 1 DPS at the current state (to turn pinned points back into DPS).
function Model.PointsPerDps(st)
    local ap = perAP(st, Model.Dps(st))
    return ap and 5 / ap or nil
end

---------------------------------------------------------------- effective health
-- The second dimension: how much raw melee damage a mob of `mobLevel` has to
-- swing at you, on average, to kill you from full health.
--   EH = health / (1 - armor reduction) / (average damage per swing)
-- Armor (vanilla formula, attacker of level L):
--   reduction = armor / (armor + 400 + 85 L), capped at 75%
-- Average damage per swing, from the mob's attack table (one roll, in order:
-- miss, dodge, parry, crit, crushing, normal hit), in units of a normal hit:
--   crit x 2 + crushing x 1.5 + normal x 1
-- so 1% more dodge pushes 1% of normal hits off the table. Block is left out
-- (a blocked hit only loses its block value, which depends on the hit size).

K.hpPerSta = 10            -- 1 Stamina = 10 health
K.armorPerAgi = 2          -- 1 Agility = 2 armor
K.agiPerDodge = 20         -- paladins: 20 Agility = 1% dodge
K.defPerPct = 0.04         -- 1 defense = 0.04% miss, dodge, parry, -0.04% crit taken
K.armorCap = 0.75          -- armor reduction cap
K.armorBase, K.armorPerLevel = 400, 85
K.mobMiss, K.mobCrit = 5, 5

-- The mob's attack table against you: { miss, dodge, parry, crit, crush, hit }
-- as chances (0-1). The sheet's dodge and parry are against your own level.
function Model.MobTable(st)
    local lvl = st.charLevel or st.level or 60
    local mob = st.mobLevel or lvl
    local skill = mob * 5
    local def = st.defense or lvl * 5
    local diff = skill - def                 -- mob skill over your defense
    local shift = (skill - lvl * 5) * K.defPerPct
    local miss = clamp(K.mobMiss - diff * K.defPerPct, 0, 100)
    local dodge = clamp((st.dodge or 0) - shift, 0, 100)
    local parry = clamp((st.parry or 0) - shift, 0, 100)
    local crit = clamp(K.mobCrit + diff * K.defPerPct, 0, 100)
    -- Crushing blows: only from mobs 3+ levels above you, from the level gap
    -- (skill over your level x 5), not your defense: 15% at +3 levels.
    local gap = skill - lvl * 5
    local crush = gap >= 15 and clamp(gap * 2 - 15, 0, 100) or 0
    -- One roll: what's above 100% falls off the end (hits first, then crushes, then crits).
    local left = 100
    local function take(x) x = math.min(x, left); left = left - x; return x / 100 end
    local t = { miss = take(miss), dodge = take(dodge), parry = take(parry) }
    t.crit, t.crush = take(crit), take(crush)
    t.hit = left / 100
    return t
end

-- EH and its parts.
function Model.EH(st)
    local hp = math.max(1, st.hp or 0)
    local armor = math.max(0, st.armor or 0)
    local mob = st.mobLevel or st.charLevel or st.level or 60
    local k = K.armorBase + K.armorPerLevel * mob
    local dr = math.min(K.armorCap, armor / (armor + k))
    local t = Model.MobTable(st)
    local perSwing = t.crit * 2 + t.crush * 1.5 + t.hit
    local raw = hp / (1 - dr)
    return raw / math.max(0.01, perSwing), {
        hp = hp, armor = armor, reduction = dr, k = k, mobLevel = mob, raw = raw,
        perSwing = perSwing, table = t, avoid = t.miss + t.dodge + t.parry,
    }
end

-- Defensive stats that move EH, and the step used to measure each one.
Model.EH_STEP = { sta = 10, armor = 100, agi = 10, hp = 100, def = 10, dodge = 1, parry = 1 }

-- New state with the defensive stats of `d` added (sign = -1 removes them).
function Model.ApplyEH(st, d, sign)
    sign = sign or 1
    local n = {}
    for k, v in pairs(st) do n[k] = v end
    local function g(id) return (d[id] or 0) * sign end
    local lvl = st.charLevel or st.level or 60
    n.hp = (st.hp or 0) + g("hp") + g("sta") * K.hpPerSta
    n.armor = (st.armor or 0) + g("armor") + g("agi") * K.armorPerAgi
    n.defense = (st.defense or lvl * 5) + g("def")
    n.dodge = (st.dodge or 0) + g("dodge") + g("agi") / K.agiPerDodge + g("def") * K.defPerPct
    n.parry = (st.parry or 0) + g("parry") + g("def") * K.defPerPct
    return n
end

-- EH per 1 point of each defensive stat, at the current state. Raw EH, not
-- scaled to Attack Power: 1 Stamina = 17 means it adds 17 effective health.
function Model.EHWeights(st)
    local base = Model.EH(st)
    local w = {}
    for id, step in pairs(Model.EH_STEP) do
        w[id] = (Model.EH(Model.ApplyEH(st, { [id] = step })) - base) / step
    end
    return w
end

-- EH change of swapping `equipped` for `candidate` (exact, not linear), and
-- the current EH.
function Model.DeltaEH(st, equipped, candidate)
    local base = Model.EH(st)
    local d = {}
    for id in pairs(Model.EH_STEP) do d[id] = (candidate[id] or 0) - (equipped[id] or 0) end
    return Model.EH(Model.ApplyEH(st, d)) - base, base
end
