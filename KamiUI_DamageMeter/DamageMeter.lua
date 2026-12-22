local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components

local Module = UI:NewModule("DamageMeter", "KamiUI_DamageMeter")


local Layout = UI.Layout.DamageMeter

local DamageMeterType = Enum.DamageMeterType
local DamageMeterSessionType = Enum.DamageMeterSessionType

local VIEW_ORDER = {
    "absorbs",
    "taken",
    "avoidable",
    "enemyTaken",
    "interrupts",
    "dispels",
    "deaths",
    "healing",
    "damage",
}

local VIEWS = {
    damage = {
        label = "Damage / DPS",
        primaryType = DamageMeterType.DamageDone,
        nameWidth = 230,
        columns = {
            {
                label = "Damage",
                tooltip = DAMAGE_METER_TYPE_DAMAGE_DONE or "Damage Done",
                width = 70,
                kind = "total",
            },
            {
                label = "DPS",
                tooltip = DAMAGE_METER_TYPE_DPS or "DPS",
                width = 46,
                kind = "rate",
            },
        },
    },
    healing = {
        label = "Healing / HPS",
        primaryType = DamageMeterType.HealingDone,
        nameWidth = 230,
        columns = {
            {
                label = "Healing",
                tooltip = DAMAGE_METER_TYPE_HEALING_DONE or "Healing Done",
                width = 70,
                kind = "total",
            },
            {
                label = "HPS",
                tooltip = DAMAGE_METER_TYPE_HPS or "HPS",
                width = 46,
                kind = "rate",
            },
        },
    },
    absorbs = {
        label = DAMAGE_METER_TYPE_ABSORBS or "Absorbs",
        primaryType = DamageMeterType.Absorbs,
        nameWidth = 274,
        columns = {
            {
                label = "Absorb",
                tooltip = DAMAGE_METER_TYPE_ABSORBS or "Absorbs",
                width = 72,
                kind = "total",
            },
        },
    },
    taken = {
        label = DAMAGE_METER_TYPE_DAMAGE_TAKEN or "Damage Taken",
        primaryType = DamageMeterType.DamageTaken,
        nameWidth = 274,
        columns = {
            {
                label = "Taken",
                tooltip = DAMAGE_METER_TYPE_DAMAGE_TAKEN or "Damage Taken",
                width = 72,
                kind = "total",
            },
        },
    },
    avoidable = {
        label = DAMAGE_METER_TYPE_AVOIDABLE_DAMAGE_TAKEN
            or "Avoidable Damage Taken",
        primaryType = DamageMeterType.AvoidableDamageTaken,
        nameWidth = 274,
        columns = {
            {
                label = "Avoid",
                tooltip = DAMAGE_METER_TYPE_AVOIDABLE_DAMAGE_TAKEN
                    or "Avoidable Damage Taken",
                width = 72,
                kind = "total",
            },
        },
    },
    enemyTaken = {
        label = DAMAGE_METER_TYPE_ENEMY_DAMAGE_TAKEN
            or "Enemy Damage Taken",
        primaryType = DamageMeterType.EnemyDamageTaken,
        nameWidth = 274,
        columns = {
            {
                label = "Enemy",
                tooltip = DAMAGE_METER_TYPE_ENEMY_DAMAGE_TAKEN
                    or "Enemy Damage Taken",
                width = 72,
                kind = "total",
            },
        },
    },
    interrupts = {
        label = DAMAGE_METER_TYPE_INTERRUPTS or "Interrupts",
        primaryType = DamageMeterType.Interrupts,
        nameWidth = 274,
        columns = {
            {
                label = "Interrupt",
                tooltip = DAMAGE_METER_TYPE_INTERRUPTS or "Interrupts",
                width = 72,
                kind = "total",
            },
        },
    },
    dispels = {
        label = DAMAGE_METER_TYPE_DISPELS or "Dispels",
        primaryType = DamageMeterType.Dispels,
        nameWidth = 274,
        columns = {
            {
                label = "Dispel",
                tooltip = DAMAGE_METER_TYPE_DISPELS or "Dispels",
                width = 72,
                kind = "total",
            },
        },
    },
    deaths = {
        label = DAMAGE_METER_TYPE_DEATHS or "Deaths",
        primaryType = DamageMeterType.Deaths,
        nameWidth = 274,
        columns = {
            {
                label = "Deaths",
                tooltip = DAMAGE_METER_TYPE_DEATHS or "Deaths",
                width = 72,
                kind = "total",
            },
        },
    },
}

-- The final column is shared by all meter modes. Values are calculated
-- from all session sources, never relative to the highest-ranked source.
for _, view in pairs(VIEWS) do
    view.columns[#view.columns + 1] = {
        label = "%",
        tooltip = "Share of total (refreshed after combat)",
        width = 52,
        kind = "percent",
    }
end

local frame
local rows = {}
local scrollOffset = 0
local scrollKey
local scrollMax = 0
local syncingScroll = false
local percentageSnapshots = {}
local QueueUpdate
local viewDropdown
local sessionDropdown
local updateQueued = false

local state = {
    view = "damage",
    sessionType = DamageMeterSessionType.Overall,
    sessionID = nil,
    minimized = false,
}

local meterFontPath, _, meterFontFlags =
    GameFontNormalSmall:GetFont()

local function ApplyMeterText(fontString, size, color)
    if not fontString then
        return
    end

    fontString:SetFont(
        meterFontPath,
        size or Styles.FontSize.DamageMeter,
        meterFontFlags
    )
    Styles:SetTextColor(fontString, color or Palette.text)
    fontString:SetShadowColor(0, 0, 0, 1)
    fontString:SetShadowOffset(1, -1)
end

local function CreateBackground(parent, alpha)
    local background = parent:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.02, 0.02, 0.025, alpha)
    return background
end

local function CreateVerticalSeparator(parent)
    local separator = parent:CreateTexture(nil, "OVERLAY")
    separator:SetWidth(1)
    separator:SetColorTexture(0.16, 0.16, 0.18, 0.85)
    return separator
end

local function CreateFlatButton(parent, text, width, options)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, Layout.HEADER_HEIGHT - 2)

    options = options or {}

    Components:StyleButton(button, {
        metallic = true,
        text = text,
        frameColor = options.frameColor or Palette:GetPlayerClassTint(),
        textColor = options.textColor,
        textRole = "normal",
    })

    ApplyMeterText(
        button:GetFontString() or button.KamiButtonText,
        Styles.FontSize.DamageMeter,
        options.textColor or Palette.text
    )

    return button
end

local function GetClassColor(classFile)
    local color = Palette:GetClassColor(classFile)

    if not color then
        return 0.24, 0.24, 0.26
    end

    return (color.r or color[1]) * 0.60,
        (color.g or color[2]) * 0.60,
        (color.b or color[3]) * 0.60
end

local function HidePopups()
    Components:CloseDropdown(viewDropdown)
    Components:CloseDropdown(sessionDropdown)
end

local function GetView()
    return VIEWS[state.view] or VIEWS.damage
end

local function UpdateViewButton()
    Components:RefreshDropdown(viewDropdown)
end

local function GetSessionLabel()
    if state.sessionID then
        local sessions = C_DamageMeter.GetAvailableCombatSessions()

        for _, session in ipairs(sessions or {}) do
            if session.sessionID == state.sessionID then
                return session.name
            end
        end

        return tostring(state.sessionID)
    end

    if state.sessionType == DamageMeterSessionType.Current then
        return DAMAGE_METER_CURRENT_SESSION or "Current"
    end

    return DAMAGE_METER_OVERALL_SESSION or "Overall"
end

local function UpdateSessionButton()
    Components:RefreshDropdown(sessionDropdown)
end

local function GetCombatSession(damageType)
    if state.sessionID then
        return C_DamageMeter.GetCombatSessionFromID(
            state.sessionID,
            damageType
        )
    end

    return C_DamageMeter.GetCombatSessionFromType(
        state.sessionType,
        damageType
    )
end

local function CreateColumnText(parent)
    local text = parent:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    text:SetJustifyH("RIGHT")
    text:SetWordWrap(false)
    ApplyMeterText(text, Styles.FontSize.DamageMeter, Palette.text)
    return text
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame.body)
    row:RegisterForClicks("LeftButtonUp")
    row:SetScript("OnClick", function(self)
        if not self.source or not Module.OpenSourceDetails then return end
        local source = self.source
        if state.view == "deaths"
            and UI:CanAccessValue(source.deathRecapID)
            and source.deathRecapID and source.deathRecapID ~= 0
            and OpenDeathRecapUI then
            OpenDeathRecapUI(source.deathRecapID)
            return
        end
        Module:OpenSourceDetails(
            source,
            GetView().primaryType,
            state.sessionType,
            state.sessionID,
            self
        )
    end)
    row:SetHeight(Layout.ROW_HEIGHT)
    row:SetPoint("LEFT", frame.body, "LEFT", 1, 0)
    row:SetPoint("RIGHT", frame.body, "RIGHT", -1, 0)

    if index == 1 then
        row:SetPoint(
            "TOP",
            frame.columnHeader,
            "BOTTOM",
            0,
            0
        )
    else
        row:SetPoint("TOP", rows[index - 1], "BOTTOM", 0, 0)
    end

    local background = CreateBackground(row, Styles.State.damageMeterRowAlpha)

    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")

    local barTexture = bar:GetStatusBarTexture()
    if barTexture then
        barTexture:SetAlpha(Styles.State.damageMeterBarAlpha)
    end

    local overlay = CreateFrame("Frame", nil, row)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(bar:GetFrameLevel() + 2)

    local indexText = overlay:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    indexText:SetPoint("LEFT", row, "LEFT", 4, 0)
    indexText:SetWidth(17)
    indexText:SetJustifyH("RIGHT")
    indexText:SetText(index .. ".")
    row.indexText = indexText
    ApplyMeterText(indexText, Styles.FontSize.DamageMeter, Palette.muted)

    local icon = overlay:CreateTexture(nil, "ARTWORK")
    icon:SetSize(14, 14)
    icon:SetPoint("LEFT", indexText, "RIGHT", 4, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local name = overlay:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    name:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    ApplyMeterText(name, Styles.FontSize.DamageMeter, Palette.text)

    row.background = background
    row.bar = bar
    row.icon = icon
    row.name = name
    row.values = {}
    row.separators = {}

    for columnIndex = 1, 5 do
        row.values[columnIndex] = CreateColumnText(overlay)
        row.separators[columnIndex] = CreateVerticalSeparator(overlay)
    end

    local bottom = row:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(1)
    bottom:SetColorTexture(0, 0, 0, 0.75)

    row:Hide()
    rows[index] = row
end

local function LayoutColumns()
    local view = GetView()
    local nameWidth = view.nameWidth - (scrollMax > 0 and 12 or 0)

    frame.columnHeader.name:ClearAllPoints()
    frame.columnHeader.name:SetPoint(
        "LEFT",
        frame.columnHeader,
        "LEFT",
        5,
        0
    )
    frame.columnHeader.name:SetWidth(nameWidth - 5)
    frame.columnHeader.name:SetJustifyH("LEFT")

    local x = nameWidth

    for columnIndex = 1, 5 do
        local column = view.columns[columnIndex]
        local headerText = frame.columnHeader.values[columnIndex]
        local headerHitbox =
            frame.columnHeader.hitboxes[columnIndex]
        local headerSeparator =
            frame.columnHeader.separators[columnIndex]

        if column then
            headerSeparator:ClearAllPoints()
            headerSeparator:SetPoint(
                "TOPLEFT",
                frame.columnHeader,
                "TOPLEFT",
                x,
                0
            )
            headerSeparator:SetPoint(
                "BOTTOMLEFT",
                frame.columnHeader,
                "BOTTOMLEFT",
                x,
                0
            )
            headerSeparator:Show()

            headerText:ClearAllPoints()
            headerText:SetPoint(
                "TOPLEFT",
                frame.columnHeader,
                "TOPLEFT",
                x + 3,
                0
            )
            headerText:SetPoint(
                "BOTTOMLEFT",
                frame.columnHeader,
                "BOTTOMLEFT",
                x + 3,
                0
            )
            headerText:SetWidth(column.width - 6)
            headerText:SetText(column.label)
            headerText:Show()

            headerHitbox:ClearAllPoints()
            headerHitbox:SetPoint(
                "TOPLEFT",
                frame.columnHeader,
                "TOPLEFT",
                x,
                0
            )
            headerHitbox:SetPoint(
                "BOTTOMLEFT",
                frame.columnHeader,
                "BOTTOMLEFT",
                x,
                0
            )
            headerHitbox:SetWidth(column.width)
            headerHitbox.tooltipText =
                column.tooltip or column.label
            headerHitbox:Show()

            x = x + column.width
        else
            headerSeparator:Hide()
            headerText:Hide()
            headerHitbox.tooltipText = nil
            headerHitbox:Hide()
        end
    end

    for _, row in ipairs(rows) do
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.name:SetWidth(nameWidth - 45)

        local rowX = nameWidth

        for columnIndex = 1, 5 do
            local column = view.columns[columnIndex]
            local value = row.values[columnIndex]
            local separator = row.separators[columnIndex]

            if column then
                separator:ClearAllPoints()
                separator:SetPoint(
                    "TOPLEFT",
                    row,
                    "TOPLEFT",
                    rowX,
                    0
                )
                separator:SetPoint(
                    "BOTTOMLEFT",
                    row,
                    "BOTTOMLEFT",
                    rowX,
                    0
                )
                separator:Show()

                value:ClearAllPoints()
                value:SetPoint(
                    "TOPLEFT",
                    row,
                    "TOPLEFT",
                    rowX + 3,
                    0
                )
                value:SetPoint(
                    "BOTTOMLEFT",
                    row,
                    "BOTTOMLEFT",
                    rowX + 3,
                    0
                )
                value:SetWidth(column.width - 6)
                value:Show()

                rowX = rowX + column.width
            else
                separator:Hide()
                value:SetText("")
                value:Hide()
            end
        end
    end
end

local function HideRows()
    for _, row in ipairs(rows) do
        row.source = nil
        row:Hide()
    end
end

local function SetSourceColumnValue(row, columnIndex, source, column)
    local value = row.values[columnIndex]

    if column.kind == "rate" then
        value:SetFormattedText("%.1f", source.amountPerSecond)
    else
        value:SetText(source.totalAmount)
    end
end

local function GetPercentageSnapshotKey()
    if state.sessionID then
        return state.view .. ":id:" .. tostring(state.sessionID)
    end

    return state.view .. ":type:" .. tostring(state.sessionType)
end

local function RefreshPercentageSnapshot(sources, key)
    -- Blizzard's per-source amounts may be secret in combat. Check each
    -- value before any numeric operations and retain the old snapshot if
    -- one source is still protected.
    local amounts = {}
    local total = 0

    for index, source in ipairs(sources) do
        local amount = source.totalAmount

        if not UI:CanAccessValue(amount)
            or type(amount) ~= "number" then
            return
        end

        amounts[index] = amount
        total = total + amount
    end

    local percentages = {}
    if total > 0 then
        for index, amount in ipairs(amounts) do
            percentages[index] = string.format(
                "%.1f%%", amount / total * 100
            )
        end
    end

    percentageSnapshots[key] = percentages
end

local function UpdateRows()
    local view = GetView()
    local session = GetCombatSession(view.primaryType)
    local sources = session.combatSources
    local snapshotKey = GetPercentageSnapshotKey()
    local inCombat = InCombatLockdown and InCombatLockdown()

    if inCombat then
        -- Recalculate once combat ends, using the existing keyed scheduler.
        UI:RunOutOfCombat("damageMeter.percentages", function()
            QueueUpdate()
        end)
    else
        RefreshPercentageSnapshot(sources, snapshotKey)
    end

    local percentages = percentageSnapshots[snapshotKey] or {}

    if scrollKey ~= snapshotKey then
        scrollKey = snapshotKey
        scrollOffset = 0
    end
    local previousMax = scrollMax
    scrollMax = math.max(0, #sources - Layout.MAX_ROWS)
    scrollOffset = math.min(scrollMax, math.max(0, scrollOffset))
    local scrollbar = frame.scrollbar
    syncingScroll = true
    scrollbar:SetMinMaxValues(0, math.max(1, scrollMax))
    scrollbar:SetValue(scrollOffset)
    scrollbar:SetShown(scrollMax > 0)
    syncingScroll = false
    if (previousMax > 0) ~= (scrollMax > 0) then
        for _, row in ipairs(rows) do
            row:SetPoint("RIGHT", frame.body, "RIGHT",
                scrollMax > 0 and -13 or -1, 0)
        end
        LayoutColumns()
    end

    for index = 1, Layout.MAX_ROWS do
        local row = rows[index]
        local sourceIndex = index + scrollOffset
        local source = sources[sourceIndex]

        if source then
            row.source = source
            row.indexText:SetText(sourceIndex .. ".")
            local r, g, b = GetClassColor(source.classFilename)

            row.bar:SetMinMaxValues(0, session.maxAmount)
            row.bar:SetValue(source.totalAmount)
            row.bar:SetStatusBarColor(r, g, b, 1)

            row.name:SetText(source.name)

            for columnIndex, column in ipairs(view.columns) do
                if column.kind == "percent" then
                    local value = row.values[columnIndex]
                    value:SetText(percentages[sourceIndex] or "--")
                    -- Frozen values are a snapshot by row position. The
                    -- live ranking may change until combat has ended.
                    value:SetAlpha(inCombat and 0.65 or 1)
                else
                    SetSourceColumnValue(
                        row,
                        columnIndex,
                        source,
                        column
                    )
                end
            end

            local iconID = source.specIconID
            -- Secret file IDs can be displayed but not compared.
            if iconID and (not UI:CanAccessValue(iconID)
                or iconID ~= 0) then
                row.icon:SetTexture(iconID)
                row.icon:Show()
            else
                row.icon:SetTexture(nil)
                row.icon:Hide()
            end

            row:Show()
        else
            row.source = nil
            row:Hide()
        end
    end
end

local function Update()
    if not frame or not C_DamageMeter then
        return
    end

    local available = C_DamageMeter.IsDamageMeterAvailable()
    if not available then
        HideRows()
        if Module.CloseSourceDetails then
            Module:CloseSourceDetails()
        end
        frame:Hide()
        return
    end

    UpdateViewButton()
    UpdateSessionButton()
    LayoutColumns()

    if not state.minimized then
        UpdateRows()
    end
    if Module.RefreshSourceDetails then
        Module:RefreshSourceDetails()
    end

    frame:Show()
end

QueueUpdate = function()
    if updateQueued then
        return
    end

    updateQueued = true

    C_Timer.After(0, function()
        updateQueued = false
        Update()
    end)
end

local function GetViewDropdownEntries()
    local entries = {}

    for _, viewKey in ipairs(VIEW_ORDER) do
        entries[#entries + 1] = {
            text = VIEWS[viewKey].label,
            viewKey = viewKey,
        }
    end

    return entries
end

local function GetSessionDropdownEntries()
    local entries = {}

    for _, session in ipairs(
        C_DamageMeter.GetAvailableCombatSessions() or {}
    ) do
        entries[#entries + 1] = {
            text = session.name,
            sessionID = session.sessionID,
        }

        if #entries >= 8 then
            break
        end
    end

    entries[#entries + 1] = {
        text = DAMAGE_METER_OVERALL_SESSION or "Overall",
        sessionType = DamageMeterSessionType.Overall,
    }

    entries[#entries + 1] = {
        text = DAMAGE_METER_CURRENT_SESSION or "Current Segment",
        sessionType = DamageMeterSessionType.Current,
    }

    return entries
end

local function IsSessionDropdownEntrySelected(entry)
    if entry.sessionID then
        return state.sessionID == entry.sessionID
    end

    return state.sessionID == nil
        and state.sessionType == entry.sessionType
end

local function ResetData()
    HidePopups()
    if Module.CloseSourceDetails then Module:CloseSourceDetails() end

    percentageSnapshots = {}
    UI:CancelOutOfCombat("damageMeter.percentages")
    state.sessionID = nil
    state.sessionType = DamageMeterSessionType.Overall

    C_DamageMeter.ResetAllCombatSessions()
    QueueUpdate()
end

local function ToggleMinimized()
    state.minimized = not state.minimized
    HidePopups()

    if state.minimized then
        if Module.CloseSourceDetails then Module:CloseSourceDetails() end
        frame.body:Hide()
        frame.columnHeader:Hide()
        frame:SetHeight(Layout.HEADER_HEIGHT)
        Components:StyleExpandButton(frame.minimizeButton, false)
    else
        frame.columnHeader:Show()
        frame.body:Show()
        frame:SetHeight(Layout.HEIGHT)
        Components:StyleExpandButton(frame.minimizeButton, true)
        QueueUpdate()
    end
end

local function ApplyPosition()
    if not frame then
        return
    end

    frame:ClearAllPoints()
    frame:SetPoint(
        "BOTTOMRIGHT",
        UIParent,
        "BOTTOMRIGHT",
        0,
        UI:GetBottomInset()
    )
end

local function SuppressBlizzardDamageMeter()
    UI:KeepFrameHidden(DamageMeter)
end

local function CreateColumnHeader()
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint(
        "TOPLEFT",
        frame.header,
        "BOTTOMLEFT",
        0,
        0
    )
    header:SetPoint(
        "TOPRIGHT",
        frame.header,
        "BOTTOMRIGHT",
        0,
        0
    )
    header:SetHeight(Layout.COLUMN_HEADER_HEIGHT)

    local background = CreateBackground(header, 0.72)
    Styles:SetColor(background, Palette.panelStrong, 0.72)

    local name = header:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    name:SetText("Name")
    ApplyMeterText(name, Styles.FontSize.DamageMeter, Palette.muted)

    header.name = name
    header.values = {}
    header.separators = {}
    header.hitboxes = {}

    for columnIndex = 1, 5 do
        local text = header:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontNormalSmall"
        )
        text:SetJustifyH("RIGHT")
        ApplyMeterText(text, Styles.FontSize.DamageMeter, Palette.gold)

        local hitbox = CreateFrame("Button", nil, header)
        hitbox:SetFrameLevel(header:GetFrameLevel() + 5)
        hitbox:SetScript("OnEnter", function(self)
            if not self.tooltipText then
                return
            end

            GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
            GameTooltip:SetText(self.tooltipText)
            GameTooltip:Show()
        end)
        hitbox:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        header.values[columnIndex] = text
        header.hitboxes[columnIndex] = hitbox
        header.separators[columnIndex] =
            CreateVerticalSeparator(header)
    end

    local bottom = header:CreateTexture(nil, "OVERLAY")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    bottom:SetHeight(1)
    Styles:SetColor(bottom, Palette.border)

    frame.columnHeader = header
end

local function CreateFrameUI()
    if frame then
        return
    end

    frame = CreateFrame("Frame", "KamiUIDamageMeter", UIParent)
    frame:SetSize(Layout.WIDTH, Layout.HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(50)
    frame:EnableMouse(true)

    frame.KamiMetallicPanel = Components:ApplyMetallicPanel(frame, {
        sliceSize = 8,
        frameColor = Palette:GetPlayerClassTint(),
        backgroundColor = { 0.02, 0.02, 0.025,
            Styles.State.damageMeterBackgroundAlpha },
    })

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(Layout.HEADER_HEIGHT - 1)

    local minimizeButton = CreateFrame("Button", nil, header)
    minimizeButton:SetSize(20, Layout.HEADER_HEIGHT - 2)
    Components:StyleExpandButton(minimizeButton, true)
    minimizeButton:SetPoint("RIGHT", header, "RIGHT", 0, 0)
    minimizeButton:SetScript("OnClick", ToggleMinimized)

    local resetButton = CreateFlatButton(
        header,
        "Reset",
        44,
        {
            frameColor = { 0.90, 0.24, 0.28, 1.00 },
            textColor = { 1.00, 0.74, 0.74, 1.00 },
        }
    )
    resetButton:SetPoint("RIGHT", minimizeButton, "LEFT", -2, 0)
    resetButton:SetScript("OnClick", ResetData)

    local sessionButton = CreateFlatButton(header, "Overall  v", 112)
    sessionButton:SetPoint("RIGHT", resetButton, "LEFT", -2, 0)

    local viewButton = CreateFlatButton(header, "Damage  v", 1)
    viewButton:SetPoint("LEFT", header, "LEFT", 0, 0)
    viewButton:SetPoint("RIGHT", sessionButton, "LEFT", -2, 0)

    frame.header = header
    frame.viewButton = viewButton
    frame.sessionButton = sessionButton

    local dropdownOptions = {
        styleButton = false,
        metallicMenu = true,
        menuFrameColor = Palette:GetPlayerClassTint(),
        direction = "up",
        menuParent = frame,
        anchor = header,
        menuWidth = 230,
        menuFrameStrata = "DIALOG",
        menuFrameLevel = frame:GetFrameLevel() + 100,
        rowHeight = Layout.POPUP_ROW_HEIGHT,
        inset = 4,
        textInset = 7,
        backgroundColor = { 0.02, 0.02, 0.025, 0.96 },
        borderColor = Palette.border,
        rowBackgroundColor = Palette.panel,
        rowBackgroundAlpha = 0.55,
        selectedBackgroundColor = Palette.panelStrong,
        selectedBackgroundAlpha = 0.85,
        rowBorder = true,
        rowBorderColor = Palette.border,
        fontSize = Styles.FontSize.DamageMeter,
        textColor = Palette.text,
        arrowText = "  v",
        closeWith = frame,
        styleRow = function(button)
            ApplyMeterText(
                button.text,
                Styles.FontSize.DamageMeter,
                Palette.text
            )
        end,
    }

    local viewOptions = {}

    for key, value in pairs(dropdownOptions) do
        viewOptions[key] = value
    end

    viewOptions.button = viewButton
    viewOptions.align = "left"
    viewOptions.getButtonText = function()
        return GetView().label
    end
    viewOptions.getEntries = GetViewDropdownEntries
    viewOptions.isSelected = function(entry)
        return state.view == entry.viewKey
    end
    viewOptions.onSelect = function(entry)
        if Module.CloseSourceDetails then Module:CloseSourceDetails() end
        state.view = entry.viewKey
        QueueUpdate()
    end
    viewDropdown = Components:CreateDropdown(frame, viewOptions)

    local sessionOptions = {}

    for key, value in pairs(dropdownOptions) do
        sessionOptions[key] = value
    end

    sessionOptions.button = sessionButton
    sessionOptions.align = "right"
    sessionOptions.getButtonText = GetSessionLabel
    sessionOptions.getEntries = GetSessionDropdownEntries
    sessionOptions.isSelected = IsSessionDropdownEntrySelected
    sessionOptions.onSelect = function(entry)
        if Module.CloseSourceDetails then Module:CloseSourceDetails() end
        state.sessionID = entry.sessionID
        state.sessionType = entry.sessionType
            or DamageMeterSessionType.Overall
        QueueUpdate()
    end
    sessionDropdown = Components:CreateDropdown(
        frame,
        sessionOptions
    )
    frame.resetButton = resetButton
    frame.minimizeButton = minimizeButton

    CreateColumnHeader()

    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint(
        "TOPLEFT",
        frame.columnHeader,
        "BOTTOMLEFT",
        0,
        0
    )
    body:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.body = body

    for index = 1, Layout.MAX_ROWS do
        CreateRow(index)
    end

    local scrollbar = CreateFrame("Slider", nil, body)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPRIGHT", body, "TOPRIGHT", -1, -2)
    scrollbar:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -1, 2)
    scrollbar:SetMinMaxValues(0, 1)
    scrollbar:SetValueStep(1)
    scrollbar:SetObeyStepOnDrag(true)
    Components:StyleScrollBar(scrollbar)
    scrollbar:Hide()
    frame.scrollbar = scrollbar

    local function ScrollTo(value)
        if syncingScroll then return end
        local offset = math.max(0, math.min(scrollMax, math.floor(value + 0.5)))
        if offset == scrollOffset then return end
        scrollOffset = offset
        if Module.CloseSourceDetails then Module:CloseSourceDetails() end
        UpdateRows()
    end
    scrollbar:SetScript("OnValueChanged", function(_, value)
        ScrollTo(value)
    end)
    local function OnWheel(_, delta)
        ScrollTo(scrollOffset - delta)
    end
    body:EnableMouseWheel(true)
    body:SetScript("OnMouseWheel", OnWheel)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript("OnMouseWheel", OnWheel)
    for _, row in ipairs(rows) do
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", OnWheel)
    end

    LayoutColumns()
    ApplyPosition()
end

function Module:GetMainFrame()
    return frame
end

function Module:Initialize()
    if not C_DamageMeter
        or not DamageMeterType
        or not DamageMeterSessionType
    then
        return
    end

    CreateFrameUI()
    QueueUpdate()
    SuppressBlizzardDamageMeter()

    UI:RegisterBottomInsetCallback(function()
        ApplyPosition()
    end)

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        QueueUpdate()
        SuppressBlizzardDamageMeter()
    end)

    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_DamageMeter" then
            SuppressBlizzardDamageMeter()
        end
    end)

    UI:RegisterEvent("DAMAGE_METER_COMBAT_SESSION_UPDATED", QueueUpdate)
    UI:RegisterEvent("DAMAGE_METER_CURRENT_SESSION_UPDATED", QueueUpdate)
    -- The protected per-source data can become readable when combat ends,
    -- even if Blizzard does not send another meter-session update.
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", QueueUpdate)

    UI:RegisterEvent("DAMAGE_METER_RESET", function()
        if Module.CloseSourceDetails then Module:CloseSourceDetails() end
        percentageSnapshots = {}
        UI:CancelOutOfCombat("damageMeter.percentages")
        state.sessionID = nil
        state.sessionType = DamageMeterSessionType.Overall
        QueueUpdate()
    end)
end

Module:Initialize()
