local UI = KamiUI
local Components = UI.Components
local Palette = UI.Palette

-- This is a display-only reminder, never a secure action or aura button.
local _, classFile = UnitClass("player")
if not UI:CanAccessValue(classFile) or classFile ~= "WARRIOR" then
    return
end

local SIZE = 64
local X, Y = 300, 0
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

-- Temporary diagnostics: enabled by default for in-game testing.
local debugEnabled = true
local lastDebug
local auraRead = "not checked"
local expirySource = "none"

local function DebugState(eligible, missing, now, trigger)
    if not debugEnabled or not inCombat then return end

    local state = not eligible and "inactive"
        or missing and "SHOW (missing)"
        or expires ~= nil and "HIDE (active)"
        or "HIDE (unknown)"
    local source = expirySource
    if trigger == "expiry timer" then
        source = "cached expiry timer (" .. expirySource .. ")"
    elseif auraRead:sub(1, 7) == "unknown" and expires ~= nil then
        source = "cached (" .. expirySource .. ")"
    end

    -- Do not include remaining seconds or the event in the dedup key.
    local message = state .. " | Aura: " .. auraRead
        .. " | Source: " .. source
    if message == lastDebug then return end
    lastDebug = message

    local remaining = expires and expires > now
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
    reminder:SetPoint("CENTER", UIParent, "CENTER", X, Y)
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
    local missing = expires ~= nil and expires <= now

    if eligible and missing then
        frame = frame or CreateReminder()
        frame:Show()
    elseif frame then
        frame:Hide()
    end

    DebugState(eligible, missing, now, trigger or "refresh")

    -- One scheduled expiry, not a periodic aura scan or OnUpdate.
    if eligible and expires and expires > now and expires < math.huge then
        timer = C_Timer.NewTimer(expires - now, function()
            timer = nil
            -- The timer is not a new aura API observation.
            auraRead = "unknown (not rechecked at expiry)"
            UpdateDisplay("expiry timer")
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

local function RefreshAura(trigger)
    if known then
        local expiry, result = ReadBattleShout()
        auraRead = result
        -- Secret data is unknown, not evidence that the buff is missing.
        if expiry ~= nil then
            expires = expiry
            expirySource = inCombat and "live combat aura"
                or "last out-of-combat aura"
        end
    else
        auraRead = "not checked (spell not known)"
    end
    UpdateDisplay(trigger)
end

local function RefreshPlayer()
    RefreshKnownSpell()
    local fighting = UI:SafeCall(UnitAffectingCombat, "player")
    if Readable(fighting, "boolean") then inCombat = fighting end
    RefreshAura("player refresh")
end

UI:RegisterEvent("PLAYER_ENTERING_WORLD", RefreshPlayer)
UI:RegisterEvent("SPELLS_CHANGED", RefreshPlayer)
UI:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    lastDebug = nil
    RefreshAura("combat start")
end)
UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    RefreshAura("combat end")
end)
UI:RegisterEvent("UNIT_AURA", function(_, unit)
    if Readable(unit, "string") and unit == "player" then
        RefreshAura("UNIT_AURA")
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
    expirySource = "successful own cast estimate"
    auraRead = "unknown (awaiting aura read)"
    UpdateDisplay("Battle Shout cast")
    C_Timer.After(0, function() RefreshAura("post-cast aura read") end)
end)
UI:RegisterEvent("PLAYER_DEAD", function()
    expires = 0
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

RefreshPlayer()
