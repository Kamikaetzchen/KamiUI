local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components

local Module = UI:NewModule("ObjectiveTracker", "KamiUI_ObjectiveTracker")

Module.providers = {}
Module.providerOrder = {}

local Layout = UI.Layout.ObjectiveTracker

local characterDatabase

local function GetDatabase()
    return characterDatabase
end

local function LoadCharacterDatabase(key)
    local root = UI:GetDatabase("objectiveTracker", { characters = {} })
    local db = root.characters[key]
    if type(db) == "table" then
        db.collapsedSections = db.collapsedSections or {}
        return db
    end

    -- Preserve the former account settings as a first-visit template.
    -- Copy nested tables so subsequent changes never affect other chars.
    db = {
        minimized = root.minimized == true,
        heightLimited = root.heightLimited ~= false,
        collapsedSections = {},
    }
    for id, collapsed in pairs(root.collapsedSections or {}) do
        db.collapsedSections[id] = collapsed == true
    end
    if type(root.position) == "table" then
        db.position = {}
        for field, value in pairs(root.position) do
            db.position[field] = value
        end
    end
    root.characters[key] = db
    return db
end

local function SavePosition(frame)
    local centerX = frame:GetCenter()
    local parentCenterX = UIParent:GetCenter()
    local top = frame:GetTop()
    local parentTop = UIParent:GetTop()

    if not centerX or not parentCenterX or not top or not parentTop then
        return
    end

    local anchor
    local x

    if centerX < parentCenterX then
        local left = frame:GetLeft()
        local parentLeft = UIParent:GetLeft()

        if not left or not parentLeft then
            return
        end

        anchor = "TOPLEFT"
        x = left - parentLeft
    else
        local right = frame:GetRight()
        local parentRight = UIParent:GetRight()

        if not right or not parentRight then
            return
        end

        anchor = "TOPRIGHT"
        x = right - parentRight
    end

    local y = top - parentTop

    frame:ClearAllPoints()
    frame:SetPoint(anchor, UIParent, anchor, x, y)

    GetDatabase().position = {
        anchor = anchor,
        x = x,
        y = y,
    }
end

local function ApplySavedPosition(frame)
    local position = GetDatabase().position

    frame:ClearAllPoints()

    if position
        and (position.anchor == "TOPLEFT"
            or position.anchor == "TOPRIGHT")
    then
        frame:SetPoint(
            position.anchor,
            UIParent,
            position.anchor,
            position.x or 0,
            position.y or -160
        )
    elseif position then
        frame:SetPoint(
            position.point or "TOPRIGHT",
            UIParent,
            position.relativePoint or "TOPRIGHT",
            position.x or -40,
            position.y or -160
        )
        Module.positionNeedsMigration = true
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -40, -160)
    end
end

local function HideBlizzardTracker()
    UI:KeepFrameHidden(_G.ObjectiveTrackerFrame)
end

local trackerHideQueued = false
local function QueueHideBlizzardTracker()
    if trackerHideQueued then return end
    trackerHideQueued = true
    C_Timer.After(0, function()
        trackerHideQueued = false
        HideBlizzardTracker()
    end)
end

local function OpenQuest(questID)
    if not questID then
        return
    end

    -- QuestMapFrame_OpenToQuestDetails creates map pins through Blizzard's
    -- protected SetPassThroughButtons path. Opening it from an addon click
    -- during combat triggers ADDON_ACTION_BLOCKED, so ignore that click.
    if InCombatLockdown and InCombatLockdown() then
        return
    end

    if QuestMapFrame_OpenToQuestDetails then
        QuestMapFrame_OpenToQuestDetails(questID)
        return
    end

    if C_QuestLog and C_QuestLog.SetSelectedQuest then
        C_QuestLog.SetSelectedQuest(questID)
    end

    if ToggleQuestLog then
        ToggleQuestLog()
    end
end

local function GetSuperTrackedQuestID()
    if C_SuperTrack
        and C_SuperTrack.GetSuperTrackedQuestID
    then
        return C_SuperTrack.GetSuperTrackedQuestID()
    end

    return nil
end

local function ToggleSuperTrackedQuest(questID)
    if not questID
        or not C_SuperTrack
        or not C_SuperTrack.SetSuperTrackedQuestID
    then
        return
    end

    local current = GetSuperTrackedQuestID()

    C_SuperTrack.SetSuperTrackedQuestID(
        current == questID and 0 or questID
    )

    Module:Refresh()
end

local function CreateQuestRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(18)
    row:RegisterForClicks("LeftButtonUp")

    local selectButton = Components:CreateRadioButton(
        row,
        {
            size = Layout.QUEST_SELECT_SIZE,
        }
    )
    selectButton:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -3)
    selectButton:RegisterForClicks("LeftButtonUp")

    selectButton:SetScript("OnClick", function()
        ToggleSuperTrackedQuest(row.questID)
    end)

    selectButton:SetScript("OnEnter", function()
        GameTooltip:SetOwner(
            selectButton,
            "ANCHOR_CURSOR_RIGHT"
        )
        GameTooltip:SetText(
            row.questID == GetSuperTrackedQuestID()
                and "Stop tracking quest"
                or "Track quest"
        )
        GameTooltip:Show()
    end)

    selectButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.selectButton = selectButton

    local level = row:CreateFontString(nil, "OVERLAY")
    level:SetPoint(
        "TOPLEFT",
        selectButton,
        "TOPRIGHT",
        Layout.QUEST_SELECT_GAP,
        2
    )
    level:SetWidth(Layout.QUEST_LEVEL_WIDTH)
    level:SetJustifyH("RIGHT")
    level:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    row.level = level

    local title = row:CreateFontString(nil, "OVERLAY")
    title:SetPoint(
        "TOPLEFT",
        level,
        "TOPRIGHT",
        Layout.QUEST_TITLE_GAP,
        0
    )
    title:SetWidth(
        Layout.PANEL_WIDTH
            - Layout.SECTION_INDENT
            - Layout.QUEST_INDENT
            - Layout.QUEST_SELECT_SIZE
            - Layout.QUEST_SELECT_GAP
            - Layout.QUEST_LEVEL_WIDTH
            - Layout.QUEST_TITLE_GAP
            - Layout.CONTENT_PADDING
            - 4
    )
    title:SetJustifyH("LEFT")
    title:SetJustifyV("TOP")
    title:SetWordWrap(true)
    title:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
    title:SetTextColor(unpack(Palette.text))
    row.title = title

    local itemButton = CreateFrame(
        "Button",
        nil,
        row,
        "SecureActionButtonTemplate"
    )
    itemButton:SetSize(Layout.QUEST_ITEM_SIZE, Layout.QUEST_ITEM_SIZE)
    itemButton:SetPoint("TOPRIGHT", row, "TOPRIGHT", -1, -1)
    -- SecureActionButtonTemplate needs both mouse phases on Forever's
    -- modern client. Registering only LeftButtonUp can show the item and
    -- tooltip but never trigger its protected use action.
    itemButton:RegisterForClicks("AnyDown", "AnyUp")
    -- Match the working RadialMenu secure item buttons: use on release,
    -- regardless of the player's ActionButtonUseKeyDown setting.
    itemButton:SetAttribute("useOnKeyDown", false)
    itemButton:SetAttribute("type", "item")
    itemButton:Hide()

    local itemBorder = itemButton:CreateTexture(nil, "BACKGROUND")
    itemBorder:SetAllPoints()
    itemBorder:SetColorTexture(0, 0, 0, 0.85)

    local itemIcon = itemButton:CreateTexture(nil, "ARTWORK")
    itemIcon:SetPoint("TOPLEFT", itemButton, "TOPLEFT", 1, -1)
    itemIcon:SetPoint("BOTTOMRIGHT", itemButton, "BOTTOMRIGHT", -1, 1)
    itemIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    itemButton.icon = itemIcon

    local itemCount = itemButton:CreateFontString(nil, "OVERLAY")
    itemCount:SetPoint("BOTTOMRIGHT", itemButton, "BOTTOMRIGHT", -1, 1)
    itemCount:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
    itemCount:SetJustifyH("RIGHT")
    itemButton.count = itemCount

    itemButton:SetScript("OnEnter", function(self)
        if not self.itemLink then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetHyperlink(self.itemLink)
        GameTooltip:Show()
    end)

    itemButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    row.itemButton = itemButton

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetPoint("TOPLEFT", row, "TOPLEFT", -2, 1)
    highlight:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 2, -1)
    highlight:SetColorTexture(1, 1, 1, 0.05)

    row.objectives = {}
    row.objectiveCounts = {}

    row:SetScript("OnClick", function(self)
        if self.onClick then
            self.onClick(self)
        elseif self.questID then
            OpenQuest(self.questID)
        end
    end)

    return row
end

local function GetObjectiveFont(row, index)
    local text = row.objectives[index]

    if text then
        return text
    end

    text = row:CreateFontString(nil, "OVERLAY")
    text:SetPoint("LEFT", row, "LEFT", (Layout.QUEST_SELECT_SIZE + Layout.QUEST_SELECT_GAP + Layout.QUEST_LEVEL_WIDTH + Layout.QUEST_TITLE_GAP), 0)
    text:SetWidth(
        Layout.PANEL_WIDTH
            - Layout.SECTION_INDENT
            - Layout.QUEST_INDENT
            - (Layout.QUEST_SELECT_SIZE + Layout.QUEST_SELECT_GAP + Layout.QUEST_LEVEL_WIDTH + Layout.QUEST_TITLE_GAP)
            - Layout.CONTENT_PADDING
            - 4
    )
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    text:SetFont("Fonts\\FRIZQT__.TTF",
        Styles.FontSize.ObjectiveTracker, "OUTLINE")
    row.objectives[index] = text

    return text
end

local function GetObjectiveCountFont(row, index)
    local count = row.objectiveCounts[index]

    if count then
        return count
    end

    count = row:CreateFontString(nil, "OVERLAY")
    count:SetWidth(Layout.OBJECTIVE_COUNT_WIDTH)
    count:SetJustifyH("RIGHT")
    count:SetJustifyV("TOP")
    count:SetWordWrap(false)
    count:SetFont("Fonts\\FRIZQT__.TTF",
        Styles.FontSize.ObjectiveTracker, "OUTLINE")
    row.objectiveCounts[index] = count

    return count
end

local function UpdateQuestItemButton(row, questItem)
    local button = row.itemButton

    if not button then
        return
    end

    if not questItem or not questItem.link then
        button.itemLink = nil
        button.icon:SetTexture(nil)
        button.count:SetText("")

        if not InCombatLockdown or not InCombatLockdown() then
            button:SetAttribute("item", nil)
            button:Hide()
        else
            UI:RunOutOfCombat("objectiveTracker.layout", function()
                Module:Refresh()
            end)
        end

        return
    end

    button.itemLink = questItem.link
    button.icon:SetTexture(questItem.texture)

    local charges = tonumber(questItem.charges) or 0
    button.count:SetText(charges > 0 and charges or "")

    if not InCombatLockdown or not InCombatLockdown() then
        button:SetAttribute("item", questItem.link)
        button:Show()
    else
        local currentItem = button:GetAttribute("item")

        if UI:CanAccessValue(currentItem)
            and currentItem == questItem.link then
            -- The existing secure action is still valid.
        else
            UI:RunOutOfCombat("objectiveTracker.layout", function()
                Module:Refresh()
            end)
        end
    end
end

-- Append the live countdown to the existing title FontString so the
-- remaining time wraps naturally with long quest names, and only the timer
-- has red text. Refreshing the whole tracker every second would touch
-- protected quest-item buttons during combat.
local function FormatQuestCountdown(seconds)
    local minutes = math.floor(seconds / 60)
    local remainder = seconds % 60
    if minutes >= 60 then
        local hours = math.floor(minutes / 60)
        return string.format("%d:%02d:%02d", hours, minutes % 60, remainder)
    end
    return string.format("%d:%02d", minutes, remainder)
end

local function UpdateQuestTimerTitle(row, now)
    if not row.timerDeadline then return end

    local seconds = math.max(0, math.ceil(row.timerDeadline - now))
    if row.timerDisplaySeconds == seconds then return end
    row.timerDisplaySeconds = seconds

    row.title:SetText(
        row.questTitle .. " |cffff4040("
            .. FormatQuestCountdown(seconds) .. ")|r"
    )
end

local function UpdateQuestRow(row, item, y)
    row:ClearAllPoints()
    row:SetPoint(
        "TOPLEFT",
        row:GetParent(),
        "TOPLEFT",
        Layout.QUEST_INDENT,
        -y
    )
    row:SetWidth(
        Layout.PANEL_WIDTH
            - Layout.SECTION_INDENT
            - Layout.QUEST_INDENT
            - Layout.CONTENT_PADDING
            - 2
    )
    row.questID = item.questID
    row.onClick = item.onClick

    local showQuestControls = item.showQuestControls ~= false
    local titleWidth

    row.title:ClearAllPoints()

    if showQuestControls then
        local level = tonumber(item.level) or 0
        local difficultyColor =
            Palette:GetLevelDifficultyColor(level)

        row.selectButton:Show()
        row.level:Show()
        row.level:SetText(
            level > 0
                and string.format(
                    "[%d%s]", level, item.isElite and "+" or ""
                )
                or "[?]"
        )
        Styles:SetTextColor(row.level, difficultyColor)
        Styles:SetTextColor(row.title, difficultyColor)
        Components:SetToggleState(
            row.selectButton,
            item.questID == GetSuperTrackedQuestID(),
            true
        )

        row.title:SetPoint(
            "TOPLEFT",
            row.level,
            "TOPRIGHT",
            Layout.QUEST_TITLE_GAP,
            0
        )

        titleWidth =
            Layout.PANEL_WIDTH
                - Layout.SECTION_INDENT
                - Layout.QUEST_INDENT
                - Layout.QUEST_SELECT_SIZE
                - Layout.QUEST_SELECT_GAP
                - Layout.QUEST_LEVEL_WIDTH
                - Layout.QUEST_TITLE_GAP
                - Layout.CONTENT_PADDING
                - 4
    else
        Components:SetToggleState(
            row.selectButton,
            false,
            true
        )
        row.selectButton:Hide()
        row.level:Hide()
        Styles:SetTextColor(row.title, Palette.text)

        row.title:SetPoint(
            "TOPLEFT",
            row,
            "TOPLEFT",
            4,
            0
        )

        titleWidth =
            Layout.PANEL_WIDTH
                - Layout.SECTION_INDENT
                - Layout.QUEST_INDENT
                - Layout.CONTENT_PADDING
                - 10
    end

    row.questTitle = item.title or "Unknown"
    row.timerDeadline = item.timerDeadline
    row.timerDisplaySeconds = nil
    if row.timerDeadline then
        UpdateQuestTimerTitle(row, GetTime())
    else
        row.title:SetText(row.questTitle)
    end
    UpdateQuestItemButton(row, item.questItem)

    if item.questItem then
        titleWidth = titleWidth
            - Layout.QUEST_ITEM_SIZE
            - Layout.QUEST_ITEM_GAP
    end

    row.title:SetWidth(titleWidth)

    local titleHeight = math.max(14, math.ceil(row.title:GetStringHeight() or 14))
    local height = titleHeight

    local objectiveIndent = showQuestControls
        and (Layout.QUEST_SELECT_SIZE + Layout.QUEST_SELECT_GAP + Layout.QUEST_LEVEL_WIDTH + Layout.QUEST_TITLE_GAP)
        or (item.objectiveIndent or 14)

    for index, objective in ipairs(item.objectives or {}) do
        local text = GetObjectiveFont(row, index)
        local count = GetObjectiveCountFont(row, index)
        local hasCount =
            objective.countText ~= nil
            and objective.countText ~= ""
        local textWidth =
            Layout.PANEL_WIDTH
                - Layout.SECTION_INDENT
                - Layout.QUEST_INDENT
                - objectiveIndent
                - Layout.CONTENT_PADDING
                - 4

        if hasCount then
            textWidth = textWidth
                - Layout.OBJECTIVE_COUNT_WIDTH
                - Layout.OBJECTIVE_COUNT_GAP
        end

        text:SetWidth(textWidth)
        text:ClearAllPoints()

        if index > 1 then
            local previousText = row.objectives[index - 1]
            local previousObjective =
                item.objectives[index - 1] or {}
            local previousHasCount =
                previousObjective.countText ~= nil
                and previousObjective.countText ~= ""
            local currentOffset = hasCount
                and Layout.OBJECTIVE_COUNT_WIDTH
                    + Layout.OBJECTIVE_COUNT_GAP
                or 0
            local previousOffset = previousHasCount
                and Layout.OBJECTIVE_COUNT_WIDTH
                    + Layout.OBJECTIVE_COUNT_GAP
                or 0

            text:SetPoint(
                "TOPLEFT",
                previousText,
                "BOTTOMLEFT",
                currentOffset - previousOffset,
                -Layout.OBJECTIVE_SPACING
            )
        else
            text:SetPoint(
                "TOPLEFT",
                row,
                "TOPLEFT",
                objectiveIndent
                    + (hasCount
                        and Layout.OBJECTIVE_COUNT_WIDTH
                            + Layout.OBJECTIVE_COUNT_GAP
                        or 0),
                -titleHeight
            )
        end

        if hasCount then
            count:ClearAllPoints()
            count:SetPoint(
                "TOPRIGHT",
                text,
                "TOPLEFT",
                -Layout.OBJECTIVE_COUNT_GAP,
                0
            )
            count:SetText(objective.countText)
            count:Show()
            text:SetText(objective.text or "")
        else
            count:Hide()
            text:SetText("- " .. (objective.text or ""))
        end

        if objective.finished then
            text:SetTextColor(unpack(Palette.success))
            count:SetTextColor(unpack(Palette.success))
        else
            text:SetTextColor(unpack(Palette.objectiveTracker.text))
            count:SetTextColor(unpack(Palette.objectiveTracker.text))
        end

        text:Show()

        local objectiveHeight =
            math.ceil(text:GetStringHeight() or 0)

        if objectiveHeight <= 0 then
            objectiveHeight = 10
        end

        height = height
            + (index == 1 and 0 or Layout.OBJECTIVE_SPACING)
            + objectiveHeight
    end

    for index = #(item.objectives or {}) + 1, #row.objectives do
        row.objectives[index]:Hide()

        if row.objectiveCounts[index] then
            row.objectiveCounts[index]:Hide()
        end
    end

    row:SetHeight(height)

    return height
end

local function CreateSection(parent, id)
    local section = CreateFrame("Frame", nil, parent)
    section.id = id

    local header = Components:CreateSection(section, {
        text = id,
        collapsible = true,
        expanded = true,
        height = Layout.SECTION_HEADER_HEIGHT,
        inset = 0,
        backgroundAlpha = 0,
    })
    -- Components:CreateSection uses a truthy alpha fallback, so force the
    -- transparent state on its actual texture (0 would be ignored there).
    if header.background then header.background:SetAlpha(0) end
    header:SetPoint("TOPLEFT")
    header:SetPoint("TOPRIGHT")
    header:RegisterForClicks("LeftButtonUp")

    header:SetScript("OnClick", function()
        local db = GetDatabase()
        db.collapsedSections[id] = not db.collapsedSections[id]
        Module:Refresh()
    end)

    section.header = header
    section.rows = {}

    return section
end

function Module:RegisterProvider(id, provider)
    if not id or not provider then
        return
    end

    if not self.providers[id] then
        self.providerOrder[#self.providerOrder + 1] = id
    end

    self.providers[id] = provider

    table.sort(self.providerOrder, function(left, right)
        local leftProvider = self.providers[left] or {}
        local rightProvider = self.providers[right] or {}

        return (leftProvider.order or 100)
            < (rightProvider.order or 100)
    end)

    if self.initialized then
        self:Refresh()
    end
end

local function UpdateHeightModeButton(frame)
    if not frame or not frame.heightModeButton then
        return
    end

    local limited = GetDatabase().heightLimited ~= false

    Components:SetButtonText(
        frame.heightModeButton,
        limited and "35%" or "75%"
    )
end

function Module:SetHeightLimited(limited)
    GetDatabase().heightLimited = limited ~= false

    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("objectiveTracker.layout", function()
            Module:SetHeightLimited(GetDatabase().heightLimited)
        end)
        return
    end

    if self.frame then
        UpdateHeightModeButton(self.frame)
        self:Refresh()
    end
end

function Module:ToggleHeightLimited()
    self:SetHeightLimited(
        GetDatabase().heightLimited == false
    )
end

function Module:SetMinimized(minimized)
    local db = GetDatabase()
    db.minimized = minimized == true

    -- Quest-item buttons are secure children. Resizing or showing their
    -- containing frames during combat is protected as well.
    if InCombatLockdown and InCombatLockdown() then
        UI:RunOutOfCombat("objectiveTracker.layout", function()
            Module:SetMinimized(GetDatabase().minimized)
        end)
        return
    end

    if not self.frame then
        return
    end

    self.frame.content:SetShown(not db.minimized)
    Components:StyleExpandButton(self.frame.toggle, not db.minimized)
    self.frame.heightModeButton:SetShown(not db.minimized)
    self.frame:SetWidth(db.minimized and Layout.COLLAPSED_WIDTH or Layout.PANEL_WIDTH)

    if db.minimized then
        self.frame:SetHeight(Layout.HEADER_HEIGHT)

        if self.frame.scrollFrame then
            self.frame.scrollFrame:SetVerticalScroll(0)
        end

        if self.frame.scrollbar then
            self.frame.scrollbar:SetValue(0)
            self.frame.scrollbar:Hide()
        end
    else
        self:Refresh()
    end
end

function Module:ToggleMinimized()
    self:SetMinimized(not GetDatabase().minimized)
end

-- Never reparent or re-anchor quest rows containing protected buttons in
-- combat. Repaint only already allocated text and counters, by quest ID.
-- New/reordered quests and action attribute changes are replayed afterward.
-- Only rebuild the tracker when monitored quest data actually changed.
-- Exclude countdown deadlines: they continuously decrease independently.
local function GetQuestSnapshot(items)
    local parts = {}

    for _, item in ipairs(items or {}) do
        parts[#parts + 1] = tostring(item.questID or "")
        parts[#parts + 1] = item.title or ""
        parts[#parts + 1] = tostring(item.level or "")
        parts[#parts + 1] = item.isElite and "1" or "0"
        local questItem = item.questItem
        parts[#parts + 1] = questItem and questItem.link or ""
        parts[#parts + 1] = tostring(questItem and questItem.charges or "")

        for _, objective in ipairs(item.objectives or {}) do
            parts[#parts + 1] = objective.text or ""
            parts[#parts + 1] = objective.finished and "1" or "0"
            parts[#parts + 1] = objective.countText or ""
        end
        parts[#parts + 1] = "\30"
    end

    return table.concat(parts, "\31")
end

function Module:RefreshLive()
    local frame = self.frame
    if not frame or GetDatabase().minimized then return end
    local provider = self.providers and self.providers.quests
    local section = frame.sections and frame.sections.quests
    if not provider or not section then return end
    local data = provider:GetSection()
    if not data or not data.items then return end
    local items = {}
    self.hasQuestTimers = false
    for _, item in ipairs(data.items) do
        if item.questID then items[item.questID] = item end
    end

    for _, row in ipairs(section.rows) do
        local item = row.questID and items[row.questID]
        if row:IsShown() and item then
            row.questTitle = item.title or row.questTitle or "Unknown"
            local level = tonumber(item.level) or 0
            Styles:SetTextColor(
                row.title, Palette:GetLevelDifficultyColor(level))
            row.timerDeadline = item.timerDeadline
            row.timerDisplaySeconds = nil
            if row.timerDeadline then
                self.hasQuestTimers = true
                UpdateQuestTimerTitle(row, GetTime())
            else
                row.title:SetText(row.questTitle)
            end

            for index, objective in ipairs(item.objectives or {}) do
                local text = row.objectives[index]
                local count = row.objectiveCounts[index]
                if text then
                    local hasCount = objective.countText ~= nil
                        and objective.countText ~= ""
                    text:SetText((hasCount and "" or "- ")
                        .. (objective.text or ""))
                    text:SetTextColor(unpack(objective.finished
                        and Palette.success or Palette.objectiveTracker.text))
                    if count then
                        count:SetText(hasCount and objective.countText or "")
                        count:SetTextColor(unpack(objective.finished
                            and Palette.success or Palette.objectiveTracker.text))
                    end
                end
            end

            -- Do not replace or reveal secured actions in combat. A matching
            -- link means the already-configured click continues to work.
            local button = row.itemButton
            local questItem = item.questItem
            if button then
                local action = button:GetAttribute("item")
                local desired = questItem and questItem.link
                if UI:CanAccessValue(action)
                    and UI:CanAccessValue(desired)
                    and action == desired and desired then
                    button.itemLink = desired
                    button.icon:SetTexture(questItem.texture)
                    local charges = tonumber(questItem.charges) or 0
                    button.count:SetText(charges > 0 and charges or "")
                end
            end
        end
    end
end

function Module:Refresh()
    local frame = self.frame

    if not frame then
        return
    end

    -- Layout, row creation and visibility changes may affect protected
    -- SecureActionButtonTemplate quest-item children. Never perform these
    -- operations in combat; coalesce them into one post-combat refresh.
    if InCombatLockdown and InCombatLockdown() then
        self:RefreshLive()
        UI:RunOutOfCombat("objectiveTracker.layout", function()
            Module:Refresh()
        end)
        return
    end

    UI:CancelOutOfCombat("objectiveTracker.layout")
    self.hasQuestTimers = false

    -- Apply any deferred minimize/height-mode settings before laying out rows.
    UpdateHeightModeButton(frame)
    Components:StyleExpandButton(frame.toggle, not GetDatabase().minimized)
    frame.heightModeButton:SetShown(not GetDatabase().minimized)

    if GetDatabase().minimized then
        frame:SetWidth(Layout.COLLAPSED_WIDTH)
        frame:SetHeight(Layout.HEADER_HEIGHT)
        frame.content:Hide()
        return
    end

    frame:SetWidth(Layout.PANEL_WIDTH)
    frame.content:Show()

    local y = 0
    local shownSections = 0

    for _, id in ipairs(self.providerOrder) do
        local provider = self.providers[id]
        local data = provider
            and provider.GetSection
            and provider:GetSection()
        local section = frame.sections[id]
        if id == "quests" then
            self.questSnapshot = GetQuestSnapshot(data and data.items)
        end

        if data and data.items and #data.items > 0 then
            if not section then
                section = CreateSection(frame.content, id)
                frame.sections[id] = section
            end

            section:ClearAllPoints()
            section:SetPoint(
                "TOPLEFT",
                frame.content,
                "TOPLEFT",
                Layout.SECTION_INDENT,
                -y
            )
            section:SetWidth(Layout.PANEL_WIDTH - Layout.SECTION_INDENT - 2)
            section.header:SetSectionText(data.title or id)
            section:Show()

            local collapsed = GetDatabase().collapsedSections[id] == true
            section.header:SetExpanded(not collapsed)

            local sectionHeight = Layout.SECTION_HEADER_HEIGHT
            local rowY = Layout.SECTION_HEADER_HEIGHT + 3

            if collapsed then
                for _, row in ipairs(section.rows) do
                    row:Hide()
                end
            else
                for index, item in ipairs(data.items) do
                    local row = section.rows[index]

                    if not row then
                        row = CreateQuestRow(section)
                        section.rows[index] = row
                    end

                    row:Show()
                    local rowHeight = UpdateQuestRow(row, item, rowY)
                    if id == "quests" and row.timerDeadline then
                        self.hasQuestTimers = true
                    end
                    rowY = rowY + rowHeight + Layout.QUEST_SPACING
                    sectionHeight = rowY
                end

                for index = #data.items + 1, #section.rows do
                    section.rows[index]:Hide()
                end
            end

            section:SetHeight(sectionHeight)
            y = y + sectionHeight + 4
            shownSections = shownSections + 1
        elseif section then
            section:Hide()
        end
    end

    frame.empty:SetShown(shownSections == 0)

    if shownSections == 0 then
        y = 24
    end

    local contentHeight = y + Layout.CONTENT_PADDING
    local viewportHeight = contentHeight

    -- Both height modes cap the tracker to avoid overlapping the chat.
    -- Keep the stored boolean so existing 35%/expanded preferences survive.
    local heightRatio = GetDatabase().heightLimited ~= false
        and Layout.MAX_HEIGHT_RATIO
        or Layout.EXPANDED_MAX_HEIGHT_RATIO
    local parentHeight = UIParent:GetHeight() or 0
    local maxFrameHeight = math.max(
        Layout.HEADER_HEIGHT + 40,
        math.floor(parentHeight * heightRatio)
    )

    viewportHeight = math.min(
        contentHeight,
        maxFrameHeight - Layout.HEADER_HEIGHT
    )

    local maxScroll = math.max(
        0,
        contentHeight - viewportHeight
    )

    frame.content:SetHeight(contentHeight)
    frame:SetHeight(Layout.HEADER_HEIGHT + viewportHeight)

    if frame.scrollbar then
        frame.scrollbar:SetMinMaxValues(0, maxScroll)

        if maxScroll > 0 then
            local current = math.min(
                frame.scrollbar:GetValue() or 0,
                maxScroll
            )
            frame.scrollbar:SetValue(current)
            frame.scrollFrame:SetVerticalScroll(current)

            if frame.scrollThumb then
                local trackHeight = math.max(
                    1,
                    frame.scrollbar:GetHeight() or 1
                )
                local thumbHeight = math.max(
                    20,
                    trackHeight
                        * viewportHeight
                        / math.max(contentHeight, 1)
                )
                frame.scrollThumb:SetHeight(
                    math.min(trackHeight, thumbHeight)
                )
            end

            frame.scrollbar:Show()
        else
            frame.scrollbar:SetValue(0)
            frame.scrollFrame:SetVerticalScroll(0)
            frame.scrollbar:Hide()
        end
    end
end

local function ScheduleRefresh()
    if Module.refreshPending then
        return
    end

    Module.refreshPending = true

    C_Timer.After(0, function()
        Module.refreshPending = false
        Module:Refresh()
    end)
end

-- Some Forever objective updates arrive before the quest log is fully
-- synchronized. A short second pass catches those without delaying the
-- immediate refresh.
local function ScheduleQuestProgressRefresh()
    ScheduleRefresh()

    if Module.progressRetryPending then return end
    Module.progressRetryPending = true
    C_Timer.After(0.15, function()
        Module.progressRetryPending = false
        ScheduleRefresh()
    end)
end

local function CreateFrameUI()
    local frame = CreateFrame(
        "Frame",
        "KamiUIObjectiveTrackerFrame",
        UIParent
    )

    frame:SetWidth(Layout.PANEL_WIDTH)
    frame:SetHeight(Layout.HEADER_HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)

    local header = CreateFrame("Button", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(Layout.HEADER_HEIGHT - 2)
    header:RegisterForClicks("LeftButtonUp")
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function(self)
        self.dragging = true

        -- Quest item buttons are secure children: the whole tracker
        -- cannot be moved by insecure addon code during combat.
        if InCombatLockdown and InCombatLockdown() then
            return
        end

        frame:StartMoving()
        self.kamiMoving = true
    end)
    header:SetScript("OnDragStop", function(self)
        if self.kamiMoving then
            if InCombatLockdown and InCombatLockdown() then
                -- Combat can start between mouse-down and mouse-up.
                -- Defer the protected stop/save until combat ends.
                self.kamiStopAfterCombat = true
            else
                frame:StopMovingOrSizing()
                SavePosition(frame)
                self.kamiMoving = nil
                self.kamiStopAfterCombat = nil
            end
        end

        C_Timer.After(0, function()
            self.dragging = false
        end)
    end)
    header:SetScript("OnClick", function(self)
        if self.dragging then
            return
        end

        Module:ToggleMinimized()
    end)
    frame.header = header

    local toggle = CreateFrame("Button", nil, header)
    toggle:SetSize(18, 18)
    toggle:SetPoint("LEFT", header, "LEFT", Layout.HEADER_INDENT, 0)
    Components:StyleExpandButton(toggle, true)
    toggle:SetScript("OnClick", function()
        Module:ToggleMinimized()
    end)
    frame.toggle = toggle

    local heightModeButton = CreateFrame("Button", nil, header)
    heightModeButton:SetSize(30, 18)
    heightModeButton:SetPoint("RIGHT", header, "RIGHT", -2, 0)
    heightModeButton:SetNormalFontObject("GameFontNormalSmall")
    Components:StyleButton(heightModeButton, {
        metallic = true,
        frameColor = Palette:GetPlayerClassTint(),
    })

    local heightModeText = heightModeButton:GetFontString()

    if heightModeText then
        heightModeText:SetFont(
            "Fonts\\FRIZQT__.TTF",
            8,
            "OUTLINE"
        )
    end
    heightModeButton:SetScript("OnClick", function()
        Module:ToggleHeightLimited()
    end)
    heightModeButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")

        if GetDatabase().heightLimited ~= false then
            GameTooltip:SetText("Tracker height: 35%")
            GameTooltip:AddLine(
                "Click to limit height to 75%.",
                1,
                1,
                1
            )
        else
            GameTooltip:SetText("Tracker height: 75%")
            GameTooltip:AddLine(
                "Click to limit height to 35%.",
                1,
                1,
                1
            )
        end

        GameTooltip:Show()
    end)
    heightModeButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    frame.heightModeButton = heightModeButton
    UpdateHeightModeButton(frame)

    local title = header:CreateFontString(nil, "OVERLAY")
    title:SetPoint("LEFT", toggle, "RIGHT", 2, 0)
    title:SetPoint("RIGHT", heightModeButton, "LEFT", -4, 0)
    title:SetJustifyH("LEFT")
    Styles:ApplyText(title, "panelTitle")
    title:SetText("Objectives")
    frame.title = title
    Components:StyleExpandButton(toggle, true, false, title)

    local scrollFrame = CreateFrame("ScrollFrame", nil, frame)
    scrollFrame:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        1,
        -Layout.HEADER_HEIGHT
    )
    scrollFrame:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -1,
        1
    )
    scrollFrame:EnableMouseWheel(true)
    frame.scrollFrame = scrollFrame

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(Layout.PANEL_WIDTH - 2)
    content:SetHeight(1)
    scrollFrame:SetScrollChild(content)
    frame.content = content

    local scrollbar = CreateFrame("Slider", nil, frame)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint(
        "TOPRIGHT",
        scrollFrame,
        "TOPRIGHT",
        -3,
        -4
    )
    scrollbar:SetPoint(
        "BOTTOMRIGHT",
        scrollFrame,
        "BOTTOMRIGHT",
        -3,
        4
    )
    scrollbar:SetMinMaxValues(0, 0)
    scrollbar:SetValueStep(20)
    local _, scrollThumb = Components:StyleScrollBar(scrollbar)

    scrollbar:SetScript("OnValueChanged", function(_, value)
        -- The scroll child contains secure quest-item buttons. Moving it
        -- in combat is protected, so apply drag changes afterward.
        if InCombatLockdown and InCombatLockdown() then
            UI:RunOutOfCombat("objectiveTracker.scroll", function()
                if not GetDatabase().minimized then
                    scrollFrame:SetVerticalScroll(
                        scrollbar:GetValue() or 0
                    )
                end
            end)
            return
        end

        scrollFrame:SetVerticalScroll(value or 0)
    end)
    scrollbar:Hide()

    frame.scrollbar = scrollbar
    frame.scrollThumb = scrollThumb

    scrollFrame:SetScript("OnMouseWheel", function(_, delta)
        -- Scrolling protected quest-item descendants in combat is blocked.
        if InCombatLockdown and InCombatLockdown() then
            return
        end

        local _, maxScroll = scrollbar:GetMinMaxValues()

        if not maxScroll or maxScroll <= 0 then
            return
        end

        scrollbar:SetValue(
            math.max(
                0,
                math.min(
                    maxScroll,
                    (scrollbar:GetValue() or 0)
                        - delta * 32
                )
            )
        )
    end)

    local empty = content:CreateFontString(nil, "OVERLAY")
    empty:SetPoint("TOPLEFT", content, "TOPLEFT", Layout.CONTENT_PADDING, -5)
    empty:SetPoint("RIGHT", content, "RIGHT", -Layout.CONTENT_PADDING, 0)
    empty:SetJustifyH("LEFT")
    Styles:ApplyText(empty, 9, Palette.muted)
    empty:SetText("No tracked objectives")
    frame.empty = empty

    frame.sections = {}

    ApplySavedPosition(frame)

    return frame
end

function Module:Initialize()
    if self.initialized then
        return
    end

    -- Wait for the canonical GUID instead of writing to a fallback name.
    local key = UI:GetCharacterGUIDKey()
    if not key then
        C_Timer.After(1, function() Module:Initialize() end)
        return
    end
    characterDatabase = LoadCharacterDatabase(key)
    self.initialized = true
    self.frame = CreateFrameUI()

    -- Update only the visible timer text, including during combat.
    -- The full tracker refresh may resize secure quest-item buttons and
    -- therefore remains deferred until combat ends.
    local timerElapsed = 0
    local questPollElapsed = 0
    self.frame:SetScript("OnUpdate", function(_, elapsed)
        -- Reconcile missed events (escort completions, loot objectives)
        -- without continuously rebuilding protected tracker rows.
        questPollElapsed = questPollElapsed + elapsed
        if questPollElapsed >= 0.75 then
            questPollElapsed = 0
            if not Module.refreshPending
                and not GetDatabase().minimized
                and not (InCombatLockdown and InCombatLockdown()) then
                local provider = Module.providers.quests
                local data = provider and provider:GetSection()
                if data and GetQuestSnapshot(data.items)
                    ~= Module.questSnapshot then
                    ScheduleRefresh()
                end
            end
        end

        if not Module.hasQuestTimers then return end
        timerElapsed = timerElapsed + elapsed
        if timerElapsed < 0.25 then return end
        timerElapsed = 0

        local section = Module.frame.sections.quests
        if not section or not section:IsShown() then return end
        local now = GetTime()
        for _, row in ipairs(section.rows) do
            if row:IsShown() and row.timerDeadline then
                UpdateQuestTimerTitle(row, now)
            end
        end
    end)

    HideBlizzardTracker()
    self:SetMinimized(GetDatabase().minimized)
    self:Refresh()

    if self.positionNeedsMigration then
        self.positionNeedsMigration = nil
        SavePosition(self.frame)
    end

    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD",
        "QUEST_LOG_UPDATE",
        "QUEST_WATCH_LIST_CHANGED",
        "QUEST_ACCEPTED",
        "QUEST_REMOVED",
        "QUEST_TURNED_IN",
        "QUEST_POI_UPDATE",
        "QUEST_DATA_LOAD_RESULT",
        "SUPER_TRACKING_CHANGED",
        "SUPER_TRACKING_PATH_UPDATED",
        "DISPLAY_SIZE_CHANGED",
        "UI_SCALE_CHANGED",
    }) do
        UI:RegisterEvent(event, ScheduleRefresh)
    end

    -- These events can arrive before the quest data is readable.
    -- The immediate refresh is retained, followed by one short retry.
    for _, event in ipairs({
        "QUEST_WATCH_UPDATE",
        "UNIT_QUEST_LOG_CHANGED",
        "QUEST_ITEM_UPDATE",
    }) do
        UI:RegisterEvent(event, ScheduleQuestProgressRefresh)
    end

    UI:RegisterEvent("PLAYER_LEVEL_UP", function()
        QueueHideBlizzardTracker()
        C_Timer.After(0.2, HideBlizzardTracker)
    end)

    UI:RegisterEvent("QUEST_WATCH_LIST_CHANGED", QueueHideBlizzardTracker)
    UI:RegisterEvent("QUEST_LOG_UPDATE", QueueHideBlizzardTracker)

    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_ObjectiveTracker" then
            HideBlizzardTracker()
        end
    end)

    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        -- If combat began during a drag, finish it safely now.
        local header = Module.frame and Module.frame.header
        if header and header.kamiStopAfterCombat then
            Module.frame:StopMovingOrSizing()
            SavePosition(Module.frame)
            header.kamiMoving = nil
            header.kamiStopAfterCombat = nil
        end


    end)
end

C_Timer.After(0, function()
    Module:Initialize()
end)
