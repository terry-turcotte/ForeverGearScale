-- Commands.lua
-- /fgs (or /gearscale) — see what the addon read, and tune it in game.

local _, NS = ...
local Commands = {}
NS.Commands = Commands

local P = "|cffe3bb5eGear Scale|r "
local function say(msg) print(P .. msg) end

local function fmtW(w) return string.format("%g", math.floor(w * 100 + 0.5) / 100) end

-- Export/import format: str=10;agi=3.5;...  (points per stat, 1 AP = 5).
-- Imports also accept the older 3-axis strings (str=10/0.3/0;...|prio=...):
-- only the DPS number is kept.
function Commands.Export(profile)
    local ids = {}
    for _, s in ipairs(NS.STATS) do
        local w = profile.weights[s.id]
        if w then  -- zeros included, so "hit = 0 once capped" survives a round trip
            ids[#ids + 1] = s.id .. "=" .. fmtW(w)
        end
    end
    return table.concat(ids, ";")
end

-- Returns weights or nil, error.
function Commands.ParseImport(str)
    local weights = {}
    local body = str:match("^(.-)|prio=") or str
    for id, v in body:gmatch("([%w_]+)=(%-?[%d%.]+)") do
        if NS.STAT_BY_ID[id] then weights[id] = tonumber(v) end
    end
    if not next(weights) then return nil, "nothing recognised" end
    return weights
end

local function help()
    say("commands (Paladin: Holy healing, Holy DPS, Shockadin DPS, Retribution DPS):")
    print("  /fgs status — character stats read, the model's DPS and Vengeance uptime")
    print("  /fgs weights — points per stat, live from your stats: Ret (1 AP = 5, * = pinned by you), Holy healing (1 healing = 1), Holy DPS (1 spell damage = 1)")
    print("  /fgs weight <stat> <points> — pin one stat's weight (no longer live)")
    print("  /fgs unpin <stat> — let that stat follow the model again")
    print("  /fgs set target||judge||execute <value> — mob level (default: yours), sec between Judgements, execute share (0-1)")
    print("  /fgs build — the talent build used (12/8/31) and what each talent does in the model")
    print("  /fgs set <talent> <rank||auto> — change a rank: divinestrength, divineintellect, improvedseals,")
    print("      precision, vengeance, champion, arbiter, unsealed (auto = back to the build)")
    print("  /fgs set uwstacks 2||3 — Unsealed Wrath: Command stacks you bank before the Righteousness swing")
    print("  /fgs set holystrike 0||1 — take Holy Strike out of (or back into) the rotation")
    print("  /fgs reset — unpin everything, default fight and talent settings")
    print("  /fgs export — print the weights as a string; /fgs import <string> to pin them")
    print("  /fgs spells — Hammer of Wrath, Holy Strike, Seal of Command numbers read from your spellbook")
    print("  /fgs set oath <0-1> — Holy: share of Holy Light / Flash of Light cast on your Oath of Light target (default 0.1)")
    print("  /fgs holy on||off — show or hide the Holy rows (healing and Holy DPS)")
    print("  /fgs shock on||off — show or hide the Shockadin DPS row (21/0/30)")
    print("  /fgs eh on||off — show or hide the Effective health line")
    print("  /fgs on||off — show or hide the tooltip lines")
end

local function changed()
    NS.Profile.Invalidate()
end

local function profileOrSay()
    local p = NS.Profile.Get()
    if not p then say("this addon only scores gear for Paladins.") end
    return p
end

local handlers = {}

function handlers.status()
    local p = profileOrSay()
    if not p then return end
    local st, t = p.state, p.state.talents
    say(string.format("Retribution %s · %d sec fight · own buffs %.0f DPS vs a mob %s · raid buffs %.0f DPS vs a level 63 boss%s",
        NS.BUILD.name, st.fight.length or 120, p.dps,
        st.target == st.level and "of your level" or string.format("%+d levels from you", st.target - st.level),
        p.raid and p.raid.dps or 0, p.overridden and " · some weights pinned" or ""))
    local names = {}
    for _, b in ipairs(p.activeBuffs or {}) do names[#names + 1] = b.key end
    print("  buffs on you now (taken off first): " .. (#names > 0 and table.concat(names, ", ") or "none"))
    for _, sc in ipairs({ p.own, p.raid }) do
        local a = sc.parts.shares or {}
        print(string.format("  %s: %d mana, %.1f mana/sec · cast share: seals %d%% · Consecration %d%% · Hammer %d%% · target armor %d",
            sc.label, math.floor(sc.state.mana or 0), sc.state.regen or 0, math.floor((a.seals or 1) * 100 + 0.5),
            math.floor((a.cons or 0) * 100 + 0.5), math.floor((a.how or 0) * 100 + 0.5), sc.state.targetArmor or 0))
        local procs = {}
        for _, x in ipairs(sc.parts.procs or {}) do
            procs[#procs + 1] = string.format("%s %d%% up", x.name, math.floor(x.uptime * 100 + 0.5))
        end
        if #procs > 0 then print("    weapon procs: " .. table.concat(procs, " · ")) end
    end
    print(string.format("  AP %d · crit %.2f%% · hit %.1f%% · weapon skill %d · weapon %.1f DPS, %.2f speed",
        st.ap, st.crit, st.hit, st.wskill, st.wdps, st.speed))
    print(string.format("  Holy spell damage %d · spell crit %.2f%% · spell hit %.1f%%", st.sp, st.spcrit, st.spellhit))
    print(string.format("  build %s as a level %d: Divine Strength %d · Divine Intellect %d · Improved Seals %d · Precision %d",
        NS.BUILD.name, st.level, t.divineStrength or 0, t.divineIntellect or 0, t.improvedSeals or 0, t.precision or 0))
    print(string.format("    Vengeance %d · Champion of the Light %d · Sacred Arbiter %d · Unsealed Wrath %d · Holy Strike %s (/fgs build)",
        t.vengeance or 0, t.champion or 0, t.sacredArbiter or 0, t.unsealedWrath or 0,
        (t.holyStrike or 1) > 0 and "on" or "off"))
    if (t.unsealedWrath or 0) > 0 then
        local M = NS.Model
        local function at(n)
            local c = {}
            for k, v in pairs(st) do c[k] = v end
            c.fight = { judge = st.fight.judge, execute = st.fight.execute, uwStacks = n }
            return (M.Dps(c))
        end
        local off = {}
        for k, v in pairs(st) do off[k] = v end
        off.talents = {}
        for k, v in pairs(t) do off.talents[k] = v end
        off.talents.unsealedWrath = 0
        local base = M.Dps(off)
        print(string.format("  Unsealed Wrath (swap at %d stacks): +%.1f DPS · at 2 stacks %.0f DPS, at 3 stacks %.0f DPS",
            st.fight.uwStacks, p.dps - base, at(2), at(3)))
    end
    local how = (p.parts.how or 0) > 0 and "yes"
        or (p.raid and (p.raid.parts.how or 0) > 0 and "raid buffs only (own buffs: out of mana by the execute phase)")
        or (st.level < NS.Model.CONST.howLevel and ("no, learned at " .. NS.Model.CONST.howLevel))
        or ((st.spells and st.spells.how and st.spells.how.known == false) and "no, not in your spellbook")
        or "no"
    print("  Hammer of Wrath: " .. how .. " · spell numbers from "
        .. (st.spells and "your spell tooltips (/fgs spells)" or "built-in defaults"))
    local x = p.parts
    print(string.format("  melee miss %.1f%% · spell miss %.0f%% · Vengeance %.1f stacks avg (+%.1f%% damage)",
        x.miss * 100, x.spellMiss * 100, x.stacks, x.vengeance * 100))
    for _, sc in ipairs({ p.own, p.raid }) do
        local y, m = sc.parts, sc.parts.mult or 1
        print(string.format("  DPS (%s): white %.0f · Windfury %.0f · Seal of Command %.0f · Righteousness %.0f · Holy Strike %.0f · Judgement %.0f · Hammer %.0f · Consecration %.0f",
            sc.label or "", y.white * m, (y.windfury or 0) * m, y.soc * m, y.sor * m, y.holyStrike * m, y.joc * m,
            y.how * m, (y.consecration or 0) * m))
    end
    if p.holyHeal then
        local h, hs = p.holyHeal, p.holyHeal.state
        local x, tm = h.parts.parts, h.parts.time
        print(string.format("  Holy %s (raid buffs, %d sec): %.0f healing per sec · healing power %d · spell crit %.2f%% · %d mana, %.1f mana/sec while casting",
            NS.BUILD_HOLY.name, hs.fight.length or 120, h.value, hs.heal or 0, hs.spcrit or 0, math.floor(hs.mana or 0), hs.regen or 0))
        print(string.format("    Holy Light %.0f · Flash of Light %.0f · Holy Shock %.0f · Light's Vigil %.0f · Divine Favor %.0f · Infusion of Light %d%% up",
            x.holyLight, x.flash, x.holyShock, x.lightsVigil, x.divineFavor, math.floor(h.parts.infusion * 100 + 0.5)))
        print(string.format("    time above 80%% mana %d%% · 50-80%% %d%% · under 50%% %d%% · out of mana %d%% · Oath target gets %d%% of Holy Light / Flash",
            math.floor(tm[1] * 100 + 0.5), math.floor(tm[2] * 100 + 0.5), math.floor(tm[3] * 100 + 0.5), math.floor(tm[4] * 100 + 0.5),
            math.floor((hs.fight.oath or NS.Holy.CONST.oathShare) * 100 + 0.5)))
        local d = p.holyDps.parts
        print(string.format("  Holy DPS (raid buffs) %.0f: white %.0f · Righteousness %.0f · Judgement %.0f · Holy Shock %.0f · Holy Strike %.0f · Hammer %.0f · Consecration %.0f · spell miss %.0f%%",
            p.holyDps.value, d.white, d.sor, d.jor, d.holyShock, d.holyStrike, d.how, d.consecration, d.spellMiss * 100))
    end
    if p.shock then
        local y, m2, a = p.shock.parts, p.shock.parts.mult or 1, p.shock.parts.shares or {}
        print(string.format("  Shockadin %s DPS (raid buffs) %.0f: white %.0f · Windfury %.0f · Seal of Command %.0f · Holy Shock %.0f · Judgement %.0f · Holy Strike %.0f · Hammer %.0f · Consecration %.0f",
            NS.BUILD_SHOCK.name, p.shock.value, y.white * m2, (y.windfury or 0) * m2, y.soc * m2, (y.holyShock or 0) * m2,
            y.joc * m2, y.holyStrike * m2, y.how * m2, (y.consecration or 0) * m2))
        print(string.format("    Holy Shock cast %d%% of its cooldowns · Vengeance %.1f stacks · spell miss %.0f%% · %d mana, %.1f mana/sec",
            math.floor((a.shock or 1) * 100 + 0.5), y.stacks, y.spellMiss * 100, math.floor(p.shock.state.mana or 0), p.shock.state.regen or 0))
    end
    local e = p.ehParts
    local m = e.table
    print(string.format("  Effective health %.0f vs a level %d mob: %d health · %d armor (%.1f%% reduction) · defense %d",
        p.eh, e.mobLevel, e.hp, e.armor, e.reduction * 100, st.defense or 0))
    print(string.format("    its swings: miss %.1f%% · dodge %.1f%% · parry %.1f%% · crit %.1f%% · crushing %.1f%% · hit %.1f%% = %.2f hits of damage per swing",
        m.miss * 100, m.dodge * 100, m.parry * 100, m.crit * 100, m.crush * 100, m.hit * 100, e.perSwing))
    if #p.estimated > 0 then
        print("  not readable, using defaults: " .. table.concat(p.estimated, ", "))
    end
end

function handlers.weights()
    local p = profileOrSay()
    if not p then return end
    say("Ret DPS points per stat (1 AP = 5 pts), own buffs / raid buffs:")
    local raid = p.raid and p.raid.weights or {}
    for _, s in ipairs(NS.STATS) do
        local w = p.weights[s.id]
        if w and w ~= 0 or p.pinned[s.id] then
            print(string.format("  %s%-9s %s: %s / %s", p.pinned[s.id] and "*" or " ", s.id, s.name, fmtW(w), fmtW(raid[s.id] or 0)))
        end
    end
    if p.holyHeal then
        local hw, dw = p.holyHeal.weights, p.holyDps.weights
        say(string.format("Holy (%s, raid buffs): healing points per stat (1 healing power = 1) / Holy DPS points (1 spell damage = 1):",
            NS.BUILD_HOLY.name))
        for _, s in ipairs(NS.STATS) do
            local a, b = hw[s.id], dw[s.id]
            if (a and a ~= 0) or (b and b ~= 0) then
                print(string.format("   %-9s %s: %s / %s", s.id, s.name, a and fmtW(a) or "-", b and fmtW(b) or "-"))
            end
        end
    end
    if p.shock then
        say("Shockadin (" .. NS.BUILD_SHOCK.name .. ", raid buffs) DPS points per stat (1 AP = 5 pts):")
        for _, s in ipairs(NS.STATS) do
            local w = p.shock.weights[s.id]
            if w and w ~= 0 then print(string.format("   %-9s %s: %s", s.id, s.name, fmtW(w))) end
        end
    end
    say(string.format("Effective health per stat (raw EH, at %.0f EH):", p.eh))
    for _, s in ipairs(NS.STATS) do
        local w = p.ehWeights[s.id]
        if w and w ~= 0 then print(string.format("   %-9s %s: %s", s.id, s.name, fmtW(w))) end
    end
end

function handlers.weight(arg)
    local id, v = (arg or ""):match("^(%S+)%s+(%-?[%d%.]+)$")
    if not id or not NS.STAT_BY_ID[id] then
        return say("usage: /fgs weight <stat> <points> — stat ids: see /fgs weights")
    end
    NS.db.pins[id] = tonumber(v)
    changed()
    say(NS.STAT_BY_ID[id].name .. " pinned at " .. fmtW(NS.db.pins[id]))
end

function handlers.unpin(arg)
    if not NS.db.pins[arg or ""] then return say("not pinned: " .. tostring(arg)) end
    NS.db.pins[arg] = nil
    changed(); say(NS.STAT_BY_ID[arg].name .. " follows the model again.")
end

local FIGHT = { target = { 1, 83 }, judge = { 1, 60 }, execute = { 0, 1 }, uwstacks = { 1, 3 }, oath = { 0, 1 } }
local TALENT = { vengeance = "vengeance", champion = "champion", arbiter = "sacredArbiter",
    unsealed = "unsealedWrath", divinestrength = "divineStrength", divineintellect = "divineIntellect",
    improvedseals = "improvedSeals", precision = "precision", holyconduit = "holyConduit",
    improvedjudgement = "improvedJudgement", conviction = "conviction", twohandspec = "twoHandSpec",
    holystrike = "holyStrike" }

function handlers.set(arg)
    local key, val = (arg or ""):lower():match("^(%S+)%s+(%S+)$")
    local n = tonumber(val)
    if key and FIGHT[key] then
        if val == "auto" then NS.db.fight[key] = nil
        elseif n and n >= FIGHT[key][1] and n <= FIGHT[key][2] then NS.db.fight[key] = n
        else return say(string.format("%s must be between %g and %g, or auto", key, FIGHT[key][1], FIGHT[key][2])) end
    elseif key and TALENT[key] then
        if val == "auto" then NS.db.talents[TALENT[key]] = nil
        elseif n and n >= 0 and n <= (NS.BUILD.maxRank[TALENT[key]] or 1) then NS.db.talents[TALENT[key]] = n
        else return say(string.format("%s must be a rank from 0 to %d, or auto", key, NS.BUILD.maxRank[TALENT[key]] or 1)) end
    else
        return say("usage: /fgs set target||judge||execute||uwstacks||oath||holystrike <value> or /fgs set <talent> <rank> (see /fgs build)")
    end
    changed(); handlers.status()
end

function handlers.reset()
    NS.db.pins, NS.db.fight, NS.db.talents = {}, {}, {}
    changed(); say("weights unpinned; fight settings and talents back to the " .. NS.BUILD.name .. " build.")
end

function handlers.export()
    local p = profileOrSay()
    if not p then return end
    say("copy this string:")
    print(Commands.Export(p))
end

function handlers.import(arg)
    local weights, err = Commands.ParseImport(arg or "")
    if not weights then return say("import failed: " .. tostring(err)) end
    for id, w in pairs(weights) do NS.db.pins[id] = w end
    changed(); say("imported (those stats are now pinned; /fgs reset to go back to live weights).")
end

function handlers.eh(arg)
    arg = (arg or ""):lower()
    if arg == "on" then NS.db.showEH = true elseif arg == "off" then NS.db.showEH = false
    else NS.db.showEH = not NS.db.showEH end
    say("Effective health line " .. (NS.db.showEH and "on" or "off") .. ".")
end

function handlers.holy(arg)
    arg = (arg or ""):lower()
    if arg == "on" then NS.db.showHoly = true elseif arg == "off" then NS.db.showHoly = false
    else NS.db.showHoly = not NS.db.showHoly end
    changed(); say("Holy rows (healing and Holy DPS) " .. (NS.db.showHoly and "on" or "off") .. ".")
end

function handlers.shock(arg)
    arg = (arg or ""):lower()
    if arg == "on" then NS.db.showShock = true elseif arg == "off" then NS.db.showShock = false
    else NS.db.showShock = not NS.db.showShock end
    changed(); say("Shockadin row " .. (NS.db.showShock and "on" or "off") .. ".")
end

function handlers.on() NS.db.enabled = true; say("on.") end
function handlers.off() NS.db.enabled = false; say("off.") end
-- Raw talent API dump, to check talent reading on a client we can't test.
local function show(v)
    if type(v) ~= "table" then return tostring(v) end
    local parts = {}
    for k, x in pairs(v) do
        if type(x) ~= "table" and type(x) ~= "function" then parts[#parts + 1] = tostring(k) .. "=" .. tostring(x) end
    end
    table.sort(parts)
    return "{" .. table.concat(parts, ", ") .. "}"
end

function handlers.build()
    local B, t = NS.BUILD, NS.db.talents
    say("talent build " .. B.name .. " (computed as a level " .. B.level .. "; * = changed by you):")
    for _, e in ipairs(B.order) do
        local key, label = e[1], e[2]
        local rank = t[key] or B.talents[key]
        print(string.format("  %s%s %d/%d — %s", t[key] and "*" or " ", label, rank, B.maxRank[key], B.effect[key]))
    end
    print("  change one: /fgs set <talent> <rank>, e.g. /fgs set improvedseals 3 (auto = back to the build)")
    local H = NS.BUILD_HOLY
    say("Holy rows: talent build " .. H.name .. " (WoWSims Forever's Holy preset, fixed):")
    for _, e in ipairs(H.order) do
        local key, label = e[1], e[2]
        local fx = H.effect[key]
        print(string.format("  %s %d/%d%s", label, H.talents[key], H.maxRank[key], fx ~= "" and (" — " .. fx) or " — not in the model"))
    end
    local Sh = NS.BUILD_SHOCK
    say("Shockadin row: talent build " .. Sh.name .. " (WoWSims Forever's Holy Shock preset, fixed):")
    for _, e in ipairs(Sh.order) do
        local key, label = e[1], e[2]
        local fx = Sh.effect[key]
        print(string.format("  %s %d/%d%s", label, Sh.talents[key], Sh.maxRank[key], fx ~= "" and (" — " .. fx) or " — not in the model"))
    end
end
handlers.talents = handlers.build

local SPELL_LABEL = { how = "Hammer of Wrath", holyStrike = "Holy Strike", soc = "Seal of Command (Judgement)",
    sor = "Seal of Righteousness (per hit)", consecration = "Consecration (per tick)", judgement = "Judgement" }

function handlers.spells()
    local spells = NS.Character.ReadSpells()
    if not spells then
        return say("no spell found in your spellbook (unknown client language or spell API): using built-in numbers.")
    end
    local K = NS.Model.CONST
    local DEF = {
        how = { base = K.howBase, cd = K.howCD }, holyStrike = { base = K.holyStrikeBase, weapon = K.holyStrikeWeapon, cd = K.holyStrikeCD },
        soc = { base = K.jocBase, weapon = K.socWeapon }, sor = {},
        consecration = { base = K.consTick }, judgement = {},
    }
    for key, d in pairs(DEF) do d.cost = K.cost[key] end
    DEF.judgement.costPct = K.judgementCostPct
    say("spell numbers read from your spellbook (default in brackets when not found):")
    for _, key in ipairs({ "how", "holyStrike", "soc", "sor", "consecration", "judgement" }) do
        local sp, d = spells[key], DEF[key]
        if sp.id then
            if key == "consecration" then sp = setmetatable({ base = sp.tick }, { __index = sp }) end
            local function f(field, fmt)
                if sp[field] then return string.format(fmt, sp[field]) end
                if d[field] then return "[" .. string.format(fmt, d[field]) .. "]" end
                return "-"
            end
            print(string.format("  %s (id %s): damage %s · weapon %s · cooldown %s", SPELL_LABEL[key], tostring(sp.id),
                f("base", "%.1f"), sp.weapon and string.format("%d%%", sp.weapon * 100)
                    or (d.weapon and string.format("[%d%%]", d.weapon * 100) or "-"), f("cd", "%g sec")))
            local cost = sp.cost and string.format("%d mana", sp.cost)
                or sp.costPct and string.format("%g%% of base mana", sp.costPct * 100)
                or d.cost and string.format("[%d mana]", d.cost)
                or d.costPct and string.format("[%g%% of base mana]", d.costPct * 100) or "-"
            print("    mana cost " .. cost)
            local text = table.concat(sp.lines or {}, " / ")
            if #text > 200 then text = text:sub(1, 200) .. "..." end
            print("    " .. text)
        else
            print("  " .. SPELL_LABEL[key] .. ": not in your spellbook")
        end
    end
end

function handlers.debug() NS.db.debug = not NS.db.debug; say("debug " .. (NS.db.debug and "on" or "off")) end

function Commands.Run(msg)
    local cmd, arg = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    local h = handlers[(cmd or ""):lower()]
    if h then h(arg) else help() end
end

function Commands.Init()
    SLASH_FOREVERGEARSCALE1 = "/fgs"
    SLASH_FOREVERGEARSCALE2 = "/gearscale"
    SlashCmdList.FOREVERGEARSCALE = Commands.Run
end
