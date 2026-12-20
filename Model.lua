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
    agiPerCrit = 19.76,     -- Forever paladins: 0.0506% melee crit per Agility
    intPerSpellCrit = 59.9, -- Forever paladins: 0.0167% spell crit per Intellect
    manaPerInt = 15,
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
    -- Consecration (rank 5): 8 ticks over 8 sec, 8 sec cooldown. Each tick
    -- 12 Holy, +27 and +4.2% of spell damage on the first 4 enemies (a boss
    -- always is one). Ticks roll spell hit and spell crit (x1.5). Cast only
    -- with 10% mana or more, after everything else.
    consTick = 39, consCoef = 0.042, consCD = 8, consMinMana = 0.10, consLevel = 20,
    spellCritMult = 1.5,
    -- Holy Shock rank 4 (Holy talent, the Shockadin row): 334 to 362 Holy
    -- +42.9% of spell damage, spell hit and crit (x1.5), 10 sec cooldown, 325
    -- mana. Divine Favor (2 min) makes one of them a sure crit.
    shockBase = 348, shockCoef = 0.429, shockCD = 10, divineFavorCD = 120, divineFavorCostPct = 0.04,
    -- Judgement of the Crusader (rank 6): the target takes up to 161 more Holy
    -- damage, scaled by each hit's own spell damage coefficient. The paladin
    -- judges it once at the pull; swings keep it up.
    socJotcCoef = 0.29,
    -- Windfury Totem (rank 3): landed swings, Holy Strike and Judgement of
    -- Command have a 20% chance of an extra main-hand hit with +246 AP, which
    -- can proc Seal of Command like a swing.
    wfChance = 0.2,
    -- Judgement of Wisdom: melee hits have a 50% chance to give 59 mana.
    jowChance = 0.5,
    -- Mana. Costs at max rank (read from the tooltips when possible).
    -- Benediction (-2%/rank) cuts the seals, Holy Strike and Consecration;
    -- Holy Conduit (-20%/rank) cuts Consecration and Hammer of Wrath;
    -- Sanctified Judgement (3/3) gives back 60% of the judged seal's cost.
    cost = { soc = 210, sor = 200, holyStrike = 20, how = 425, consecration = 565, sotc = 160, shock = 325 },
    judgementCostPct = 0.06,   -- of base mana
    benedictionPerRank = 0.02, holyConduitPerRank = 0.2, sanctifiedPerRank = 0.2,
    fightLength = 120,
}
local K = Model.CONST

-- judge = nil: Judgement on cooldown (10 sec, -1 per Improved Judgement rank).
-- length: the fight the mana has to last, in seconds.
Model.DEFAULT_FIGHT = { execute = 0.2, uwStacks = 3, length = 120 }

-- A level-60 Ret with blues/epics, used when the client gives us nothing.
function Model.DefaultState()
    return {
        level = 60, target = 60, charLevel = 60, mobLevel = 60,
        ap = 1100, crit = 18, hit = 3, wskill = 300, wdps = 60, speed = 3.6,
        sp = 60, heal = 60, spcrit = 8, spellhit = 0,
        str = 200, agi = 80, int = 150, spi = 80, sta = 180,
        mana = 3500, baseMana = 1512, regen = 2,
        hp = 4500, armor = 4500, defense = 300, dodge = 5, parry = 5,
        talents = { vengeance = 0, champion = 0, sacredArbiter = 0, unsealedWrath = 0, holyStrike = 1 },
        fight = { execute = 0.2, uwStacks = 3, length = 120 },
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

-- Mana over the fight. r holds what each part of the rotation costs per
-- second when cast on cooldown: judge (net of Sanctified Judgement, can be
-- negative), hs, seals (the Unsealed Wrath twist), shock (Holy Shock, the
-- Shockadin row; optional), how (execute phase only), cons (Consecration,
-- cast only with 10% mana or more). gain = regen.
-- The fight is cut in stretches where the rates hold: everything cast, no
-- Consecration (under 10%), and out of mana, where the rotation casts in its
-- priority order what the regen pays for: Judgement, Holy Strike, the seal
-- twist, then Holy Shock (Hammer of Wrath needs a mana pool it never gets back).
-- Returns the share of the fight each part is cast (how: of the execute).
function Model.ManaShares(T, M, start, gain, r, execShare)
    local te = T * (1 - execShare)
    local thr = K.consMinMana * M
    local eps = 1e-9
    local t, m = 0, math.max(0, M - start)
    local acc = { judge = 0, hs = 0, seals = 0, shock = 0, how = 0, cons = 0 }
    for _ = 1, 64 do
        if t >= T - eps then break end
        local isEx = t >= te - eps
        local how = isEx and r.how or 0
        local core = r.judge + r.hs + r.seals + (r.shock or 0) + how
        local tEnd = isEx and T or te
        local sh = { judge = 1, hs = 1, seals = 1, shock = 1, how = 1, cons = 0 }
        local net, dt = 0, tEnd - t
        if m > thr + eps then
            sh.cons, net = 1, gain - core - r.cons
            if net < 0 then dt = math.min(dt, (m - thr) / -net) end
        elseif m > eps then
            net = gain - core
            if net < 0 then
                dt = math.min(dt, m / -net)
            elseif m < thr - eps then
                if net > 0 then dt = math.min(dt, (thr - m) / net) end
            else
                -- at 10%: Consecration takes what the rest leaves
                sh.cons = r.cons > 0 and math.min(1, net / r.cons) or 0
                net = net - sh.cons * r.cons
            end
        elseif gain >= core - how then
            -- out of mana, but regen pays for everything but Hammer of Wrath
            sh.how = 0
            net = gain - (core - how)
            if net > 0 then dt = math.min(dt, thr / net) end
        else
            sh.how = 0
            local left = gain
            for _, k in ipairs({ "judge", "hs", "seals", "shock" }) do
                local c = r[k] or 0
                if c <= 0 then left = left - c
                else
                    sh[k] = math.min(1, math.max(0, left) / c)
                    left = left - sh[k] * c
                end
            end
        end
        for k in pairs(acc) do
            if k ~= "how" then acc[k] = acc[k] + sh[k] * dt
            elseif isEx then acc.how = acc.how + sh.how * dt end
        end
        m = math.min(M, math.max(0, m + net * dt))
        t = t + dt
    end
    for k in pairs(acc) do
        if k == "how" then acc.how = T - te > 0 and acc.how / (T - te) or 1
        else acc[k] = acc[k] / T end
    end
    return acc
end

-- Returns total DPS and a breakdown.
-- Scenario fields (see Profile): st.jotc (Judgement of the Crusader, Holy
-- damage taken), st.windfuryAP (Windfury Totem up), st.jowMana (Judgement of
-- Wisdom up), st.targetArmor (the target's armor after debuffs).
-- Melee attack table (vanilla rules) against st.target, white swings
-- included. Shared with the Holy model (HolyModel.lua).
function Model.MeleeTable(st)
    local level = st.level or 60
    local target = st.target or level
    local skill = st.wskill or level * 5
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
    local crit = math.max(0, (st.crit or 0) - (d > 10 and 0.2 * d or 0.04 * d)) / 100
    local landed = math.max(0, 1 - miss - dodge)
    -- Armor of the target, on Physical hits only.
    local armor = math.max(0, st.targetArmor or 0)
    local speed = (st.speed and st.speed > 0) and st.speed or 3.6
    local m = {
        level = level, target = target, miss = miss, dodge = dodge, glance = glance,
        glanceMult = (glanceLow + glanceHigh) / 2, crit = crit, landed = landed,
        whiteCrit = math.min(crit, math.max(0, landed - glance)), specialCrit = math.min(crit, landed),
        physical = 1 - armor / (armor + 400 + 85 * level), speed = speed,
        swing = ((st.wdps or 0) + (st.ap or 0) / 14) * speed,
    }
    m.white = m.swing / speed * (m.glance * m.glanceMult + m.whiteCrit * 2 + (landed - m.glance - m.whiteCrit)) * m.physical
    -- Spell hit table (Consecration, Holy Shock): 17% miss vs a level 63 boss.
    local spellMissBase = ({ [0] = 4, 5, 6, 17 })[clamp(target - level, 0, 3)]
        + math.max(0, target - level - 3) * 11
    m.spellHit = 1 - math.max(1, spellMissBase - (st.spellhit or 0)) / 100
    m.spellCrit = math.max(0, st.spcrit or 0) / 100
    return m
end

local function dpsCore(st)
    local f = st.fight or Model.DEFAULT_FIGHT
    local t = st.talents or {}
    local level = st.level or 60
    local target = st.target or level

    local tb = Model.MeleeTable(st)
    local miss, crit, landed, whiteCrit = tb.miss, tb.crit, tb.landed, tb.whiteCrit
    local specialCrit, physical, speed, swing, white = tb.specialCrit, tb.physical, tb.speed, tb.swing, tb.white

    -- Spell numbers read from the tooltips win over the constants.
    local S = st.spells or {}
    local function val(key, field, default)
        local v = S[key] and S[key][field]
        return type(v) == "number" and v or default
    end
    local function known(key) return not (S[key] and S[key].known == false) end

    local sp = st.sp or 0
    local jb = st.jotc or 0
    local judge = math.max(1, f.judge or (K.judgementCD - (t.improvedJudgement or 0) * K.improvedJudgementPerRank))
    local jHit = 1 - miss
    local useHS = (t.holyStrike or 1) > 0 and known("holyStrike")
    local hsCD = math.max(1, val("holyStrike", "cd", K.holyStrikeCD))

    -- Windfury Totem: extra main-hand hits (special table: no glancing).
    local wfPerSec, wf = 0, 0
    if (st.windfuryAP or 0) > 0 then
        wfPerSec = K.wfChance * (landed / speed + (useHS and landed / hsCD or 0) + jHit / judge)
        local wfSwing = ((st.wdps or 0) + ((st.ap or 0) + st.windfuryAP) / 14) * speed
        wf = wfPerSec * wfSwing * (landed + specialCrit) * physical
    end

    -- Unsealed Wrath cycle: `uwStacks` landed swings with Command (one stored
    -- copy each), then one landed swing with Righteousness releases them all.
    local procChance = math.min(1, K.socPPM * speed / 60)
    local uwShare, storedPerSec, sorPerSec, cycleSec = 1, 0, 0, 30
    if (t.unsealedWrath or 0) > 0 and landed > 0 then
        local stacks = clamp(math.floor(f.uwStacks or 3), 1, K.uwMaxStacks)
        local socSwings = stacks / landed            -- swings needed to land `stacks` hits
        cycleSec = (socSwings + 1 / landed) * speed
        uwShare = socSwings / (socSwings + 1 / landed)
        storedPerSec = stacks * procChance / cycleSec
        sorPerSec = 1 / cycleSec
    end
    -- Seal of Command: 7 procs per minute on landed swings and Windfury hits
    -- (a Windfury hit right after a swing that procced is inside the 1 sec
    -- cooldown).
    local swingProcs = K.socPPM / 60 * landed + wfPerSec * landed * procChance * (1 - procChance)
    local seals = 1 + (t.improvedSeals or 0) * K.improvedSealsPerRank
    local socHit = ((val("soc", "weapon", K.socWeapon) * swing + K.socCoef * sp) * seals
        + K.socJotcCoef * jb) * (landed + specialCrit)
    local sor = 2 * sorPerSec * ((val("sor", "base", K.sorPerSpeed * speed) + K.sorCoef * sp) * seals + K.sorCoef * jb)

    -- Spell hit table (Consecration).
    local sHit, spcrit = tb.spellHit, tb.spellCrit
    -- Judgement of Command: melee table, never dodged (no active defense).
    local joc = ((val("soc", "base", K.jocBase) + K.jocCoef * sp) * seals + K.jocCoef * jb) * jHit * (1 + crit) / judge
    -- Holy Strike: a melee special (miss/dodge, melee crit x2), on cooldown.
    -- Weapon percent x (normalized weapon damage + flat + spell damage share).
    local hs = 0
    if useHS then
        local normSwing = (st.wdps or 0) * speed + (st.ap or 0) / 14 * K.normalizedSpeed
        hs = (val("holyStrike", "weapon", K.holyStrikeWeapon)
            * (normSwing + val("holyStrike", "base", K.holyStrikeBase) + K.holyStrikeCoef * sp)
            * (1 + (t.sacredArbiter or 0) * K.sacredArbiterBonus) + K.holyStrikeCoef * jb)
            * (landed + specialCrit) / hsCD
    end
    -- Hammer of Wrath: only once learned (level 44), only in the execute phase.
    local useHoW = known("how") and level >= K.howLevel
    local exec = clamp(f.execute or 0, 0, 1)
    local howCD = math.max(1, val("how", "cd", K.howCD))
    local howAll = useHoW and (val("how", "base", K.howBase) + K.howCoef * (sp + jb)) * (1 - miss) * (1 + crit) / howCD or 0
    -- Consecration, when cast on cooldown: damage per second.
    local useCons = known("consecration") and level >= K.consLevel
    local consAll = useCons and (val("consecration", "tick", K.consTick) + K.consCoef * (sp + jb))
        * sHit * (1 + spcrit * (K.spellCritMult - 1)) or 0
    -- Holy Shock (Shockadin): on cooldown, after Holy Strike. Divine Favor is
    -- cast when Holy Shock is ready: one sure crit every 2 min.
    local useShock = (t.holyShock or 0) > 0
    local shockCD = K.shockCD
    local shockCrit = spcrit
    if useShock and (t.divineFavor or 0) > 0 then
        shockCrit = shockCrit + (1 - shockCrit) * math.min(1, shockCD / K.divineFavorCD)
    end
    local shockAll = useShock and (K.shockBase + K.shockCoef * (sp + jb)) * sHit
        * (1 + shockCrit * (K.spellCritMult - 1)) / shockCD or 0

    -- Mana: what each part of the rotation costs per second, and what comes in.
    local bene = 1 - (t.benediction or 0) * K.benedictionPerRank
    local conduit = 1 - (t.holyConduit or 0) * K.holyConduitPerRank
    local function cost(key) return val(key, "cost", K.cost[key]) end
    local twist = (t.unsealedWrath or 0) > 0
    local sealCost = (cost("soc") + (twist and cost("sor") or 0)) * bene
    local judgeCost = val("judgement", "cost", val("judgement", "costPct", K.judgementCostPct) * (st.baseMana or 0))
    local refund = (t.sanctifiedJudgement or 0) * K.sanctifiedPerRank * cost("soc") * bene
    local r = {
        judge = (judgeCost - refund) / judge,
        hs = useHS and cost("holyStrike") * bene / hsCD or 0,
        seals = sealCost / cycleSec,
        how = useHoW and cost("how") * conduit / howCD or 0,
        cons = useCons and cost("consecration") * bene * conduit / K.consCD or 0,
        shock = useShock and (K.cost.shock / shockCD
            + ((t.divineFavor or 0) > 0 and K.divineFavorCostPct * (st.baseMana or 0) / K.divineFavorCD or 0)) or 0,
    }
    -- Judgement of Wisdom: from the hits of the full rotation (close enough).
    local gain = math.max(0, st.regen or 0)
    if (st.jowMana or 0) > 0 then
        local hitsPerSec = landed / speed + wfPerSec * landed + (swingProcs * uwShare + storedPerSec) * landed
            + jHit / judge + (useHS and landed / hsCD or 0) + (useShock and sHit / shockCD or 0)
        gain = gain + K.jowChance * hitsPerSec * st.jowMana
    end
    local T = f.length or K.fightLength
    local a = { judge = 1, hs = 1, seals = 1, shock = 1, how = 1, cons = useCons and 1 or 0 }
    if (st.mana or 0) > 0 then
        a = Model.ManaShares(T, st.mana, jb > 0 and cost("sotc") * bene or 0, gain, r, exec)
    end
    -- Without the twist, Seal of Command stays up on every swing (no stored
    -- copies, no Righteousness).
    local socPerSec = swingProcs * (uwShare * a.seals + (1 - a.seals)) + storedPerSec * a.seals
    local soc = socPerSec * socHit
    sor = sor * a.seals
    joc, hs = joc * a.judge, hs * a.hs
    local how = howAll * exec * a.how
    local cons = consAll * a.cons
    local shock = shockAll * a.shock

    -- Vengeance: every non-periodic hit above can crit and refresh the buff.
    local dur = K.vengeanceDuration
    local events = {
        { dur / speed, whiteCrit },
        { dur * wfPerSec, specialCrit },
        { dur * socPerSec, specialCrit },
        { 2 * dur * sorPerSec * a.seals, 0 },
        { dur / judge * a.judge, jHit * crit },
        { useHS and dur / hsCD * a.hs or 0, specialCrit },
        { useHoW and exec * a.how * dur / howCD or 0, (1 - miss) * crit },
        { useShock and dur / shockCD * a.shock or 0, sHit * shockCrit },
    }
    local n, pc = 0, 0
    for _, e in ipairs(events) do n, pc = n + e[1], pc + e[1] * e[2] end
    local stacks = n > 0 and Model.VengeanceStacks(pc / n, n) or 0
    local veng = (t.vengeance or 0) * K.vengeancePerRank / 100 * stacks

    local raw = white + wf + soc + sor + joc + hs + how + cons + shock
    -- Two-Handed Weapon Specialization: every hit above is Physical or Holy.
    local twoHand = 1 + (t.twoHandSpec or 0) * K.twoHandSpecPerRank
    return raw * (1 + veng) * twoHand, {
        white = white, windfury = wf, soc = soc, sor = sor, joc = joc, holyStrike = hs, how = how,
        consecration = cons, holyShock = shock, vengeance = veng, stacks = stacks, miss = miss, spellMiss = 1 - sHit,
        shares = a, mult = (1 + veng) * twoHand,
        -- landed melee hits per second that can trigger a weapon proc
        procHits = landed / speed + wfPerSec * landed + (useHS and landed / hsCD * a.hs or 0)
            + jHit / judge * a.judge + socPerSec * landed + 2 * sorPerSec * a.seals * landed,
    }
end

-- Average uptime of a proc over a fight of T sec from the pull, when it
-- triggers `rate` times a second on average and lasts `dur` (a new proc
-- refreshes it).
function Model.ProcUptime(rate, dur, T)
    if rate <= 0 or dur <= 0 or T <= 0 then return 0 end
    local e = math.exp(-rate * math.min(dur, T))
    local down = (1 - e) / rate + math.max(0, T - dur) * e
    return 1 - down / T
end

-- DPS with the weapon procs in st.procs counted at their average uptime:
-- the hit rate comes from a first pass, then their average stats are added.
function Model.Dps(st)
    if not st.procs or not next(st.procs) or not NS.PROCS then return dpsCore(st) end
    local _, b0 = dpsCore(st)
    local f = st.fight or Model.DEFAULT_FIGHT
    local T = f.length or K.fightLength
    local wspeed = (st.wspeed and st.wspeed > 0) and st.wspeed or st.speed or 3.6
    local avg, list = {}, {}
    for key, count in pairs(st.procs) do
        local p = NS.PROCS[key]
        if p and count > 0 then
            local up = Model.ProcUptime(b0.procHits * p.ppm * wspeed / 60, p.dur, T)
            up = 1 - (1 - up) ^ count   -- two of the same: either one up
            list[#list + 1] = { key = key, name = p.name, uptime = up }
            for stat, v in pairs(p.stats) do avg[stat] = (avg[stat] or 0) + v * up end
        end
    end
    local n = Model.Apply(st, avg)
    local d, b = dpsCore(n)
    table.sort(list, function(x, y) return x.key < y.key end)
    b.procs, b.procStats = list, avg
    return d, b
end

-- Stats the model understands, and the step used to measure each one.
Model.STEP = {
    str = 10, agi = 10, int = 10, ap = 10, crit = 1, hit = 1, exp = 1, wskill = 1, wdps = 1,
    spdmg = 10, spboth = 10, spcrit = 1, spellhit = 1, mp5 = 5, mana = 100,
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
    -- Blessing of Kings (statMult, set by AddBuffs) multiplies them all.
    local km = st.statMult or 1
    local str = g("str") * (1 + (t.divineStrength or 0) * K.divineStrengthPerRank) * km
    local int = g("int") * (1 + (t.divineIntellect or 0) * K.divineIntellectPerRank) * km
    local agi = g("agi") * km
    n.ap = (st.ap or 0) + g("ap") + str * K.apPerStr
    n.crit = (st.crit or 0) + g("crit") + agi / K.agiPerCrit
    n.hit = (st.hit or 0) + g("hit")
    n.exp = (st.exp or 0) + g("exp")
    n.wskill = (st.wskill or 300) + g("wskill")
    n.wdps = (st.wdps or 0) + g("wdps")
    n.sp = (st.sp or 0) + g("spdmg") + g("spboth") + int * champ
    n.spcrit = (st.spcrit or 0) + g("spcrit") + int / K.intPerSpellCrit
    n.spellhit = (st.spellhit or 0) + g("spellhit")
    -- Primary totals (after talents), mana and in-combat regen.
    n.str = (st.str or 0) + str
    n.agi = (st.agi or 0) + agi
    n.int = (st.int or 0) + int
    n.spi = (st.spi or 0) + g("spi") * km
    n.sta = (st.sta or 0) + g("sta") * km
    -- Weapon procs ("proc647"): counts, added or taken away.
    for k, v in pairs(d) do
        if NS.PROCS and NS.PROCS[k] then
            if n.procs == st.procs then
                n.procs = {}
                for pk, pv in pairs(st.procs or {}) do n.procs[pk] = pv end
            end
            n.procs[k] = math.max(0, (n.procs[k] or 0) + v * sign)
        end
    end
    n.mana = (st.mana or 0) + int * K.manaPerInt + g("mana")
    -- Healing power: "healing" lines and "damage and healing" lines.
    n.heal = (st.heal or 0) + g("heal") + g("spboth")
    -- In-combat regen: mp5, and the share of Spirit regen that goes on while
    -- casting (st.spiritCast: Reverence for Holy, 0 for Ret).
    n.regen = (st.regen or 0) + g("mp5") / 5
        + (st.spiritCast or 0) * (Model.SpiritRegen(n.spi) - Model.SpiritRegen(st.spi or 0))
    return n
end

-- Forever's Spirit regen, mana per second: 1/4 per point for the first 50
-- Spirit, 1/8 per point above (WoWSims Forever's mana.go).
function Model.SpiritRegen(spi)
    spi = math.max(0, spi or 0)
    return 0.25 * math.min(spi, 50) + 0.125 * math.max(spi - 50, 0)
end

-- Blessing of Kings: every primary stat x(1 + pct). It multiplies with
-- Divine Strength / Intellect, so the raw amount Apply gets is divided by them.
local function scalePrimaries(st, pct)
    local t = st.talents or {}
    -- Apply multiplies what it gets by these; we hand it totals, so divide.
    local km = st.statMult or 1
    local ds = (1 + (t.divineStrength or 0) * K.divineStrengthPerRank) * km
    local di = (1 + (t.divineIntellect or 0) * K.divineIntellectPerRank) * km
    return Model.Apply(st, {
        str = (st.str or 0) * pct / ds, int = (st.int or 0) * pct / di,
        agi = (st.agi or 0) * pct / km, spi = (st.spi or 0) * pct / km, sta = (st.sta or 0) * pct / km,
    })
end

-- Buffs: a list of stat tables ({ ap, str, agi, int, spi, sta, crit, mp5,
-- kings = 0.10 }). AddBuffs puts them on (Kings last, so it multiplies the
-- others); RemoveBuffs takes them off (Kings first).
function Model.AddBuffs(st, list)
    local kings = 0
    for _, b in ipairs(list or {}) do
        local d = {}
        for k, v in pairs(b) do if k == "kings" then kings = kings + v else d[k] = v end end
        st = Model.Apply(st, d)
    end
    if kings > 0 then
        st = scalePrimaries(st, kings)
        st.statMult = (st.statMult or 1) * (1 + kings)
    end
    return st
end

function Model.RemoveBuffs(st, list)
    local kings = 0
    for _, b in ipairs(list or {}) do kings = kings + (b.kings or 0) end
    if kings > 0 then
        st = scalePrimaries(st, 1 / (1 + kings) - 1)
        st.statMult = 1   -- the other buffs came on before Kings
    end
    for _, b in ipairs(list or {}) do
        local d = {}
        for k, v in pairs(b) do if k ~= "kings" then d[k] = v end end
        st = Model.Apply(st, d, -1)
    end
    return st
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
    -- Weapon procs leave with the old weapon and come with the new one.
    for _, side in ipairs({ equipped, candidate }) do
        for k in pairs(side) do
            if NS.PROCS and NS.PROCS[k] then d[k] = (candidate[k] or 0) - (equipped[k] or 0) end
        end
    end
    local n = Model.Apply(st, d)
    -- Weapon swap: the new weapon's speed replaces the old one.
    if candidate.speed and candidate.speed > 0 then n.speed, n.wspeed = candidate.speed, candidate.speed end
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

K.hpPerSta = 15            -- 1 Stamina = 15 health (Forever hotfix, Dec 1 2026; was 10).
                           -- Only above the first 20 Stamina, which any character with gear is.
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
-- scaled to Attack Power: 1 Stamina = 26 means it adds 17 effective health.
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
