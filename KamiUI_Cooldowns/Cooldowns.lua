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
local SHOUT_COOLDOWN_ID = 199688
local ranks = {
    [6673] = true, [5242] = true, [6192] = true, [11549] = true,
    [11550] = true, [11551] = true, [25289] = true,
}
local lastSetupStatus
local queued = false
local hooks = setmetatable({}, { __mode = "k" })

local function Readable(value, kind)
    return UI:CanAccessValue(value) and type(value) == kind
end

local function ReadableTable(value)
    return Readable(value, "table")
        and not (issecrettable and issecrettable(value))
end

local function NeedsBattleShout()
    local _, classFile = UnitClass("player")
    if not Readable(classFile, "string") or classFile ~= "WARRIOR" then
        return false
    end
    local loaded = C_AddOns and UI:SafeCall(
        C_AddOns.IsAddOnLoaded, "KamiUI_Auras"
    )
    return Readable(loaded, "boolean") and loaded
end

local function ReportSetup(message)
    if message == lastSetupStatus then return end
    lastSetupStatus = message
    UI:Print("CDM Battle Shout: " .. message)
end

local function IsShoutInfo(info)
    if not ReadableTable(info) then return false end
    for _, key in ipairs({ "spellID", "overrideSpellID", "linkedSpellID" }) do
        local id = info[key]
        if Readable(id, "number") and ranks[id] then return true end
    end
    if ReadableTable(info.linkedSpellIDs) then
        for _, id in ipairs(info.linkedSpellIDs) do
            if Readable(id, "number") and ranks[id] then return true end
        end
    end
    return false
end

-- Use Blizzard's settings data provider rather than editing its saved
-- layout tables or replacing the user's layout. Only move Battle Shout.
local function ConfigureBattleShout()
    if not NeedsBattleShout() then return end
    if not C_CVar or not C_CVar.GetCVarBool then
        ReportSetup("CVar API unavailable; enable CDM manually.")
        return
    end
    local enabled = UI:SafeCall(
        C_CVar.GetCVarBool, "cooldownViewerEnabled"
    )
    if Readable(enabled, "boolean") and not enabled then
        local setter = C_CVar.SetCVar or SetCVar
        UI:SafeCall(setter, "cooldownViewerEnabled", "1")
        enabled = UI:SafeCall(
            C_CVar.GetCVarBool, "cooldownViewerEnabled"
        )
    end
    if not Readable(enabled, "boolean") or not enabled then
        ReportSetup("could not enable CDM; enable it manually.")
        return
    end

    local settings = CooldownViewerSettings
    local categories = Enum and Enum.CooldownViewerCategory
    local statuses = Enum and Enum.CooldownLayoutStatus
    if not settings or not settings.GetDataProvider
        or not categories or not categories.TrackedBuff
        or not statuses or not settings.SaveCurrentLayout then
        ReportSetup("settings API not ready; will retry on login/spell changes.")
        return
    end
    if settings:IsShown() then return end
    local provider = settings:GetDataProvider()
    if not provider or not provider.GetCooldownInfoForID
        or not provider.SetCooldownToCategory then
        ReportSetup("category setter unavailable; use /cdm.")
        return
    end
    local info = provider:GetCooldownInfoForID(SHOUT_COOLDOWN_ID)
    if not IsShoutInfo(info) then
        ReportSetup("Battle Shout entry not available yet.")
        return
    end
    if not Readable(info.category, "number") then
        ReportSetup("category unreadable; use /cdm.")
        return
    end
    if info.category == categories.TrackedBuff
        or info.category == categories.TrackedBar then
        ReportSetup("enabled; already tracked.")
        return
    end
    if Readable(info.isKnown, "boolean") and not info.isKnown then
        ReportSetup("spell not learned yet.")
        return
    end

    local status = provider:SetCooldownToCategory(
        SHOUT_COOLDOWN_ID, categories.TrackedBuff
    )
    if not Readable(status, "number") or status ~= statuses.Success then
        ReportSetup("category change rejected; use /cdm.")
        return
    end
    local updated = provider:GetCooldownInfoForID(SHOUT_COOLDOWN_ID)
    if not IsShoutInfo(updated) or not Readable(updated.category, "number")
        or updated.category ~= categories.TrackedBuff then
        ReportSetup("category change not confirmed; use /cdm.")
        return
    end
    settings:SaveCurrentLayout()
    ReportSetup("enabled; added to Tracked Buffs and saved.")
end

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
    UI:RunOutOfCombat("cooldowns:setup", function()
        local ok = pcall(ConfigureBattleShout)
        if not ok then
            ReportSetup("automatic setup failed; use /cdm.")
        end
        Module:Apply()
    end)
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
