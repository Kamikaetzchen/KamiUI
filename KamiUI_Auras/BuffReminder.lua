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
local BASE_DURATION = 180
local RANKS = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 }
local rankSet = {}
for _, id in ipairs(RANKS) do rankSet[id] = true end

local known = false
local inCombat = false
-- nil = unknown, 0 = confirmed missing, otherwise absolute expiry.
local expires
local ownDuration = BASE_DURATION
local timer
local frame
local RefreshAura
local cdmActive
local cdmRead = "not checked"
local cdmSeen = {}
local castGraceUntil = 0
local deferredRead = false

-- Temporary diagnostics: enabled by default for in-game testing.
local debugEnabled = true
local lastDebug
local auraRead = "not checked"
local expirySource = "none"

local function DebugState(eligible, missing, now, trigger)
    if not debugEnabled or not inCombat then return end

    local state = not eligible and "inactive"
        or missing and "SHOW (missing)"
        or (cdmActive == true or expires ~= nil) and "HIDE (active)"
        or "HIDE (unknown)"
    local source = expirySource
    if cdmActive ~= nil then
        source = "live CDM"
    elseif trigger == "expiry timer"
        and auraRead:sub(1, 7) == "unknown" then
        source = "cached expiry timer (" .. expirySource .. ")"
    elseif auraRead:sub(1, 7) == "unknown" and expires ~= nil then
        source = "cached (" .. expirySource .. ")"
    end

    -- Do not include remaining seconds or the event in the dedup key.
    local message = state .. " | Aura: " .. auraRead
        .. " | CDM: " .. cdmRead .. " | Source: " .. source
    if message == lastDebug then return end
    lastDebug = message

    local remaining = cdmActive == nil and expires and expires > now
        and expires < math.huge
        and string.format(" | %.1fs left", expires - now) or ""
    UI:Print("Battle Shout [combat] " .. message
        .. remaining .. " | " .. trigger)
end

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

local function UpdateDisplay(trigger)
    if timer then
        timer:Cancel()
        timer = nil
    end

    local now = GetTime()
    local dead = UnitIsDeadOrGhost
        and UI:SafeCall(UnitIsDeadOrGhost, "player")
    local eligible = known and inCombat
        and not (Readable(dead, "boolean") and dead)
    local missing = cdmActive == false
        or (cdmActive == nil and expires ~= nil and expires <= now)

    if eligible and missing then
        frame = frame or CreateReminder()
        frame:Show()
    elseif frame then
        frame:Hide()
    end

    DebugState(eligible, missing, now, trigger or "refresh")

    -- One scheduled expiry, not a periodic aura scan or OnUpdate.
    if eligible and cdmActive == nil and expires and expires > now
        and expires < math.huge then
        timer = C_Timer.NewTimer(expires - now, function()
            timer = nil
            RefreshAura("expiry timer")
        end)
    end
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

local function ReadExpiry(aura)
    if not ReadableTable(aura) then return nil end
    local duration, expiration = aura.duration, aura.expirationTime
    if not Readable(expiration, "number") then return nil end
    if Readable(duration, "number") and duration > 0 then
        local source = aura.sourceUnit
        if Readable(source, "string") and source == "player" then
            ownDuration = duration
        end
    end
    return expiration == 0 and math.huge or expiration
end

local function ReadBattleShout()
    if not C_UnitAuras then
        return nil, "unknown (aura API unavailable)"
    end
    local restricted = C_Secrets
        and UI:SafeCall(C_Secrets.ShouldAurasBeSecret)
    local canConfirmMissing = Readable(restricted, "boolean")
        and not restricted
    if not Readable(restricted, "boolean") then
        canConfirmMissing = not inCombat
    end

    -- Some auras may remain readable even when general aura access is
    -- restricted. Accept positive evidence, never a restricted nil.
    if C_UnitAuras.GetPlayerAuraBySpellID then
        for _, id in ipairs(RANKS) do
            local aura = UI:SafeCall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            local expiry = ReadExpiry(aura)
            if expiry ~= nil then
                return expiry, "present (direct spell lookup)"
            end
        end
    end

    if not canConfirmMissing or not C_UnitAuras.GetAuraDataByIndex then
        return nil, "unknown (restricted or scan unavailable)"
    end

    -- Distinguish an empty scan from API errors or secret values.
    for index = 1, 255 do
        local ok, aura = pcall(
            C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL"
        )
        if not ok or not UI:CanAccessValue(aura) then
            return nil, "unknown (scan failed or secret aura)"
        end
        if aura == nil then return 0, "missing (complete aura scan)" end
        if not ReadableTable(aura) then
            return nil, "unknown (unreadable aura table)"
        end
        local id = aura.spellId
        if not Readable(id, "number") then
            return nil, "unknown (secret spell ID)"
        end
        if rankSet[id] then
            local expiry = ReadExpiry(aura)
            if expiry ~= nil then return expiry, "present (aura scan)" end
            return nil, "unknown (unreadable expiration)"
        end
    end
    return nil, "unknown (scan limit)"
end

-- CDM is a read-only secondary source. A tracked frame may represent
-- only one rank, so do not equate an absent frame with a missing buff.
-- Consult only the two buff viewers, never action/cooldown buttons.
local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }

local function MatchesRank(id)
    return Readable(id, "number") and rankSet[id] == true
end

local function IsShoutFrame(item)
    local cid = item.cooldownID
    if not Readable(cid, "number") then return false end
    local info = UI:SafeCall(
        C_CooldownViewer.GetCooldownViewerCooldownInfo, cid
    )
    if MatchesRank(item.auraSpellID) then return true, cid end
    if not ReadableTable(info) then return false end
    if MatchesRank(info.spellID) or MatchesRank(info.overrideSpellID)
        or MatchesRank(info.linkedSpellID) then
        return true, cid
    end
    if ReadableTable(info.linkedSpellIDs) then
        for _, id in ipairs(info.linkedSpellIDs) do
            if MatchesRank(id) then return true, cid end
        end
    end
    return false
end

local function ReadCDMFrames()
    local matched, inactive, uncertain = 0, 0, 0
    local observedInactive = false
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        local pool = viewer and viewer.itemFramePool
        if pool and pool.EnumerateActive then
            for item in pool:EnumerateActive() do
                local match, cid = IsShoutFrame(item)
                if match then
                    matched = matched + 1
                    local active = item.isActive
                    local instance = item.auraInstanceID
                    local expiry = ReadExpiry(item.auraDataCached)
                    if expiry and expiry > GetTime() then
                        cdmSeen[cid] = true
                        return true, "present (cached aura)", expiry
                    elseif Readable(active, "boolean") and active then
                        cdmSeen[cid] = true
                        return true, "present (active frame)"
                    elseif (Readable(active, "boolean") and not active)
                        or (UI:CanAccessValue(instance)
                            and instance == nil) then
                        inactive = inactive + 1
                        if cdmSeen[cid] then observedInactive = true end
                    else
                        uncertain = uncertain + 1
                    end
                end
            end
        end
    end
    if matched == 0 then return nil, "unknown (no tracked frame)" end
    if uncertain == 0 and inactive == matched and observedInactive then
        return false, "missing (previously active frame)"
    end
    return nil, "unknown (inactive unconfirmed or restricted)"
end

local function ReadCDM()
    if not C_CooldownViewer
        or not C_CooldownViewer.GetCooldownViewerCooldownInfo then
        return nil, "unknown (API unavailable)"
    end
    local enabled = C_CVar
        and UI:SafeCall(C_CVar.GetCVarBool, "cooldownViewerEnabled")
    if Readable(enabled, "boolean") and not enabled then
        return nil, "unknown (disabled)"
    end
    local available = UI:SafeCall(
        C_CooldownViewer.IsCooldownViewerAvailable
    )
    if Readable(available, "boolean") and not available then
        return nil, "unknown (unavailable)"
    end
    -- Frame pools and metadata may be protected in some client builds.
    -- A failed read is unknown; never inspect or stringify secret data.
    local ok, active, result, expiry = pcall(ReadCDMFrames)
    if not ok then return nil, "unknown (frame read failed)" end
    return active, result, expiry
end

-- Temporary read-only diagnostics. Never format secret values or
-- change the viewers' alpha, input, anchors or enabled state.
local function DebugValue(value)
    if not UI:CanAccessValue(value) then return "secret" end
    local kind = type(value)
    if kind == "nil" or kind == "number" or kind == "boolean"
        or kind == "string" then
        return tostring(value)
    end
    return kind
end

local function DebugMethod(object, method)
    local ok, value = pcall(function() return object[method](object) end)
    return ok and DebugValue(value) or "unavailable"
end

local function DumpCDMItem(item, index)
    local cid = item.cooldownID
    local info
    if Readable(cid, "number") and C_CooldownViewer then
        info = UI:SafeCall(
            C_CooldownViewer.GetCooldownViewerCooldownInfo, cid
        )
    end
    local spell, override, linked, linkedIDs = "?", "?", "?", "?"
    if ReadableTable(info) then
        spell = DebugValue(info.spellID)
        override = DebugValue(info.overrideSpellID)
        linked = DebugValue(info.linkedSpellID)
        if ReadableTable(info.linkedSpellIDs) then
            local ids = {}
            for _, id in ipairs(info.linkedSpellIDs) do
                ids[#ids + 1] = DebugValue(id)
            end
            linkedIDs = table.concat(ids, ",")
        else
            linkedIDs = DebugValue(info.linkedSpellIDs)
        end
    end
    local match = IsShoutFrame(item)
    UI:Print(string.format(
        "  #%d cid=%s spell=%s override=%s linked=%s [%s]"
            .. " auraSpell=%s match=%s",
        index, DebugValue(cid), spell, override, linked, linkedIDs,
        DebugValue(item.auraSpellID), DebugValue(match)
    ))
    UI:Print("    active=" .. DebugValue(item.isActive)
        .. " instance=" .. DebugValue(item.auraInstanceID)
        .. " shown=" .. DebugMethod(item, "IsShown")
        .. " visible=" .. DebugMethod(item, "IsVisible")
        .. " alpha=" .. DebugMethod(item, "GetAlpha")
        .. " effectiveAlpha=" .. DebugMethod(item, "GetEffectiveAlpha"))
end

local function DumpCDMViewer(name)
    local viewer = _G[name]
    if not viewer then
        UI:Print(name .. ": missing")
        return
    end
    UI:Print(name .. ": shown=" .. DebugMethod(viewer, "IsShown")
        .. " visible=" .. DebugMethod(viewer, "IsVisible")
        .. " alpha=" .. DebugMethod(viewer, "GetAlpha")
        .. " effectiveAlpha=" .. DebugMethod(viewer, "GetEffectiveAlpha")
        .. " children=" .. DebugMethod(viewer, "GetNumChildren"))
    local pool = viewer.itemFramePool
    if not pool or not pool.EnumerateActive then
        UI:Print("  itemFramePool: unavailable")
        return
    end
    local count = 0
    for item in pool:EnumerateActive() do
        count = count + 1
        local ok = pcall(DumpCDMItem, item, count)
        if not ok then
            UI:Print("  #" .. count .. ": frame read failed")
        end
    end
    UI:Print("  Enumerated active pool frames: " .. count)
end

local function DumpCDM()
    local enabled = C_CVar
        and UI:SafeCall(C_CVar.GetCVarBool, "cooldownViewerEnabled")
    UI:Print("CDM enabled=" .. DebugValue(enabled)
        .. " combat=" .. DebugValue(inCombat))
    local _, status = ReadCDM()
    UI:Print("Battle Shout CDM: " .. status)
    for _, name in ipairs(VIEWERS) do
        local ok = pcall(DumpCDMViewer, name)
        if not ok then UI:Print(name .. ": viewer read failed") end
    end
end

RefreshAura = function(trigger)
    cdmActive = nil
    cdmRead = "not checked"
    if known then
        local expiry, result = ReadBattleShout()
        auraRead = result
        if expiry ~= nil then
            expires = expiry
            expirySource = inCombat and "live combat aura"
                or "last out-of-combat aura"
            -- Observe the tracked frame even when direct data wins.
            if inCombat then
                local _, status = ReadCDM()
                cdmRead = status
            end
        elseif inCombat then
            local active, status, cdmExpiry = ReadCDM()
            cdmRead = status
            -- A cast event can precede Blizzard's aura refresh.
            if active == false and GetTime() < castGraceUntil then
                active = nil
                cdmRead = "unknown (post-cast grace)"
            end
            cdmActive = active
            if active == false then
                expires = 0
                expirySource = "last CDM missing"
            elseif active == true and cdmExpiry then
                expires = cdmExpiry
                expirySource = "last CDM aura expiry"
            elseif active == true and expires and expires <= GetTime() then
                -- A live positive reading supersedes an expired guess.
                expires = nil
                expirySource = "CDM present; expiry unknown"
            end
        end
    else
        auraRead = "not checked (spell not known)"
    end
    UpdateDisplay(trigger)
end

-- UNIT_AURA can arrive before Blizzard has refreshed its viewer pools.
-- Coalesce a delayed second read without adding permanent polling.
local function QueueCDMRead()
    if deferredRead or not inCombat or not known then return end
    deferredRead = true
    C_Timer.After(0.15, function()
        deferredRead = false
        if inCombat then RefreshAura("deferred CDM read") end
    end)
end

local function RefreshPlayer()
    RefreshKnownSpell()
    local fighting = UI:SafeCall(UnitAffectingCombat, "player")
    if Readable(fighting, "boolean") then inCombat = fighting end
    RefreshAura("player refresh")
end

-- Only advise on configuration. Do not call Blizzard's settings
-- provider, change CVars, or invoke its layout/refresh methods.
local function CheckTrackedShout()
    if not C_CooldownViewer
        or not C_CooldownViewer.GetCooldownViewerCooldownInfo then
        return nil
    end
    local complete = true
    for _, name in ipairs(VIEWERS) do
        local viewer = _G[name]
        local pool = viewer and viewer.itemFramePool
        if not pool or not pool.EnumerateActive then
            complete = false
        else
            for item in pool:EnumerateActive() do
                if IsShoutFrame(item) then return true end
                if not UI:CanAccessValue(item.cooldownID) then
                    complete = false
                end
            end
        end
    end
    if complete then return false end
    return nil
end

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

    local ok, tracked = pcall(CheckTrackedShout)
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
        UI:RunOutOfCombat("auras:cdm-setup-check", CheckCDMSetup)
    end)
end

UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    RefreshPlayer()
    worldEntered = true
    QueueSetupCheck()
end)
UI:RegisterEvent("ADDON_LOADED", function(_, addon)
    if addon == "Blizzard_CooldownViewer" then
        if inCombat then QueueCDMRead() end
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
UI:RegisterEvent("SPELLS_CHANGED", function()
    RefreshPlayer()
    QueueSetupCheck()
end)
UI:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    lastDebug = nil
    cdmSeen = {}
    RefreshAura("combat start")
    QueueCDMRead()
end)
UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    RefreshAura("combat end")
end)
UI:RegisterEvent("UNIT_AURA", function(_, unit)
    if Readable(unit, "string") and unit == "player" then
        RefreshAura("UNIT_AURA")
        QueueCDMRead()
    end
end)
UI:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if not Readable(unit, "string") or unit ~= "player"
        or not Readable(spellID, "number") or not rankSet[spellID] then
        return
    end

    -- Forever may conceal newly applied auras in combat. Use the actual
    -- successful self cast and last observed own duration (180s default).
    known = true
    expires = GetTime() + ownDuration
    castGraceUntil = GetTime() + 0.3
    cdmActive = nil
    cdmRead = "not checked (awaiting viewer refresh)"
    expirySource = "successful own cast estimate"
    auraRead = "unknown (awaiting aura read)"
    UpdateDisplay("Battle Shout cast")
    C_Timer.After(0, function() RefreshAura("post-cast aura read") end)
    QueueCDMRead()
end)
UI:RegisterEvent("PLAYER_DEAD", function()
    expires = 0
    cdmActive = nil
    cdmRead = "not checked (death)"
    expirySource = "death"
    auraRead = "not checked (death)"
    UpdateDisplay("death")
end)
UI:RegisterEvent("PLAYER_ALIVE", RefreshPlayer)
UI:RegisterEvent("PLAYER_UNGHOST", RefreshPlayer)

-- Session-only switch, so testing can be silenced without a reload.
UI:RegisterCommand("auras", "debug", function()
    debugEnabled = not debugEnabled
    lastDebug = nil
    UI:Print("Battle Shout debug " .. (debugEnabled and "ON" or "OFF"))
    if debugEnabled then RefreshAura("debug enabled") end
end, "toggle Battle Shout diagnostics")

UI:RegisterCommand("auras", "cdm", DumpCDM,
    "dump tracked CDM buff frames")

RefreshPlayer()
