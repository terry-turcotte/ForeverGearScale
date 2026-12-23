-- ItemStats.lua
-- "input: stats from both gears". Reads an item link's tooltip text through
-- the Blizzard API and parses it into stat values, with a small cache.

local _, NS = ...
local C = NS.Compat
local ItemStats = {}
NS.ItemStats = ItemStats

local cache = {}
local sets = {}   -- set name -> { name, id, bonuses }, see readSet

-- Drop the enchant (and gems) from an item link so the equipped piece isn't
-- favoured by its enchant against a fresh drop.
-- item:itemID:enchantID:gem1:gem2:gem3:gem4:...
function ItemStats.StripEnchant(link)
    return (link:gsub("(item:%-?%d+):[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*", "%1:::::"))
end

-- Key used for "is this the same item": the item string without enchant/gems.
function ItemStats.Key(link)
    local s = ItemStats.StripEnchant(link)
    return s:match("item:[%-%d:]+") or s
end

-- Item and enchant ids of an item link (item:itemID:enchantID:...).
function ItemStats.ItemID(link)
    return tonumber(link and link:match("item:(%-?%d+)"))
end

-- Fill in how many pieces each bonus needs. The game's own numbers come first
-- (and are kept in the saved variables), then Data/Sets.lua.
local function fillPieces(set)
    local known = {}
    if NS.db then
        NS.db.sets = NS.db.sets or {}
        known = NS.db.sets[set.name] or {}
    end
    local data = set.id and NS.SET_PIECES and NS.SET_PIECES[set.id]
    if data and #data ~= #set.bonuses then data = nil end
    for i, b in ipairs(set.bonuses) do
        if b.pieces then
            known[i] = b.pieces
            if data and data[i] ~= b.pieces then data = nil end   -- out of date
        end
    end
    if NS.db and next(known) then NS.db.sets[set.name] = known end
    set.complete = true
    for i, b in ipairs(set.bonuses) do
        b.pieces = b.pieces or known[i] or (data and data[i])
        if not b.pieces then set.complete = false end
    end
end

local function readSet(link, lines)
    local set = NS.Parser.Set(lines)
    if not set then return nil end
    set.id = C.GetSetID(link)
    fillPieces(set)
    if not (sets[set.name] and sets[set.name].complete) then sets[set.name] = set end
    return set.name
end

-- Returns stats, misses — or nil when the item isn't in the client cache yet.
function ItemStats.Get(link)
    if not link or C.IsSecret(link) then return nil end
    if NS.db and NS.db.ignoreEnchants ~= false then link = ItemStats.StripEnchant(link) end
    local hit = cache[link]
    if hit then return hit.stats, hit.miss end

    local ok, lines = pcall(C.GetTooltipLines, link)
    if not ok or not lines or #lines < 2 then return nil end
    -- Uncached items come back as a single "Retrieving item information" line.
    local stats, miss = NS.Parser.Parse(lines)
    -- A weapon proc the model knows is scored, not "not scored".
    local id = ItemStats.ItemID(link)
    if id and NS.PROCS and NS.PROCS["proc" .. id] then
        stats["proc" .. id] = 1
        for i = #miss, 1, -1 do
            local l = miss[i]:lower()
            if l:match("^chance on hit") or l:match("^chances quand vous touchez") then table.remove(miss, i); break end
        end
    end
    cache[link] = { stats = stats, miss = miss, set = readSet(link, lines) }
    return stats, miss
end

-- Sum the stats of several links (e.g. main hand + off hand).
function ItemStats.Sum(links)
    local total, miss = {}, {}
    for _, link in ipairs(links) do
        local s, m = ItemStats.Get(link)
        if not s then return nil end
        for k, v in pairs(s) do total[k] = (total[k] or 0) + v end
        for _, x in ipairs(m) do miss[#miss + 1] = x end
    end
    return total, miss
end

-- Set an item belongs to: { name, bonuses, complete }, or nil.
function ItemStats.GetSet(link)
    if not ItemStats.Get(link) then return nil end
    if NS.db and NS.db.ignoreEnchants ~= false then link = ItemStats.StripEnchant(link) end
    local name = cache[link] and cache[link].set
    if not name then return nil end
    if not sets[name].complete then   -- read again: the game may number more bonuses now
        local ok, lines = pcall(C.GetTooltipLines, link)
        if ok and lines then readSet(link, lines) end
    end
    return sets[name]
end

local function wornLinks()
    local out = {}
    for slot = 1, 19 do
        local ok, l = pcall(GetInventoryItemLink, "player", slot)
        if ok and l and not C.IsSecret(l) then out[#out + 1] = l end
    end
    return out
end

-- Pieces per set name (two of the same item count once), and the sets.
local function countSets(links)
    local count, found, seen = {}, {}, {}
    for _, l in ipairs(links) do
        local id = ItemStats.ItemID(l) or l
        local set = not seen[id] and ItemStats.GetSet(l)
        seen[id] = true
        if set then
            count[set.name] = (count[set.name] or 0) + 1
            found[set.name] = set
        end
    end
    return count, found
end

local function addStats(to, s)
    for k, v in pairs(s or {}) do to[k] = (to[k] or 0) + v end
end

-- Stats of the set bonuses you have now.
function ItemStats.ActiveSetStats()
    local out = {}
    local count, found = countSets(wornLinks())
    for name, set in pairs(found) do
        for _, b in ipairs(set.bonuses) do
            if b.pieces and count[name] >= b.pieces then addStats(out, b.stats) end
        end
    end
    return out
end

-- Set bonuses changed by taking off `removed` (list of worn links) and
-- putting on `added` (a link or nil): stats lost, stats gained, and the list
-- of changes { set, pieces, change = "lost"|"gained"|"unknown", stats }.
-- "unknown": the set's piece count changes and we don't know what it breaks.
function ItemStats.SetChanges(removed, added)
    local before = wornLinks()
    local after = {}
    local off = {}
    for _, l in ipairs(removed) do off[l] = (off[l] or 0) + 1 end
    for _, l in ipairs(before) do
        if (off[l] or 0) > 0 then off[l] = off[l] - 1 else after[#after + 1] = l end
    end
    if added then after[#after + 1] = added end

    local n0, s0 = countSets(before)
    local n1, s1 = countSets(after)
    local lost, gained, list = {}, {}, {}
    local names = {}
    for name in pairs(s0) do names[#names + 1] = name end
    for name in pairs(s1) do if not s0[name] then names[#names + 1] = name end end
    table.sort(names)
    for _, name in ipairs(names) do
        local a, b = n0[name] or 0, n1[name] or 0
        local unknown = false
        for _, x in ipairs(a ~= b and (s0[name] or s1[name]).bonuses or {}) do
            if not x.pieces then
                unknown = true
            elseif (a >= x.pieces) ~= (b >= x.pieces) then
                local isLost = a >= x.pieces
                addStats(isLost and lost or gained, x.stats)
                list[#list + 1] = { set = name, pieces = x.pieces, change = isLost and "lost" or "gained", stats = x.stats }
            end
        end
        if unknown then list[#list + 1] = { set = name, change = "unknown" } end
    end
    return lost, gained, list
end

-- `stats` + `extra`, as a new table.
function ItemStats.Plus(stats, extra)
    local out = {}
    addStats(out, stats); addStats(out, extra)
    return out
end

function ItemStats.ClearCache() wipe(cache); wipe(sets) end
