local UI = KamiUI
local Components = UI.Components
local Palette = UI.Palette

-- This is a display-only reminder, never a secure action or aura button.
local _, classFile = UnitClass("player")
if not UI:CanAccessValue(classFile) or classFile ~= "WARRIOR" then
    return
end

local SIZE = 64
local X_FRACTION, Y_FRACTION = 0.75, 0.75
local RANKS = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 }
local rankSet = {}
for _, id in ipairs(RANKS) do rankSet[id] = true end

local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
local known = false
local inCombat = false
local frame
local deferredRead = false

local function Readable(value, kind)
    return UI:CanAccessValue(value) and type(value) == kind
end

local function ReadableTable(value)
    return Readable(value, "table")
        and not (issecrettable and issecrettable(value))
end

local function PositionReminder(reminder)
    reminder:ClearAllPoints()
    reminder:SetPoint("CENTER", UIParent, "BOTTOMLEFT",
        UIParent:GetWidth() * X_FRACTION,
        UIParent:GetHeight() * Y_FRACTION)
end

local function CreateReminder()
    local reminder = Components:CreateItemSlot(UIParent, {
        name = "KamiUIBattleShoutReminder",
        frameType = "Frame",
        size = SIZE,
        metallic = true,
        frameColor = Palette.gold,
        rarityGlow = false,
        highlight = false,
    })
    PositionReminder(reminder)
    reminder:SetFrameStrata("HIGH")
    reminder:EnableMouse(false)
    local icon = C_Spell and UI:SafeCall(C_Spell.GetSpellTexture, RANKS[1])
    reminder.icon:SetTexture(Readable(icon, "number") and icon
        or "Interface\\Icons\\Ability_Warrior_BattleShout")

    local glow = reminder:CreateTexture(nil, "OVERLAY", nil, 1)
    glow:SetAllPoints(reminder.icon)
    glow:SetTexture(
        UI.Media:GetDarkMetallicTexture(UI.Media.DarkMetallic.itemGlow)
    )
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(Palette.gold[1], Palette.gold[2], Palette.gold[3])
    glow:SetAlpha(0.35)

    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local alpha = pulse:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.35)
    alpha:SetToAlpha(1)
    alpha:SetDuration(0.6)
    alpha:SetSmoothing("IN_OUT")
    reminder:SetScript("OnShow", function() pulse:Play() end)
    reminder:SetScript("OnHide", function()
        pulse:Stop()
        glow:SetAlpha(0.35)
    end)
    reminder:Hide()
    return reminder
end

local function RefreshKnownSpell()
    known = false
    for _, id in ipairs(RANKS) do
        local result = C_SpellBook
            and UI:SafeCall(C_SpellBook.IsSpellKnown, id)
        if not Readable(result, "boolean") then
            result = UI:SafeCall(IsSpellKnown, id)
        end
        if not Readable(result, "boolean") and C_SpellBook then
            result = UI:SafeCall(C_SpellBook.IsSpellInSpellBook, id)
        end
        if Readable(result, "boolean") and result then
            known = true
            break
        end
    end
end

-- Match the public CDM spell metadata, not secret aura payloads.
-- Battle Shout's observed CDM entry links all seven ranks.
local function MatchesRank(id)
    return Readable(id, "number") and rankSet[id] == true
end

local function IsShoutFrame(item)
    local cid = item.cooldownID
    if not UI:CanAccessValue(cid) then return nil end
    if cid == nil then return false end
    if not Readable(cid, "number") then return nil end

    local info = UI:SafeCall(
        C_CooldownViewer.GetCooldownViewerCooldownInfo, cid
    )
    if not ReadableTable(info) then return nil end
    if MatchesRank(info.spellID) or MatchesRank(info.overrideSpellID)
        or MatchesRank(info.linkedSpellID) then
        return true
    end
    if ReadableTable(info.linkedSpellIDs) then
        for _, id in ipairs(info.linkedSpellIDs) do
            if MatchesRank(id) then return true end
        end
    end
    return false
end

-- Returns tracked (true/false/nil) and active (true/false/nil).
-- Trust readable isActive=false even before the first cast. A missing
-- frame or inaccessible state is unknown, not evidence of absence.
local function ReadCDMFrames()
    if not C_CooldownViewer
        or not C_CooldownViewer.GetCooldownViewerCooldownInfo then
        return nil, nil
    end
    local matched, uncertain = false, false
    local complete = true
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        local pool = viewer and viewer.itemFramePool
        if not pool or not pool.EnumerateActive then
            complete = false
        else
            for item in pool:EnumerateActive() do
                local match = IsShoutFrame(item)
                if match == true then
                    matched = true
                    local visible = UI:SafeCall(viewer.IsVisible, viewer)
                    local active = item.isActive
                    if not Readable(visible, "boolean") or not visible
                        or not Readable(active, "boolean") then
                        uncertain = true
                    elseif active then
                        return true, true
                    end
                elseif match == nil then
                    complete = false
                end
            end
        end
    end
    if matched then
        if uncertain or not complete then return true, nil end
        return true, false
    end
    if complete then return false, nil end
    return nil, nil
end

local function ReadCDM()
    local enabled = C_CVar
        and UI:SafeCall(C_CVar.GetCVarBool, "cooldownViewerEnabled")
    if not Readable(enabled, "boolean") or not enabled then return nil end
    local ok, _, active = pcall(ReadCDMFrames)
    if not ok then return nil end
    return active
end

local function UpdateDisplay()
    local dead = UnitIsDeadOrGhost
        and UI:SafeCall(UnitIsDeadOrGhost, "player")
    if known and inCombat
        and not (Readable(dead, "boolean") and dead)
        and ReadCDM() == false then
        frame = frame or CreateReminder()
        frame:Show()
    elseif frame then
        frame:Hide()
    end
end

-- UNIT_AURA only signals that something changed. Read the CDM again
-- after Blizzard's update; no aura scan, expiry timer or polling.
local function QueueCDMRead()
    if deferredRead or not inCombat or not known then return end
    deferredRead = true
    C_Timer.After(0.15, function()
        deferredRead = false
        if inCombat then UpdateDisplay() end
    end)
end

local function RefreshPlayer()
    RefreshKnownSpell()
    local fighting = UI:SafeCall(UnitAffectingCombat, "player")
    if Readable(fighting, "boolean") then inCombat = fighting end
    UpdateDisplay()
    QueueCDMRead()
end

-- Configuration advice only; never change Blizzard settings.
local function CheckCDMSetup()
    local enabled = C_CVar
        and UI:SafeCall(C_CVar.GetCVarBool, "cooldownViewerEnabled")
    if Readable(enabled, "boolean") and not enabled then
        UI:Print("Battle Shout reminder: enable Cooldown Manager"
            .. " and make sure Battle Shout is under Tracked Buffs"
            .. " or Tracked Bars in /cdm for live combat detection.")
        return
    end
    if not Readable(enabled, "boolean") then
        UI:Print("Battle Shout reminder: could not check CDM settings."
            .. " Verify that CDM is enabled and Battle Shout is tracked"
            .. " in /cdm for live combat detection.")
        return
    end

    local ok, tracked = pcall(ReadCDMFrames)
    if ok and tracked == true then return end
    if ok and tracked == false then
        UI:Print("Battle Shout reminder: no tracked Battle Shout frame"
            .. " found. Add Battle Shout under Tracked Buffs or"
            .. " Tracked Bars in /cdm for live combat detection.")
    else
        UI:Print("Battle Shout reminder: could not verify tracked buffs."
            .. " Check Battle Shout in /cdm for live combat detection.")
    end
end

-- Once per UI session, after login initialization. Low-level Warriors
-- receive the check when they first learn Battle Shout instead.
local worldEntered = false
local setupCheckQueued = false
local function QueueSetupCheck()
    if not worldEntered or not known or setupCheckQueued then return end
    setupCheckQueued = true
    C_Timer.After(3, function()
        UI:RunOutOfCombat("cooldowns:cdm-setup-check", CheckCDMSetup)
    end)
end

UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    RefreshPlayer()
    worldEntered = true
    QueueSetupCheck()
end)
UI:RegisterEvent("SPELLS_CHANGED", function()
    RefreshPlayer()
    QueueSetupCheck()
end)
UI:RegisterEvent("ADDON_LOADED", function(_, addon)
    if Readable(addon, "string") and addon == "Blizzard_CooldownViewer" then
        QueueCDMRead()
    end
end)
UI:RegisterEvent("DISPLAY_SIZE_CHANGED", function()
    if frame then PositionReminder(frame) end
end)
UI:RegisterEvent("UI_SCALE_CHANGED", function()
    if frame then PositionReminder(frame) end
end)
UIParent:HookScript("OnSizeChanged", function()
    if frame then PositionReminder(frame) end
end)
UI:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    UpdateDisplay()
    QueueCDMRead()
end)
UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    UpdateDisplay()
end)
UI:RegisterEvent("UNIT_AURA", function(_, unit)
    if inCombat and known and Readable(unit, "string")
        and unit == "player" then
        UpdateDisplay()
        QueueCDMRead()
    end
end)
UI:RegisterEvent("PLAYER_DEAD", function()
    if frame then frame:Hide() end
end)
UI:RegisterEvent("PLAYER_ALIVE", RefreshPlayer)
UI:RegisterEvent("PLAYER_UNGHOST", RefreshPlayer)

RefreshPlayer()
