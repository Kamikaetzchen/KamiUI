local UI = KamiUI
local Styles = UI.Styles
local UF = UI:GetModule("UnitFrames")

local Layout = UI.Layout.UnitFrames.Auras
local containers = {}
local pendingBounce = {}

local DISPEL_TYPES = {
    "Curse",
    "Disease",
    "Magic",
    "Poison",
}

local function BuildDispelColorMap(defaultColor)
    local source = DebuffTypeColor or {
        Magic = { r = 0.20, g = 0.60, b = 1.00 },
        Disease = { r = 0.60, g = 0.40, b = 0.00 },
        Poison = { r = 0.00, g = 0.60, b = 0.00 },
        Curse = { r = 0.60, g = 0.00, b = 1.00 },
    }

    local map = {}

    for _, dispelType in ipairs(DISPEL_TYPES) do
        local color = source[dispelType]

        if color then
            map[dispelType] = CreateColor(
                color.r, color.g, color.b, 1
            )
        end
    end

    map.Bleed = CreateColor(0.80, 0.20, 0.20, 1)
    map.None = CreateColor(
        defaultColor[1],
        defaultColor[2],
        defaultColor[3],
        1
    )

    return map
end

local BUFF_BORDER_COLORS = BuildDispelColorMap({ 0, 0, 0 })
local DEBUFF_BORDER_COLORS = BuildDispelColorMap({ 0.80, 0.20, 0.20 })
-- Native dispel coloring can replace the texture alpha. Keep the
-- palette opaque and apply the tint opacity to an ordinary parent.
local DISPEL_ALPHA = 0.38

local function CreateDispelBorder(button, colorMap, thickness)
    local edges = Styles:CreateBorder(button, {
        color = { 1, 1, 1, 1 },
        size = thickness,
    })

    for _, edge in ipairs(edges) do
        if thickness then
            -- Preserve fractional raid icon borders where supported.
            if edge.SetSnapToPixelGrid then
                edge:SetSnapToPixelGrid(false)
            end
            if edge.SetTexelSnappingBias then
                edge:SetTexelSnappingBias(0)
            end
        end
        button:AddDispelTypeTexture(edge, {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            showWhenHelpful = true,
            showWhenHarmful = true,
            showWithoutDispelType = true,
            customDispelColorMap = colorMap,
        })
    end
end

local function InitializeAuraButton(button, size, harmful, compact)
    button:SetSize(size, size)
    button:EnableMouse(not compact)

    local inset = compact and UI.Layout.UnitFrames.Raid.AURA_BORDER_SIZE
        or 1
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    if compact then
        if icon.SetSnapToPixelGrid then icon:SetSnapToPixelGrid(false) end
        if icon.SetTexelSnappingBias then icon:SetTexelSnappingBias(0) end
    end
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    if compact then
        CreateDispelBorder(
            button, harmful and DEBUFF_BORDER_COLORS or BUFF_BORDER_COLORS,
            inset
        )
        button:SetIcon(icon)
        button:SetMouseMotionEnabled(false)
        button:SetHideTooltipInCombat(true)
        return
    end

    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(button:GetFrameLevel() + 2)
    overlay:EnableMouse(false)

    local duration = overlay:CreateFontString(nil, "OVERLAY")
    duration:SetPoint("BOTTOM", button, "BOTTOM", 0, 1)
    duration:SetJustifyH("CENTER")
    duration:SetTextColor(1, 1, 1)
    duration:SetShadowColor(0, 0, 0, 1)
    duration:SetShadowOffset(1, -1)

    local stacks = overlay:CreateFontString(nil, "OVERLAY")
    stacks:SetPoint("TOPRIGHT", button, "TOPRIGHT", -2, -1)
    stacks:SetJustifyH("RIGHT")
    stacks:SetTextColor(1, 1, 1)
    stacks:SetShadowColor(0, 0, 0, 1)
    stacks:SetShadowOffset(1, -1)

    local fontPath = GameFontNormalSmall:GetFont()
    local fontSize = math.max(5, math.min(8, math.floor(size * 0.32)))

    duration:SetFont(fontPath, fontSize, "OUTLINE")
    stacks:SetFont(fontPath, fontSize, "OUTLINE")

    CreateDispelBorder(
        button,
        harmful and DEBUFF_BORDER_COLORS or BUFF_BORDER_COLORS
    )

    button:SetIcon(icon)
    button:SetDurationText(duration)
    button:SetApplicationCount(stacks)
    button:SetTooltipAnchorPoint("ANCHOR_RIGHT")
    button:SetMouseMotionEnabled(true)
    button:SetHideTooltipInCombat(false)
end

local function AddAuraGroup(
    container,
    key,
    filter,
    maxCount,
    size,
    index,
    forceNewLine,
    harmful,
    sortDirection,
    compact
)
    local spacing = compact and 0 or Layout.AURA_SPACING
    container:AddAuraGroup(key, filter, {
        maxFrameCount = maxCount,
        sortMethod = AuraContainerSortMethod.Expiration,
        sortDirection = sortDirection or AuraContainerSortDirection.Reverse,
        initializeFrame = function(button)
            InitializeAuraButton(button, size, harmful, compact)
        end,
        layout = {
            elementWidth = size,
            elementHeight = size,
            elementSpacing = spacing,
            lineSpacing = spacing,
            groupSpacing = spacing,
            groupLineSpacing = spacing,
            forceNewLine = forceNewLine,
            layoutIndex = index,
        },
    })
end

local function CreateAuraContainer(
    parent,
    unit,
    buffCount,
    debuffCount,
    rows,
    growUp,
    aurasPerRow
)
    local width = parent:GetWidth()
    aurasPerRow = aurasPerRow or Layout.DEFAULT_AURAS_PER_ROW

    local size = (width - (aurasPerRow - 1) * Layout.AURA_SPACING)
        / aurasPerRow
    local height = size * rows + (rows - 1) * Layout.AURA_SPACING

    local container = CreateFrame(
        "AuraContainer",
        nil,
        parent,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )

    container:SetSize(width, height)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint(growUp and "BOTTOMLEFT" or "TOPLEFT")
    container:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection.Right,
        growUp and AnchorUtil.FlowDirection.Up or AnchorUtil.FlowDirection.Down
    )
    container:SetFlowLayoutMaximumLineSize(width)

    AddAuraGroup(
        container,
        "buffs",
        "HELPFUL",
        buffCount,
        size,
        1,
        false,
        false,
        -- On Forever, Reverse can push our HoTs behind other buffs.
        -- Normal prioritizes player-applied auras within the slot limit.
        AuraContainerSortDirection.Normal
    )
    AddAuraGroup(
        container,
        "debuffs",
        "HARMFUL",
        debuffCount,
        size,
        2,
        true,
        true,
        -- Expiration/Normal puts the player's auras first on Forever;
        -- Reverse currently pushes them behind other players' debuffs.
        unit == "target" and AuraContainerSortDirection.Normal or nil
    )

    if growUp then
        container:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", 0, 1)
    else
        container:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -1)
    end

    container:SetEnabled(true)
    container:SetUnit(unit)
    container:UpdateAllAuras()

    container.unit = unit
    containers[#containers + 1] = container

    return container
end

local function RebindContainer(container)
    -- SetUnit() is a no-op when the token string is unchanged. Dynamic chains
    -- such as targettargettarget can therefore keep the previous resolved
    -- unit. Clear the cached token first so SetUnit() actually re-registers.
    if container.SetUnit and container.unit then
        -- SetUnit() only refreshes when the token string changes. Bounce
        -- through an inert token so dynamic chains are resolved again.
        container:SetUnit("none")
        container:SetUnit(container.unit)
    end
end

local function BounceContainer(container)
    if container.KamiDispelFrame then
        UF:UpdateDispelFriendliness(container.KamiDispelFrame)
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingBounce[container] = true
        container:UpdateAllAuras()
        return
    end

    pendingBounce[container] = nil
    RebindContainer(container)
    container:Hide()
    container:Show()
    container:UpdateAllAuras()
end

local function RefreshAuras(unit)
    for _, container in ipairs(containers) do
        if not unit or container.unit == unit then
            BounceContainer(container)
        end
    end
end

local function CreatePartyBuffContainer(parent, unit)
    local size = (parent:GetWidth() - 9 * Layout.AURA_SPACING) / 10

    local container = CreateFrame(
        "AuraContainer",
        nil,
        parent,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )

    container:SetSize(parent:GetWidth(), size)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint("TOPLEFT")
    container:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection.Right,
        AnchorUtil.FlowDirection.Down
    )
    container:SetFlowLayoutMaximumLineSize(parent:GetWidth())

    AddAuraGroup(
        container,
        "buffs",
        "HELPFUL",
        10,
        size,
        1,
        false,
        false,
        AuraContainerSortDirection.Normal
    )

    container:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -1)
    container:SetEnabled(true)
    container:SetUnit(unit)
    container:UpdateAllAuras()

    container.unit = unit
    containers[#containers + 1] = container

    return container
end

local function CreatePartyDebuffContainer(parent, unit)
    local size = 25
    local width = size * 5 + Layout.AURA_SPACING * 4

    local container = CreateFrame(
        "AuraContainer",
        nil,
        parent,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )

    container:SetSize(width, size)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint("LEFT")
    container:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection.Right,
        AnchorUtil.FlowDirection.Down
    )
    container:SetFlowLayoutMaximumLineSize(width)

    AddAuraGroup(
        container,
        "debuffs",
        "HARMFUL",
        5,
        size,
        1,
        false,
        true
    )

    container:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", 2, 0)
    container:SetEnabled(true)
    container:SetUnit(unit)
    container:UpdateAllAuras()

    container.unit = unit
    containers[#containers + 1] = container

    return container
end

-- Native filtering and aura updates remain in the client's container.
-- The two compact groups grow inward from opposite health-bar corners.
local function CreateRaidAuraContainer(frame, harmful)
    local raidLayout = UI.Layout.UnitFrames.Raid
    local size = raidLayout.AURA_SIZE
    local count = harmful and raidLayout.MAX_DEBUFFS or raidLayout.MAX_BUFFS
    local width = size * count
    local parent = frame.health
    local point = harmful and "TOPRIGHT" or "TOPLEFT"
    local container = CreateFrame(
        "AuraContainer",
        nil,
        parent,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )
    container:SetSize(width, size)
    container:SetPoint(point, parent, point, 0, 0)
    container:SetFrameLevel(parent:GetFrameLevel() + 10)
    container:EnableMouse(false)
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint(point)
    container:SetFlowLayoutGrowthDirection(
        harmful and AnchorUtil.FlowDirection.Left
            or AnchorUtil.FlowDirection.Right,
        AnchorUtil.FlowDirection.Down
    )
    container:SetFlowLayoutMaximumLineSize(width)
    AddAuraGroup(
        container,
        harmful and "debuffs" or "buffs",
        harmful and "HARMFUL|RAID" or "HELPFUL|RAID",
        count, size, 1, false, harmful,
        AuraContainerSortDirection.Normal,
        true
    )
    container:SetEnabled(true)
    container:SetUnit(frame.unit)
    container:UpdateAllAuras()
    container.unit = frame.unit
    container.KamiRaidAura = true
    containers[#containers + 1] = container
    return container
end

local function PositionDispelOverlay(overlay, frame)
    local border = Styles.Metrics.borderSize
    local width = frame:GetWidth() - 2 * border
    local height = frame:GetHeight() - 2 * border
    local level = frame.health:GetFrameLevel()

    -- Health-only secondary frames do not have a content wrapper.
    overlay:SetSize(width, height)
    overlay:SetPoint("TOPLEFT", frame.content or frame.health, "TOPLEFT")
    for _, key in ipairs({ "power", "portrait", "cast", "druidMana" }) do
        if frame[key] then
            level = math.max(level, frame[key]:GetFrameLevel())
        end
    end
    overlay:SetFrameLevel(level + 5)
    overlay:EnableMouse(false)
    return width, height
end

-- Gate the wrapper's opacity, never the native aura button or texture.
-- Secret reaction booleans go straight to an alpha sink; unknown states
-- stay untinted.
function UF:UpdateDispelFriendliness(frame)
    local overlay = frame.dispelFriendliness
    if not overlay then return end

    local assist = UI:SafeCall(UnitCanAssist, "player", frame.unit)
    if UI:CanAccessValue(assist) then
        overlay:SetAlpha(assist == true and DISPEL_ALPHA or 0)
    elseif overlay.SetAlphaFromBoolean and pcall(
        overlay.SetAlphaFromBoolean, overlay, assist, DISPEL_ALPHA, 0
    ) then
        return
    else
        overlay:SetAlpha(0)
    end
end

-- A separate one-aura group owns its full-frame texture. Native aura
-- filtering, selection, color and visibility stay inside the container.
-- Never read a secret aura ID, color or button visibility from Lua.
local function CreateDispelContainer(frame, checkFriendly)
    -- All live units inherit the same opacity from a non-aura frame.
    -- The native color/visibility update cannot overwrite this alpha.
    local overlay = CreateFrame("Frame", nil, frame.content or frame)
    local width, height = PositionDispelOverlay(overlay, frame)
    overlay:SetAlpha(DISPEL_ALPHA)

    if checkFriendly then
        overlay:SetAlpha(0)
        frame.dispelFriendliness = overlay
        UF:UpdateDispelFriendliness(frame)
    end

    local container = CreateFrame(
        "AuraContainer",
        nil,
        overlay,
        "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
    )
    container:SetSize(width, height)
    container:SetPoint("TOPLEFT", overlay, "TOPLEFT")
    container:EnableMouse(false)
    container:SetFrameLevel(overlay:GetFrameLevel() + 1)
    if container.SetIgnoreParentAlpha then
        container:SetIgnoreParentAlpha(false)
    end
    container:SetFlowLayoutAxis(AnchorUtil.FlowLayoutAxis.Horizontal)
    container:SetFlowLayoutAnchorPoint("TOPLEFT")
    container:SetFlowLayoutGrowthDirection(
        AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Down
    )
    container:SetFlowLayoutMaximumLineSize(width)
    container:AddAuraGroup("dispel", "HARMFUL|RAID", {
        maxFrameCount = 1,
        sortMethod = AuraContainerSortMethod.Expiration,
        sortDirection = AuraContainerSortDirection.Normal,
        initializeFrame = function(button)
            button:SetSize(width, height)
            button:EnableMouse(false)
            button:SetMouseMotionEnabled(false)
            button:SetHideTooltipInCombat(true)
            if button.SetIgnoreParentAlpha then
                button:SetIgnoreParentAlpha(false)
            end

            local texture = button:CreateTexture(nil, "ARTWORK")
            texture:SetAllPoints()
            texture:SetColorTexture(1, 1, 1, 1)
            if texture.SetIgnoreParentAlpha then
                texture:SetIgnoreParentAlpha(false)
            end
            button:AddDispelTypeTexture(texture, {
                style = Enum.CustomAuraButtonDispelTypeTextureStyle
                    .PreserveAsset,
                showWhenHelpful = false,
                showWhenHarmful = true,
                showWithoutDispelType = false,
                customDispelColorMap = DEBUFF_BORDER_COLORS,
            })
        end,
        layout = {
            elementWidth = width,
            elementHeight = height,
            elementSpacing = 0,
            lineSpacing = 0,
            groupSpacing = 0,
            groupLineSpacing = 0,
            forceNewLine = false,
            layoutIndex = 1,
        },
    })
    container:SetEnabled(true)
    container:SetUnit(frame.unit)
    container:UpdateAllAuras()
    container.unit = frame.unit
    container.KamiRaidAura = frame.frameType == "raid"
    container.KamiDispelFrame = checkFriendly and frame or nil
    containers[#containers + 1] = container
    return container
end

-- Isolated preview: use the same tint and layer, but no real aura data.
function UF:RenderRaidPreviewDispel(frame, dispelType)
    if not frame.KamiRaidPreview then return end
    if not frame.previewDispel then
        local overlay = CreateFrame("Frame", nil, frame.content)
        PositionDispelOverlay(overlay, frame)
        overlay:SetAlpha(DISPEL_ALPHA)
        local texture = overlay:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        overlay.texture = texture
        frame.previewDispel = overlay
    end

    local overlay = frame.previewDispel
    local color = dispelType and DEBUFF_BORDER_COLORS[dispelType]
    if color then
        overlay.texture:SetColorTexture(color:GetRGBA())
        overlay:Show()
    else
        overlay:Hide()
    end
end

local function UpdatePartyDebuffAnchor(index)
    local group = UF.partyFrames and UF.partyFrames[index]

    if not group or not group.debuffs then
        return
    end

    -- Secure party/pet frames must not be reanchored during combat.
    if InCombatLockdown and InCombatLockdown() then
        return
    end

    local petExists = UnitExists("partypet" .. index)
    local anchor = (UI:CanAccessValue(petExists) and petExists)
        and group.pet or group.main

    if group.debuffAnchor == anchor then
        return
    end

    group.debuffs:ClearAllPoints()
    group.debuffs:SetPoint("BOTTOMLEFT", anchor, "BOTTOMRIGHT", 2, 0)
    group.debuffAnchor = anchor
end

local function AttachAuras()
    if UF.playerFrame then
        UF.playerFrame.dispel = CreateDispelContainer(UF.playerFrame)
    end
    if UF.targetFrame then
        UF.targetFrame.dispel = CreateDispelContainer(UF.targetFrame, true)
        UF.targetFrame.auras = CreateAuraContainer(
            UF.targetFrame,
            "target",
            16,
            8,
            3,
            true,
            Layout.TARGET_AURAS_PER_ROW
        )
    end

    local secondary = {
        { UF.targetTargetFrame, "targettarget" },
        { UF.targetTargetTargetFrame, "targettargettarget" },
        { UF.focusFrame, "focus" },
        { UF.focusTargetFrame, "focustarget" },
        { UF.petFrame, "pet" },
    }

    for _, entry in ipairs(secondary) do
        local frame, unit = unpack(entry)

        if frame then
            frame.auras = CreateAuraContainer(
                frame,
                unit,
                8,
                8,
                2,
                false,
                Layout.DEFAULT_AURAS_PER_ROW
            )
        end
    end

    -- Secondary targets may be friendly or hostile, just like target.
    for _, frame in ipairs({
        UF.targetTargetFrame, UF.targetTargetTargetFrame,
        UF.focusFrame, UF.focusTargetFrame, UF.petTargetFrame,
    }) do
        frame.dispel = CreateDispelContainer(frame, true)
    end

    for index, group in ipairs(UF.partyFrames or {}) do
        local unit = "party" .. index
        group.main.dispel = CreateDispelContainer(group.main)
        group.target.dispel = CreateDispelContainer(group.target, true)

        group.main.buffs = CreatePartyBuffContainer(
            group.main,
            unit
        )
        -- Parent to the party member so debuffs remain visible without a pet.
        group.debuffs = CreatePartyDebuffContainer(
            group.main,
            unit
        )
        UpdatePartyDebuffAnchor(index)
    end

    for _, frame in ipairs(UF.raidFrames or {}) do
        frame.raidBuffs = CreateRaidAuraContainer(frame, false)
        frame.raidDebuffs = CreateRaidAuraContainer(frame, true)
        frame.raidDispel = CreateDispelContainer(frame)
    end
end

AttachAuras()

UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(0, function()
        RefreshAuras()
    end)
end)

UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
    for container in pairs(pendingBounce) do
        pendingBounce[container] = nil
        RebindContainer(container)
        container:Hide()
        container:Show()
        container:UpdateAllAuras()
    end

    -- Apply any pet changes deferred while in combat.
    for index = 1, 4 do
        UpdatePartyDebuffAnchor(index)
    end
end)

UI:RegisterEvent("PLAYER_TARGET_CHANGED", function()
    RefreshAuras("target")
    RefreshAuras("targettarget")

    C_Timer.After(0, function()
        RefreshAuras("targettargettarget")
    end)
end)

UI:RegisterEvent("PLAYER_FOCUS_CHANGED", function()
    RefreshAuras("focus")
    RefreshAuras("focustarget")
end)

UI:RegisterEvent("UNIT_TARGET", function(_, unit)
    if unit == "target" then
        RefreshAuras("targettarget")

        C_Timer.After(0, function()
            RefreshAuras("targettargettarget")
        end)
    elseif unit == "targettarget" then
        RefreshAuras("targettargettarget")
    elseif unit == "focus" then
        RefreshAuras("focustarget")
    elseif unit == "pet" then
        RefreshAuras("pettarget")
    elseif unit and string.match(unit, "^party%d$") then
        RefreshAuras(unit .. "target")
    end
end)

UI:RegisterEvent("UNIT_PET", function(_, unit)
    if unit == "player" then
        C_Timer.After(0, function()
            RefreshAuras("pet")
            RefreshAuras("pettarget")
        end)
    elseif unit and string.match(unit, "^party%d$") then
        C_Timer.After(0, function()
            RefreshAuras(unit)
            RefreshAuras(unit .. "target")
            UpdatePartyDebuffAnchor(tonumber(string.match(unit, "%d")))
        end)
    end
end)

UI:RegisterEvent("GROUP_ROSTER_UPDATE", function()
    C_Timer.After(0, function()
        for index = 1, 4 do
            RefreshAuras("party" .. index)
            RefreshAuras("party" .. index .. "target")
            UpdatePartyDebuffAnchor(index)
        end
        for _, container in ipairs(containers) do
            if container.KamiRaidAura then BounceContainer(container) end
        end
    end)
end)
