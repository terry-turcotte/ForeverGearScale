-- Data/Buffs.lua
-- The two buff scenarios the tooltip shows DPS for, on a 120 sec fight:
--   own  — only what a Ret paladin gives itself: Blessing of Might and
--          Judgement of the Crusader, against a mob of your level.
--   raid — the classic raid buffs and debuffs, against a level 63 boss.
-- Amounts are Forever's, measured on WoWSims Forever's character sheet.
--
-- Buffs you have right now are taken off the character sheet first (when the
-- game tells us the amount, we use it, so a low rank comes off as a low
-- rank), then the scenario's buffs are put on.

local _, NS = ...

-- ids: one spell per name the buff can show as (the name is looked up in the
-- client's language; `names` are English fallbacks). stats: what it gives.
-- point: the stat the aura's first value is (used when the game gives it).
-- sheet = false: not on the character sheet (nothing to take off).
NS.BUFFS = {
    { key = "might", ids = { 19740, 25782 }, names = { "Blessing of Might", "Greater Blessing of Might" },
      stats = { ap = 112 }, point = "ap" },
    { key = "kings", ids = { 20217, 25898 }, names = { "Blessing of Kings", "Greater Blessing of Kings" },
      stats = { kings = 0.10 } },
    { key = "wisdom", ids = { 19742, 25894 }, names = { "Blessing of Wisdom", "Greater Blessing of Wisdom" },
      stats = { mp5 = 36 }, point = "mp5" },
    { key = "battleShout", ids = { 6673 }, names = { "Battle Shout" }, stats = { ap = 115 }, point = "ap" },
    { key = "strengthOfEarth", ids = { 8076 }, names = { "Strength of Earth" }, stats = { str = 42 }, point = "str" },
    { key = "graceOfAir", ids = { 8836 }, names = { "Grace of Air" }, stats = { agi = 77 }, point = "agi" },
    { key = "markOfTheWild", ids = { 1126, 21849 }, names = { "Mark of the Wild", "Gift of the Wild" },
      stats = { str = 16, agi = 16, int = 16, spi = 16, sta = 16 } },
    { key = "arcaneIntellect", ids = { 1459, 23028 }, names = { "Arcane Intellect", "Arcane Brilliance" },
      stats = { int = 31 }, point = "int" },
    { key = "leaderOfThePack", ids = { 24932 }, names = { "Leader of the Pack" }, stats = { crit = 3 } },
    -- Mana Spring is a pulse of mana, not regen on the sheet.
    { key = "manaSpring", ids = { 5677 }, names = { "Mana Spring" }, stats = { mp5 = 25 }, sheet = false },
}

NS.SCENARIOS = {
    own = {
        label = "own buffs",
        buffs = { "might" },
        jotc = 161,            -- Judgement of the Crusader, judged at the pull
    },
    raid = {
        label = "raid buffs",
        buffs = { "might", "kings", "wisdom", "battleShout", "strengthOfEarth", "graceOfAir",
                  "markOfTheWild", "arcaneIntellect", "leaderOfThePack", "manaSpring" },
        jotc = 161,
        windfuryAP = 246,      -- Windfury Totem
        jowMana = 59,          -- Judgement of Wisdom (another paladin's)
        target = 63,           -- a boss
        -- 3731 armor less Sunder Armor (5 x 450) and Faerie Fire or Curse of
        -- Recklessness (505; they don't stack).
        targetArmor = 976,
    },
}

-- Armor of a mob of level L (no debuffs): a rough curve through a level 63
-- boss's 3731.
function NS.MobArmor(level)
    return math.floor(3731 * (math.max(1, level) / 63) ^ 1.3 + 0.5)
end
