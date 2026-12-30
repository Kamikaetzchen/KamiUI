-- Run from the repository root with Lua 5.1+.
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function() end }
end
SlashCmdList = {}
dofile("KamiUI/Core.lua")
local UI = KamiUI
local function Capture(...)
    return { n = select("#", ...), ... }
end

local function Check(fn, ...)
    local expected = Capture(fn(...))
    local actual = Capture(UI:SafeCall(fn, ...))
    assert(expected.n == actual.n, "return count changed")
    for i = 1, expected.n do
        assert(expected[i] == actual[i], "return value " .. i .. " changed")
    end
end

Check(function(...) return ... end, 1, nil, false, 4, nil, 6, 7, 8,
    9, nil, 11, 12, 13, 2, 0, nil, false, nil)
Check(function() return end)
Check(function() return nil end)
Check(function() return false end)
Check(function() return "one", nil end)
for _, fn in ipairs({ false, "not a function", function() error("API error") end }) do
    local actual = Capture(UI:SafeCall(fn))
    assert(actual.n == 1 and actual[1] == nil)
end
assert(select("#", UI:SafeCall(nil)) == 1)

local _, _, _, _, _, _, _, _, _, _, _, _, _, bindType =
    UI:SafeCall(function()
        return "gear", "link", 2, 50, 45, "Armor", "Mail", 1,
            "INVTYPE_WRIST", 123, 1234, 4, 3, 2, 0, nil, false
    end)
assert(bindType == 2, "GetItemInfo bindType must survive")
-- Exercise the two Characters consumers that must not rely on padding.
local file = assert(io.open("KamiUI_Characters/Characters.lua"))
local source = file:read("*a")
file:close()
local function Extract(name)
    return assert(source:match(
        "(local function " .. name .. "%(.-\nend)"))
end
local loadChunk = loadstring or load
local statLayout = assert(loadChunk("local UI = KamiUI\n" ..
    Extract("IsStatVisibleForPlayer") .. "\n" ..
    Extract("GetNativeStatLayout") .. "\nreturn GetNativeStatLayout"))()
local skillCount = assert(loadChunk("local UI = KamiUI\n" ..
    Extract("GetNumSkillLinesValue") .. "\nreturn GetNumSkillLinesValue"))()
PAPERDOLL_STATCATEGORIES = {
    { categoryName = "Stats", stats = {
        { stat = "STAMINA" }, { stat = "INTELLECT", primary = 4 },
    } },
}
PAPERDOLL_STATINFO = { STAMINA = true, INTELLECT = true }
UnitSex = function() return 2 end
C_SpecializationInfo = { GetSpecialization = function() return 1 end }
C_SpecializationInfo.GetSpecializationInfo = function() return 1 end
assert(#statLayout() == 2, "short specialization return")
C_SpecializationInfo.GetSpecializationInfo = function() error("unavailable") end
assert(#statLayout() == 2, "failed specialization API")
C_SpecializationInfo.GetSpecializationInfo = function()
    return 1, nil, nil, nil, nil, 4
end
assert(#statLayout() == 3, "sixth result determines primary stat")
C_SkillInfo = { GetNumSkillLines = function() return end }
assert(skillCount() == 0, "missing skill count")
C_SkillInfo.GetNumSkillLines = function() return 9, "unexpected second result" end
assert(skillCount() == 9, "skill count must consume only one result")
C_SkillInfo = nil
GetNumSkillLines = function() return end
assert(skillCount() == 0, "missing legacy skill count")

print("core-safe-call: OK")
