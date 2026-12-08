local UI = KamiUI
local Styles = UI.Styles
local UF = UI:GetModule("UnitFrames")

local Layout = UI.Layout.UnitFrames.Indicators

local READY_CHECK_STAY_TIME = DEFAULT_READY_CHECK_STAY_TIME or 5
local readyCheckGeneration = 0


local function IsTruthy(value)
    return UI:CanAccessValue(value) and value and true or false
end

-- Evaluate potentially secret unit-state booleans in a native widget sink.
-- Keep shown-state ordinary so LayoutCenterIndicators can inspect IsShown.
local function SetIndicatorVisible(icon, state)
    local alpha = icon.KamiStatusAlpha or 0.60
    if UI:CanAccessValue(state) then
        icon:SetAlpha(alpha)
        icon:SetShown(state == true)
    elseif icon.SetAlphaFromBoolean then
        icon:Show()
        icon:SetAlphaFromBoolean(state, alpha, 0)
    else
        icon:Hide()
    end
end

local function SetIndicatorAtlas(icon, atlas, fallbackTexture)
    if icon.SetAtlas and atlas then
        local ok = pcall(icon.SetAtlas, icon, atlas, false)

        if ok then
            return
        end
    end

    icon:SetTexture(fallbackTexture or atlas)
    icon:SetTexCoord(0, 1, 0, 1)
end

local function IsReadyCheckUnit(unit)
    if unit == "player" then
        return true
    end

    local inParty = UnitInParty and UnitInParty(unit)
    local inRaid = UnitInRaid and UnitInRaid(unit)

    return IsTruthy(inParty) or IsTruthy(inRaid)
end

local function CreateIcon(parent)
    local icon = parent:CreateTexture(nil, "OVERLAY")
    icon:SetSize(Layout.STATUS_ICON_SIZE, Layout.STATUS_ICON_SIZE)
    icon:SetAlpha(Styles.State.indicatorAlpha)
    icon:Hide()
    return icon
end

local function CreateCenterIndicators(frame)
    local row = CreateFrame("Frame", nil, frame)

    local level = frame:GetFrameLevel()

    if frame.health then
        level = math.max(level, frame.health:GetFrameLevel())
    end

    if frame.power then
        level = math.max(level, frame.power:GetFrameLevel())
    end

    row:SetFrameLevel(level + 20)

    -- Anchor the indicator area to the actual bars, not the whole unit frame.
    -- This automatically excludes portraits on player/target/party frames.
    if frame.health and frame.power then
        row:SetPoint("TOPLEFT", frame.health, "TOPLEFT", 0, 0)
        row:SetPoint("BOTTOMRIGHT", frame.power, "BOTTOMRIGHT", 0, 0)
    elseif frame.health then
        row:SetAllPoints(frame.health)
    else
        row:SetAllPoints(frame)
    end

    row.icons = {
        raid = CreateIcon(row),
        ready = CreateIcon(row),
        resurrect = CreateIcon(row),
        summon = CreateIcon(row),
        offline = CreateIcon(row),
        ghost = CreateIcon(row),
    }

    local indicatorSize = math.floor(frame:GetHeight() * 0.75 + 0.5)
    indicatorSize = math.max(12, math.min(30, indicatorSize))
    local alpha = 0.60
    if frame.frameType == "raid" then
        indicatorSize = UI.Layout.UnitFrames.Raid.CENTER_INDICATOR_SIZE
        alpha = UI.Layout.UnitFrames.Raid.CENTER_INDICATOR_ALPHA
    end

    for _, icon in pairs(row.icons) do
        icon:SetSize(indicatorSize, indicatorSize)
        icon.KamiStatusAlpha = alpha
        icon:SetAlpha(alpha)
    end

    frame.centerIndicators = row
end

local function LayoutCenterIndicators(frame)
    local row = frame.centerIndicators
    if not row then
        return
    end

    local visible = {}

    for _, key in ipairs({
        "raid",
        "ready",
        "resurrect",
        "summon",
        "offline",
        "ghost",
    }) do
        local icon = row.icons[key]

        if icon:IsShown() then
            visible[#visible + 1] = icon
        end
    end

    local count = #visible

    if count == 0 then
        return
    end

    local iconSize = visible[1]:GetWidth()
    local gap = 2
    local totalWidth = count * iconSize + (count - 1) * gap
    local x = -totalWidth / 2 + iconSize / 2

    for _, icon in ipairs(visible) do
        icon:ClearAllPoints()
        icon:SetPoint("CENTER", row, "CENTER", x, 0)
        x = x + iconSize + gap
    end
end


local function UpdateRaidMarker(frame, preview)
    local icon = frame.centerIndicators.icons.raid
    local index
    if preview then
        index = preview.marker
    else
        index = GetRaidTargetIndex and GetRaidTargetIndex(frame.unit)
    end

    -- The index can be a secret number in instances. Pass it directly to
    -- Blizzard's texture sink rather than discarding it or comparing it.
    if UI:CanAccessValue(index)
        and (type(index) ~= "number" or index < 1 or index > 8) then
        icon:Hide()
        return
    end

    icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")

    if SetRaidTargetIconTexture
        and pcall(SetRaidTargetIconTexture, icon, index)
    then
        icon:SetAlpha(icon.KamiStatusAlpha or 0.60)
        icon:Show()
    else
        icon:Hide()
    end
end

local function UpdateReadyCheck(frame)
    local icon = frame.centerIndicators.icons.ready
    local status = frame.readyCheckStatus

    if status == "ready" then
        SetIndicatorAtlas(
            icon,
            READY_CHECK_READY_TEXTURE_RAID
                or "UI-LFG-ReadyMark-Raid",
            "Interface\\RaidFrame\\ReadyCheck-Ready"
        )
        icon:Show()
    elseif status == "notready" then
        SetIndicatorAtlas(
            icon,
            READY_CHECK_NOT_READY_TEXTURE_RAID
                or "UI-LFG-DeclineMark-Raid",
            "Interface\\RaidFrame\\ReadyCheck-NotReady"
        )
        icon:Show()
    elseif status == "waiting" then
        SetIndicatorAtlas(
            icon,
            READY_CHECK_WAITING_TEXTURE_RAID
                or "UI-LFG-PendingMark-Raid",
            "Interface\\RaidFrame\\ReadyCheck-Waiting"
        )
        icon:Show()
    else
        icon:Hide()
    end
end

local function UpdateResurrection(frame, preview)
    local icon = frame.centerIndicators.icons.resurrect
    local incoming
    if preview then
        incoming = preview.resurrect == true
    else
        incoming = UnitHasIncomingResurrection
            and UnitHasIncomingResurrection(frame.unit)
    end

    SetIndicatorAtlas(
        icon,
        "RaidFrame-Icon-Rez",
        "Interface\\RaidFrame\\Raid-Icon-Rez"
    )
    SetIndicatorVisible(icon, incoming)
end

local function UpdateSummon(frame, preview)
    local icon = frame.centerIndicators.icons.summon
    local incoming
    if preview then
        incoming = preview.summon ~= nil
    else
        incoming = C_IncomingSummon
            and C_IncomingSummon.HasIncomingSummon
            and C_IncomingSummon.HasIncomingSummon(frame.unit)
    end

    if UI:CanAccessValue(incoming) and not incoming then
        icon:Hide()
        return
    end

    local status
    if not preview and C_IncomingSummon
        and C_IncomingSummon.IncomingSummonStatus then
        status = C_IncomingSummon.IncomingSummonStatus(frame.unit)
    end

    local accepted = Enum
        and Enum.SummonStatus
        and Enum.SummonStatus.Accepted
        or 2
    local declined = Enum
        and Enum.SummonStatus
        and Enum.SummonStatus.Declined
        or 3

    if (preview and preview.summon == "accepted")
        or (UI:CanAccessValue(status) and status == accepted) then
        SetIndicatorAtlas(
            icon,
            "RaidFrame-Icon-SummonAccepted",
            "Interface\\RaidFrame\\Raid-Icon-SummonAccepted"
        )
    elseif (preview and preview.summon == "declined")
        or (UI:CanAccessValue(status) and status == declined) then
        SetIndicatorAtlas(
            icon,
            "RaidFrame-Icon-SummonDeclined",
            "Interface\\RaidFrame\\Raid-Icon-SummonDeclined"
        )
    else
        SetIndicatorAtlas(
            icon,
            "RaidFrame-Icon-SummonPending",
            "Interface\\RaidFrame\\Raid-Icon-SummonPending"
        )
    end

    SetIndicatorVisible(icon, incoming)
end

local function UpdateConnection(frame, preview)
    local offlineIcon = frame.centerIndicators.icons.offline
    local ghostIcon = frame.centerIndicators.icons.ghost

    local connected
    if preview then
        connected = not preview.offline
    else
        connected = UnitIsConnected and UnitIsConnected(frame.unit)
    end
    offlineIcon:SetTexture("Interface\\CharacterFrame\\Disconnect-Icon")
    offlineIcon:SetTexCoord(0, 1, 0, 1)
    if UI:CanAccessValue(connected) then
        SetIndicatorVisible(offlineIcon, connected == false)
    elseif offlineIcon.SetAlphaFromBoolean then
        -- C-side inversion avoids 'not' on the secret connection flag.
        offlineIcon:Show()
        offlineIcon:SetAlphaFromBoolean(
            connected, 0, offlineIcon.KamiStatusAlpha or 0.60
        )
    else
        offlineIcon:Hide()
    end

    -- Released ghosts and dead players both need a status indicator.
    local deadOrGhost
    if preview then
        deadOrGhost = preview.dead == true
    elseif UnitIsDeadOrGhost then
        deadOrGhost = UnitIsDeadOrGhost(frame.unit)
    elseif UnitIsGhost then
        deadOrGhost = UnitIsGhost(frame.unit)
    end

    ghostIcon:SetTexture(
        "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
    )
    ghostIcon:SetTexCoord(0, 1, 0, 1)
    SetIndicatorVisible(ghostIcon, deadOrGhost)
end

local function UpdateCenterIndicators(frame)
    if not frame.centerIndicators then return end

    local exists = UnitExists(frame.unit)
    if UI:CanAccessValue(exists) and not exists then
        -- Reused group frames must not retain a previous unit's icons.
        for _, icon in pairs(frame.centerIndicators.icons) do
            icon:Hide()
        end
        return
    end

    UpdateRaidMarker(frame)
    UpdateReadyCheck(frame)
    UpdateResurrection(frame)
    UpdateSummon(frame)
    UpdateConnection(frame)
    LayoutCenterIndicators(frame)
end

local function CreatePortraitIndicators(frame)
    local target = frame.frameType == "raid" and frame.power
        or frame.portrait
    if not target then return end

    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(target)
    overlay:SetFrameLevel(math.max(
        frame:GetFrameLevel(), target:GetFrameLevel()
    ) + 20)
    overlay:EnableMouse(false)

    local leader = overlay:CreateTexture(nil, "OVERLAY")
    leader:SetSize(10, 10)
    if frame.frameType == "raid" then
        local size = UI.Layout.UnitFrames.Raid.INDICATOR_SIZE
        leader:SetSize(size, size)
        leader:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -1, 0)
    else
        leader:SetPoint("CENTER", target, "TOPLEFT", 5, 0)
    end
    leader:Hide()

    local role = overlay:CreateTexture(nil, "OVERLAY")
    role:SetSize(10, 10)
    if frame.frameType == "raid" then
        local size = UI.Layout.UnitFrames.Raid.INDICATOR_SIZE
        role:SetSize(size, size)
        role:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 1, 0)
    else
        role:SetPoint("CENTER", target, "TOPRIGHT", -5, 0)
    end
    role:Hide()

    local loot = overlay:CreateTexture(nil, "OVERLAY")
    loot:SetSize(10, 10)
    if frame.frameType == "raid" then
        local size = UI.Layout.UnitFrames.Raid.INDICATOR_SIZE
        loot:SetSize(size, size)
        loot:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -10, 0)
    else
        loot:SetPoint("CENTER", target, "TOP", 0, 0)
    end
    loot:Hide()

    frame.portraitIndicatorOverlay = overlay
    frame.leaderIndicator = leader
    frame.roleIndicator = role
    frame.lootIndicator = loot

    if frame.portrait then
        local pvp = overlay:CreateTexture(nil, "OVERLAY")
        pvp:SetSize(10, 10)
        -- Target combo points occupy y = 2 through 5.
        local _, class = UnitClass("player")
        local hasComboPoints = frame.unit == "target"
            and UI:CanAccessValue(class)
            and (class == "DRUID" or class == "ROGUE")
        pvp:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT",
            1, hasComboPoints and 6 or 1)
        pvp:Hide()
        frame.pvpIndicator = pvp
        frame.pvpElements = { pvpIcon = pvp }
    end
end

local function UpdatePvPIndicator(frame)
    local icon = frame.pvpIndicator
    if not icon then return end

    -- The shared Blizzard delegate can select the icon and visibility
    -- even when unit identity is restricted. Keep our own icon size.
    if UnitFrameUtil and UnitFrameUtil.UpdateUnitPvPIndicator
        and pcall(UnitFrameUtil.UpdateUnitPvPIndicator,
            frame.pvpElements, frame.unit, true, nil, false) then
        return
    end

    -- Older clients may not expose the delegate. Only inspect readable
    -- PvP and faction values; never infer PvP from hostile reaction.
    local ffa = UI:SafeCall(UnitIsPVPFreeForAll, frame.unit)
    if IsTruthy(ffa) then
        icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-FFA")
    else
        local pvp = UI:SafeCall(UnitIsPVP, frame.unit)
        local faction = UI:SafeCall(UnitFactionGroup, frame.unit)
        if not IsTruthy(pvp) or not UI:CanAccessValue(faction)
            or (faction ~= "Alliance" and faction ~= "Horde") then
            icon:Hide()
            return
        end
        icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. faction)
    end
    icon:SetTexCoord(0, 1, 0, 1)
    icon:Show()
end

local function IsMasterLooter(unit)
    if not C_PartyInfo or not C_PartyInfo.GetLootMethod then
        return false
    end

    local method, partyID, raidID = C_PartyInfo.GetLootMethod()
    if not UI:CanAccessValue(method) or method ~= 2 then
        return false
    end

    if UI:CanAccessValue(raidID) and type(raidID) == "number"
        and raidID > 0 then
        local token = "raid" .. raidID
        if unit == token then return true end
        return UI:SafeCall(UnitIsUnit, unit, token)
    end

    if UI:CanAccessValue(partyID) and type(partyID) == "number" then
        local token = partyID == 0 and "player" or "party" .. partyID
        if unit == token then return true end
        return UI:SafeCall(UnitIsUnit, unit, token)
    end

    return false
end

local function ApplyGroupIndicators(frame, leader, assistant, master, role)
    if IsTruthy(leader) then
        frame.leaderIndicator:SetTexture(
            "Interface\\GroupFrame\\UI-Group-LeaderIcon"
        )
        frame.leaderIndicator:Show()
    elseif IsTruthy(assistant) then
        frame.leaderIndicator:SetTexture(
            "Interface\\GroupFrame\\UI-Group-AssistantIcon"
        )
        frame.leaderIndicator:Show()
    else
        frame.leaderIndicator:Hide()
    end

    if IsTruthy(master) then
        frame.lootIndicator:SetTexture(
            "Interface\\GroupFrame\\UI-Group-MasterLooter"
        )
        frame.lootIndicator:Show()
    else
        frame.lootIndicator:Hide()
    end

    if UI:CanAccessValue(role)
        and (role == "TANK" or role == "HEALER" or role == "DAMAGER")
    then
        frame.roleIndicator:SetTexture(
            "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
        )

        if GetTexCoordsForRoleSmallCircle then
            frame.roleIndicator:SetTexCoord(
                GetTexCoordsForRoleSmallCircle(role)
            )
        else
            frame.roleIndicator:SetTexCoord(0, 1, 0, 1)
        end

        frame.roleIndicator:Show()
    else
        frame.roleIndicator:Hide()
    end
end


local function UpdatePortraitIndicators(frame)
    if not frame.portraitIndicatorOverlay then return end
    local exists = UnitExists(frame.unit)
    if not UI:CanAccessValue(exists) or not exists then
        frame.leaderIndicator:Hide()
        frame.roleIndicator:Hide()
        frame.lootIndicator:Hide()
        if frame.pvpIndicator then frame.pvpIndicator:Hide() end
        return
    end
    UpdatePvPIndicator(frame)
    ApplyGroupIndicators(
        frame,
        UnitIsGroupLeader and UnitIsGroupLeader(frame.unit),
        UnitIsGroupAssistant and UnitIsGroupAssistant(frame.unit),
        IsMasterLooter(frame.unit),
        UnitGroupRolesAssigned and UnitGroupRolesAssigned(frame.unit)
    )
end

local function UpdateUnitLabel(frame)
    if not frame.nameText or not UnitExists(frame.unit) then
        return
    end

    if frame.nameMode == "raid" then
        UF:SetRaidUnitName(frame.nameText, frame.unit)
    elseif frame.nameMode == "first" then
        UF:SetUnitFirstName(frame.nameText, frame.unit)
    else
        UF:SetUnitDisplayName(frame.nameText, frame.unit)
    end
end

local function CreateHealPrediction(frame)
    if not frame.health then return end
    if not frame.KamiRaidPreview and (
        not UF:HasFeature(frame, "healPrediction")
        or not CreateUnitHealPredictionCalculator
        or not UnitGetDetailedHealPrediction
    ) then return end

    if frame.health.SetClipsChildren then
        frame.health:SetClipsChildren(true)
    end

    local incoming = CreateFrame("StatusBar", nil, frame.health)
    incoming:SetPoint(
        "TOPLEFT",
        frame.health:GetStatusBarTexture(),
        "TOPRIGHT",
        0,
        0
    )
    incoming:SetPoint(
        "BOTTOMLEFT",
        frame.health:GetStatusBarTexture(),
        "BOTTOMRIGHT",
        0,
        0
    )
    incoming:SetWidth(frame.health:GetWidth())
    incoming:SetStatusBarTexture(UF.barTexture)
    incoming:SetStatusBarColor(0.35, 0.80, 1.00, 0.70)

    local absorb = CreateFrame("StatusBar", nil, frame.health)
    absorb:SetPoint(
        "TOPLEFT",
        incoming:GetStatusBarTexture(),
        "TOPRIGHT",
        0,
        0
    )
    absorb:SetPoint(
        "BOTTOMLEFT",
        incoming:GetStatusBarTexture(),
        "BOTTOMRIGHT",
        0,
        0
    )
    absorb:SetWidth(frame.health:GetWidth())
    absorb:SetStatusBarTexture("Interface\\RaidFrame\\Shield-Fill")
    absorb:SetStatusBarColor(0.45, 0.70, 1.00, 0.80)

    frame.healPrediction = {
        calculator = not frame.KamiRaidPreview
            and CreateUnitHealPredictionCalculator() or nil,
        incoming = incoming,
        absorb = absorb,
    }
end

local function UpdateHealPrediction(frame)
    local prediction = frame.healPrediction
    if not prediction or not UnitExists(frame.unit) then
        return
    end

    local calculator = prediction.calculator
    calculator:Reset()
    UnitGetDetailedHealPrediction(frame.unit, nil, calculator)

    local maximum = calculator:GetMaximumHealth()
    local incoming = calculator:GetIncomingHeals()
    local absorbs = calculator:GetDamageAbsorbs()

    prediction.incoming:SetMinMaxValues(0, maximum)
    prediction.incoming:SetValue(incoming)

    prediction.absorb:SetMinMaxValues(0, maximum)
    prediction.absorb:SetValue(absorbs)
end

-- Preview-only input; no live unit reads or registrations.
function UF:RenderRaidPreviewIndicators(frame, sample)
    if not frame.KamiRaidPreview then return end
    if not frame.centerIndicators then
        CreateCenterIndicators(frame)
        CreatePortraitIndicators(frame)
        CreateHealPrediction(frame)
    end
    frame.readyCheckStatus = sample.ready
    UpdateRaidMarker(frame, sample)
    UpdateReadyCheck(frame)
    UpdateResurrection(frame, sample)
    UpdateSummon(frame, sample)
    UpdateConnection(frame, sample)
    LayoutCenterIndicators(frame)
    ApplyGroupIndicators(frame, sample.leader == true,
        sample.assistant == true, sample.master == true, sample.role)

    local prediction = frame.healPrediction
    prediction.incoming:SetMinMaxValues(0, sample.maximum)
    prediction.incoming:SetValue(sample.incoming or 0)
    prediction.absorb:SetMinMaxValues(0, sample.maximum)
    prediction.absorb:SetValue(sample.absorbs or 0)
end

local comboBars = {}

local function CreateComboPoints()
    local frame = UF.targetFrame
    if not frame or not frame.portrait then
        return
    end

    local _, class = UnitClass("player")
    if class ~= "ROGUE" and class ~= "DRUID" then
        return
    end

    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame.portrait)
    overlay:SetFrameLevel(math.max(
        frame:GetFrameLevel(),
        frame.portrait:GetFrameLevel()
    ) + 20)
    overlay:EnableMouse(false)
    frame.comboPointOverlay = overlay

    for i = 1, 5 do
        local bar = overlay:CreateTexture(nil, "OVERLAY")
        bar:SetSize(6, 3)
        bar:SetPoint(
            "BOTTOMLEFT",
            overlay,
            "BOTTOMLEFT",
            2 + (i - 1) * 7,
            2
        )
        bar:SetColorTexture(0.12, 0.12, 0.12, 0.90)
        comboBars[i] = bar
    end
end

local function UpdateComboPoints()
    if #comboBars == 0 or not GetComboPoints then
        return
    end

    local points = GetComboPoints("player", "target")
    if not UI:CanAccessValue(points) then
        return
    end

    for i, bar in ipairs(comboBars) do
        if i <= points then
            bar:SetColorTexture(1.00, 0.80, 0.05, 0.95)
        else
            bar:SetColorTexture(0.12, 0.12, 0.12, 0.90)
        end
    end
end

local function UpdateFrame(frame)
    UpdateUnitLabel(frame)
    UpdatePortraitIndicators(frame)
    UpdateCenterIndicators(frame)
    UpdateHealPrediction(frame)
end


local function UpdateAll()
    UF:ForEachFrame(function(frame)
        if UF:HasFeature(frame, "indicators")
            or UF:HasFeature(frame, "healPrediction")
        then
            UpdateFrame(frame)
        end
    end)

    UpdateComboPoints()
end
local function UpdateUnit(_, unit)
    if not unit then
        UpdateAll()
        return
    end

    UF:ForEachMatchingUnitFrame(unit, function(frame)
        if UF:HasFeature(frame, "indicators")
            or UF:HasFeature(frame, "healPrediction")
        then
            UpdateFrame(frame)
        end
    end)

    if unit == "target" or unit == "player" then
        UpdateComboPoints()
    end
end

-- Frequent health events need only one exact-token refresh: avoid
-- scheduling an extra callback and scanning every unit frame per hit.
local function UpdateCenterIndicatorsForUnit(_, unit)
    if unit then
        UF:ForEachUnitFrame(unit, UpdateCenterIndicators, "indicators")
    else
        UF:ForEachFrame(UpdateCenterIndicators, "indicators")
    end
end

local function RefreshCenterIndicatorsForUnit(_, unit)
    local function Refresh()
        if unit then
            UF:ForEachMatchingUnitFrame(
                unit, UpdateCenterIndicators, "indicators"
            )
        else
            UF:ForEachFrame(UpdateCenterIndicators, "indicators")
        end
    end

    -- Resurrection/summon/marker changes are infrequent; a next-frame
    -- retry accounts for Blizzard applying those flags after the event.
    Refresh()
    if C_Timer and C_Timer.After then
        C_Timer.After(0, Refresh)
    end
end

local function SyncReadyCheckStatuses()
    UF:ForEachFrame(function(frame)
        if not UnitExists(frame.unit) or not IsReadyCheckUnit(frame.unit) then
            frame.readyCheckStatus = nil
            UpdateCenterIndicators(frame)
            return
        end

        local status = GetReadyCheckStatus
            and GetReadyCheckStatus(frame.unit)

        if UI:CanAccessValue(status)
            and (
                status == "ready"
                or status == "notready"
                or status == "waiting"
            )
        then
            frame.readyCheckStatus = status
        elseif not frame.readyCheckStatus then
            frame.readyCheckStatus = "waiting"
        end

        UpdateCenterIndicators(frame)
    end, "indicators")
end

local function BeginReadyCheck()
    readyCheckGeneration = readyCheckGeneration + 1

    UF:ForEachFrame(function(frame)
        frame.readyCheckStatus = IsReadyCheckUnit(frame.unit)
            and "waiting"
            or nil
        UpdateCenterIndicators(frame)
    end, "indicators")

    if C_Timer and C_Timer.After then
        local generation = readyCheckGeneration

        C_Timer.After(0, function()
            if generation == readyCheckGeneration then
                SyncReadyCheckStatuses()
            end
        end)
    else
        SyncReadyCheckStatuses()
    end
end

local function ConfirmReadyCheck(_, unit, isReady)
    if not unit then
        return
    end

    local status = (isReady == true or isReady == 1)
        and "ready"
        or "notready"

    UF:ForEachMatchingUnitFrame(unit, function(frame)
        frame.readyCheckStatus = status
        UpdateCenterIndicators(frame)
    end, "indicators")
end

local function FinishReadyCheck()
    local generation = readyCheckGeneration

    UF:ForEachFrame(function(frame)
        if frame.readyCheckStatus == "waiting" then
            frame.readyCheckStatus = "notready"
        end

        UpdateCenterIndicators(frame)
    end, "indicators")

    if not C_Timer or not C_Timer.After then
        return
    end

    C_Timer.After(READY_CHECK_STAY_TIME, function()
        if generation ~= readyCheckGeneration then
            return
        end

        UF:ForEachFrame(function(frame)
            frame.readyCheckStatus = nil
            UpdateCenterIndicators(frame)
        end, "indicators")
    end)
end

UF:ForEachFrame(function(frame)
    if UF:HasFeature(frame, "indicators") then
        CreateCenterIndicators(frame)
        CreatePortraitIndicators(frame)
    end

    if UF:HasFeature(frame, "healPrediction") then
        CreateHealPrediction(frame)
    end
end)

CreateComboPoints()
UpdateAll()

UI:RegisterEvent("PLAYER_ENTERING_WORLD", UpdateAll)
UI:RegisterEvent("GROUP_ROSTER_UPDATE", UpdateAll)
UI:RegisterEvent("PARTY_LEADER_CHANGED", UpdateAll)
UI:RegisterEvent("PARTY_LOOT_METHOD_CHANGED", UpdateAll)
UI:RegisterEvent("PLAYER_ROLES_ASSIGNED", UpdateAll)
UI:RegisterEvent("ROLE_CHANGED_INFORM", UpdateAll)
UI:RegisterEvent("RAID_TARGET_UPDATE", RefreshCenterIndicatorsForUnit)

UI:RegisterEvent("READY_CHECK", BeginReadyCheck)
UI:RegisterEvent("READY_CHECK_CONFIRM", ConfirmReadyCheck)
UI:RegisterEvent("READY_CHECK_FINISHED", FinishReadyCheck)
UI:RegisterEvent(
    "INCOMING_RESURRECT_CHANGED",
    RefreshCenterIndicatorsForUnit
)
UI:RegisterEvent(
    "INCOMING_SUMMON_CHANGED",
    RefreshCenterIndicatorsForUnit
)

UI:RegisterEvent("UNIT_FLAGS", UpdateUnit)
UI:RegisterEvent("UNIT_FACTION", function(_, unit)
    if unit then
        UF:ForEachMatchingUnitFrame(unit, UpdatePvPIndicator, "indicators")
    else
        UF:ForEachFrame(UpdatePvPIndicator, "indicators")
    end
end)
UI:RegisterEvent("PLAYER_FLAGS_CHANGED", function()
    if UF.playerFrame then UpdatePvPIndicator(UF.playerFrame) end
end)
UI:RegisterEvent("UNIT_CONNECTION", UpdateUnit)
UI:RegisterEvent("UNIT_HEALTH", UpdateCenterIndicatorsForUnit)
UI:RegisterEvent("UNIT_MAXHEALTH", UpdateCenterIndicatorsForUnit)
UI:RegisterEvent("UNIT_NAME_UPDATE", UpdateUnit)
UI:RegisterEvent("UNIT_HEAL_PREDICTION", UpdateUnit)
UI:RegisterEvent("UNIT_ABSORB_AMOUNT_CHANGED", UpdateUnit)
UI:RegisterEvent("UNIT_POWER_UPDATE", UpdateUnit)
UI:RegisterEvent("PLAYER_TARGET_CHANGED", UpdateAll)

-- Native alpha selection is permitted for secret range booleans. A
-- failed or invalid check must not be interpreted as out of range.
local function UpdateRangeAlpha(frame)
    if not frame:IsVisible() then return end
    UF:UpdateDispelFriendliness(frame)
    local exists = UI:SafeCall(UnitExists, frame.unit)
    if UI:CanAccessValue(exists) and exists ~= true then
        frame:SetAlpha(1)
        return
    end

    local inRange, checked = UI:SafeCall(UnitInRange, frame.unit)
    local dim = Styles.State.outOfRangeAlpha

    if UI:CanAccessValue(checked) then
        if checked ~= true then
            frame:SetAlpha(1)
        elseif UI:CanAccessValue(inRange) then
            frame:SetAlpha(inRange == false and dim or 1)
        elseif frame.SetAlphaFromBoolean and pcall(
            frame.SetAlphaFromBoolean, frame, inRange, 1, dim
        ) then
            return
        else
            frame:SetAlpha(1)
        end
        return
    end

    -- Both results may be restricted. Select the range alpha natively,
    -- then select it only if the range check itself was valid.
    if frame.SetAlphaFromBoolean and C_CurveUtil
        and C_CurveUtil.EvaluateColorValueFromBoolean then
        local ok = pcall(function()
            local alpha = C_CurveUtil.EvaluateColorValueFromBoolean(
                inRange, 1, dim
            )
            frame:SetAlphaFromBoolean(checked, alpha, 1)
        end)
        if ok then return end
    end
    frame:SetAlpha(1)
end

local rangeElapsed = 0
local rangeUpdater = CreateFrame("Frame")

rangeUpdater:SetScript("OnUpdate", function(_, elapsed)
    rangeElapsed = rangeElapsed + elapsed
    if rangeElapsed < 0.20 then
        return
    end

    rangeElapsed = 0

    UF:ForEachFrame(UpdateRangeAlpha, "range")
end)
