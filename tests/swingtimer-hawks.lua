-- Run from repository root with Lua (or texlua).
local now, pending, events, slots, commands, module
local secret = {}
local known, dead
local setting
local function Object()
    local o = { shown = true }
    local noop = function() end
    for _, method in ipairs({
        "SetSize", "EnableMouse", "SetAlpha", "SetAllPoints", "SetTexture",
        "SetHeight", "SetVertexColor", "SetFrameLevel", "SetFont",
        "SetTextColor", "SetShadowColor", "SetShadowOffset",
    }) do o[method] = noop end
    function o:CreateTexture() return Object() end
    function o:CreateFontString() return Object() end
    function o:SetPoint(_, relative) self.anchor = relative end
    function o:ClearAllPoints() self.anchor = nil end
    function o:GetFrameLevel() return 1 end
    function o:SetWidth(width) self.width = width end
    function o:SetText(value) self.text = value end
    function o:Hide() self.shown = false end
    function o:Show() self.shown = true end
    function o:IsShown() return self.shown end
    function o:SetScript(_, callback) self.update = callback end
    return o
end

local function Setup(class)
    now, pending, events, slots, commands = 100, {}, {}, {}, {}
    known, dead, setting = true, false, nil
    UIParent, KamiUIPlayerFrame = Object(), Object()
    CreateFrame = Object
    UnitClass = function() return class, class end
    UnitIsDeadOrGhost = function() return dead end
    GetTime = function() return now end
    C_Timer = { After = function(delay, fn)
        pending[#pending + 1] = { at = now + delay, fn = fn }
    end }
    C_SpellBook = { IsSpellKnown = function(id)
        return known and id == 1293241
    end }
    MAX_TOTEMS = 4
    GetTotemInfo = function(slot)
        local data = slots[slot]
        if data == secret then return secret, secret end
        if data then return true, "Hawk", data, 18, 1, 1, 1312637 end
        return false, "", 0, 0
    end
    Settings = {
        RegisterVerticalLayoutCategory = function() return {} end,
        RegisterAddOnCategory = function() end,
        CreateCheckbox = function() end,
        RegisterAddOnSetting = function(_, _, key, db)
            setting = {
                SetValueChangedCallback = function(self, fn)
                    self.fn = fn
                end,
                SetValue = function(self, value)
                    db[key] = value
                    self.fn()
                end,
            }
            return setting
        end,
    }
    KamiUI = {
        Layout = { SwingTimer = { WIDTH = 200, HEIGHT = 10,
            SPACING = 0, OFFSET_Y = 2 } },
        Styles = { State = { aurasBarAlpha = 1, aurasBackgroundAlpha = 1 },
            CreateBorder = function() end },
        Palette = { auras = { background = { 0, 0, 0 } } },
        Media = { KamiFacet = "test" },
        NewModule = function() module = {}; return module end,
        CanAccessValue = function(_, value) return value ~= secret end,
        SafeCall = function(_, fn, ...) if fn then return fn(...) end end,
        GetDatabase = function(_, _, defaults) return defaults end,
        RegisterEvent = function(_, event, fn) events[event] = fn end,
        RegisterCommand = function(_, _, key, fn) commands[key] = fn end,
        Print = function() end,
    }
    dofile("KamiUI_SwingTimer/SwingTimer.lua")
end

local function Fire(event, ...)
    events[event](event, ...)
end
local function Advance(time)
    now = time
    local i = 1
    while i <= #pending do
        if pending[i].at <= now then
            local job = table.remove(pending, i)
            job.fn()
        else
            i = i + 1
        end
    end
    module.driver.update()
end
local function Cast(id, unit)
    Fire("UNIT_SPELLCAST_SUCCEEDED", unit or "player", "cast", id)
end
local function Near(a, b)
    assert(math.abs(a - b) < 0.001)
end

Setup("HUNTER")
local hawk, ranged, melee = module.hawkBar, module.bars.ranged,
    module.bars.mainhand
assert(not hawk:IsShown())
Cast(1293241, "party1")
Cast(secret)
assert(not hawk:IsShown())
Fire("START_AUTOREPEAT_SPELL")
Cast(1293241)
assert(hawk:IsShown() and hawk.anchor == ranged)
assert(hawk.timeText.text == "18.0" and not hawk.secondFill:IsShown())
Advance(106)
Cast(1293525)
assert(hawk.secondFill:IsShown() and hawk.timeText.text == "12.0 / 18.0")
Near(hawk.fill.width, 198 * 12 / 18)
Near(hawk.secondFill.width, 198)
Fire("PLAYER_SWING", 2, 0)
assert(melee.anchor == ranged and hawk.anchor == melee)
Advance(112)
Cast(1293526)
assert(hawk.timeText.text == "12.0 / 18.0")
Advance(113)
assert(not melee:IsShown() and hawk.anchor == ranged)
Fire("PLAYER_REGEN_ENABLED")
assert(hawk:IsShown() and hawk.anchor == KamiUIPlayerFrame)
setting:SetValue(false)
assert(not hawk:IsShown())
commands.hawk("on")
assert(hawk:IsShown())
Advance(124)
assert(hawk:IsShown() and hawk.timeText.text == "6.0")
Advance(130)
assert(not hawk:IsShown())
Cast(1293527)
Cast(2641)
assert(not hawk:IsShown())
known = false
Fire("SPELLS_CHANGED")
assert(not module.hawkKnown)
known = true
Fire("SPELLS_CHANGED")
assert(module.hawkKnown)
Cast(1293241)
Fire("PLAYER_DEAD")
assert(not hawk:IsShown())

-- Fully readable native slots override estimates and detect early removal.
Setup("HUNTER")
Cast(1293241)
slots[1] = 100
Fire("PLAYER_TOTEM_UPDATE")
Advance(101)
assert(module.hawkNativeSeen and #module.hawkEnds == 1)
Advance(106)
Cast(1293525)
slots[2] = 106
Fire("PLAYER_TOTEM_UPDATE")
Advance(107)
assert(#module.hawkEnds == 2)
slots[1], slots[2] = nil, secret
Fire("PLAYER_TOTEM_UPDATE")
assert(#module.hawkEnds == 2)
slots[2] = 106
Fire("PLAYER_TOTEM_UPDATE")
assert(#module.hawkEnds == 1)
slots[2] = nil
Fire("PLAYER_TOTEM_UPDATE")
assert(not module.hawkBar:IsShown())
-- Reload recovery through a positive snapshot.
slots[1] = 106
Fire("PLAYER_ENTERING_WORLD")
Advance(108)
assert(module.hawkBar:IsShown())

Setup("DRUID")
assert(not module.hawkBar and not events.UNIT_SPELLCAST_SUCCEEDED)
Fire("PLAYER_SWING", 2, 0)
assert(module.bars.mainhand:IsShown())
assert(module.bars.mainhand.anchor == KamiUIPlayerFrame)
Fire("PLAYER_REGEN_ENABLED")
assert(not module.bars.mainhand:IsShown())
print("swingtimer-hawks: OK")
