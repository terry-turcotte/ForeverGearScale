-- HolyModel.lua
-- Holy Paladin rows: healing per second and Holy DPS, on the 35/16/0 build
-- (Data/Build.lua, NS.BUILD_HOLY). Pure Lua, no game API: it runs in the
-- offline tests, like Model.lua, whose state, Apply and mana helpers it uses.
--
-- Healing: WoWSims Forever's Holy preset rotation (raid healing), as rates:
--   Oath of Light on the tank before the pull;
--   mana > 50%: Light's Vigil on the tank, then Holy Shock on the tank (no
--     cooldown, heals the tank's party), then Holy Shock on a raid member
--     once it is ready again;
--   Divine Favor + Holy Light on cooldown;
--   Holy Light while mana > 80%, Flash of Light below.
-- The fight is cut in stretches where the rates hold (above 80% mana, 50-80%,
-- under 50%, out of mana), so Intellect, Spirit and mp5 are worth what they
-- keep you casting. Raw healing: no overhealing.
--
-- Holy DPS: melee with Seal of Righteousness, Judgement of Righteousness on
-- cooldown, Holy Shock, Consecration, Holy Strike and Hammer of Wrath (execute)
-- on cooldown, in that order when mana runs short. Exorcism and Holy Wrath are
-- left out: they only hit Undead and Demons.
--
-- Spell numbers are Forever's level-60 ones, from the game files as WoWSims
-- Forever reads them.

local _, NS = ...
local Holy = {}
NS.Holy = Holy
local Model = NS.Model

Holy.CONST = {
    -- Holy Light rank 9: 1580 average, +71.4% of healing power, 2.5 sec cast.
    hl = { base = 1580, coef = 0.714, cast = 2.5, cost = 660, oath = 600 },
    -- Flash of Light rank 6: 308 average at level 60, +42.9%, 1.5 sec cast.
    fol = { base = 308.2, coef = 0.429, cast = 1.5, cost = 140, oath = 350 },
    -- Holy Shock rank 4: heal 768 average (+42.9%), damage 348 (+42.9% of
    -- spell damage, spell hit and crit). Instant, 10 sec cooldown.
    hs = { base = 768, coef = 0.429, cost = 325, cd = 10, oath = 600, dmg = 348 },
    -- Light's Vigil rank 3: 1.5 sec cast, 6 sec cooldown; the Holy Shock that
    -- ends it heals the target's party (5) for 704 each, +14.3%.
    lv = { base = 704, coef = 0.143, cast = 1.5, cost = 1070, party = 5 },
    df = { costPct = 0.04, cd = 120 },     -- Divine Favor
    gcd = 1.5,
    healCrit = 1.5,                        -- heals crit for x1.5 ...
    holyPowerPerRank = 0.1,                -- ... and Holy Power adds 10% of that bonus per rank
    healingLightPerRank = 0.04,
    illuminationPerRank = 0.2, illuminationRefund = 0.7,
    boundlessLightPerRank = 15,            -- % crit
    infusionPerRank = 0.5, infusionDur = 15,
    reverencePerRank = 0.15,
    divinePrecisionPerRank = 4,            -- % Holy spell hit
    hlAbove = 0.8, vigilAbove = 0.5,       -- the preset's mana thresholds
    oathShare = 0.1,                       -- share of Holy Light / Flash on the Oath target (1 of 10)
    -- Holy DPS
    jor = { base = 178.2, coef = 0.429 },  -- Judgement of Righteousness rank 8
    sorPerSpeed = 18.8, sorHand2H = 1.2, sorCoef2H = 0.12, sorCoef1H = 0.1,
    sealCost = 200,                        -- Seal of Righteousness, recast after each Judgement
    normalized2H = 3.3, normalized1H = 2.4,
}
local H = Holy.CONST
local K = Model.CONST

local function clamp(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end

-- The Holy version of a Ret state (before buffs): Holy talents (or those of
-- `build`: the Shockadin row uses NS.BUILD_SHOCK), Reverence's share of
-- Spirit regen while casting, Divine Precision's spell hit.
-- st.regenBase (the regen while not casting, when the game gives it) tells
-- what share of Spirit regen the sheet's casting regen already holds, so the
-- mp5 part can be told apart from it.
function Holy.State(st, talents, build)
    local n = {}
    for k, v in pairs(st) do n[k] = v end
    local t = { holyStrike = 1 }
    for k, v in pairs((build or NS.BUILD_HOLY).talents) do t[k] = v end
    for k, v in pairs(talents or {}) do t[k] = v end
    n.talents = t
    n.spiritCast = (t.reverence or 0) * H.reverencePerRank
    local S = Model.SpiritRegen(st.spi)
    local casting = math.max(0, st.regen or 0)
    local had = 0
    if st.regenBase and S > 0 and st.regenBase >= casting then
        had = clamp(1 - (st.regenBase - casting) / S, 0, 1)
    end
    n.mp5Regen = math.max(0, casting - had * S)
    n.regen = n.mp5Regen + n.spiritCast * S
    n.spellhit = (st.spellhit or 0) + (t.divinePrecision or 0) * H.divinePrecisionPerRank
    return n
end

---------------------------------------------------------------- healing

-- One cast's average healing and the mana Illumination gives back.
-- oath: chance the target has your Oath of Light; boundless: crit bonus (%)
-- off the Oath target; bonusCrit: extra crit chance (0-1, Divine Favor).
local function cast(st, spell, oath, boundless, bonusCrit, noHealingLight)
    local t = st.talents
    local c = clamp((st.spcrit or 0) / 100, 0, 1)
    local mult = noHealingLight and 1 or 1 + (t.healingLight or 0) * H.healingLightPerRank
    local critX = 1 + (H.healCrit - 1) * (1 + (t.holyPower or 0) * H.holyPowerPerRank)
    local illum = math.min(1, (t.illumination or 0) * H.illuminationPerRank) * H.illuminationRefund
    local heal, crit, refund = 0, 0, 0
    -- on the Oath target / off it
    for _, side in ipairs({ { oath, true }, { 1 - oath, false } }) do
        local w, onOath = side[1], side[2]
        if w > 0 then
            local amount = (spell.base + spell.coef * (st.heal or 0) + (onOath and (t.oathOfLight or 0) > 0 and spell.oath or 0)) * mult
            local cc = clamp(c + (bonusCrit or 0) + ((not onOath) and (boundless or 0) / 100 or 0), 0, 1)
            heal = heal + w * amount * (1 + cc * (critX - 1))
            crit = crit + w * cc
            refund = refund + w * cc * illum * (spell.cost or 0)
        end
    end
    return heal, crit, refund
end

-- Healing and mana per second in each stretch of the rotation.
local function regimes(st)
    local t = st.talents
    local f = st.fight or {}
    local o = clamp(f.oath or H.oathShare, 0, 1)
    local boundless = (t.boundlessLight or 0) * H.boundlessLightPerRank
    local vigil = (t.lightsVigil or 0) > 0 and (t.holyShock or 0) > 0
    local useHS = (t.holyShock or 0) > 0
    local gcd = H.gcd

    local hsO, hsOc, hsOr = cast(st, H.hs, 1, 0)
    local hsR, hsRc, hsRr = cast(st, H.hs, o, boundless)
    local fol, folC, folR = cast(st, H.fol, o, 0)
    local hl, hlC, hlR = cast(st, H.hl, o, 0)
    local lvOne = cast(st, H.lv, 0, 0, 0, true)
    local lvHeal = lvOne * H.lv.party

    -- Vigil cycle: Light's Vigil, Holy Shock on the tank (its cooldown is
    -- reset), Holy Shock on a raid member, then fillers until Holy Shock is
    -- ready again.
    local cycV = H.lv.cast + 2 * gcd + (H.hs.cd - gcd)
    -- Holy Shock alone: on cooldown.
    local cycS = H.hs.cd
    -- Infusion of Light: Holy Shock (and Flash) crits cut Holy Light's cast.
    local function hlCast(critsPerSec)
        local up = 1 - math.exp(-critsPerSec * H.infusionDur)
        return math.max(gcd, H.hl.cast - (t.infusionOfLight or 0) * H.infusionPerRank * up), up
    end

    local function make(withVigil, filler)
        local cyc = (withVigil and vigil) and cycV or (useHS and cycS or 1)
        local parts = { holyShock = 0, lightsVigil = 0, holyLight = 0, flash = 0 }
        local cost, crits, busy = 0, 0, 0
        if withVigil and vigil then
            parts.lightsVigil = lvHeal
            parts.holyShock = hsO + hsR
            cost = H.lv.cost + 2 * H.hs.cost - hsOr - hsRr
            crits, busy = hsOc + hsRc, H.lv.cast + 2 * gcd
        elseif useHS then
            parts.holyShock = hsR
            cost, crits, busy = H.hs.cost - hsRr, hsRc, gcd
        end
        local free = math.max(0, cyc - busy)
        local up = 0
        if filler == "hl" then
            local ct
            ct, up = hlCast(crits / cyc)
            local n = free / ct
            parts.holyLight = n * hl
            cost = cost + n * (H.hl.cost - hlR)
        else
            local n = free / H.fol.cast
            parts.flash = n * fol
            cost = cost + n * (H.fol.cost - folR)
            -- Flash crits feed Infusion of Light too, but no Holy Light is cast here
        end
        local heal = 0
        for k, v in pairs(parts) do parts[k] = v / cyc; heal = heal + parts[k] end
        return { heal = heal, cost = cost / cyc, parts = parts, infusion = up }
    end
    return {
        make(true, "hl"),    -- above 80%
        make(true, "fol"),   -- 50 to 80%
        make(false, "fol"),  -- under 50%
    }, { hl = hl, hlC = hlC, hlR = hlR }
end

-- Healing done over the fight: total, per second and its breakdown.
function Holy.Heal(st)
    local f = st.fight or {}
    local T = f.length or K.fightLength
    local M = math.max(1, st.mana or 0)
    local gain = math.max(0, st.regen or 0)
    local R, dfInfo = regimes(st)
    local thr = { H.hlAbove * M, H.vigilAbove * M, 0 }
    local tops = { M, thr[1], thr[2] }
    local acc = { holyShock = 0, lightsVigil = 0, holyLight = 0, flash = 0, divineFavor = 0 }
    local time = { 0, 0, 0, 0 }   -- time in each stretch (4: out of mana)
    local total = 0
    local function add(r, w, dt, slot)
        for k, v in pairs(r.parts) do acc[k] = acc[k] + v * w * dt end
        total = total + r.heal * w * dt
        time[slot] = time[slot] + w * dt
    end

    -- Divine Favor: a sure crit on one Holy Light each 2 min, from the pull.
    local t = st.talents
    local m = M
    if (t.divineFavor or 0) > 0 then
        local uses = math.floor(math.max(0, T - 1) / H.df.cd) + 1
        local critX = 1 + (H.healCrit - 1) * (1 + (t.holyPower or 0) * H.holyPowerPerRank)
        local nonCrit = dfInfo.hl / (1 + dfInfo.hlC * (critX - 1))
        local illum = math.min(1, (t.illumination or 0) * H.illuminationPerRank) * H.illuminationRefund
        acc.divineFavor = uses * nonCrit * (critX - 1) * (1 - dfInfo.hlC)
        total = total + acc.divineFavor
        m = m - uses * (H.df.costPct * (st.baseMana or 0) - (1 - dfInfo.hlC) * illum * H.hl.cost)
        m = clamp(m, 0, M)
    end

    local tNow, eps = 0, 1e-9
    for _ = 1, 32 do
        if tNow >= T - eps then break end
        local left = T - tNow
        if m <= eps then
            -- out of mana: Flash of Light (and Holy Shock) as the regen pays
            local r = R[3]
            local w = r.cost > 0 and math.min(1, gain / r.cost) or 1
            add(r, w, left, 4)
            time[4] = time[4] + (1 - w) * left   -- the time waiting for mana counts too
            break
        end
        -- the stretch m is in: (lo, hi]
        local i = m > thr[1] + eps and 1 or (m > thr[2] + eps and 2 or 3)
        local lo, hi = thr[i], tops[i]
        local r = R[i]
        local net = gain - r.cost
        if m >= hi - eps and i > 1 and net > 0 then
            -- at the top of a stretch the one above drains: hover on the line
            local up = R[i - 1]
            local netUp = gain - up.cost
            if netUp < 0 then
                local x = net / (net - netUp)
                add(up, x, left, i - 1); add(r, 1 - x, left, i)
                break
            end
        end
        if net < 0 then
            local dt = math.min(left, (m - lo) / -net)
            add(r, 1, dt, i)
            m, tNow = m + net * dt, tNow + dt
            if m - lo < 1e-6 then m = lo end
            if i < 3 and m <= lo + eps then
                -- crossing a line: if the stretch below gains mana, hover on it
                local below = R[i + 1]
                local netB = gain - below.cost
                if netB > 0 and tNow < T - eps then
                    local x = netB / (netB - net)
                    add(r, x, T - tNow, i); add(below, 1 - x, T - tNow, i + 1)
                    break
                end
                m = lo - 2 * eps
            end
        else
            -- regen pays for this stretch: mana climbs to the top and stays
            local dt = i == 1 and left or math.min(left, (hi - m) / math.max(net, eps))
            add(r, 1, dt, i)
            m, tNow = math.min(M, m + net * dt), tNow + dt
            if i > 1 and m >= hi - eps then m = hi end
        end
    end
    for k in pairs(acc) do acc[k] = acc[k] / T end
    for k in ipairs(time) do time[k] = time[k] / T end
    return total / T, { parts = acc, time = time, infusion = R[1].infusion, regen = gain }
end

---------------------------------------------------------------- Holy DPS

function Holy.Dps(st)
    local f = st.fight or Model.DEFAULT_FIGHT
    local t = st.talents or {}
    local tb = Model.MeleeTable(st)
    local miss, crit, landed, specialCrit = tb.miss, tb.crit, tb.landed, tb.specialCrit
    local speed, swing, white = tb.speed, tb.swing, tb.white
    local S = st.spells or {}
    local function val(key, field, default)
        local v = S[key] and S[key][field]
        return type(v) == "number" and v or default
    end
    local function known(key) return not (S[key] and S[key].known == false) end
    local sp, jb = st.sp or 0, st.jotc or 0
    local twoHand = st.twoHand
    if twoHand == nil then twoHand = speed >= 3 end

    -- Seal of Righteousness on every landed swing (melee crit, no miss of its own).
    local hand = twoHand and H.sorHand2H or (0.85 - 0.17 * math.max(0, 2 - speed))
    local coef = twoHand and H.sorCoef2H or H.sorCoef1H
    local sorHit = val("sor", "base", H.sorPerSpeed * speed * hand) + coef * (sp + jb)
    local sor = landed / speed * sorHit * (1 + crit)

    -- Judgement of Righteousness on cooldown (no Improved Judgement): ranged table.
    local judge = math.max(1, f.judge or K.judgementCD)
    local jor = (H.jor.base + H.jor.coef * (sp + jb)) * (1 - miss) * (1 + crit) / judge
    -- Holy Strike: 50% of (normalized weapon damage + flat + spell damage share).
    local useHS = (t.holyStrike or 1) > 0 and known("holyStrike")
    local hsCD = math.max(1, val("holyStrike", "cd", K.holyStrikeCD))
    local hs = 0
    if useHS then
        local norm = (st.wdps or 0) * speed + (st.ap or 0) / 14 * (twoHand and H.normalized2H or H.normalized1H)
        hs = (val("holyStrike", "weapon", K.holyStrikeWeapon)
            * (norm + val("holyStrike", "base", K.holyStrikeBase) + K.holyStrikeCoef * sp) + K.holyStrikeCoef * jb)
            * (landed + specialCrit) / hsCD
    end
    -- Holy Shock (damage): spell table, x1.5 crits.
    local spellX = 1 + tb.spellCrit * (K.spellCritMult - 1)
    local useShock = (t.holyShock or 0) > 0
    local shock = useShock and (H.hs.dmg + H.hs.coef * (sp + jb)) * tb.spellHit * spellX / H.hs.cd or 0
    -- Hammer of Wrath (execute) and Consecration, as for Ret.
    local level = st.level or 60
    local useHoW = known("how") and level >= K.howLevel
    local exec = clamp(f.execute or 0, 0, 1)
    local howCD = math.max(1, val("how", "cd", K.howCD))
    local howAll = useHoW and (val("how", "base", K.howBase) + K.howCoef * (sp + jb)) * (1 - miss) * (1 + crit) / howCD or 0
    local useCons = known("consecration") and level >= K.consLevel
    local consAll = useCons and (val("consecration", "tick", K.consTick) + K.consCoef * (sp + jb)) * tb.spellHit * spellX or 0

    -- Mana: Model.ManaShares casts, in this order when short: Judgement (and
    -- the Seal again), Holy Strike, Holy Shock (in its "seals" slot), then
    -- Hammer of Wrath and Consecration (only above 10% mana).
    local function cost(key, default) return val(key, "cost", default) end
    local judgeCost = val("judgement", "cost", val("judgement", "costPct", K.judgementCostPct) * (st.baseMana or 0))
    local r = {
        judge = (judgeCost + cost("sor", H.sealCost)) / judge,
        hs = useHS and cost("holyStrike", K.cost.holyStrike) / hsCD or 0,
        seals = useShock and H.hs.cost / H.hs.cd or 0,
        how = useHoW and cost("how", K.cost.how) / howCD or 0,
        cons = useCons and cost("consecration", K.cost.consecration) / K.consCD or 0,
    }
    local gain = math.max(0, st.regen or 0)
    if (st.jowMana or 0) > 0 then
        local hits = landed / speed + (1 - miss) / judge + (useHS and landed / hsCD or 0) + (useShock and tb.spellHit / H.hs.cd or 0)
        gain = gain + K.jowChance * hits * st.jowMana
    end
    local T = f.length or K.fightLength
    local a = { judge = 1, hs = 1, seals = 1, how = 1, cons = useCons and 1 or 0 }
    if (st.mana or 0) > 0 then
        a = Model.ManaShares(T, st.mana, cost("sor", H.sealCost), gain, r, exec)
    end
    jor, hs, shock = jor * a.judge, hs * a.hs, shock * a.seals
    local how = howAll * exec * a.how
    local cons = consAll * a.cons
    local dps = white + sor + jor + hs + shock + how + cons
    return dps, {
        white = white, sor = sor, jor = jor, holyStrike = hs, holyShock = shock, how = how,
        consecration = cons, shares = a, miss = miss, spellMiss = 1 - tb.spellHit,
    }
end

---------------------------------------------------------------- weights

-- Stats each row understands, the step used to measure them, and the stat
-- worth 1 point (WoWSims Forever's reference stats: healing power for the
-- healing EP, spell damage for the DPS EP).
Holy.HEAL_STEP = { heal = 10, spboth = 10, int = 10, spi = 10, mp5 = 5, spcrit = 1, mana = 100 }
Holy.DPS_STEP = {
    str = 10, agi = 10, ap = 10, crit = 1, hit = 1, exp = 1, wskill = 1, wdps = 1,
    spdmg = 10, spboth = 10, int = 10, spcrit = 1, spellhit = 1, mp5 = 5, mana = 100, spi = 10,
}
Holy.ROWS = {
    heal = { fn = Holy.Heal, step = Holy.HEAL_STEP, anchor = "heal" },
    dps = { fn = Holy.Dps, step = Holy.DPS_STEP, anchor = "spdmg" },
}

-- Value gained per 1 point of the anchor stat.
local function perAnchor(row, st, base)
    local s = row.step[row.anchor]
    local v = (row.fn(Model.Apply(st, { [row.anchor] = s })) - base) / s
    return v > 0 and v or nil
end

-- Points per 1 stat (1 healing power = 1 pt, or 1 spell damage = 1 pt).
function Holy.Weights(kind, st)
    local row = Holy.ROWS[kind]
    local base = row.fn(st)
    local a = perAnchor(row, st, base)
    local w = {}
    if not a then return w end
    for id, step in pairs(row.step) do
        w[id] = (row.fn(Model.Apply(st, { [id] = step })) - base) / step / a
    end
    return w
end

-- Swap `equipped` for `candidate` on the full model: points, value change
-- (HPS or DPS) and the current value.
function Holy.Delta(kind, st, equipped, candidate)
    local row = Holy.ROWS[kind]
    local base = row.fn(st)
    local a = perAnchor(row, st, base)
    if not a then return 0, 0, base end
    local d = {}
    for id in pairs(row.step) do d[id] = (candidate[id] or 0) - (equipped[id] or 0) end
    local n = Model.Apply(st, d)
    if kind == "dps" and candidate.speed and candidate.speed > 0 then n.speed, n.wspeed = candidate.speed, candidate.speed end
    local gain = row.fn(n) - base
    return gain / a, gain, base
end
