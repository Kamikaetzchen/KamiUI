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

local function UpdateDisplay()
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

    -- One scheduled expiry, not a periodic aura scan or OnUpdate.
    if eligible and expires and expires > now and expires < math.huge then
        timer = C_Timer.NewTimer(expires - now, function()
            timer = nil
            UpdateDisplay()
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
    if not C_UnitAuras then return nil end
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
            if expiry ~= nil then return expiry end
        end
    end

    if not canConfirmMissing or not C_UnitAuras.GetAuraDataByIndex then
        return nil
    end

    -- Distinguish an empty scan from API errors or secret values.
    for index = 1, 255 do
        local ok, aura = pcall(
            C_UnitAuras.GetAuraDataByIndex, "player", index, "HELPFUL"
        )
        if not ok or not UI:CanAccessValue(aura) then return nil end
        if aura == nil then return 0 end
        if not ReadableTable(aura) then return nil end
        local id = aura.spellId
        if not Readable(id, "number") then return nil end
        if rankSet[id] then return ReadExpiry(aura) end
    end
    return nil
end

local function RefreshAura()
    if known then
        local expiry = ReadBattleShout()
        -- Secret data is unknown, not evidence that the buff is missing.
        if expiry ~= nil then expires = expiry end
    end
    UpdateDisplay()
end

local function RefreshPlayer()
    RefreshKnownSpell()
    local fighting = UI:SafeCall(UnitAffectingCombat, "player")
    if Readable(fighting, "boolean") then inCombat = fighting end
    RefreshAura()
end

UI:RegisterEvent("PLAYER_ENTERING_WORLD", RefreshPlayer)
UI:RegisterEvent("SPELLS_CHANGED", RefreshPlayer)
UI:RegisterEvent("PLAYER_REGEN_DISABLED", function()
    inCombat = true
    RefreshAura()
end)
UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    inCombat = false
    RefreshAura()
end)
UI:RegisterEvent("UNIT_AURA", function(_, unit)
    if Readable(unit, "string") and unit == "player" then RefreshAura() end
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
    UpdateDisplay()
    C_Timer.After(0, RefreshAura)
end)
UI:RegisterEvent("PLAYER_DEAD", function()
    expires = 0
    UpdateDisplay()
end)
UI:RegisterEvent("PLAYER_ALIVE", RefreshPlayer)
UI:RegisterEvent("PLAYER_UNGHOST", RefreshPlayer)

RefreshPlayer()
