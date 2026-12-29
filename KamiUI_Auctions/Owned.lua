local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Components, Styles, Palette = UI.Components, UI.Styles, UI.Palette
local GOLD = Palette.metallicTint.auctions
local ROWS, HEIGHT = 15, 23
local COLUMNS = {
    { key = "name", title = "Item", x = 28, width = 362 },
    { key = "quantity", title = "Qty", x = 394, width = 59 },
    { key = "status", title = "Status", x = 459, width = 86 },
    { key = "bid", title = "Bid", x = 549, width = 104 },
    { key = "buyout", title = "Buyout / incoming", x = 657, width = 144 },
    { key = "remaining", title = "Time left", x = 805, width = 101 },
}

local function API(name, ...)
    return UI:SafeCall(C_AuctionHouse and C_AuctionHouse[name], ...)
end

local function Readable(value)
    return UI:CanAccessValue(value) and type(value) == "table"
        and not (issecrettable and issecrettable(value))
end

local function Number(value)
    if Module:IsNumber(value) and value >= 0 then return value end
end

local function Label(parent, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(text, 10, color or Palette.text)
    return text
end

-- Owned results belong to the current character and AH visit only.
-- Never use them as market observations or infer a sale from disappearance.
function Module:ReadOwnedAuctions()
    if API("HasFullOwnedAuctionResults") ~= true then return false end
    local count = Number(API("GetNumOwnedAuctions"))
    if not count or count % 1 ~= 0 then return false end
    local statuses = Enum and Enum.AuctionStatus
    if not statuses then return false end
    local rows, unread = {}, 0
    local observed = GetTime()
    for i = 1, count do
        local info = API("GetOwnedAuctionInfo", i)
        local key = Readable(info) and info.itemKey
        if Readable(key) and self:IsNumber(key.itemID)
            and self:IsNumber(info.status)
            and self:IsNumber(info.quantity) and info.quantity > 0 then
            local meta = API("GetItemKeyInfo", key)
            local link = self:IsString(info.itemLink) and info.itemLink or nil
            local name = link and link:match("|h%[(.-)%]|h")
            if not name and Readable(meta) and self:IsString(meta.itemName) then
                name = meta.itemName
            end
            local seconds = Number(info.timeLeftSeconds)
            rows[#rows + 1] = {
                itemID = key.itemID, link = link,
                name = name or ("Item " .. key.itemID),
                icon = Readable(meta) and Number(meta.iconFileID) or 134400,
                quality = Readable(meta) and Number(meta.quality) or nil,
                quantity = info.quantity, bid = Number(info.bidAmount),
                buyout = Number(info.buyoutAmount),
                status = info.status,
                sold = info.status == statuses.Sold,
                active = info.status == statuses.Active,
                deadline = seconds and (observed + seconds) or nil,
                band = Number(info.timeLeft),
            }
        else
            unread = unread + 1
        end
    end
    if API("HasFullOwnedAuctionResults") ~= true
        or Number(API("GetNumOwnedAuctions")) ~= count then return false end
    self.ownedRows, self.ownedUnread = rows, unread
    self.ownedReady, self.ownedStale = true, nil
    table.sort(rows, function(a, b)
        if a.sold ~= b.sold then return a.sold end
        local an, bn = a.deadline or math.huge, b.deadline or math.huge
        if an ~= bn then return an < bn end
        return a.name < b.name
    end)
    return true
end

function Module:ResetOwnedAuctions()
    self.ownedRows, self.ownedReady, self.ownedStale = nil, nil, nil
    self.ownedUnread = nil
    if self.frame and self.frame.ownedPanel then
        self.frame.ownedPanel.offset = 0
    end
end

function Module:RequestOwnedAuctions()
    if not self.ahOpen or self.nativeMode or self.closingAH
        or self.job or self.purchase or self.sellPost or self.sniper
        or self.queryUncertain then return end
    if not C_AuctionHouse or not C_AuctionHouse.QueryOwnedAuctions
        or not C_AuctionHouse.GetOwnedAuctionInfo
        or not C_AuctionHouse.GetNumOwnedAuctions
        or not C_AuctionHouse.HasFullOwnedAuctionResults then
        self:SetStatus("Owned auction API unavailable.")
        return
    end
    self.ownedStale = true
    self:StartJob("owned")
end

local function TimeText(row)
    if row.deadline then
        local seconds = math.max(0, math.ceil(row.deadline - GetTime()))
        if seconds == 0 then return "Due" end
        if seconds >= 3600 then
            return string.format("%dh %02dm", math.floor(seconds / 3600),
                math.floor(seconds / 60) % 60)
        elseif seconds >= 60 then
            return math.ceil(seconds / 60) .. "m"
        end
        return seconds .. "s"
    end
    if row.band ~= nil then
        local _, maximum = API("GetTimeLeftBandInfo", row.band)
        if Module:IsNumber(maximum) and maximum > 0 then
            if maximum >= 3600 then return "< " .. maximum / 3600 .. "h" end
            return "< " .. math.ceil(maximum / 60) .. "m"
        end
    end
    return "-"
end

function Module:CreateOwnedPanel(frame)
    local panel = CreateFrame("Frame", nil, frame)
    local inset = Styles.Metrics.windowContentInset
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -42)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, 12)
    frame.ownedPanel = panel
    panel.refresh = CreateFrame("Button", nil, panel)
    panel.refresh:SetSize(85, 24)
    panel.refresh:SetPoint("TOPLEFT")
    Components:StyleButton(panel.refresh, {
        metallic = true, text = "Refresh", frameColor = GOLD,
    })
    panel.refresh:SetScript("OnClick", function()
        Module:RequestOwnedAuctions()
    end)
    panel.summary = Label(panel, Palette.gold)
    panel.summary:SetPoint("LEFT", panel.refresh, "RIGHT", 12, 0)
    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -49)
    list:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -49)
    list:SetHeight(20 + ROWS * HEIGHT)
    for _, column in ipairs(COLUMNS) do
        local title = Label(list, Palette.gold)
        title:SetPoint("TOPLEFT", list, "TOPLEFT", column.x, 0)
        title:SetWidth(column.width)
        title:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        title:SetText(column.title)
    end
    panel.rows = {}
    local function Scroll(delta)
        panel.offset = (panel.offset or 0) - delta * 3
        Module:UpdateOwnedControls()
    end
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -20 - (i - 1) * HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -12, -20 - (i - 1) * HEIGHT)
        row:SetHeight(HEIGHT)
        Module:StyleListRow(row)
        row.icon = Components:CreateItemSlot(row, {
            frameType = "Frame", size = 20, metallic = true,
            highlight = false, count = false,
        })
        row.icon:SetPoint("LEFT", 3, 0)
        row.icon:EnableMouse(false)
        row.cells = {}
        for _, column in ipairs(COLUMNS) do
            local label = Label(row)
            label:SetPoint("LEFT", row, "LEFT", column.x, 0)
            label:SetWidth(column.width)
            label:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
            label:SetWordWrap(false)
            row.cells[column.key] = label
        end
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, mouseButton)
            if not self.data then return end
            if mouseButton == "LeftButton" then
                Module:HandleItemRowModifier(self.data)
            elseif mouseButton == "RightButton" and not IsModifiedClick()
                and not IsShiftKeyDown() and not IsControlKeyDown()
                and not IsAltKeyDown() then
                Module:SearchClickedItem(self.data.link, self.data.name)
            end
        end)
        row:SetScript("OnEnter", function(self)
            local data = self.data
            if not data then return end
            GameTooltip:SetOwner(self, "ANCHOR_NONE")
            if data.link then
                GameTooltip:SetHyperlink(data.link)
            elseif GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(data.itemID)
            else
                GameTooltip:SetText(data.name)
            end
            if data.sold then
                GameTooltip:AddLine("Incoming gold: " .. Module:Money(data.buyout))
            end
            if data.deadline then
                local remaining = math.max(0, data.deadline - GetTime())
                GameTooltip:AddLine((data.sold and "Estimated delivery: "
                    or "Estimated expiration: ")
                    .. date("%H:%M:%S", Module:Now() + math.ceil(remaining)),
                    1, 1, 1)
            end
            GameTooltip:Show()
            Module:PositionItemTooltip()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
        row:Hide()
        panel.rows[i] = row
    end
    local slider = CreateFrame("Slider", nil, list)
    slider:SetOrientation("VERTICAL")
    slider:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -20)
    slider:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -2, 0)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    Components:StyleScrollBar(slider)
    slider:SetScript("OnValueChanged", function(_, value)
        if panel.syncing then return end
        panel.offset = math.floor(value + 0.5)
        Module:UpdateOwnedControls()
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    panel.scroll = slider
    panel.count = Label(panel, Palette.muted)
    panel.count:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -10)
    panel:Hide()
end

function Module:UpdateOwnedControls()
    local panel = self.frame and self.frame.ownedPanel
    if not panel or self.page ~= "Auctions" then return end
    local ready = self.ahOpen and not self.nativeMode and not self.closingAH
        and not self.job and not self.purchase and not self.sellPost
        and not self.sniper and not self.queryUncertain
    panel.refresh:SetEnabled(ready == true)
    local rows = self.ownedRows or {}
    local active, sold, incoming, missing = 0, 0, 0, false
    for _, row in ipairs(rows) do
        if row.active then active = active + 1 end
        if row.sold then
            sold = sold + 1
            if row.buyout then incoming = incoming + row.buyout
            else missing = true end
        end
    end
    local summary = self.ownedReady and string.format(
        "%d active   |   %d sold   |   Incoming: %s%s", active, sold,
        incoming == 0 and "0c" or self:Money(incoming),
        missing and " + unknown" or "") or "Refresh to load your auctions."
    if self.ownedStale and self.ownedReady then
        summary = summary .. " (stale)"
    end
    panel.summary:SetText(summary)
    local maximum = math.max(0, #rows - ROWS)
    local offset = math.max(0, math.min(panel.offset or 0, maximum))
    panel.offset = offset
    for i, row in ipairs(panel.rows) do
        local data = rows[offset + i]
        row.data = data
        row:SetShown(data ~= nil)
        if data then
            self:SetListRowStripe(row, offset + i)
            Components:SetItemSlotData(row.icon, {
                itemID = data.itemID, link = data.link,
                icon = data.icon, quality = data.quality,
            })
            row.cells.name:SetText(data.name)
            Styles:SetTextColor(row.cells.name, self:ItemRarityColor(
                data.quality, data.link or data.itemID))
            row.cells.quantity:SetText(tostring(data.quantity))
            row.cells.status:SetText(data.sold and "Sold"
                or data.active and "Active" or "Unknown")
            Styles:SetTextColor(row.cells.status,
                data.sold and Palette.success or Palette.muted)
            row.cells.bid:SetText(data.sold and "-" or self:Money(data.bid))
            row.cells.buyout:SetText(self:Money(data.buyout))
            Styles:SetTextColor(row.cells.buyout,
                data.sold and Palette.success or Palette.text)
            row.cells.remaining:SetText(TimeText(data))
        end
    end
    panel.syncing = true
    panel.scroll:SetMinMaxValues(0, math.max(1, maximum))
    panel.scroll:SetValue(offset)
    panel.scroll:EnableMouse(maximum > 0)
    panel.scroll:SetAlpha(maximum > 0 and 1 or 0.45)
    local thumb = panel.scroll:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, panel.scroll:GetHeight()
            * math.min(1, ROWS / math.max(1, #rows))))
    end
    panel.syncing = false
    local count = self.ownedReady and (#rows == 0 and "No owned auctions."
        or string.format("%d-%d / %d auctions", offset + 1,
            math.min(#rows, offset + ROWS), #rows)) or ""
    if (self.ownedUnread or 0) > 0 then
        count = count .. " | " .. self.ownedUnread .. " unreadable"
    end
    panel.count:SetText(count)
end
