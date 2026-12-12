-- Data/Procs.lua
-- "Chance on hit" stat procs the model counts, at their average uptime over
-- the fight. Taken from WoWSims Forever's item database (every melee stat
-- proc it has). Keys: "proc<itemID>" for a weapon, "ench<enchantID>" for an
-- enchant.
--   stats: what the buff gives, dur: seconds, ppm: procs per minute (the
--   chance per hit is ppm x weapon speed / 60).
-- A weapon proc triggers on your melee hits with that weapon: white swings,
-- Holy Strike, Judgement, Seal of Command and Righteousness hits, Windfury.
-- Not here: procs on spell casts (Grand Arcanist, Grand Sorcerer), on being
-- hit, and those with no stat the model uses.

local _, NS = ...

NS.PROCS = {
    proc647 = { name = "Destiny", stats = { str = 200 }, dur = 12, ppm = 1.05 },
    proc12790 = { name = "Arcanite Champion", stats = { str = 120 }, dur = 30, ppm = 1 },
    proc10626 = { name = "Ragehammer", stats = { ap = 102 }, dur = 15, ppm = 2 },
    proc11817 = { name = "Lord General's Sword", stats = { ap = 84 }, dur = 10, ppm = 2 },
    proc13246 = { name = "Argent Avenger", stats = { ap = 100 }, dur = 10, ppm = 1.05 },
    proc278661 = { name = "Hexcalibur", stats = { spdmg = 50 }, dur = 10, ppm = 1.95 },
    ench1900 = { name = "Crusader", stats = { str = 100 }, dur = 15, ppm = 1 },
}
