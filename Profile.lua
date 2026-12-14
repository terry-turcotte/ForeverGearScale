-- Profile.lua
-- "pull: current character + weights". Paladin only: reads the character
-- sheet and talents, runs the Ret model to get live DPS weights, then applies
-- the stats the player pinned with /fgs weight.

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
    local sc = { label = label, state = st, dps = dps, parts = parts, weights = weights }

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

    local eh, ehParts = Model.EH(live)
    current = {
        specName = RET.name,
        pinned = pinned,
        overridden = next(pinned) ~= nil,
        live = live,
        activeBuffs = active,
        estimated = estimated,
        -- The two DPS scenarios; the plain fields are the own-buffs one.
        own = own,
        raid = raid,
        scenarios = { own, raid },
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
