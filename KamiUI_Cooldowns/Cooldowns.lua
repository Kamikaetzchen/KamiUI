local UI = KamiUI
local Module = UI:NewModule("Cooldowns", "KamiUI_Cooldowns")

local hiddenViewers = {
    "EssentialCooldownViewer",
    "UtilityCooldownViewer",
}
local buffViewers = {
    "BuffIconCooldownViewer",
    "BuffBarCooldownViewer",
}

local function Readable(value, kind)
    return UI:CanAccessValue(value) and type(value) == kind
end

-- CDM enablement and tracked buffs remain manually configured.
-- Use only the native alpha setter while isolating viewer taint.
function Module:Apply()
    UI:RunOutOfCombat("cooldowns:apply", function()
        for _, name in ipairs(hiddenViewers) do
            UI:KeepFrameHidden(_G[name])
        end
        for _, name in ipairs(buffViewers) do
            local viewer = _G[name]
            if viewer then
                viewer:SetAlpha(0)
            end
        end
    end)
end

local function Setup()
    Module:Apply()
end

local function SetupAfterLayout()
    Setup()
    C_Timer.After(0.2, Setup)
end

function Module:Initialize()
    self:Apply()
    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        SetupAfterLayout()
        C_Timer.After(1, Setup)
    end)
    UI:RegisterEvent("PLAYER_LEVEL_UP", SetupAfterLayout)
    UI:RegisterEvent("SPELLS_CHANGED", SetupAfterLayout)
    UI:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", function(_, unit)
        if Readable(unit, "string") and unit == "player" then
            SetupAfterLayout()
        end
    end)
    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_CooldownViewer"
            or addonName == "KamiUI_Auras" then
            C_Timer.After(0, SetupAfterLayout)
        end
    end)
end

Module:Initialize()
