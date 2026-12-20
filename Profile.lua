-- Profile.lua
-- "pull: current character + weights". Paladin only: reads the character
-- sheet, runs the Ret model (12/8/31) and the Holy model (35/16/0) to get
-- live weights, then applies the stats the player pinned with /fgs weight
-- (Ret DPS weights only).

local _, NS = ...
local Profile = {}
NS.Profile = Profile

local current

function Profile.Invalidate() current = nil end

function Profile.IsPaladin()
    local _, classFile = UnitClass("player")
    return classFile == "PALADIN"
end

-- A scenario's state: the unbuffed character with the scenario's buffs on.
local function scenarioState(base, sc)
    local Model = NS.Model
    local byKey = {}
    for _, b in ipairs(NS.BUFFS) do byKey[b.key] = b end
    local list = {}
    for _, k in ipairs(sc.buffs) do list[#list + 1] = byKey[k].stats end
    local st = Model.AddBuffs(base, list)
    st.jotc = sc.jotc or 0
    st.windfuryAP = sc.windfuryAP or 0
    st.jowMana = sc.jowMana or 0
    if sc.target then st.target = sc.target end   -- the model plays a level 60
    st.targetArmor = sc.targetArmor or NS.MobArmor(st.target)
    return st
end
Profile.ScenarioState = scenarioState

-- DPS, weights and swap function of one scenario.
local function scenario(st, label, pins)
    local Model, RET = NS.Model, NS.RET
    local weights = {}
    for id, w in pairs(RET.weights) do weights[id] = w end
    for id, w in pairs(Model.Weights(st)) do weights[id] = w end
    for id, w in pairs(pins) do weights[id] = w end
    local dps, parts = Model.Dps(st)
    local ptsPerDps = Model.PointsPerDps(st)
    local sc = { label = label, spec = "ret", kind = "dps", state = st, dps = dps, value = dps, parts = parts, weights = weights }

    -- Swap `equipped` for `candidate`: points, and the DPS change. Full model
    -- for the stats it knows; the weight for pinned stats and anything else.
    function sc.dpsDelta(equipped, candidate)
        local pts, gain = Model.Delta(st, equipped, candidate, pins)
        local extra, seen = 0, {}
        local function linear(id)
            if seen[id] then return end
            seen[id] = true
            if pins[id] or not Model.STEP[id] then
                local w = weights[id]
                if w and w ~= 0 then extra = extra + ((candidate[id] or 0) - (equipped[id] or 0)) * w end
            end
        end
        for id in pairs(equipped) do linear(id) end
        for id in pairs(candidate) do linear(id) end
        if ptsPerDps then gain = gain + extra / ptsPerDps end
        return pts + extra, gain
    end
    return sc
end

-- A Holy row (kind "heal" or "dps"), on the 35/16/0 build with the raid
-- buffs: value (HPS or DPS), live weights (1 healing power = 1 pt, or 1 spell
-- damage = 1 pt) and swap function. Pinned weights are Ret's: not used here.
local function holyScenario(base, kind)
    local Holy, sc0 = NS.Holy, NS.SCENARIOS.raid
    local st = scenarioState(Holy.State(base), sc0)
    local row = Holy.ROWS[kind]
    local v, parts = row.fn(st)
    local sc = { label = sc0.label, spec = "holy", kind = kind, state = st, value = v, dps = v, parts = parts,
        weights = Holy.Weights(kind, st) }
    function sc.dpsDelta(equipped, candidate)
        local pts, gain = Holy.Delta(kind, st, equipped, candidate)
        return pts, gain
    end
    return sc
end
Profile.HolyScenario = holyScenario

-- The Shockadin row: the 21/0/30 build on the Ret model (Holy Shock, Seal of
-- Command, Vengeance), raid buffs vs a boss. Ret scale: 1 AP = 5 pts. Pinned
-- weights are for the Ret rows: not used here.
local function shockScenario(base)
    local Model, sc0 = NS.Model, NS.SCENARIOS.raid
    local st = scenarioState(NS.Holy.State(base, nil, NS.BUILD_SHOCK), sc0)
    local v, parts = Model.Dps(st)
    local weights = {}
    for id, w in pairs(NS.RET.weights) do weights[id] = w end
    for id, w in pairs(Model.Weights(st)) do weights[id] = w end
    local sc = { label = sc0.label, spec = "shock", kind = "dps", state = st, value = v, dps = v, parts = parts,
        weights = weights }
    function sc.dpsDelta(equipped, candidate)
        local pts, gain = Model.Delta(st, equipped, candidate)
        return pts, gain
    end
    return sc
end
Profile.ShockScenario = shockScenario

function Profile.Get()
    if current then return current end
    if not Profile.IsPaladin() then return nil end
    local db, Model, RET = NS.db, NS.Model, NS.RET

    local live, estimated = NS.Character.Read(db.fight, db.talents)
    -- Take off the buffs you have now, then put on each scenario's.
    local active = NS.Character.ActiveBuffs()
    local list = {}
    for _, b in ipairs(active) do list[#list + 1] = b.stats end
    local base = Model.RemoveBuffs(live, list)

    local pinned = {}
    for id in pairs(db.pins) do pinned[id] = true end
    local own = scenario(scenarioState(base, NS.SCENARIOS.own), NS.SCENARIOS.own.label, db.pins)
    local raid = scenario(scenarioState(base, NS.SCENARIOS.raid), NS.SCENARIOS.raid.label, db.pins)

    local holyHeal, holyDps
    if db.showHoly ~= false then
        holyHeal, holyDps = holyScenario(base, "heal"), holyScenario(base, "dps")
    end
    local shock = db.showShock ~= false and shockScenario(base) or nil
    -- The rows in tooltip order; the Holy and Shockadin ones can be turned off.
    local scenarios = {}
    if holyHeal then scenarios[#scenarios + 1] = holyHeal; scenarios[#scenarios + 1] = holyDps end
    if shock then scenarios[#scenarios + 1] = shock end
    scenarios[#scenarios + 1] = own; scenarios[#scenarios + 1] = raid

    local eh, ehParts = Model.EH(live)
    current = {
        specName = "Paladin",
        pinned = pinned,
        overridden = next(pinned) ~= nil,
        live = live,
        activeBuffs = active,
        estimated = estimated,
        -- The tooltip rows: Holy healing, Holy DPS (raid buffs), then the two
        -- Ret DPS scenarios. The plain fields below are Ret's own-buffs one.
        own = own,
        raid = raid,
        holyHeal = holyHeal,
        holyDps = holyDps,
        shock = shock,
        scenarios = scenarios,
        weights = own.weights,
        state = own.state,
        dps = own.dps,
        parts = own.parts,
        dpsDelta = own.dpsDelta,
        -- Second dimension: effective health, on the live character sheet.
        -- Weights are raw EH per point.
        eh = eh,
        ehParts = ehParts,
        ehWeights = Model.EHWeights(live),
    }

    -- Swap `equipped` for `candidate`: EH change (exact) and the current EH.
    function current.ehDelta(equipped, candidate)
        return (Model.DeltaEH(live, equipped, candidate))
    end
    return current
end
