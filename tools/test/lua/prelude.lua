-- prelude.lua: minimal FS25 engine mock and a tiny test framework for the offline tests.
-- Loaded first by run-tests.mjs, then the src modules a test declares, then the test.

unpack = unpack or table.unpack

-- FS25 Class(base): a metatable whose __index chains to base.
function Class(base)
    local mt = {}
    mt.__index = base or mt
    return mt
end

-- Logger stand-in: records messages so a test can look at them.
SLLogger = { warnings = {}, errors = {} }
function SLLogger.debug() end
function SLLogger.info() end
function SLLogger.warning(fmt, ...) SLLogger.warnings[#SLLogger.warnings + 1] = string.format(fmt, ...) end
function SLLogger.error(fmt, ...) SLLogger.errors[#SLLogger.errors + 1] = string.format(fmt, ...) end

-- Note: this mock keeps attributes as plain strings. It does not model the engine's own XML storage
-- (limits, escaping); the in-game run is the check for that.
-- In-memory XMLFile. Values are kept as the strings the engine writes to the file, so a
-- number that goes through setString comes back exactly as written. FS_FILES plays the disk.
FS_FILES = {}
XMLFile = {}
local XMLFile_mt = { __index = XMLFile }
local function newHandle(path) return setmetatable({ path = path, attrs = {} }, XMLFile_mt) end
function XMLFile.create(_name, path, _root) return newHandle(path) end
function XMLFile.loadIfExists(_name, path)
    local disk = FS_FILES[path]
    if disk == nil then return nil end
    local h = newHandle(path)
    for k, v in pairs(disk) do h.attrs[k] = v end
    return h
end
function XMLFile:setString(key, v) self.attrs[key] = tostring(v) end
function XMLFile:setInt(key, v) self.attrs[key] = tostring(math.floor(v)) end
function XMLFile:setBool(key, v) self.attrs[key] = v and "true" or "false" end
function XMLFile:getString(key) return self.attrs[key] end
function XMLFile:getInt(key, default)
    local v = self.attrs[key]
    if v == nil then return default end
    return math.floor(tonumber(v))
end
function XMLFile:getBool(key, default)
    local v = self.attrs[key]
    if v == nil then return default end
    return v == "true"
end
function XMLFile:save()
    local disk = {}
    for k, v in pairs(self.attrs) do disk[k] = v end
    FS_FILES[self.path] = disk
end
function XMLFile:delete() end
function fileExists(path) return FS_FILES[path] ~= nil end

-- Test framework: ##TEST_PASS / ##TEST_FAIL lines and one ##TEST_SUMMARY, read by run-tests.mjs.
T = { pass = 0, fail = 0 }
function T.check(name, cond, detail)
    if cond then
        T.pass = T.pass + 1
        print("##TEST_PASS " .. name)
    else
        T.fail = T.fail + 1
        print("##TEST_FAIL " .. name .. (detail and (" :: " .. tostring(detail)) or ""))
    end
end
function T.eq(name, got, want)
    T.check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end
function T.summary()
    print(string.format("##TEST_SUMMARY pass=%d fail=%d", T.pass, T.fail))
end
