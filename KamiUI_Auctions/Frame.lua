local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Components = UI.Components
local Styles = UI.Styles
local Palette = UI.Palette

local WIDTH, HEIGHT = 760, 526
local INSET = Styles.Metrics.windowContentInset
local ROWS, ROW_HEIGHT = 15, 23
local TABS = { "Browse", "Sell", "Auctions", "History", "Sniper" }
local COLUMNS = {
    { key = "name", title = "Item", x = 28, width = 270 },
    { key = "quantity", title = "Qty", x = 302, width = 66 },
    { key = "price", title = "Lowest / unit", x = 372, width = 108 },
    { key = "usual", title = "Usual / unit", x = 484, width = 108 },
    { key = "percent", title = "% of usual", x = 596, width = 100 },
}

local function Label(parent, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(text, size, color or Palette.text)
    return text
end

local function Button(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 24)
    Components:StyleButton(button, { metallic = true, text = text })
    button:SetScript("OnClick", callback)
    return button
end

local function MakeRow(parent, index)
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0,
        -(index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0,
        -(index - 1) * ROW_HEIGHT)
    row:SetHeight(ROW_HEIGHT)
    row.highlight = row:CreateTexture(nil, "BACKGROUND")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(1, 1, 1, 0.10)
    row.highlight:Hide()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 3, 0)
    row.cells = {}
    for _, column in ipairs(COLUMNS) do
        local text = Label(row, 10)
        text:SetPoint("LEFT", row, "LEFT", column.x, 0)
        text:SetWidth(column.width)
        text:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        text:SetWordWrap(false)
        row.cells[column.key] = text
    end
    row:SetScript("OnClick", function(self)
        Module.selected = self.data
        Module:RenderRows()
    end)
    row:SetScript("OnEnter", function(self)
        local data = self.data
        if not data then return end
        self.highlight:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if Module:IsString(data.link) then
            GameTooltip:SetHyperlink(data.link)
        else
            GameTooltip:SetText(data.name or ("Item " .. data.itemID))
        end
        GameTooltip:AddLine("Observed low: " .. Module:Money(data.price))
        local item = Module:GetHistoryItem(data, Module:ViewScope())
        local usual, days = Module:GetUsual(item)
        GameTooltip:AddLine("Usual: " .. Module:Money(usual)
            .. " (" .. days .. " reference days)")
        if data.seenAt then
            GameTooltip:AddLine("Observed: "
                .. date("%Y-%m-%d %H:%M", data.seenAt))
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        if Module.selected ~= self.data then self.highlight:Hide() end
        GameTooltip:Hide()
    end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta)
        Module:Scroll(-delta * 3)
    end)
    return row
end

function Module:ViewScope()
    if self.page == "Browse" then return self.resultScope end
    return self:GetMarketKey()
end

local function Age(at)
    if not at then return "-" end
    local seconds = math.max(0, Module:Now() - at)
    if seconds < 60 then return "<1m" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
    return math.floor(seconds / 86400) .. "d"
end

function Module:RenderRows()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end
    local rows = self.viewRows or {}
    self.offset = math.max(0, math.min(self.offset or 0, #rows - ROWS))
    for index, row in ipairs(frame.rows) do
        local data = rows[self.offset + index]
        row.data = data
        row:SetShown(data ~= nil)
        if data then
            row.highlight:SetShown(self.selected == data)
            row.icon:SetTexture(data.icon or 134400)
            row.cells.name:SetText(data.name or ("Item " .. data.itemID))
            row.cells.quantity:SetText(tostring(data.quantity or 0))
            row.cells.price:SetText(self:Money(data.price))
            local item = self:GetHistoryItem(data, self:ViewScope())
            local usual = self:GetUsual(item)
            row.cells.usual:SetText(self:Money(usual))
            local percent = usual and data.price > 0
                and math.floor(data.price / usual * 100 + 0.5)
            row.cells.percent:SetText(percent and (percent .. "%") or "-")
            local color = percent and percent < 100 and Palette.success
                or Palette.text
            row.cells.percent:SetTextColor(Styles:GetColorChannels(color))
        end
    end
    frame.counter:SetText(#rows == 0 and "0 results" or string.format(
        "%d-%d / %d", self.offset + 1, math.min(#rows, self.offset + ROWS),
        #rows))
    frame.prev:SetEnabled(self.offset > 0)
    frame.next:SetEnabled(self.offset + ROWS < #rows)

    local selected = self.selected
    local item = self:GetHistoryItem(selected, self:ViewScope())
    if not selected then
        frame.details:SetText("Select a row to inspect price history.")
        return
    end
    local usual, days = self:GetUsual(item)
    local summary = (selected.name or ("Item " .. selected.itemID))
        .. "  |  Usual: " .. self:Money(usual)
        .. " (" .. days .. " past reference days)"
        .. "  |  Last seen: " .. Age(selected.seenAt)
        .. "  |  " .. (selected.source or "unknown")
    local history = {}
    for day, point in pairs(item and item.days or {}) do
        history[#history + 1] = { day = day, point = point }
    end
    table.sort(history, function(a, b) return a.day > b.day end)
    local parts = {}
    for index = 1, math.min(5, #history) do
        local entry = history[index]
        parts[#parts + 1] = date("!%d.%m.", entry.day * 86400)
            .. " " .. self:Money(entry.point.reference or entry.point.low)
            .. (entry.point.reference and "" or "*")
    end
    frame.details:SetText(summary .. "\n" .. table.concat(parts, "  |  ")
        .. (#parts > 0 and "\n* Lowest observed; not a full-depth reference."
            or ""))
end

function Module:Scroll(delta)
    self.offset = (self.offset or 0) + delta
    self:RenderRows()
end

function Module:Refresh()
    local frame = self.frame
    if not frame then return end
    if self.page == "Browse" then
        self.viewRows = self.results
    elseif self.page == "History" then
        self.viewRows = self:GetHistoryRows(frame.search:GetText())
    else
        self.viewRows = {}
    end
    self.selected = nil
    self.offset = 0
    self:RenderRows()
    self:UpdateControls()
end

function Module:UpdateControls()
    local frame = self.frame
    if not frame then return end
    frame.status:SetText(self.status)
    frame.market:SetText(self:GetMarketKey() or "Market unknown")
    local ready = self.ahOpen and not self.job and not self.queryUncertain
    frame.searchButton:SetEnabled(ready == true)
    local remaining = self:FullScanRemaining()
    Components:SetButtonText(frame.scanButton, remaining > 0
        and string.format("Full scan %d:%02d",
            math.floor(remaining / 60), remaining % 60) or "Full scan")
    frame.scanButton:SetEnabled(ready == true and remaining == 0
        and self:GetMarketKey() ~= nil)
end

local PLACEHOLDERS = {
    Sell = "Sell\n\nPosting and pricing are planned.\n"
        .. "Use the native auction house for now.",
    Auctions = "Auctions\n\nOwned auctions and cancellation are planned.\n"
        .. "Use the native auction house for now.",
    Sniper = "Sniper\n\nWatchlists, live validation, deal selection and "
        .. "player-initiated buying are planned.",
}

function Module:SetPage(page)
    local frame = self.frame
    self.page = page
    local list = page == "Browse" or page == "History"
    frame.list:SetShown(list)
    frame.placeholder:SetShown(not list)
    frame.placeholder:SetText(PLACEHOLDERS[page] or "")
    frame.search:SetShown(list)
    frame.searchButton:SetShown(page == "Browse")
    frame.scanButton:SetShown(page == "Browse")
    frame.prev:SetShown(list)
    frame.next:SetShown(list)
    frame.counter:SetShown(list)
    frame.details:SetShown(list)
    frame.search:ClearFocus()
    frame.search:SetText(page == "Browse" and (self.searchText or "")
        or page == "History" and (self.historyFilter or "") or "")
    for _, tab in ipairs(frame.tabs) do
        Components:SetTabState(tab, tab.page == page, true)
    end
    self:Refresh()
end

function Module:CreateFrame()
    local frame, header = Components:CreateWindow("KamiUIAuctionsFrame", {
        metallic = true, width = WIDTH, height = HEIGHT,
        backgroundColor = Palette.window.neutral,
        borderColor = Palette.metallicTint.neutral,
        header = { title = "Auctions", height = 32 },
        onDragStop = function(target)
            UI:SaveFramePosition(target, Module:GetDatabase())
        end,
    })
    self.frame = frame
    Components:CreateHeaderCloseButton(header, {
        metallic = true, clicks = { "LeftButtonUp" },
        onClick = function() frame:Hide() end,
    })
    frame.market = Label(header, 10, Palette.muted)
    frame.market:SetPoint("LEFT", header, "LEFT", 110, 0)
    frame.tabs = {}
    for index, page in ipairs(TABS) do
        local tab = Components:CreateTab(frame, {
            metallic = true, width = 100, height = 22,
            text = page, orientation = "bottom", joinLeft = index > 1,
        })
        tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT",
            INSET + (index - 1) * 100, 1)
        tab.page = page
        tab:SetScript("OnClick", function(self) Module:SetPage(self.page) end)
        frame.tabs[#frame.tabs + 1] = tab
    end

    local search = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -40)
    search:SetSize(330, 24)
    search:SetAutoFocus(false)
    search:SetMaxLetters(64)
    search:SetTextInsets(7, 7, 0, 0)
    Components:StyleInput(search, { metallic = true })
    frame.search = search
    local function Search()
        if Module.page == "Browse" then
            Module.searchText = search:GetText()
            search:ClearFocus()
            Module:Search(Module.searchText)
        end
    end
    search:SetScript("OnEnterPressed", Search)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnTextChanged", function(self, user)
        if user and Module.page == "History" then
            Module.historyFilter = self:GetText()
            Module:Refresh()
        elseif user and Module.page == "Browse" then
            Module.searchText = self:GetText()
        end
    end)

    frame.searchButton = Button(frame, "Search", 95, Search)
    frame.searchButton:SetPoint("LEFT", search, "RIGHT", 5, 0)
    frame.scanButton = Button(frame, "Full scan", 140,
        function() Module:FullScan() end)
    frame.scanButton:SetPoint("LEFT", frame.searchButton, "RIGHT", 5, 0)

    frame.status = Label(frame, 10, Palette.muted)
    frame.status:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -70)
    frame.status:SetWidth(WIDTH - 2 * INSET)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetWordWrap(false)

    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -91)
    list:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET, -91)
    list:SetHeight(20 + ROWS * ROW_HEIGHT)
    frame.list = list
    for _, column in ipairs(COLUMNS) do
        local text = Label(list, 10, Palette.gold)
        text:SetPoint("TOPLEFT", list, "TOPLEFT", column.x, 0)
        text:SetWidth(column.width)
        text:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        text:SetText(column.title)
    end
    local rows = CreateFrame("Frame", nil, list)
    rows:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -20)
    rows:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT")
    rows:EnableMouseWheel(true)
    rows:SetScript("OnMouseWheel", function(_, delta)
        Module:Scroll(-delta * 3)
    end)
    frame.rows = {}
    for index = 1, ROWS do frame.rows[index] = MakeRow(rows, index) end

    frame.prev = Button(frame, "<", 34, function() Module:Scroll(-ROWS) end)
    frame.prev:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -3)
    frame.next = Button(frame, ">", 34, function() Module:Scroll(ROWS) end)
    frame.next:SetPoint("LEFT", frame.prev, "RIGHT", 3, 0)
    frame.counter = Label(frame, 10, Palette.muted)
    frame.counter:SetPoint("LEFT", frame.next, "RIGHT", 8, 0)
    frame.details = Label(frame, 10)
    frame.details:SetPoint("TOPLEFT", frame.prev, "BOTTOMLEFT", 0, -5)
    frame.details:SetWidth(WIDTH - 2 * INSET)
    frame.details:SetJustifyH("LEFT")
    frame.details:SetJustifyV("TOP")

    frame.placeholder = Label(frame, 12, Palette.muted)
    frame.placeholder:SetPoint("CENTER")
    frame.placeholder:SetWidth(WIDTH - 2 * INSET)
    frame.placeholder:SetJustifyH("CENTER")

    local elapsed = 0
    frame:SetScript("OnUpdate", function(_, delta)
        elapsed = elapsed + delta
        if elapsed >= 1 then elapsed = 0; Module:UpdateControls() end
    end)
    frame:SetScript("OnHide", function()
        frame.search:ClearFocus()
        GameTooltip:Hide()
    end)
    Components:RegisterEscapeClose(frame)
    UI:ApplyFramePosition(frame, self:GetDatabase(), "position", 210, 0)
end

function Module:Show(page)
    if not self.frame then self:CreateFrame() end
    self.frame:Show()
    self:SetPage(page or self.page)
end

UI:RegisterCommand("auctions", "show", function()
    Module:Show(Module.ahOpen and "Browse" or "History")
end, "Open Auctions")
UI:RegisterCommand("auctions", "scan", function() Module:FullScan() end,
    "Request full auction scan")
