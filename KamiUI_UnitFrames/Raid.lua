local UI = KamiUI
local UF = UI:GetModule("UnitFrames")

local Layout = UI.Layout.UnitFrames.Raid

local frames = {}
local framesByUnit = {}
local layoutPending = false

local blockWidth =
    Layout.GROUP_COUNT * Layout.FRAME_WIDTH
    + (Layout.GROUP_COUNT - 1) * Layout.GROUP_SPACING
local blockHeight =
    Layout.GROUP_SIZE * Layout.FRAME_HEIGHT
    + (Layout.GROUP_SIZE - 1) * Layout.MEMBER_SPACING

local anchor = CreateFrame("Frame", "KamiUIRaidFrameAnchor", UIParent)
anchor:SetSize(blockWidth, blockHeight)

local partyAnchor = UF.partyFrames
    and UF.partyFrames[1]
    and UF.partyFrames[1].main

if partyAnchor then
    anchor:SetPoint(
        "BOTTOMLEFT",
        partyAnchor,
        "TOPLEFT",
        Layout.LEFT_OFFSET,
        Layout.PARTY_GAP
    )
else
    anchor:SetPoint("BOTTOMLEFT", UIParent, "LEFT", Layout.LEFT_OFFSET, 190)
end

local function CreateAuraSlot(parent)
    local slot = CreateFrame("Frame", nil, parent)
    slot:SetSize(Layout.AURA_SIZE, Layout.AURA_SIZE)
    slot:SetFrameLevel(parent:GetFrameLevel() + 10)
    slot:EnableMouse(false)

    local border = slot:CreateTexture(nil, "BACKGROUND")
    border:SetAllPoints()
    border:SetColorTexture(0, 0, 0, 1)

    local icon = slot:CreateTexture(nil, "OVERLAY")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    slot.icon = icon
    slot:Hide()

    return slot
end

local function CreateAuraSlots(frame)
    frame.raidBuffs = {}
    frame.raidDebuffs = {}

    for index = 1, Layout.MAX_BUFFS do
        local slot = CreateAuraSlot(frame.health)
        slot:SetPoint(
            "TOPLEFT",
            frame.health,
            "TOPLEFT",
            (index - 1) * Layout.AURA_SIZE,
            0
        )
        frame.raidBuffs[index] = slot
    end

    for index = 1, Layout.MAX_DEBUFFS do
        local slot = CreateAuraSlot(frame.health)
        slot:SetPoint(
            "TOPRIGHT",
            frame.health,
            "TOPRIGHT",
            -(index - 1) * Layout.AURA_SIZE,
            0
        )
        frame.raidDebuffs[index] = slot
    end
end

local function ClearAuraSlots(slots)
    for _, slot in ipairs(slots) do
        slot.icon:SetTexture(nil)
        slot:Hide()
    end
end

local function IsPlayerAura(auraData)
    local sourceUnit = auraData and auraData.sourceUnit

    if not UI:CanAccessValue(sourceUnit)
        or type(sourceUnit) ~= "string" then
        return false
    end

    if sourceUnit == "player" then
        return true
    end

    if not UnitIsUnit then
        return false
    end

    local isPlayer = UI:SafeCall(UnitIsUnit, sourceUnit, "player")

    return UI:CanAccessValue(isPlayer) and isPlayer or false
end

local function CanReadRaidAuras()
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
        local restricted = UI:SafeCall(C_Secrets.ShouldAurasBeSecret)
        return UI:CanAccessValue(restricted) and restricted == false
    end
    return true
end

local function FillAuraSlots(frame, slots, filter, playerOnly)
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then
        return
    end

    local shown = 0

    -- Do not use AuraUtil.ForEachAura: GetAuraSlots throws when the
    -- client's aura access is restricted. Guard the individual reads
    -- as well, since some auras can be restricted independently.
    for index = 1, 40 do
        local auraData = UI:SafeCall(
            C_UnitAuras.GetAuraDataByIndex, frame.unit, index, filter
        )
        if not UI:CanAccessValue(auraData)
            or type(auraData) ~= "table" then
            break
        end

        local icon = auraData.icon
        if UI:CanAccessValue(icon) and icon
            and (not playerOnly or IsPlayerAura(auraData)) then
            shown = shown + 1
            local slot = slots[shown]
            slot.icon:SetTexture(icon)
            slot:Show()
            if shown >= #slots then break end
        end
    end
end

local function UpdateAuras(frame)
    ClearAuraSlots(frame.raidBuffs)
    ClearAuraSlots(frame.raidDebuffs)

    local exists = UnitExists(frame.unit)
    if not UI:CanAccessValue(exists) or not exists
        or not CanReadRaidAuras() then
        return
    end

    FillAuraSlots(frame, frame.raidBuffs, "HELPFUL", true)
    FillAuraSlots(frame, frame.raidDebuffs, "HARMFUL", false)
end

local function CreateRaidMember(index)
    local unit = "raid" .. index

    local frame = UF:CreateRaidFrame({
        name = "KamiUIRaid" .. index .. "Frame",
        unit = unit,
        width = Layout.FRAME_WIDTH,
        height = Layout.FRAME_HEIGHT,
        healthHeight = Layout.HEALTH_HEIGHT,
        powerHeight = Layout.POWER_HEIGHT,
        features = {
            indicators = true,
            healPrediction = true,
            range = true,
        },
    })

    CreateAuraSlots(frame)

    frames[index] = frame
    framesByUnit[unit] = frame

    return frame
end

for index = 1, Layout.GROUP_COUNT * Layout.GROUP_SIZE do
    CreateRaidMember(index)
end

local function GetLayoutPosition(index, groupCounts)
    local subgroup

    if GetRaidRosterInfo then
        subgroup = select(3, GetRaidRosterInfo(index))
    end

    if subgroup
        and UI:CanAccessValue(subgroup)
        and subgroup >= 1
        and subgroup <= Layout.GROUP_COUNT
    then
        groupCounts[subgroup] = (groupCounts[subgroup] or 0) + 1

        return subgroup, groupCounts[subgroup]
    end

    return math.floor((index - 1) / Layout.GROUP_SIZE) + 1,
        ((index - 1) % Layout.GROUP_SIZE) + 1
end

local function PositionRaidMember(frame, parent, group, slot)
    local x = (group - 1) * (Layout.FRAME_WIDTH + Layout.GROUP_SPACING)
    local y = -(slot - 1) * (Layout.FRAME_HEIGHT + Layout.MEMBER_SPACING)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    frame.raidGroup = group
    frame.raidSlot = slot
end

local function LayoutFrames()
    if InCombatLockdown and InCombatLockdown() then
        layoutPending = true
        return
    end

    layoutPending = false

    local groupCounts = {}

    for index, frame in ipairs(frames) do
        local group, slot = GetLayoutPosition(index, groupCounts)
        PositionRaidMember(frame, anchor, group, slot)
    end
end

local function UpdateAll()
    for _, frame in ipairs(frames) do
        UF:UpdateUnitFrame(frame)
        UpdateAuras(frame)
    end
end

LayoutFrames()
UpdateAll()

UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(0, function()
        LayoutFrames()
        UpdateAll()
    end)
end)

UI:RegisterEvent("GROUP_ROSTER_UPDATE", function()
    LayoutFrames()
    UpdateAll()
end)

local function RefreshAllAuras()
    for _, frame in ipairs(frames) do
        UpdateAuras(frame)
    end
end

UI:RegisterEvent("PLAYER_REGEN_DISABLED", RefreshAllAuras)
UI:RegisterEvent("ENCOUNTER_START", RefreshAllAuras)
UI:RegisterEvent("ENCOUNTER_END", RefreshAllAuras)

UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    if layoutPending then
        LayoutFrames()
        UpdateAll()
    else
        RefreshAllAuras()
    end
end)

UI:RegisterEvent("UNIT_AURA", function(_, unit)
    local frame = unit and framesByUnit[unit]

    if frame then
        UpdateAuras(frame)
    end
end)

UF.raidFrames = frames
UF.raidFrameAnchor = anchor

-- Visual-only fixtures. Never register fake units or hide real raid frames.
local previewAnchor
local previewFrames = {}
local previewCount = 0

local PREVIEW_MEMBERS = {
    { name = "Ironwall", class = "WARRIOR", role = "TANK",
        leader = true, master = true, marker = 6, power = 60 },
    { name = "Moonleaf", class = "DRUID", role = "HEALER",
        health = 0.62, incoming = 1250, buffs = 2 },
    { name = "Nightblade", class = "ROGUE", role = "DAMAGER",
        dead = true, health = 0 },
    { name = "Lightbringer", class = "PALADIN", role = "HEALER",
        dead = true, resurrect = true, health = 0 },
    { name = "Stormcaller", class = "SHAMAN", role = "DAMAGER",
        offline = true, health = 0.7 },
    { name = "Frostweaver", class = "MAGE", role = "DAMAGER",
        assistant = true, health = 0.48, absorbs = 900, debuffs = 2 },
    { name = "Wildshot", class = "HUNTER", role = "DAMAGER",
        summon = "pending", range = false },
    { name = "Soulbinder", class = "WARLOCK", role = "DAMAGER",
        summon = "accepted", buffs = 1 },
    { name = "Dawnpriest", class = "PRIEST", role = "HEALER",
        summon = "declined", health = 0.22, debuffs = 3 },
    { name = "Shieldbearer", class = "WARRIOR", role = "TANK",
        ready = "ready", health = 0.82, incoming = 450 },
    { name = "Swiftstep", class = "ROGUE", role = "DAMAGER",
        ready = "notready", marker = 8, buffs = 3 },
    { name = "Starfall", class = "DRUID", role = "DAMAGER",
        ready = "waiting", health = 0.34, incoming = 1800,
        absorbs = 400, buffs = 3, debuffs = 3, range = false },
    { name = "Silentwatch", class = "HUNTER", role = "DAMAGER",
        health = 1, power = 100 },
}

local PREVIEW_BUFFS = {
    "Interface\\Icons\\Spell_Nature_Rejuvenation",
    "Interface\\Icons\\Spell_Holy_Renew",
    "Interface\\Icons\\Spell_Nature_Regenerate",
}
local PREVIEW_DEBUFFS = {
    "Interface\\Icons\\Spell_Shadow_CurseOfTounges",
    "Interface\\Icons\\Ability_Creature_Poison_02",
    "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
}

local function RenderPreviewAuras(slots, textures, count)
    ClearAuraSlots(slots)
    for i = 1, math.min(count or 0, #slots, #textures) do
        slots[i].icon:SetTexture(textures[i])
        slots[i]:Show()
    end
end

local function RenderPreviewMember(frame, index)
    local source = PREVIEW_MEMBERS[(index - 1) % #PREVIEW_MEMBERS + 1]
    local sample = {}
    for key, value in pairs(source) do sample[key] = value end

    if index > #PREVIEW_MEMBERS then
        sample.leader, sample.master = nil, nil
    end
    sample.maximum = sample.role == "TANK" and 8800 or 5200
    local current = math.floor(sample.maximum * (sample.health or 1))
    local color = UI.Palette:GetClassColor(sample.class) or { 0.2, 0.8, 0.2 }
    frame.health:SetStatusBarColor(UF:DarkenColor(
        color.r or color[1], color.g or color[2], color.b or color[3]
    ))
    frame.health:SetMinMaxValues(0, sample.maximum)
    frame.health:SetValue(current)
    frame.healthText:SetText(current < sample.maximum
        and tostring(current - sample.maximum) or "")

    local powerType = sample.class == "WARRIOR" and "RAGE"
        or sample.class == "ROGUE" and "ENERGY" or "MANA"
    frame.power:SetMinMaxValues(0, 100)
    frame.power:SetValue(sample.dead and 0
        or sample.power or (35 + index * 13 % 65))
    frame.power:SetStatusBarColor(UI.Palette:GetReadablePowerColor(
        powerType, UF.powerColorMultiplier
    ))
    frame.nameText:SetText(sample.name)
    UF:UpdateNameFontForText(frame.nameText, sample.name)
    frame:SetAlpha(sample.range == false
        and UI.Styles.State.outOfRangeAlpha or 1)

    RenderPreviewAuras(frame.raidBuffs, PREVIEW_BUFFS, sample.buffs)
    RenderPreviewAuras(frame.raidDebuffs, PREVIEW_DEBUFFS, sample.debuffs)
    UF:RenderRaidPreviewIndicators(frame, sample)
end

local function HideRaidPreview()
    previewCount = 0
    if previewAnchor then previewAnchor:Hide() end
end

local function ShowRaidPreview(count)
    if not previewAnchor then
        previewAnchor = CreateFrame("Frame", nil, UIParent)
        previewAnchor:SetSize(blockWidth, blockHeight)
        previewAnchor:SetPoint("TOPLEFT", anchor, "TOPLEFT")
        previewAnchor:EnableMouse(false)
        local label = previewAnchor:CreateFontString(
            nil, "OVERLAY", "GameFontNormalSmall"
        )
        label:SetPoint("BOTTOMLEFT", previewAnchor, "TOPLEFT", 0, 3)
        label:SetText("Raid Preview")
        previewAnchor:Hide()
    end

    for index = 1, count do
        local frame = previewFrames[index]
        if not frame then
            frame = UF:CreateRaidFrame({
                parent = previewAnchor, preview = true,
            })
            CreateAuraSlots(frame)
            previewFrames[index] = frame
        end
        local group = math.floor((index - 1) / Layout.GROUP_SIZE) + 1
        local slot = (index - 1) % Layout.GROUP_SIZE + 1
        PositionRaidMember(frame, previewAnchor, group, slot)
        RenderPreviewMember(frame, index)
        frame:Show()
    end
    for index = count + 1, #previewFrames do
        previewFrames[index]:Hide()
    end
    previewCount = count
    previewAnchor:Show()
end

UI:RegisterCommand("raid", "test", function(argument)
    local maximum = Layout.GROUP_COUNT * Layout.GROUP_SIZE
    if argument == "off" or argument == "0"
        or (not argument and previewCount > 0) then
        HideRaidPreview()
        UI:Print("Raid preview hidden.")
        return
    end

    local count = maximum
    if argument then count = tonumber(argument) end
    if not count or count < 1 or count > maximum
        or count ~= math.floor(count) then
        UI:Print("Usage: /kami raid test [1-" .. maximum .. "|off]")
        return
    end

    if previewCount == count then
        HideRaidPreview()
        UI:Print("Raid preview hidden.")
        return
    end
    if IsInRaid and IsInRaid() then
        UI:Print("Leave the real raid before showing preview frames.")
        return
    end

    ShowRaidPreview(count)
    UI:Print("Raid preview: " .. count .. " players.")
end, "Toggle raid preview (1-40, off)")

UI:RegisterEvent("GROUP_ROSTER_UPDATE", function()
    if previewCount > 0 and IsInRaid and IsInRaid() then
        HideRaidPreview()
    end
end)
