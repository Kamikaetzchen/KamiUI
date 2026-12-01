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
local queued = false
local hooks = setmetatable({}, { __mode = "k" })

local function Readable(value, kind)
    return UI:CanAccessValue(value) and type(value) == kind
end

-- CDM enablement and tracked buffs are configured manually for now.
-- Avoid touching Blizzard's settings provider while isolating taint.
local function SuppressBuffViewer(viewer)
    -- Keep native parent and shown state so the backend remains active.
    UI:SuppressFrame(viewer, { children = true })
    if viewer.SetTooltipsShown then
        viewer:SetTooltipsShown(false)
    end
end

local function QueueApply()
    if queued then return end
    queued = true
    C_Timer.After(0, function()
        queued = false
        Module:Apply()
    end)
end

function Module:Apply()
    UI:RunOutOfCombat("cooldowns:apply", function()
        for _, name in ipairs(hiddenViewers) do
            UI:KeepFrameHidden(_G[name])
        end
        for _, name in ipairs(buffViewers) do
            local viewer = _G[name]
            if viewer then
                -- New layout entries can acquire new mouse-enabled children.
                -- Reapply after Blizzard refreshes the pool, not on every aura.
                if not hooks[viewer] and hooksecurefunc
                    and viewer.RefreshLayout then
                    hooksecurefunc(viewer, "RefreshLayout", QueueApply)
                    hooks[viewer] = true
                end
                local ok = pcall(SuppressBuffViewer, viewer)
                if not ok then
                    UI:Print("CDM buff viewer suppression incomplete: " .. name)
                end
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
