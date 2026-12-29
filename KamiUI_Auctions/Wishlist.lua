local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Components, Styles, Palette = UI.Components, UI.Styles, UI.Palette
local GOLD = Palette.metallicTint.auctions
local ROWS, HEIGHT = 16, 23

local function Trim(value)
    return (value or ""):match("^%s*(.-)%s*$")
end

function Module:GetWishlist()
    local db = self:GetDatabase()
    if type(db.wishlist) ~= "table" then db.wishlist = {} end
    return db.wishlist
end

-- Store a calendar date, not a timestamp, so an entry remains active
-- through the entire local day, including daylight-saving transitions.
function Module:ParseWishlistDate(value)
    value = Trim(value)
    if value == "" then return nil end
    local y, m, d = value:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or y < 1970 or m < 1 or m > 12 then return nil, "Invalid date." end
    local leap = y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0)
    local days = ({31, leap and 29 or 28, 31, 30, 31, 30,
        31, 31, 30, 31, 30, 31})[m]
    if d < 1 or d > days then return nil, "Invalid date." end
    return value
end

function Module:WishlistExpired(entry, today)
    return entry.expires and entry.expires < (today or date("%Y-%m-%d", self:Now()))
end

function Module:CheckWishlistExpiry()
    local today = date("%Y-%m-%d", self:Now())
    for _, entry in pairs(self:GetWishlist()) do
        if self:WishlistExpired(entry, today) and not entry.expiryNotified then
            entry.expiryNotified = true
            UI:Print("Wishlist expired: " .. (entry.link or entry.name)
                .. " (" .. entry.expires .. ").")
        end
    end
end

-- Names must resolve to one price identity. Use cached client item info
-- and the current market catalogue, not a new auction query.
function Module:ResolveWishlistItem(value)
    value = Trim(value)
    if value == "" then return nil, "Enter an item name, ID or link." end
    local id = tonumber(value:match("^%d+$") or value:match("|Hitem:(%d+)[:|]"))
    if value:find("|", 1, true) and not id then
        return nil, "Enter a valid item link."
    end
    local input = id and (value:find("|Hitem:", 1, true) and value or id) or value
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, link, quality = UI:SafeCall(getInfo, input)
    local found, ambiguous
    local function Add(row)
        local key = self:PriceKey(row.itemID, row.name)
        if not key then return end
        if found and found.key ~= key then ambiguous = true; return end
        if not found then
            found = { key = key, itemID = row.itemID, name = row.name,
                link = row.link, quality = row.quality, icon = row.icon }
        end
    end
    if self:IsString(name) and self:IsString(link) then
        local linkID = tonumber(link:match("|Hitem:(%d+)[:|]"))
        local linkName = link:match("|h%[(.-)%]|h") or name
        local requestedName = value:match("|h%[(.-)%]|h")
        if (id and id == linkID
                and (not requestedName or requestedName == linkName))
            or (not id and linkName:lower() == value:lower()) then
            Add({itemID = linkID, name = linkName, link = link,
                quality = self:IsNumber(quality) and quality or nil})
        end
    end
    if found then
        local icon = UI:SafeCall((C_Item and C_Item.GetItemIconByID) or GetItemIcon,
            found.itemID)
        if self:IsNumber(icon) then found.icon = icon end
    end
    if id then
        if found then return found end
        return nil, "Item data unavailable. Try again or use the full name."
    end
    local lower = value:lower()
    local market = self:GetMarket(self:GetMarketKey())
    for _, row in pairs(market and market.items or {}) do
        if row.name:lower() == lower then Add(row) end
    end
    local bucket = market and market.itemKeys and market.itemKeys[lower]
    for _, row in pairs(bucket or {}) do Add(row) end
    if ambiguous then return nil, "Ambiguous name. Use an item ID or link." end
    if not found then return nil, "Unknown item. Try its ID or link." end
    return found
end

function Module:SaveWishlistEntry(item, maximum, expires, editing)
    local price = self:ParseSnipePrice(maximum)
    if not price then return nil, "Enter a positive price, e.g. 70g." end
    local expiry, reason = self:ParseWishlistDate(expires)
    if reason then return nil, reason .. " Use YYYY-MM-DD or leave blank." end
    if expiry and expiry < date("%Y-%m-%d", self:Now()) then
        return nil, "Expiry must be today or later."
    end
    local list = self:GetWishlist()
    local row = editing and list[editing]
    if not row then
        row, reason = self:ResolveWishlistItem(item)
        if not row then return nil, reason end
        if list[row.key] then return nil, "Already on Wishlist. Click its row to edit." end
    end
    row.maximum, row.expires, row.expiryNotified = price, expiry, nil
    list[row.key] = row
    return true
end

-- Stage only matching fresh prices, not historical records. The owner
-- is a single Browse job or its entire combined-search session.
function Module:CollectWishlistPrices(owner, rows)
    local list = self:GetWishlist()
    if not next(list) then return end
    owner.wishlistPrices = owner.wishlistPrices or {}
    for _, row in pairs(rows) do
        local key = self:PriceKey(row.itemID, row.name)
        if key and list[key] and self:IsNumber(row.price) and row.price > 0
            and self:IsNumber(row.quantity) and row.quantity > 0 then
            local old = owner.wishlistPrices[key]
            if not old or row.price < old.price then
                owner.wishlistPrices[key] = {price = row.price, link = row.link}
            end
        end
    end
end

function Module:NotifyWishlist(owner, scope, buyout)
    if not scope or scope ~= self:GetMarketKey() then return end
    self:CheckWishlistExpiry()
    local today = date("%Y-%m-%d", self:Now())
    for key, entry in pairs(self:GetWishlist()) do
        local result = owner.wishlistPrices and owner.wishlistPrices[key]
        if result and not self:WishlistExpired(entry, today)
            and result.price <= entry.maximum then
            UI:Print("Wishlist: " .. (result.link or entry.link or entry.name)
                .. " - " .. self:Money(result.price)
                .. (buyout and " buyout/unit" or " AH low/unit (may be bid)")
                .. " (max " .. self:Money(entry.maximum) .. ").")
        end
    end
    owner.wishlistPrices = nil
end

UI:RegisterEvent("PLAYER_LOGIN", function() Module:CheckWishlistExpiry() end)

local function Label(parent, color)
    local label = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(label, 10, color or Palette.text)
    return label
end

local function Input(panel, title, x, width, max)
    local label = Label(panel, Palette.gold)
    label:SetPoint("TOPLEFT", x, 0)
    label:SetText(title)
    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetPoint("TOPLEFT", x, -16)
    box:SetSize(width, 24)
    box:SetAutoFocus(false)
    box:SetMaxLetters(max)
    box:SetTextInsets(7, 7, 0, 0)
    Components:StyleInput(box, {metallic = true, frameColor = GOLD})
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local function Button(panel, title, x, width, callback)
    local button = CreateFrame("Button", nil, panel)
    button:SetSize(width, 24)
    button:SetPoint("TOPLEFT", x, -16)
    Components:StyleButton(button, {metallic = true, frameColor = GOLD, text = title})
    button:SetScript("OnClick", callback)
    return button
end

local COLUMNS = {
    {key = "name", title = "Item", x = 28, width = 365},
    {key = "maximum", title = "Max / unit", x = 398, width = 130},
    {key = "latest", title = "Last observed / unit", x = 540, width = 150},
    {key = "expiry", title = "Expires (local)", x = 705, width = 125},
}

function Module:ClearWishlistFocus()
    local panel = self.frame and self.frame.wishlistPanel
    if not panel then return end
    panel.item:ClearFocus()
    panel.maximum:ClearFocus()
    panel.expiry:ClearFocus()
end

function Module:EditWishlist(entry)
    local panel = self.frame.wishlistPanel
    self:ClearWishlistFocus()
    panel.editing = entry and entry.key or nil
    panel.item:SetEnabled(not entry)
    panel.item:SetText(entry and entry.name or "")
    panel.maximum:SetText(entry and self:FormatSnipePrice(entry.maximum) or "")
    panel.expiry:SetText(entry and entry.expires or "")
    Components:SetButtonText(panel.save, entry and "Save" or "Add")
    panel.cancel:SetShown(entry ~= nil)
    panel.message:SetText("")
end

function Module:CreateWishlistPanel(frame)
    local panel = CreateFrame("Frame", nil, frame)
    frame.wishlistPanel = panel
    local inset = Styles.Metrics.windowContentInset
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -42)
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, 12)
    panel.item = Input(panel, "Item name / ID / link", 0, 320, 255)
    panel.maximum = Input(panel, "Max / unit (e.g. 70g)", 332, 150, 32)
    panel.expiry = Input(panel, "Expiry (YYYY-MM-DD, optional)", 494, 200, 10)
    local function Save()
        local ok, reason = Module:SaveWishlistEntry(panel.item:GetText(),
            panel.maximum:GetText(), panel.expiry:GetText(), panel.editing)
        if ok then
            Module:EditWishlist()
            Module:RenderWishlist()
        else
            panel.message:SetText(reason)
        end
    end
    panel.save = Button(panel, "Add", 706, 82, Save)
    panel.cancel = Button(panel, "Cancel", 800, 82, function() Module:EditWishlist() end)
    panel.cancel:Hide()
    for _, box in ipairs({panel.item, panel.maximum, panel.expiry}) do
        box:SetScript("OnEnterPressed", Save)
    end
    panel.message = Label(panel, Palette.difficulty.veryHard)
    panel.message:SetPoint("TOPLEFT", 0, -44)
    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -70)
    list:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -70)
    list:SetHeight(20 + ROWS * HEIGHT)
    for _, column in ipairs(COLUMNS) do
        local title = Label(list, Palette.gold)
        title:SetPoint("TOPLEFT", column.x, 0)
        title:SetWidth(column.width)
        title:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        title:SetText(column.title)
    end
    local function Scroll(delta)
        panel.offset = (panel.offset or 0) - delta * 3
        Module:RenderWishlist()
    end
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    panel.rows = {}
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
        Components:CreateWindowCloseButton(row, {
            metallic = true, frameColor = GOLD,
            width = 20, height = 20, point = "RIGHT", x = -4, y = 0,
            onClick = function()
                if not row.data then return end
                local key = row.data.key
                Module:GetWishlist()[key] = nil
                if panel.editing == key then Module:EditWishlist() end
                GameTooltip:Hide()
                Module:RenderWishlist()
            end,
        })
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, mouseButton)
            if not self.data then return end
            if mouseButton == "LeftButton" then
                if Module:HandleItemRowModifier(self.data) then return end
                Module:EditWishlist(self.data)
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
            if data.link then GameTooltip:SetHyperlink(data.link)
            elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(data.itemID)
            else GameTooltip:SetText(data.name) end
            if self.seenAt then
                GameTooltip:AddLine("Last observed: " .. date("%Y-%m-%d %H:%M", self.seenAt))
            end
            GameTooltip:AddLine("Historical price, not a live buyout quote.", 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Click to edit maximum price or expiry.")
            GameTooltip:Show()
            Module:PositionItemTooltip()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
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
        Module:RenderWishlist()
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    panel.scroll = slider
    panel.count = Label(panel, Palette.muted)
    panel.count:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -8)
    panel:Hide()
end

function Module:RenderWishlist()
    local panel = self.frame and self.frame.wishlistPanel
    if not panel or self.page ~= "Wishlist" then return end
    local entries, today = {}, date("%Y-%m-%d", self:Now())
    for _, entry in pairs(self:GetWishlist()) do entries[#entries + 1] = entry end
    table.sort(entries, function(a, b)
        local ae, be = self:WishlistExpired(a, today) and true or false,
            self:WishlistExpired(b, today) and true or false
        if ae ~= be then return not ae end
        if a.name == b.name then return a.key < b.key end
        return a.name < b.name
    end)
    local market = self:GetMarket(self:GetMarketKey())
    local maximum = math.max(0, #entries - ROWS)
    panel.offset = math.max(0, math.min(panel.offset or 0, maximum))
    for i, row in ipairs(panel.rows) do
        local entry = entries[panel.offset + i]
        row.data = entry
        row:SetShown(entry ~= nil)
        if entry then
            local observed = market and market.items[entry.key]
            local price = observed and observed.latest
            local expired = self:WishlistExpired(entry, today)
            row.seenAt = observed and observed.seenAt
            self:SetListRowStripe(row, panel.offset + i)
            Components:SetItemSlotData(row.icon, {
                itemID = entry.itemID, link = entry.link,
                icon = entry.icon or (observed and observed.icon) or 134400,
                quality = entry.quality or (observed and observed.quality),
            })
            row.cells.name:SetText(entry.name)
            Styles:SetTextColor(row.cells.name, expired and Palette.muted
                or self:ItemRarityColor(entry.quality, entry.link or entry.itemID))
            row.cells.maximum:SetText(self:Money(entry.maximum))
            row.cells.latest:SetText(self:Money(price))
            Styles:SetTextColor(row.cells.latest, not expired and price
                and price > 0 and price <= entry.maximum and Palette.success or Palette.muted)
            row.cells.expiry:SetText(expired and (entry.expires .. " (expired)")
                or entry.expires or "-")
            Styles:SetTextColor(row.cells.expiry, expired and Palette.difficulty.veryHard or Palette.text)
        end
    end
    panel.syncing = true
    panel.scroll:SetMinMaxValues(0, math.max(1, maximum))
    panel.scroll:SetValue(panel.offset)
    panel.scroll:EnableMouse(maximum > 0)
    panel.scroll:SetAlpha(maximum > 0 and 1 or 0.45)
    local thumb = panel.scroll:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, panel.scroll:GetHeight()
            * math.min(1, ROWS / math.max(1, #entries))))
    end
    panel.syncing = false
    panel.count:SetText(#entries == 0 and "No wishlist entries."
        or string.format("%d-%d / %d items", panel.offset + 1,
            math.min(#entries, panel.offset + ROWS), #entries))
end
