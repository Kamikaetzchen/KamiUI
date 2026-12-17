local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Styles, Palette = UI.Styles, UI.Palette
local DAYS, DAY = 14, 86400

local function Label(parent, size, color)
    local label = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(label, size, color or Palette.text)
    return label
end

local function Line(parent, color, thickness)
    local line = parent:CreateLine(nil, "ARTWORK")
    line:SetThickness(thickness or 1)
    line:SetColorTexture(Styles:GetColorChannels(color))
    line:Hide()
    return line
end

local function Segment(line, parent, x1, y1, x2, y2)
    line:SetStartPoint("BOTTOMLEFT", parent, x1, y1)
    line:SetEndPoint("BOTTOMLEFT", parent, x2, y2)
    line:Show()
end

function Module:CreatePriceChart(frame, list, width)
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -22)
    panel:SetSize(width, 92)
    frame.priceChart = panel
    panel.title = Label(panel, 11)
    panel.title:SetPoint("TOPLEFT", 0, 0)
    panel.title:SetWidth(width)
    panel.title:SetJustifyH("LEFT")
    panel.title:SetWordWrap(false)
    local info = CreateFrame("Frame", nil, panel)
    info:SetAllPoints(panel.title)
    info:EnableMouse(true)
    info:SetScript("OnEnter", function(self)
        if not panel.row then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(panel.row.name or "Item")
        GameTooltip:AddLine("14 UTC calendar days, including today.")
        GameTooltip:AddLine("Gold dashes: current Usual reference.")
        GameTooltip:AddLine("Green: complete; orange: estimated; gray: observed low.")
        GameTooltip:AddLine("Source: " .. (panel.row.source or "unknown"))
        GameTooltip:AddLine("Reference days: " .. tostring(panel.days or 0))
        if panel.row.seenAt then
            GameTooltip:AddLine("Last seen: " .. date("%d.%m. %H:%M", panel.row.seenAt))
        end
        if panel.row.price and panel.row.price > 0 then
            GameTooltip:AddLine((Module.page == "History" and "Last observed: "
                or "Selected price: ") .. Module:Money(panel.row.price))
        end
        GameTooltip:Show()
    end)
    info:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel.plot = CreateFrame("Frame", nil, panel)
    local plot = panel.plot
    plot:SetPoint("TOPLEFT", 72, -20)
    plot:SetSize(width - 82, 50)
    panel.high, panel.low = Label(panel, 9, Palette.muted), Label(panel, 9, Palette.muted)
    panel.high:SetPoint("TOPRIGHT", plot, "TOPLEFT", -6, 2)
    panel.low:SetPoint("BOTTOMRIGHT", plot, "BOTTOMLEFT", -6, -2)
    panel.first, panel.last = Label(panel, 9, Palette.muted), Label(panel, 9, Palette.muted)
    panel.first:SetPoint("TOPLEFT", plot, "BOTTOMLEFT", 0, -3)
    panel.last:SetPoint("TOPRIGHT", plot, "BOTTOMRIGHT", 0, -3)
    panel.legend = Label(panel, 9, Palette.muted)
    panel.legend:SetPoint("TOP", plot, "BOTTOM", 0, -3)
    panel.legend:SetText("14 days  |  Usual - - -")
    plot.lines, plot.dashes, plot.points = {}, {}, {}
    plot.bottom = Line(plot, {0.4, 0.4, 0.4, 0.5})
    plot.top = Line(plot, {0.4, 0.4, 0.4, 0.3})
    for i = 1, DAYS - 1 do
        plot.lines[i] = Line(plot, Palette.success, 1.5)
    end
    for i = 1, 32 do plot.dashes[i] = Line(plot, Palette.gold, 1) end
    for i = 1, DAYS do
        local point = CreateFrame("Button", nil, plot)
        point:SetSize(12, 12)
        point.dot = point:CreateTexture(nil, "OVERLAY")
        point.dot:SetPoint("CENTER")
        point.dot:SetSize(5, 5)
        point:SetScript("OnEnter", function(self)
            if not self.data then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(date("!%d.%m.%Y", self.data.day * DAY) .. " UTC")
            GameTooltip:AddLine(Module:Money(self.data.price))
            GameTooltip:AddLine(self.data.kind)
            if self.data.blockCount then
                GameTooltip:AddLine(string.format("Daily median: %d/6 blocks",
                    self.data.blockCount))
            end
            if self.data.coverage then
                GameTooltip:AddLine(string.format("%s: %.1f%%",
                    self.data.blockCount and "Min. coverage" or "Coverage",
                    self.data.coverage * 100))
            end
            GameTooltip:Show()
        end)
        point:SetScript("OnLeave", function() GameTooltip:Hide() end)
        point:Hide()
        plot.points[i] = point
    end
end

function Module:RenderPriceChart(row, scope)
    local panel = self.frame and self.frame.priceChart
    if not panel then return end
    panel.row = row
    local plot = panel.plot
    local item = row and self:GetHistoryItem(row, scope)
    local usual, days = self:GetUsual(item)
    panel.days = days
    if not row then
        panel.title:SetText(self.page == "Browse"
            and "Select an item to see its auctions." or "Select an item to inspect prices.")
    else
        local price = row.price
        local pct = usual and self:IsNumber(price) and price > 0
            and math.floor(price / usual * 100 + 0.5)
        local color = self:PricePercentColor(pct)
        local r, g, b = Styles:GetColorChannels(color)
        local percent = pct and string.format(" |cff%02x%02x%02x%d%%|r",
            math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
            math.floor(b * 255 + 0.5), pct) or ""
        panel.title:SetText((row.name or ("Item " .. row.itemID))
            .. "  |  Usual: " .. self:Money(usual)
            .. "  |  " .. (self.page == "History" and "Last: " or "Current: ")
            .. self:Money(price) .. percent)
    end
    for _, line in ipairs(plot.lines) do line:Hide() end
    for _, line in ipairs(plot.dashes) do line:Hide() end
    for _, point in ipairs(plot.points) do point:Hide(); point.data = nil end
    local today = math.floor(self:Now() / DAY)
    local first = today - DAYS + 1
    local values, low, high = {}, nil, nil
    for day = first, today do
        local data = item and item.days and item.days[day]
        local price = data and (data.reference or data.low)
        if self:IsNumber(price) and price > 0 then
            local coverage = data.reference and (data.referenceCoverage or 1)
            local kind = not data.reference and "Observed low only"
                or (data.importedReference and "Imported reference"
                    or coverage < 1 and "Estimated reference" or "Complete reference")
            values[day] = {
                day = day, price = price, kind = kind, coverage = coverage,
                blockCount = data.referenceBlockCount,
            }
            low = math.min(low or price, price)
            high = math.max(high or price, price)
        end
    end
    local hasData = low ~= nil
    plot:SetShown(hasData)
    for _, label in ipairs({panel.high, panel.low, panel.first, panel.last, panel.legend}) do
        label:SetShown(hasData)
    end
    if not hasData then return end
    if usual then low, high = math.min(low, usual), math.max(high, usual) end
    local pad = math.max(1, (high - low) * 0.12, high * 0.015)
    low, high = math.max(0, low - pad), high + pad
    local width, height = plot:GetWidth(), plot:GetHeight()
    local function Y(price) return (price - low) / (high - low) * height end
    panel.high:SetText(self:Money(math.ceil(high)))
    panel.low:SetText(self:Money(math.floor(low)))
    panel.first:SetText(date("!%d.%m.", first * DAY))
    panel.last:SetText(date("!%d.%m.", today * DAY))
    Segment(plot.bottom, plot, 0, 0, width, 0)
    Segment(plot.top, plot, 0, height, width, height)
    if usual then
        for i, line in ipairs(plot.dashes) do
            local x = (i - 1) * width / #plot.dashes
            Segment(line, plot, x, Y(usual),
                x + width / #plot.dashes * 0.58, Y(usual))
        end
    end
    local previous
    for i = 1, DAYS do
        local data = values[first + i - 1]
        if data then
            local x, y = (i - 1) * width / (DAYS - 1), Y(data.price)
            local point = plot.points[i]
            point:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y)
            local color = data.kind == "Complete reference" and Palette.success
                or data.kind == "Observed low only" and Palette.muted
                or Palette.difficulty.hard
            point.dot:SetColorTexture(Styles:GetColorChannels(color))
            point.data = data
            point:Show()
            if previous then
                Segment(plot.lines[i - 1], plot, previous.x, previous.y, x, y)
            end
            previous = { x = x, y = y }
        else
            -- Missing dates create actual gaps, not synthetic price points.
            previous = nil
        end
    end
end
