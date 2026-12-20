-- Data/Build.lua
-- The talent build the model assumes. Forever's talent API can't be read
-- reliably, so we don't read talents: we go by build. Change a rank in game
-- with /fgs set <talent> <rank>, or here.
--
-- Ranks are those of the 12/8/31 Unsealed Wrath build (WoWSims Forever's
-- preset, talent string 050050002-503-05233011201301351). Effects
-- come from the talent guides (vanilla values where Forever kept them); the
-- per-rank numbers live in Model.CONST.

local _, NS = ...

NS.BUILD = {
    name = "12/8/31",
    talents = {
        -- Holy / Protection
        divineStrength = 5,  -- +2% Strength per rank
        divineIntellect = 5, -- +2% Intellect per rank
        improvedSeals = 5,   -- +3% Seal and Judgement damage per rank
        precision = 3,       -- +1% melee hit per rank (already on your character sheet)
        holyConduit = 2,     -- -20% mana cost per rank on Consecration and Hammer of Wrath
        -- Retribution
        benediction = 5,     -- -2% mana cost per rank on seals, Holy Strike, Consecration
        improvedJudgement = 2, -- Judgement cooldown -1 sec per rank (10 -> 8 sec)
        conviction = 3,      -- +2% crit per rank (already on your character sheet)
        sanctifiedJudgement = 3, -- Judgement gives back 60% of the judged seal's mana
        twoHandSpec = 3,     -- Two-Handed Weapon Specialization: +2% Physical and Holy damage per rank
        vengeance = 3,       -- +1% Physical and Holy damage per rank per stack, 5 stacks
        champion = 5,        -- Champion of the Light: 12% of Intellect as spell damage per rank
        sacredArbiter = 1,   -- Holy Strike +20%
        unsealedWrath = 1,   -- bank Seal of Command copies, release with another seal
    },
    -- Display order and names for /fgs build.
    order = {
        { "divineStrength", "Divine Strength" }, { "divineIntellect", "Divine Intellect" },
        { "improvedSeals", "Improved Seals" }, { "precision", "Precision" },
        { "holyConduit", "Holy Conduit" },
        { "benediction", "Benediction" },
        { "improvedJudgement", "Improved Judgement" }, { "conviction", "Conviction" },
        { "sanctifiedJudgement", "Sanctified Judgement" },
        { "twoHandSpec", "Two-Handed Weapon Specialization" },
        { "vengeance", "Vengeance" }, { "champion", "Champion of the Light" },
        { "sacredArbiter", "Sacred Arbiter" }, { "unsealedWrath", "Unsealed Wrath" },
    },
    -- What each talent changes in the model ("" = nothing, said so in /fgs build).
    effect = {
        divineStrength = "Strength from gear x(1 + 2%/rank)",
        divineIntellect = "Intellect from gear x(1 + 2%/rank)",
        improvedSeals = "Seal of Command, Righteousness and Judgement damage +3%/rank",
        precision = "+1% hit/rank, already counted in your sheet's hit",
        holyConduit = "Consecration and Hammer of Wrath cost -20%/rank",
        benediction = "seals, Holy Strike and Consecration cost -2%/rank",
        sanctifiedJudgement = "Judgement gives back 20%/rank of the seal's cost",
        improvedJudgement = "Judgement every 10 - 1/rank sec (unless you /fgs set judge)",
        conviction = "+2% crit/rank, already counted in your sheet's crit",
        twoHandSpec = "Physical and Holy damage +2%/rank (two-hander)",
        vengeance = "+1%/rank damage per stack (5 stacks, 30 sec)",
        champion = "12%/rank of Intellect as spell damage",
        sacredArbiter = "Holy Strike +20%",
        unsealedWrath = "seal twist: banked Seal of Command procs",
    },
    maxRank = {
        divineStrength = 5, divineIntellect = 5, improvedSeals = 5, precision = 3, holyConduit = 3,
        improvedJudgement = 2, conviction = 3, twoHandSpec = 3, vengeance = 3,
        benediction = 5, sanctifiedJudgement = 3, champion = 5, sacredArbiter = 1, unsealedWrath = 1,
    },
    level = 60,   -- the model always plays a level 60 vs a level 63 boss
}

-- The Holy build the healing and Holy DPS rows assume: 35/16/0, WoWSims
-- Forever's Holy preset (talent string 55320015022101251-503020005001).
-- Only the talents that change a number in HolyModel.lua are listed with
-- their effect; the others are there so /fgs build shows the whole build.
NS.BUILD_HOLY = {
    name = "35/16/0",
    talents = {
        -- Holy (35)
        spiritualFocus = 5,  -- casts pushed back less (not modelled: no damage taken)
        divineStrength = 5,  -- +2% Strength per rank
        healingLight = 3,    -- Holy Light, Flash of Light, Holy Shock healing +4% per rank
        reverence = 2,       -- 15% per rank of Spirit regen goes on while casting
        divineFavor = 1,     -- next heal is a sure crit, 2 min cooldown
        illumination = 5,    -- heal crits: 20%/rank chance to get 70% of the spell's base cost back
        divinePrecision = 2, -- +4% Holy spell hit per rank
        infusionOfLight = 2, -- Holy Shock / Flash of Light crits: Holy Light cast -0.5 sec per rank, 15 sec
        oathOfLight = 1,     -- one ally: Holy Light +600, Flash of Light +350, Holy Shock +600
        holyShock = 1,
        boundlessLight = 2,  -- Holy Shock +15% crit per rank on allies without your Oath
        holyPower = 5,       -- +10% per rank to the heal crit bonus (x1.75 at 5/5)
        lightsVigil = 1,     -- next Holy Shock on the ally: no cooldown, heals their party
        -- Protection (16)
        divineIntellect = 5, -- +2% Intellect per rank
        precision = 3,       -- +1% melee hit per rank (already on your character sheet)
        sacredDuty = 2, toughness = 5, anticipation = 1, -- defensive, not in the rows
    },
    order = {
        { "healingLight", "Healing Light" }, { "illumination", "Illumination" },
        { "holyPower", "Holy Power" }, { "reverence", "Reverence" },
        { "divineFavor", "Divine Favor" }, { "infusionOfLight", "Infusion of Light" },
        { "oathOfLight", "Oath of Light" }, { "boundlessLight", "Boundless Light" },
        { "lightsVigil", "Light's Vigil" }, { "divinePrecision", "Divine Precision" },
        { "divineIntellect", "Divine Intellect" }, { "divineStrength", "Divine Strength" },
        { "spiritualFocus", "Spiritual Focus" }, { "precision", "Precision" },
        { "toughness", "Toughness" }, { "sacredDuty", "Sacred Duty" }, { "anticipation", "Anticipation" },
    },
    effect = {
        healingLight = "Holy Light, Flash of Light, Holy Shock heal +4%/rank",
        illumination = "heal crit: 20%/rank chance of 70% of the base cost back",
        holyPower = "heal crits x(1.5 + 0.05/rank): x1.75 at 5/5",
        reverence = "15%/rank of Spirit regen while casting",
        divineFavor = "one sure-crit Holy Light every 2 min",
        infusionOfLight = "Holy Shock crits: Holy Light -0.5 sec/rank cast for 15 sec",
        oathOfLight = "on the tank: Holy Light +600, Flash +350, Holy Shock +600",
        boundlessLight = "Holy Shock +15%/rank crit off the Oath target",
        lightsVigil = "Light's Vigil > Holy Shock: party heal, Holy Shock without cooldown",
        divinePrecision = "+4%/rank Holy spell hit (Holy Shock, Consecration)",
        divineIntellect = "Intellect from gear x(1 + 2%/rank)",
        divineStrength = "Strength from gear x(1 + 2%/rank)",
        spiritualFocus = "", precision = "+1% hit/rank, already counted in your sheet's hit",
        toughness = "", sacredDuty = "", anticipation = "",
    },
    maxRank = {
        healingLight = 3, illumination = 5, holyPower = 5, reverence = 2, divineFavor = 1, infusionOfLight = 2,
        oathOfLight = 1, boundlessLight = 2, lightsVigil = 1, divinePrecision = 2, divineIntellect = 5,
        divineStrength = 5, spiritualFocus = 5, precision = 3, toughness = 5, sacredDuty = 2, anticipation = 1,
        holyShock = 1,
    },
    level = 60,
}

-- The Shockadin row: WoWSims Forever's "Holy Shock" Retribution preset, 21/0/30
-- (talent string 05025210221001--0523330110130035). Seal of Command with
-- Vengeance and Champion of the Light, and Holy Shock (with Divine Favor,
-- Divine Precision and Reverence) from Holy. It runs on the Ret model
-- (Model.lua) without Unsealed Wrath.
NS.BUILD_SHOCK = {
    name = "21/0/30",
    talents = {
        -- Holy (21)
        divineStrength = 5, reverence = 2, improvedSeals = 5, purifyingPower = 2, divineFavor = 1,
        holyConduit = 2, divinePrecision = 2, infusionOfLight = 1, holyShock = 1,
        -- Retribution (30)
        benediction = 5, improvedJudgement = 2, conviction = 3, sanctifiedJudgement = 3, vindication = 3,
        sealOfCommand = 1, pursuitOfJustice = 1, sacredArbiter = 1, twoHandSpec = 3, vengeance = 3, champion = 5,
    },
    order = {
        { "holyShock", "Holy Shock" }, { "divineFavor", "Divine Favor" }, { "divinePrecision", "Divine Precision" },
        { "reverence", "Reverence" }, { "divineStrength", "Divine Strength" }, { "improvedSeals", "Improved Seals" },
        { "holyConduit", "Holy Conduit" }, { "purifyingPower", "Purifying Power" }, { "infusionOfLight", "Infusion of Light" },
        { "benediction", "Benediction" }, { "improvedJudgement", "Improved Judgement" }, { "conviction", "Conviction" },
        { "sanctifiedJudgement", "Sanctified Judgement" }, { "vindication", "Vindication" },
        { "sealOfCommand", "Seal of Command" }, { "pursuitOfJustice", "Pursuit of Justice" },
        { "sacredArbiter", "Sacred Arbiter" }, { "twoHandSpec", "Two-Handed Weapon Specialization" },
        { "vengeance", "Vengeance" }, { "champion", "Champion of the Light" },
    },
    effect = {
        holyShock = "Holy Shock on cooldown: 334-362 Holy +42.9%, spell hit and crit",
        divineFavor = "one sure-crit Holy Shock every 2 min",
        divinePrecision = "+4%/rank Holy spell hit (Holy Shock, Consecration)",
        reverence = "15%/rank of Spirit regen while casting",
        divineStrength = "Strength from gear x(1 + 2%/rank)",
        improvedSeals = "Seal of Command and Judgement damage +3%/rank",
        holyConduit = "Consecration and Hammer of Wrath cost -20%/rank",
        purifyingPower = "", infusionOfLight = "", vindication = "", pursuitOfJustice = "",
        benediction = "seals, Holy Strike and Consecration cost -2%/rank",
        improvedJudgement = "Judgement every 10 - 1/rank sec",
        conviction = "+2% crit/rank, already counted in your sheet's crit",
        sanctifiedJudgement = "Judgement gives back 20%/rank of the seal's cost",
        sealOfCommand = "Seal of Command on every swing (no twist)",
        sacredArbiter = "Holy Strike +20%",
        twoHandSpec = "Physical and Holy damage +2%/rank (two-hander)",
        vengeance = "+1%/rank damage per stack, Holy Shock crits count",
        champion = "12%/rank of Intellect as spell damage",
    },
    maxRank = {
        divineStrength = 5, reverence = 2, improvedSeals = 5, purifyingPower = 2, divineFavor = 1, holyConduit = 2,
        divinePrecision = 2, infusionOfLight = 2, holyShock = 1, benediction = 5, improvedJudgement = 2, conviction = 3,
        sanctifiedJudgement = 3, vindication = 3, sealOfCommand = 1, pursuitOfJustice = 2, sacredArbiter = 1,
        twoHandSpec = 3, vengeance = 3, champion = 5,
    },
    level = 60,
}
