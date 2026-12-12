--!load: src/StateLedgerXML.lua, src/StateLedger.lua
-- SL-T-n: a number key must come back as the same number after save and load.
-- Goes through the real entry the game calls: StateLedger:save() and StateLedger:parseFile().

local function roundTrip(state)
    FS_FILES = {}
    g_currentMission = {
        getIsServer = function() return true end,
        missionInfo = { savegameDirectory = "savegame1" },
    }
    local writer = StateLedger.new()
    writer:registerModule("T", { serialize = function() return state end, deserialize = function() end })
    writer:save()

    local got
    local reader = StateLedger.new()
    reader:registerModule("T", { serialize = function() return {} end, deserialize = function(d) got = d end })
    reader:parseFile()
    return got
end

local function hasKey(tbl, k)
    return tbl ~= nil and tbl[k] ~= nil
end

-- Non-integer keys (the bug): tostring keeps 14 digits, the key comes back as another number.
local frac = { 0.1 + 0.2, 1 / 3, 2 / 3, math.pi, 123456.789012345678, -0.1 - 0.2 }
for i, k in ipairs(frac) do
    local got = roundTrip({ [k] = "v" })
    T.check("fraction key " .. i .. " survives (" .. string.format("%.17g", k) .. ")", hasKey(got, k),
        "keys back: " .. (got and next(got) and string.format("%.17g", next(got)) or "none"))
end

-- Several fractional keys at once: none is lost or merged.
do
    local k1, k2 = 0.1 + 0.2, 0.3
    local got = roundTrip({ [k1] = "a", [k2] = "b" })
    T.check("0.30000000000000004 and 0.3 stay two keys", got ~= nil and got[k1] == "a" and got[k2] == "b")
end

-- Nested table keyed by a fraction.
do
    local k = 1 / 3
    local got = roundTrip({ outer = { [k] = { x = 5 } } })
    T.check("nested fraction key survives", got ~= nil and got.outer ~= nil and got.outer[k] ~= nil and got.outer[k].x == 5)
end

-- Values were already exact; they must stay exact.
do
    local got = roundTrip({ a = 0.1 + 0.2, b = 1 / 3 })
    T.check("number value 0.1+0.2 exact", got ~= nil and got.a == 0.1 + 0.2)
    T.check("number value 1/3 exact", got ~= nil and got.b == 1 / 3)
end

-- Behaviour that must not change: integer keys, big integer keys, negative, zero, string keys.
do
    local got = roundTrip({ [1] = "a", [2] = "b", [0] = "z", [-7] = "n", [1e15] = "big", [2 ^ 53] = "max", s = "str", ["5"] = "five", [5] = "num5" })
    T.check("array keys 1 and 2", got ~= nil and got[1] == "a" and got[2] == "b")
    T.check("zero and negative key", got ~= nil and got[0] == "z" and got[-7] == "n")
    T.check("large integer keys", got ~= nil and got[1e15] == "big" and got[2 ^ 53] == "max")
    T.check("string key '5' and number key 5 stay distinct", got ~= nil and got["5"] == "five" and got[5] == "num5")
    T.check("string key", got ~= nil and got.s == "str")
end

-- An old save wrote keys with tostring (kt="n", k="0.1"): it must still load.
do
    FS_FILES = {
        ["savegame1/" .. StateLedger.SAVE_FILE] = {
            ["RealisticFarming#saveVersion"] = "1",
            ["RealisticFarming#moduleCount"] = "1",
            ["RealisticFarming.module(0)#name"] = "T",
            ["RealisticFarming.module(0)#n"] = "2",
            ["RealisticFarming.module(0).e(0)#k"] = "0.1", ["RealisticFarming.module(0).e(0)#kt"] = "n",
            ["RealisticFarming.module(0).e(0)#t"] = "str", ["RealisticFarming.module(0).e(0)#v"] = "old",
            ["RealisticFarming.module(0).e(1)#k"] = "3", ["RealisticFarming.module(0).e(1)#kt"] = "n",
            ["RealisticFarming.module(0).e(1)#t"] = "str", ["RealisticFarming.module(0).e(1)#v"] = "three",
        },
    }
    g_currentMission = { getIsServer = function() return true end, missionInfo = { savegameDirectory = "savegame1" } }
    local got
    local l = StateLedger.new()
    l:registerModule("T", { serialize = function() return {} end, deserialize = function(d) got = d end })
    l:parseFile()
    T.check("old save with tostring keys still loads", got ~= nil and got[0.1] == "old" and got[3] == "three")
end

-- A non-finite key is skipped with a warning (it cannot be read back the same on every platform);
-- the other entries of the table are kept and no key 0 appears.
for _, inf in ipairs({ math.huge, -math.huge }) do
    SLLogger.warnings = {}
    local ok, got = pcall(roundTrip, { [inf] = "inf", x = 1, [0.1 + 0.2] = "f" })
    T.check("non-finite key " .. tostring(inf) .. " does not raise", ok)
    T.check("other entries survive a non-finite key", ok and got ~= nil and got.x == 1 and got[0.1 + 0.2] == "f")
    T.check("non-finite key is skipped, not stored as 0", ok and got ~= nil and got[0] == nil and got[inf] == nil)
    T.check("non-finite key is reported", #SLLogger.warnings == 1 and SLLogger.warnings[1]:find("skipping unsupported entry", 1, true) ~= nil,
        SLLogger.warnings[1])
end

-- The warning for a non-finite value names the fractional key exactly (not the 14 digit form).
do
    SLLogger.warnings = {}
    roundTrip({ [0.1 + 0.2] = 0 / 0 })
    T.check("non-finite value warning shows the exact key", SLLogger.warnings[1] ~= nil
        and SLLogger.warnings[1]:find("0.30000000000000004", 1, true) ~= nil, SLLogger.warnings[1])
end
