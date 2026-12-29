local UI = KamiUI
local Module = UI:GetModule("Auctions")
local Components = UI.Components
local Styles = UI.Styles
local Palette = UI.Palette
local GOLD_TINT = Palette.metallicTint.auctions
local Clock = GetTimePreciseSec or GetTime

local WIDTH, HEIGHT = 960, 550
local INSET = Styles.Metrics.windowContentInset
local SIDEBAR_WIDTH, SIDEBAR_GAP = 218, 12
local SIDEBAR_HEIGHT = HEIGHT - 91 - 8
local CONTENT_WIDTH = WIDTH - 2 * INSET - SIDEBAR_WIDTH - SIDEBAR_GAP
local ROWS, ROW_HEIGHT = 14, 21
local COUNTER_WIDTH = 112
local TABS = { "Browse", "Sell", "Auctions", "History", "Wishlist" }
local COLUMNS = {
    { key = "name", title = "Item", x = 28, width = 300 },
    { key = "slots", title = "Slots", x = 332, width = 54 },
    { key = "level", title = "Req. Lv", x = 332, width = 54 },
    { key = "quantity", title = "Qty", x = 390, width = 58 },
    { key = "price", title = "Lowest / unit", x = 454, width = 120 },
    { key = "percent", title = "% of usual", x = 580, width = 112 },
}

local function ExtraColumn(module)
    if module.page ~= "Browse" and module.page ~= "History" then return end
    if module.page == "Browse" and module.detailItem then return end
    local path, options
    if module.page == "History" then
        path, options = module.historyAppliedCategory, module.historyAppliedOptions
    else
        path, options = module.resultCategoryPath, module.resultBrowseOptions
    end
    if module:IsBagCategory(path, options) then return "slots" end
    if not path or (options and (options.minLevel or options.maxLevel)) then
        return "level"
    end
    local category = module:GetBrowseCategory(path)
    local classes = Enum and Enum.ItemClass
    if category and classes then
        for _, f in ipairs(category.classFilters) do
            if f.classID == classes.Weapon or f.classID == classes.Armor then
                return "level"
            end
        end
    end
end

local function Label(parent, size, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(text, size, color or Palette.text)
    return text
end

local function Button(parent, text, width, callback)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 24)
    Components:StyleButton(button, {
        metallic = true, text = text, frameColor = GOLD_TINT,
    })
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
    Module:StyleListRow(row)
    row.highlight = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(1, 0.84, 0, 0.20)
    row.highlight:Hide()
    row.itemSlot = Components:CreateItemSlot(row, {
        frameType = "Frame", size = 20, metallic = true,
        highlight = false, count = false,
    })
    row.itemSlot:SetPoint("LEFT", 3, 0)
    row.itemSlot:EnableMouse(false)
    row.cells = {}
    for _, column in ipairs(COLUMNS) do
        local text = Label(row, 10)
        text:SetPoint("LEFT", row, "LEFT", column.x, 0)
        text:SetWidth(column.width)
        text:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        text:SetWordWrap(false)
        row.cells[column.key] = text
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, mouseButton)
        if mouseButton == "LeftButton" and Module:HandleItemRowModifier(self.data) then return end
        if mouseButton == "RightButton" then
            if self.data and not IsModifiedClick() and not IsShiftKeyDown()
                and not IsControlKeyDown() and not IsAltKeyDown() then
                Module:SearchClickedItem(self.data.link, self.data.name)
            end
            return
        end
        if Module.purchase or Module.job or not self.data then return end
        if Module.page == "Browse" and Module.detailItem
            and Module.detailItem.isCommodity then
            if Module.sniper then return end
            Module:SelectCommodityTier(self.data)
        elseif Module.page == "Browse" and not Module.detailItem
            and self.data and self.data.itemKey then
            Module:OpenDetails(self.data)
        else
            Module.selected = self.data
            Module:RenderRows()
        end
    end)
    row:SetScript("OnEnter", function(self)
        local data = self.data
        if not data then return end
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        if Module:IsString(data.link) then
            GameTooltip:SetHyperlink(data.link)
        elseif GameTooltip.SetItemByID and Module:IsNumber(data.itemID)
            and data.itemID > 0 then
            GameTooltip:SetItemByID(data.itemID)
            if not GameTooltip:NumLines() or GameTooltip:NumLines() == 0 then
                GameTooltip:SetText(data.name or ("Item " .. data.itemID))
            end
        else
            GameTooltip:SetText(data.name or ("Item " .. data.itemID))
        end
        if data.itemKey and data.displayName then
            local key = data.itemKey
            GameTooltip:AddLine(string.format(
                "ItemKey: %d / %d / %d / %d", key.itemID,
                key.itemLevel, key.itemSuffix, key.battlePetSpeciesID))
        end
        -- The shared Tooltips module displays AH Price. Row-specific
        -- prices and observation details remain in the Auctions view.
        GameTooltip:Show()
        Module:PositionItemTooltip()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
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

-- Keep independent local sort choices for Browse and History.
-- Sort copies of the displayed lists, not the scanner's result buffer.
local function SortState(module)
    module.sortStates = module.sortStates or {}
    local state = module.sortStates[module.page]
    if not state then
        state = {
            key = module.page == "History" and "name" or "price",
            ascending = true,
        }
        module.sortStates[module.page] = state
    end
    return state
end

function Module:UpdateColumnLabels()
    local frame = self.frame
    if not frame then return end
    local state = SortState(self)
    local extra = ExtraColumn(self)
    frame.columnLabels.slots:GetParent():SetShown(extra == "slots")
    frame.columnLabels.level:GetParent():SetShown(extra == "level")
    frame.columnLabels.name:GetParent():SetWidth(extra and 300 or 358)
    if (state.key == "slots" or state.key == "level") and state.key ~= extra then
        state.key, state.ascending = "price", true
    end
    for _, column in ipairs(COLUMNS) do
        local title = column.title
        if column.key == "price" and self.page == "Browse"
            and self.detailItem then
            title = "Price / unit"
        end
        if state.key == column.key then
            title = title .. (state.ascending and " ^" or " v")
        end
        frame.columnLabels[column.key]:SetText(title)
    end
end

function Module:SortRows()
    local rows = self.viewRows or {}
    self:UpdateColumnLabels()
    local state = SortState(self)
    local key, ascending = state.key, state.ascending
    local scope = self:ViewScope()
    local now = self:Now()
    local decorated = {}
    local usualCache = {}
    for index, row in ipairs(rows) do
        local value
        if key == "name" then
            value = row.name and row.name:lower() or nil
        elseif key == "price" then
            value = row.price and row.price > 0 and row.price or nil
        elseif key == "quantity" then
            value = row.quantity
        elseif key == "slots" then
            value = row.bagSlots or (self.page == "History"
                and self:ResolveHistoryBagSlots(row) or nil)
        elseif key == "level" then
            value = self:ResolveRequiredLevel(row, self.page == "History")
        else
            local item = self:GetHistoryItem(row, scope)
            local usual
            if item then
                if usualCache[item] == nil then
                    usualCache[item] = self:GetUsual(item, now) or false
                end
                usual = usualCache[item]
            end
            if usual and usual > 0 then
                if row.price and row.price > 0 then
                    -- Compare the numeric ratio, not the formatted text.
                    value = row.price / usual
                end
            end
        end
        decorated[index] = { row = row, value = value, index = index }
    end
    table.sort(decorated, function(a, b)
        -- Missing values always follow known values, in either direction.
        if a.value == nil then
            if b.value ~= nil then return false end
        elseif b.value == nil then
            return true
        elseif a.value ~= b.value then
            if ascending then return a.value < b.value end
            return a.value > b.value
        end
        return a.index < b.index
    end)
    local sorted = {}
    for index, entry in ipairs(decorated) do sorted[index] = entry.row end
    self.viewRows = sorted
    self:UpdateColumnLabels()
end

function Module:SelectSort(key)
    local state = SortState(self)
    if state.key == key then
        state.ascending = not state.ascending
    else
        state.key = key
        state.ascending = key ~= "quantity"
    end
    self.offset = 0
    self:SortRows()
    self:RenderRows()
end

local function Age(at)
    if not at then return "-" end
    local seconds = math.max(0, Module:Now() - at)
    if seconds < 60 then return "<1m" end
    if seconds < 3600 then return math.floor(seconds / 60) .. "m" end
    if seconds < 86400 then return math.floor(seconds / 3600) .. "h" end
    return math.floor(seconds / 86400) .. "d"
end

-- Clicking a commodity tier sets the cumulative eligible quantity,
-- not a specific seller or a maximum unit price. Native execution
-- still uses the frozen PurchasePlan and its live revalidation.
function Module:SelectCommodityTier(selected)
    local snapshot = self.purchaseSnapshot
    if not snapshot or not snapshot.request.commodity
        or snapshot.rows ~= self.results or self.purchase or self.job
        or self.sniper or self.nativeMode or self.queryUncertain then return end
    local quantity, found = 0, false
    for _, row in ipairs(snapshot.rows) do
        if row.price <= selected.price then
            quantity = quantity + (row.buyable or 0)
        end
        if row == selected then found = true end
    end
    if not found or quantity <= 0 then return end
    if quantity > 999999 then
        self:SetStatus("Quantity exceeds the input limit; enter a smaller amount.")
        return
    end
    if not self:PurchasePlan(quantity, selected) then return end
    self.selected = selected
    self.frame.buyQuantity:SetText(tostring(quantity))
    self:RenderRows()
end

function Module:UpdatePurchaseHighlights(plan)
    local frame = self.frame
    if not frame or not frame.rows or self.page ~= "Browse"
        or not self.detailItem or not self.detailItem.isCommodity then return end
    local allocated = {}
    local snapshot = self.purchaseSnapshot
    if plan and plan.commodity and snapshot and snapshot.rows == self.results
        and snapshot.request == plan.request then
        local remaining = plan.quantity
        for _, row in ipairs(snapshot.rows) do
            if remaining <= 0 then break end
            if not plan.maximum or row.price <= plan.maximum then
                local take = math.min(remaining, row.buyable or 0)
                if take > 0 then
                    allocated[row] = take >= row.quantity and 1 or 0.5
                end
                remaining = remaining - take
            end
        end
    end
    for _, row in ipairs(frame.rows) do
        local alpha = row.data and allocated[row.data]
        row.highlight:SetAlpha(alpha or 1)
        row.highlight:SetShown(alpha ~= nil)
    end
end

function Module:RenderRows()
    local frame = self.frame
    if not frame or not frame:IsShown() then return end
    local rows = self.viewRows or {}
    local extra = ExtraColumn(self)
    self.offset = math.max(0, math.min(self.offset or 0, #rows - ROWS))
    for index, row in ipairs(frame.rows) do
        local data = rows[self.offset + index]
        row.data = data
        row:SetShown(data ~= nil)
        if data then
            self:SetListRowStripe(row, self.offset + index)
            row.highlight:SetAlpha(1)
            row.highlight:SetShown(self.selected == data)
            Components:SetItemSlotData(row.itemSlot, {
                itemID = data.itemID, link = data.link,
                icon = data.icon or 134400, quality = data.quality,
            })
            row.cells.name:SetText(data.displayName or data.name
                or ("Item " .. data.itemID))
            Styles:SetTextColor(row.cells.name, self:ItemRarityColor(
                data.quality, data.link or data.itemID))
            row.cells.name:SetWidth(extra and 300 or 358)
            row.cells.slots:SetShown(extra == "slots")
            row.cells.level:SetShown(extra == "level")
            if extra == "slots" then
                row.cells.slots:SetText(data.bagSlots or (self.page == "History"
                    and self:ResolveHistoryBagSlots(data)) or "-")
            elseif extra == "level" then
                row.cells.level:SetText(self:ResolveRequiredLevel(data,
                    self.page == "History") or "-")
            end
            row.cells.quantity:SetText(tostring(data.quantity or 0))
            row.cells.price:SetText(self:Money(data.price))
            local item = self:GetHistoryItem(data, self:ViewScope())
            local usual = self:GetUsual(item)
            local percent = usual and data.price > 0
                and math.floor(data.price / usual * 100 + 0.5)
            row.cells.percent:SetText(percent and (percent .. "%") or "-")
            Styles:SetTextColor(row.cells.percent,
                self:PricePercentColor(percent))
        end
    end
    frame.counter:SetText(#rows == 0 and "0 results" or string.format(
        "%d-%d / %d", self.offset + 1, math.min(#rows, self.offset + ROWS),
        #rows))
    local maxOffset = math.max(0, #rows - ROWS)
    local scrollbar = frame.scrollbar
    self.syncingScroll = true
    scrollbar:SetMinMaxValues(0, math.max(1, maxOffset))
    scrollbar:SetValue(self.offset)
    scrollbar:EnableMouse(maxOffset > 0)
    scrollbar:SetAlpha(maxOffset > 0 and 1 or 0.45)
    local thumb = scrollbar:GetThumbTexture()
    if thumb then
        local fraction = math.min(1, ROWS / math.max(1, #rows))
        thumb:SetHeight(math.max(18, scrollbar:GetHeight() * fraction))
    end
    self.syncingScroll = false
    self:UpdatePurchaseControls()

    self:RenderPriceChart(self.selected or (self.page == "Browse"
        and self.detailItem), self:ViewScope())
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
        self.viewRows = self:GetHistoryRows(frame.search:GetText(),
            self.historyAppliedCategory, self.historyAppliedOptions)
    else
        self.viewRows = {}
    end
    self.selected = nil
    if self.page == "Browse" and self.detailItem
        and self.purchaseSnapshot then
        for _, row in ipairs(self.results) do
            if (row.buyable or 0) > 0
                and (not self.sniper or row.price <= self.sniper.maximum) then
                self.selected = row
                break
            end
        end
    end
    self.offset = 0
    self:SortRows()
    self:RenderRows()
    self:UpdateControls()
    if self.page == "Wishlist" then self:RenderWishlist() end
end

-- Forever's AuctionHouseFrame OnHide closes the actual AH session.
-- Keep it shown and registered for events (including won notifications),
-- but move it entirely offscreen so transparent children cannot eat
-- clicks. Restore the standard Blizzard panel position, not a saved
-- anchor that could already be parked or changed by the panel manager.
local PARK_OFFSET = 2000

local function IsParked(native)
    local point, relative, relativePoint, x, y = native:GetPoint(1)
    -- GetPoint may round through the effective frame scale. In-game
    -- the parked x was 2000.0002441406, not exactly 2000.
    return native:GetNumPoints() == 1 and point == "LEFT"
        and relative == UIParent and relativePoint == "RIGHT"
        and type(x) == "number" and type(y) == "number"
        and math.abs(x - PARK_OFFSET) < 0.1 and math.abs(y) < 0.1
end

local function PanelOffset(getter, fallback, ...)
    local value = UI:SafeCall(getter, ...)
    return Module:IsNumber(value) and value or fallback
end

local function PositionNativeWindow(native)
    -- Match Forever's left/doublewide UIPanel layout. The default
    -- layout offsets are 16 and -116, adjusted for panel scale.
    local x = PanelOffset(GetUIPanelLayoutAttribute, 16, "LEFT_OFFSET")
        + PanelOffset(GetUIPanelAttribute, 0, native, "xoffset")
    local y = PanelOffset(GetUIPanelLayoutAttribute, -116, "TOP_OFFSET")
        + PanelOffset(GetUIPanelAttribute, 0, native, "yoffset")
    local scale = native:GetScale()
    if not Module:IsNumber(scale) or scale <= 0 then scale = 1 end
    native:ClearAllPoints()
    native:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / scale, y / scale)
    native:SetClampedToScreen(true)
    native:SetAlpha(1)
end

function Module:ParkNativeWindow()
    local native = AuctionHouseFrame
    if not self.ahOpen or self.closingAH or self.nativeMode or not native
        or not native:IsShown() or InCombatLockdown() then return end
    if self.nativeParking and IsParked(native)
        and native:GetAlpha() == 0 then return end
    self.nativeParking = { frame = native }
    native:SetAlpha(0)
    native:SetClampedToScreen(false)
    native:ClearAllPoints()
    native:SetPoint("LEFT", UIParent, "RIGHT", PARK_OFFSET, 0)
    Components:RefreshAuctionContainerGuards()
end

function Module:RestoreNativeWindow()
    Components:RefreshAuctionContainerGuards()
    return UI:RunOutOfCombat("auctions-native-window", function()
        if Module.ahOpen and not Module.nativeMode and Module.frame
            and Module.frame:IsShown() then return false end
        local saved = Module.nativeParking
        local native = saved and saved.frame
            or (Module.ahOpen and Module.nativeMode and AuctionHouseFrame)
        if not native then return false end
        PositionNativeWindow(native)
        Module.nativeParking = nil
        if Module.ahOpen and native:IsShown() then native:Raise() end
        Components:RefreshAuctionContainerGuards()
        return native:IsShown()
    end)
end

local function NativeDialogOpen(native)
    if native.BuyDialog and native.BuyDialog:IsShown() then return true end
    if native.DialogOverlay and native.DialogOverlay:IsShown() then return true end
    if AuctionHouseMultisellProgressFrame
        and AuctionHouseMultisellProgressFrame:IsShown() then return true end
    if StaticPopup_Visible then
        for _, which in ipairs(AUCTION_HOUSE_STATIC_POPUPS or {}) do
            if StaticPopup_Visible(which) then return true end
        end
        for _, which in ipairs(AuctionHouseFramePopups or {}) do
            if StaticPopup_Visible(which) then return true end
        end
    end
    return false
end

function Module:ToggleNativeWindow()
    if not self.ahOpen or self.closingAH
        or not AuctionHouseFrame or InCombatLockdown() then
        return
    end
    if self.job or self.purchase or self.sellPost then
        self:SetStatus("Finish the current query, purchase or posting first.")
        return
    end
    if self.nativeMode then
        if NativeDialogOpen(AuctionHouseFrame)
            or self:GetNativeRequestReady() ~= true then
            self:SetStatus("Finish the native AH operation first.")
            return
        end
        -- Do not leave native sell/buy-detail subframes active behind
        -- KamiUI. Keep the root and all of its native lifecycle intact.
        if AuctionHouseFrameDisplayMode and AuctionHouseFrame.SetDisplayMode then
            AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
        end
        self.nativeMode = false
        self:ParkNativeWindow()
        self:SetStatus("Ready to search.")
    else
        if self.sniper then self:StopSniping("Sniping stopped.") end
        self.nativeMode = true
        if not self:RestoreNativeWindow() then
            self.nativeMode = false
            self:ParkNativeWindow()
            self:SetStatus("Native AH unavailable. Reopen the auction house.")
            return
        end
        self:SetStatus("Native AH active. Hide it to use KamiUI searches.")
    end
    -- Never authorize a KamiUI purchase from a pre-switch result.
    self.purchaseSnapshot = nil
    self:ClearSellSelection()
    self:ResetOwnedAuctions()
    self.results, self.summaryResults, self.selected = {}, nil, nil
    self.detailItem, self.directQuery = nil, nil
    self:Refresh()
    if self.page == "Auctions" and not self.nativeMode then
        self:RequestOwnedAuctions()
    end
end

function Module:UpdateControls()
    local frame = self.frame
    if not frame then return end
    frame.status:SetText(self:GetFullScanStatus() or self.status)
    local showCounter = (self.page == "Browse" or self.page == "History")
        and not self.showSearchHistory
    frame.status:SetWidth(WIDTH - 2 * INSET
        - (showCounter and COUNTER_WIDTH + 12 or 0))
    local ready = self.ahOpen and not self.nativeMode
        and not self.job and not self.purchase and not self.sellPost
        and not self.queryUncertain
    if frame.nativeButton then
        Components:SetButtonText(frame.nativeButton,
            self.nativeMode and "Hide AH" or "Native AH")
        frame.nativeButton:SetEnabled(self.ahOpen == true
            and not self.job and not self.purchase and not self.sellPost
            and AuctionHouseFrame ~= nil
            and not InCombatLockdown())
    end
    frame.searchButton:SetEnabled(self.page == "History" or ready == true)
    if frame.filtersPanel then
        self:UpdateFilterControls(ready == true and not self.sniper)
        if frame.filterSummary then
            local path = self.browseCategoryPath
            local options = self:GetBrowseOptionsFromUI()
            local changed = path ~= self.resultCategoryPath
                or self:BrowseOptionsSignature(options) ~=
                    self:BrowseOptionsSignature(self.resultBrowseOptions)
            local active = path or self:BrowseOptionsSignature(options) ~= ""
            if self.page == "History" then
                path, options = self.historyAppliedCategory,
                    self.historyAppliedOptions
                changed = false
                active = path or self:BrowseOptionsSignature(options) ~= ""
            end
            local optionText = self:BrowseOptionsText(options)
            frame.filterSummary:SetText((active or changed)
                and ((changed and "Next search: " or "Category: ")
                    .. (path or "All") .. (optionText ~= ""
                        and " | " .. optionText or "")) or "")
            local showSummary = (active or changed)
                and (self.page == "Browse" or self.page == "History")
                and not self.showSearchHistory
            frame.filterSummary:SetShown(showSummary and true or false)
            frame.filterSummaryHover:SetShown(showSummary and true or false)
        end
    end
    local remaining = self:FullScanRemaining()
    Components:SetButtonText(frame.scanButton, remaining > 0
        and string.format("Full scan %d:%02d",
            math.floor(remaining / 60), remaining % 60)
        or self:FullScanRetryAvailable() and "Retry full scan" or "Full scan")
    frame.scanButton:SetEnabled(ready == true and remaining == 0
        and self:GetMarketKey() ~= nil)
    frame.back:SetShown(self.page == "Browse" and self.detailItem ~= nil
        and self.summaryResults ~= nil and #self.summaryResults > 1
        and not self.showSearchHistory)
    frame.back:SetEnabled(not self.nativeMode and not self.job
        and not self.purchase)
    if frame.searchHistoryButton then
        Components:SetButtonText(frame.searchHistoryButton,
            self.showSearchHistory and "Results" or "Search history")
        frame.searchHistoryButton:SetEnabled(not self.job
            and not self.purchase and not self.sellPost and not self.sniper)
    end
    self:UpdateColumnLabels()
    self:UpdatePurchaseControls()
    self:UpdateSellControls()
    self:UpdateOwnedControls()
end

function Module:ResetPurchaseQuantity()
    if self.frame and self.frame.buyQuantity then
        self.frame.buyQuantity:SetText("1")
    end
end

function Module:UpdatePurchaseControls()
    local frame = self.frame
    if not frame or not frame.buyBar or not frame.snipeButton then return end
    local plan = self.purchase
    local sniper = self.sniper
    local visible = self.page == "Browse" and not self.showSearchHistory
    frame.buyBar:SetShown(visible)
    if not visible then return end
    Components:SetButtonText(frame.snipeButton, sniper and "Stop" or "Start")
    frame.snipeButton:SetEnabled(sniper ~= nil or (self.ahOpen
        and not self.nativeMode and not self.job and not plan and not self.purchaseBlocked
        and not self.queryUncertain))
    frame.snipePrice:SetEnabled(not sniper and not plan)
    if frame.snipeStrict then
        frame.snipeStrict:SetEnabled(not sniper and not plan)
    end
    frame.snipeNotice:SetText(self.sniperNotice or "")
    Styles:SetTextColor(frame.snipeNotice,
        self.sniperError and { 1, 0.28, 0.28, 1 } or Palette.muted)
    frame.snipeNotice:SetShown(self.sniperNotice ~= nil)
    local commodity = not self.detailItem or self.detailItem.isCommodity == true
    if not commodity and frame.buyQuantity:GetText() ~= "1" then
        frame.buyQuantity:SetText("1")
    end
    local quantity = tonumber(frame.buyQuantity:GetText())
    local preview, available = self:PurchasePlan(quantity, self.selected)
    self:UpdatePurchaseHighlights(plan or preview)
    frame.buyQuantity:SetEnabled(commodity and not plan and not sniper
        and not self.purchaseBlocked and not self.job)
    frame.buyCancel:SetShown(not self.purchaseBlocked and plan ~= nil
        and plan.phase ~= "submitted")
    if frame.buyUnlock then
        frame.buyUnlock:SetShown(self.purchaseBlocked == true)
        frame.buyUnlock:SetEnabled(self.ahOpen and not self.nativeMode
            and not self.job
            and not plan and not self.queryUncertain)
        Components:SetButtonText(frame.buyUnlock, self.purchaseUnlockArmed
            and "Confirm unlock" or "Unlock")
    end
    frame.buyNotice:SetText(self.purchaseNotice or "")
    frame.buyNotice:SetShown(self.purchaseNotice ~= nil)
    -- Keep the error and sniper status in separate non-overlapping lines.
    frame.buyAverage:SetShown(false)
    local amount = plan and (plan.quoteTotal or plan.total)
        or preview and preview.total
    available = plan and plan.available or available
    -- The exceptional actions keep their own slot; give totals the
    -- remaining width instead of letting text overlap Cancel/Unlock.
    local action = frame.buyUnlock:IsShown() and frame.buyUnlock
        or frame.buyCancel:IsShown() and frame.buyCancel or frame.snipeStrict
    if frame.totalAnchor ~= action then
        frame.totalAnchor = action
        frame.buyTotal:ClearAllPoints()
        frame.buyTotal:SetPoint("LEFT", action, "RIGHT", 8, 0)
        frame.buyTotal:SetPoint("RIGHT", frame.buyQuantity, "LEFT", -8, 0)
    end
    frame.buyTotal:SetText((sniper and "Eligible: " or "Available: ")
        .. (available or "-")
        .. (action == frame.snipeStrict and "  |  " or "\n")
        .. "Total: " .. self:Money(amount))
    local displayed = plan or preview
    if frame.buyAverage and displayed and displayed.commodity and amount then
        frame.buyAverage:SetText("Avg / unit: "
            .. self:Money(math.ceil(amount / displayed.quantity)))
        frame.buyAverage:Show()
    end
    local funds = UI:SafeCall(GetMoney)
    local affordable = amount and self:IsNumber(funds) and funds >= amount
    local snapshot = self.purchaseSnapshot
    if snapshot and not snapshot.nativeReadyAt
        and self:GetNativeRequestReady() == true then
        snapshot.nativeReadyAt = Clock()
    end
    local allowQueue = sniper ~= nil and preview and preview.commodity == true
    local enabled = not self.purchaseBlocked and not self.job
        and self.ahOpen and not self.nativeMode
        and affordable and not plan and preview
        and self:CanPurchaseRequest(allowQueue == true)
    frame.buyButton:SetEnabled(enabled and true or false)
    if enabled and frame:IsShown() and self.purchaseSnapshot
        and not self.purchaseSnapshot.readyAt then
        self.purchaseSnapshot.readyAt = Clock()
    end
    Components:SetButtonText(frame.buyButton, plan and "Waiting..."
        or sniper and preview and ("Buy " .. preview.quantity) or "Buy")
    if self.purchaseBlocked then
        frame.buyTotal:SetText("Purchase locked")
        -- Preserve the full warning even when the totals area is narrow.
        frame.buyNotice:SetText(self.purchaseNotice
            or "Purchase locked: check mail/gold, then unlock.")
        frame.buyNotice:Show()
    end
end

function Module:SetPage(page)
    if self.sellPost and page ~= "Sell" then return end
    if self.purchase and self.purchase.phase == "submitted" then return end
    if self.page == "Sell" and page ~= "Sell" then
        self:ClearSellSelection()
    end
    if self.sniper and page ~= "Browse" then
        self:StopSniping("Sniping stopped.")
    end
    if self.purchase then self:CancelPurchase() end
    local frame = self.frame
    frame.CancelCompletion()
    self.page = page
    self.showSearchHistory = false
    self.showFilters = false
    frame.searchHistoryPanel:Hide()
    frame.filtersPanel:SetShown(page == "Browse")
    frame.historyFiltersPanel:SetShown(page == "History")
    self:ClearFilterFocus()
    self:RenderBrowseFilters()
    frame.searchHistoryButton:SetShown(page == "Browse")
    if page == "Sell" then self.sellInventoryDirty = true end
    local list = page == "Browse" or page == "History"
    frame.list:SetShown(list)
    frame.sellPanel:SetShown(page == "Sell")
    frame.ownedPanel:SetShown(page == "Auctions")
    frame.wishlistPanel:SetShown(page == "Wishlist")
    self:ClearWishlistFocus()
    if page == "Wishlist" then self:CheckWishlistExpiry() end
    frame.placeholder:Hide()
    frame.search:SetShown(list)
    frame.searchButton:SetShown(list)
    Components:SetButtonText(frame.searchButton, page == "History" and "Apply" or "Search")
    frame.clearSearch:SetShown(list)
    frame.scanButton:SetShown(page == "Browse")
    frame.counter:SetShown(list)
    frame.priceChart:SetShown(list)
    frame.search:ClearFocus()
    frame.search:SetText(page == "Browse" and (self.searchText or "")
        or page == "History" and (self.historyFilter or "") or "")
    for _, tab in ipairs(frame.tabs) do
        Components:SetTabState(tab, tab.page == page, true)
    end
    self:Refresh()
    if page == "Auctions" then self:RequestOwnedAuctions() end
end

local SEARCH_HISTORY_HEIGHT = ROW_HEIGHT
local SEARCH_HISTORY_HEADER = 22
local SEARCH_HISTORY_FOOTER = 20
local SEARCH_HISTORY_ROWS = math.floor((SIDEBAR_HEIGHT
    - SEARCH_HISTORY_HEADER - SEARCH_HISTORY_FOOTER) / SEARCH_HISTORY_HEIGHT)

-- Format each saved term independently without modifying its replay
-- expression. Resolve exact names only from local market data.
local function ExactSearchTerm(term)
    return term:match("^(.-)%s*/[eE][xX][aA][cC][tT]%s*$")
end

local function ColorSearchText(text, color)
    local r, g, b = Styles:GetColorChannels(color)
    return string.format("|cff%02x%02x%02x%s|r",
        math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5), (text:gsub("|", "||")))
end

local function FormatSearchHistory(items)
    local market = Module:GetMarket(Module:GetMarketKey())
    local wanted, matches = {}, {}
    for _, entry in ipairs(items) do
        for term in entry.expression:gmatch("[^;]+") do
            local name = ExactSearchTerm(term:match("^%s*(.-)%s*$"))
            if name then wanted[name:lower()] = true end
        end
    end
    local function Add(name, item)
        local existing = matches[name]
        if existing == false then return end
        if existing and existing.itemID ~= item.itemID then
            matches[name] = false
        elseif not existing or (not Module:IsNumber(existing.quality)
            and Module:IsNumber(item.quality)) then
            matches[name] = item
        end
    end
    for name in pairs(wanted) do
        for _, item in pairs(market and market.itemKeys
            and market.itemKeys[name] or {}) do
            Add(name, item)
        end
    end
    -- One local pass also finds imported history without catalogue keys.
    if next(wanted) then
        for _, item in pairs(market and market.items or {}) do
            local name = item.name and item.name:lower()
            if name and wanted[name] then Add(name, item) end
        end
    end
    for _, entry in ipairs(items) do
        local parts = {}
        for term in entry.expression:gmatch("[^;]+") do
            term = term:match("^%s*(.-)%s*$")
            local name = ExactSearchTerm(term)
            if name then
                local item = matches[name:lower()]
                local color = item and Module:ItemRarityColor(item.quality,
                    item.link or item.itemID) or Palette.muted
                parts[#parts + 1] = ColorSearchText("[" .. name .. "]", color)
            else
                parts[#parts + 1] = ColorSearchText(term, Palette.muted)
            end
        end
        local display = table.concat(parts, "; ")
        if entry.categoryPath then
            display = (display ~= "" and display .. "  " or "")
                .. ColorSearchText("[" .. entry.categoryPath .. "]", Palette.gold)
        end
        local optionsText = Module:BrowseOptionsText(entry.options)
        if optionsText ~= "" then
            display = (display ~= "" and display .. "  " or "")
                .. ColorSearchText("[" .. optionsText .. "]", Palette.gold)
        end
        entry.displayExpression = display
    end
end

-- Scrolling only consumes the session-local formatted row snapshot.
local function RenderSearchColumn(column)
    local items = column.items or {}
    local maximum = math.max(0, #items - SEARCH_HISTORY_ROWS)
    local offset = math.max(0, math.min(column.offset or 0, maximum))
    column.offset = offset
    for i, row in ipairs(column.rows) do
        local data = items[offset + i]
        row.data = data
        row:SetShown(data ~= nil)
        if data then
            Module:SetListRowStripe(row, offset + i)
            row.expression:SetText(data.displayExpression or data.expression)
        end
    end
    column.count:SetText(#items == 0 and "No entries."
        or string.format("%d-%d / %d", offset + 1,
            math.min(#items, offset + SEARCH_HISTORY_ROWS), #items))
    column.syncing = true
    local slider = column.scrollbar
    slider:SetMinMaxValues(0, math.max(1, maximum))
    slider:SetValue(offset)
    slider:EnableMouse(maximum > 0)
    slider:SetAlpha(maximum > 0 and 1 or 0.45)
    local thumb = slider:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, slider:GetHeight()
            * math.min(1, SEARCH_HISTORY_ROWS / math.max(1, #items))))
    end
    column.syncing = false
end

function Module:RenderSearchHistory()
    local panel = self.frame and self.frame.searchHistoryPanel
    if not panel or not panel:IsShown() then return end
    local bookmarks, recent = {}, {}
    local items = self:GetSearchHistoryRows()
    FormatSearchHistory(items)
    for _, item in ipairs(items) do
        local target = item.bookmarked and bookmarks or recent
        target[#target + 1] = item
    end
    panel.bookmarks.items = bookmarks
    panel.recent.items = recent
    RenderSearchColumn(panel.bookmarks)
    RenderSearchColumn(panel.recent)
end

function Module:SetSearchHistoryVisible(show)
    local frame = self.frame
    if not frame or not frame.searchHistoryPanel or self.page ~= "Browse"
        then return end
    if show and (self.job or self.purchase or self.sellPost or self.sniper)
        then return end
    self.showSearchHistory = show == true
    self.showFilters = false
    self:ClearFilterFocus()
    frame.list:SetShown(not self.showSearchHistory)
    frame.counter:SetShown(not self.showSearchHistory)
    frame.priceChart:SetShown(not self.showSearchHistory)
    frame.searchHistoryPanel:SetShown(self.showSearchHistory)
    if show then
        frame.CancelCompletion()
        frame.search:ClearFocus()
        self:RenderSearchHistory()
    end
    self:UpdateControls()
end

local FILTER_ROWS = 17
local QUALITY_NAMES = { "Any", "Common", "Uncommon", "Rare", "Epic", "Legendary" }

local function FiltersBusy(panel)
    if panel and panel.history then return false end
    return not Module.ahOpen or Module.closingAH or Module.queryUncertain
        or Module.job or Module.purchase or Module.sellPost
        or Module.sniper or Module.nativeMode
end

local function PanelPath(panel)
    if panel.history then return Module.historyCategoryPath end
    return Module.browseCategoryPath
end

local function SetPanelPath(panel, path)
    if panel.history then Module.historyCategoryPath = path
    else Module.browseCategoryPath = path end
    if not Module:IsBagCategory(path) then
        for _, key in ipairs({ "minSlots", "maxSlots" }) do
            panel.inputs[key]:SetText("")
            panel.inputs[key]:ClearFocus()
        end
    end
end

local function PanelOptions(panel)
    local options = { quality = panel.qualityValue,
        usable = panel.usable:GetChecked() == true }
    for key, input in pairs(panel.inputs) do
        if input:IsShown() then options[key] = input:GetText() end
    end
    return Module:NormalizeBrowseOptions(options)
end

local function QualityText(quality)
    if not quality then return "Any" end
    local r, g, b = Styles:GetColorChannels(Module:ItemRarityColor(quality))
    return string.format("|cff%02x%02x%02x%s+|r", math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5),
        QUALITY_NAMES[quality + 1])
end

local function SetPanelOptions(panel, options)
    options = options or {}
    for key, input in pairs(panel.inputs) do
        input:SetText(options[key] ~= nil and tostring(options[key]) or "")
        input:ClearFocus()
    end
    panel.qualityValue = options.quality
    Components:RefreshDropdown(panel.qualityDropdown)
    Components:SetToggleState(panel.usable, options.usable == true, true)
end

function Module:ClearFilterFocus()
    for _, panel in ipairs({self.frame.filtersPanel, self.frame.historyFiltersPanel}) do
        for _, input in pairs(panel.inputs) do input:ClearFocus() end
        Components:CloseDropdown(panel.qualityDropdown)
    end
end

function Module:RenderBrowseFilters(panel)
    local frame = self.frame
    if not frame then return end
    panel = panel or (self.page == "History" and frame.historyFiltersPanel
        or frame.filtersPanel)
    if not panel or not panel:IsShown() then return end
    local categories = self:GetBrowseCategories()
    local path, tree = PanelPath(panel), panel.tree
    local bags = self:IsBagCategory(path)
    for _, widget in ipairs(panel.slotWidgets) do widget:SetShown(bags) end
    local top = bags and 151 or 130
    panel.qualityLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top + 36)
    panel.quality:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -top + 40)
    panel.usable:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top + 14)
    panel.reset:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -top + 15)
    tree:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -top - 12)
    tree:SetHeight(SIDEBAR_HEIGHT - top - 12)
    local visibleRows = math.min(FILTER_ROWS,
        math.floor((SIDEBAR_HEIGHT - top - 12 - 20) / 18))
    local items = { { name = "All", depth = 0 } }
    local function Add(nodes, depth)
        for _, node in ipairs(nodes) do
            items[#items + 1] = { name = node.name, path = node.path,
                depth = depth, hasChildren = #node.children > 0 }
            if tree.expanded[node.path] then Add(node.children, depth + 1) end
        end
    end
    Add(categories or {}, 0)
    local maximum = math.max(0, #items - visibleRows)
    tree.offset = math.max(0, math.min(tree.offset or 0, maximum))
    for i, row in ipairs(tree.rows) do
        local entry = i <= visibleRows and items[tree.offset + i] or nil
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local selected = path == entry.path
            self:SetListRowStripe(row, tree.offset + i)
            row.selected:SetShown(selected)
            row.label:SetPoint("LEFT", row, "LEFT", 20 + entry.depth * 13, 0)
            row.label:SetText(entry.name)
            Styles:SetTextColor(row.label, selected and Palette.gold or Palette.text)
            row.arrow:SetPoint("LEFT", row, "LEFT", 5 + entry.depth * 13, 0)
            row.arrow:SetText(entry.hasChildren
                and (tree.expanded[entry.path] and "-" or "+") or "")
            row:SetEnabled(not FiltersBusy(panel))
        end
    end
    tree.syncing = true
    tree.slider:SetMinMaxValues(0, math.max(1, maximum))
    tree.slider:SetValue(tree.offset)
    tree.slider:SetShown(maximum > 0)
    local thumb = tree.slider:GetThumbTexture()
    if thumb then
        thumb:SetHeight(math.max(18, tree.slider:GetHeight()
            * math.min(1, visibleRows / math.max(1, #items))))
    end
    tree.syncing = false
    tree.heading:SetText(categories and "Categories" or "Categories unavailable")
end

function Module:SetBrowseCategory(path)
    self.browseCategoryPath = path
    local panel = self.frame and self.frame.filtersPanel
    if not panel then return end
    SetPanelPath(panel, path)
    panel.tree.offset, panel.tree.expanded = 0, {}
    local node = self:GetBrowseCategory(path)
    while node do
        panel.tree.expanded[node.path] = true
        node = node.parent
    end
    self:RenderBrowseFilters(panel)
end

function Module:GetBrowseOptionsFromUI()
    local panel = self.frame and self.frame.filtersPanel
    if not panel then return self.browseOptions or {} end
    return PanelOptions(panel)
end

function Module:SetBrowseOptions(options)
    self.browseOptions = options or {}
    local panel = self.frame and self.frame.filtersPanel
    if panel then SetPanelOptions(panel, options) end
end

function Module:ApplyHistoryFilters()
    local panel = self.frame.historyFiltersPanel
    local options, reason = PanelOptions(panel)
    if not options then self:SetStatus(reason); return end
    self.historyAppliedCategory = self.historyCategoryPath
    self.historyAppliedOptions = options
    self.historyFilter = self.frame.search:GetText()
    self:Refresh()
end

function Module:UpdateFilterControls(ready)
    local frame = self.frame
    for _, panel in ipairs({frame.filtersPanel, frame.historyFiltersPanel}) do
        local enabled = panel.history or ready
        panel.reset:SetEnabled(enabled)
        panel.quality:SetEnabled(enabled)
        panel.usable:SetEnabled(enabled)
        for _, input in pairs(panel.inputs) do input:SetEnabled(enabled) end
        for _, row in ipairs(panel.tree.rows) do row:SetEnabled(enabled) end
        if not enabled then Components:CloseDropdown(panel.qualityDropdown) end
    end
end

function Module:CreateFiltersPanel(frame, search, historical)
    local panel = CreateFrame("Frame", nil, frame)
    panel.history = historical == true
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -91)
    panel:SetSize(SIDEBAR_WIDTH, SIDEBAR_HEIGHT)
    if historical then frame.historyFiltersPanel = panel
    else frame.filtersPanel = panel end
    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOPRIGHT", panel, "TOPRIGHT", SIDEBAR_GAP / 2, 0)
    divider:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", SIDEBAR_GAP / 2, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(1, 0.84, 0, 0.15)
    local title = Label(panel, 12, Palette.gold)
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetText("Filters")
    local minLabel, maxLabel = Label(panel, 10, Palette.muted),
        Label(panel, 10, Palette.muted)
    minLabel:SetPoint("TOPLEFT", 131, 0)
    maxLabel:SetPoint("TOPLEFT", 179, 0)
    minLabel:SetText("Min")
    maxLabel:SetText("Max")
    panel.inputs, panel.slotWidgets = {}, {}
    for i, range in ipairs(self.browseRanges) do
        local y = -18 - (i - 1) * 21
        local label = Label(panel, 10)
        label:SetPoint("TOPLEFT", 0, y - 4)
        label:SetText(range.label)
        if range.min == "minSlots" then panel.slotWidgets[#panel.slotWidgets + 1] = label end
        for j, key in ipairs({range.min, range.max}) do
            local input = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
            input:SetSize(42, 19)
            input:SetPoint("TOPLEFT", 127 + (j - 1) * 48, y)
            input:SetAutoFocus(false)
            input:SetMaxLetters(7)
            input:SetTextInsets(3, 3, 0, 0)
            Components:StyleInput(input, { metallic = true, frameColor = GOLD_TINT })
            input:SetScript("OnEnterPressed", function(box)
                box:ClearFocus()
                search()
            end)
            input:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
            panel.inputs[key] = input
            if range.min == "minSlots" then
                panel.slotWidgets[#panel.slotWidgets + 1] = input
            end
        end
    end
    panel.qualityLabel = Label(panel, 10)
    panel.qualityLabel:SetText("Min. quality")
    panel.quality = Button(panel, "Any", 110, function() end)
    panel.quality:SetHeight(21)
    local entries = {}
    for i = 0, 5 do entries[#entries + 1] = { quality = i } end
    panel.qualityDropdown = Components:CreateDropdown(panel, {
        button = panel.quality, metallicMenu = true, menuFrameColor = GOLD_TINT,
        menuParent = frame, closeWith = panel, menuFrameStrata = "DIALOG",
        menuFrameLevel = frame:GetFrameLevel() + 20,
        minWidth = 110, rowHeight = 20,
        getEntries = function() return entries end,
        getText = function(entry)
            return QualityText(entry.quality > 0 and entry.quality or nil)
        end,
        getButtonText = function() return QualityText(panel.qualityValue) end,
        isSelected = function(entry)
            return entry.quality == (panel.qualityValue or 0)
        end,
        onSelect = function(entry)
            if FiltersBusy(panel) then return end
            panel.qualityValue = entry.quality > 0 and entry.quality or nil
            Components:RefreshDropdown(panel.qualityDropdown)
            Module:UpdateControls()
        end,
    })
    panel.usable = Components:CreateCheckbox(panel, {
        label = "Usable only", width = 106, size = 14, textRole = 10,
        textColor = Palette.text,
    })
    Components:SetToggleState(panel.usable, false, true)
    panel.usable:HookScript("OnClick", function() Module:UpdateControls() end)
    if historical then
        panel.usable:SetScript("OnEnter", function(box)
            GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
            GameTooltip:SetText("Local usability")
            GameTooltip:AddLine("Uses cached item usability and required level, not the live AH filter.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        panel.usable:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    panel.reset = Button(panel, "Reset", 66, function()
        if FiltersBusy(panel) then return end
        SetPanelPath(panel, nil)
        panel.tree.offset, panel.tree.expanded = 0, {}
        SetPanelOptions(panel, {})
        Module:RenderBrowseFilters(panel)
        if historical then Module:ApplyHistoryFilters() end
        Module:UpdateControls()
    end)
    panel.reset:SetHeight(20)
    local tree = CreateFrame("Frame", nil, panel)
    tree:SetSize(SIDEBAR_WIDTH, 230)
    tree.rows, tree.expanded = {}, {}
    panel.tree = tree
    tree.heading = Label(tree, 12, Palette.gold)
    tree.heading:SetPoint("TOPLEFT", 0, 0)
    local function Scroll(delta)
        tree.offset = (tree.offset or 0) - delta * 3
        Module:RenderBrowseFilters(panel)
    end
    tree:EnableMouse(true)
    tree:EnableMouseWheel(true)
    tree:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    for i = 1, FILTER_ROWS do
        local row = CreateFrame("Button", nil, tree)
        row:SetPoint("TOPLEFT", 0, -20 - (i - 1) * 18)
        row:SetSize(SIDEBAR_WIDTH - 12, 18)
        Module:StyleListRow(row)
        row.selected = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.selected:SetAllPoints()
        row.selected:SetColorTexture(1, 0.84, 0, 0.16)
        row.label = Label(row, 10)
        row.label:SetPoint("LEFT", 20, 0)
        row.label:SetPoint("RIGHT", -3, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.arrow = Label(row, 10, Palette.gold)
        row.arrow:SetPoint("LEFT", 5, 0)
        row:SetScript("OnClick", function(button)
            local entry = button.entry
            if FiltersBusy(panel) or not entry then return end
            if entry.path and entry.hasChildren then
                if PanelPath(panel) == entry.path then
                    tree.expanded[entry.path] = not tree.expanded[entry.path]
                else
                    tree.expanded[entry.path] = true
                end
            end
            SetPanelPath(panel, entry.path)
            Module:RenderBrowseFilters(panel)
            Module:UpdateControls()
        end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
        tree.rows[i] = row
    end
    local slider = CreateFrame("Slider", nil, tree)
    slider:SetOrientation("VERTICAL")
    slider:SetPoint("TOPRIGHT", 0, -20)
    slider:SetPoint("BOTTOMRIGHT", 0, 2)
    slider:SetMinMaxValues(0, 1)
    slider:SetValueStep(1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    Components:StyleScrollBar(slider)
    slider:SetScript("OnValueChanged", function(_, value)
        if tree.syncing then return end
        tree.offset = math.floor(value + 0.5)
        Module:RenderBrowseFilters(panel)
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    tree.slider = slider
    SetPanelOptions(panel, {})
    panel:Hide()
end

local function CreateSearchColumn(frame, panel, name, left)
    local column = CreateFrame("Frame", nil, panel)
    local width = (CONTENT_WIDTH - 12) / 2
    local x = left and 0 or width + 12
    column:SetPoint("TOPLEFT", panel, "TOPLEFT", x, 0)
    column:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", x, 0)
    column:SetWidth(width)
    local title = Label(column, 12, Palette.gold)
    title:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -1)
    title:SetText(name)
    column.rows = {}
    local list = CreateFrame("Frame", nil, column)
    list:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -SEARCH_HISTORY_HEADER)
    list:SetPoint("TOPRIGHT", column, "TOPRIGHT", -12, -SEARCH_HISTORY_HEADER)
    list:SetHeight(SEARCH_HISTORY_ROWS * SEARCH_HISTORY_HEIGHT)
    local function Scroll(delta)
        column.offset = (column.offset or 0) - delta * 3
        RenderSearchColumn(column)
    end
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    for i = 1, SEARCH_HISTORY_ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0,
            -(i - 1) * SEARCH_HISTORY_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0,
            -(i - 1) * SEARCH_HISTORY_HEIGHT)
        row:SetHeight(SEARCH_HISTORY_HEIGHT)
        Module:StyleListRow(row)
        row.expression = Label(row, 10)
        row.expression:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.expression:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.expression:SetJustifyH("LEFT")
        row.expression:SetWordWrap(false)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, mouse)
            local data = self.data
            if not data or IsModifiedClick() then return end
            if mouse == "RightButton" then
                Module:ToggleSearchBookmark(data.signature)
                Module:RenderSearchHistory()
                return
            end
            if not Module.ahOpen or Module.nativeMode or Module.closingAH
                or Module.job or Module.purchase or Module.sellPost
                or Module.queryUncertain then
                Module:SetStatus("Auction house is not ready for a new search.")
                return
            end
            frame.CancelCompletion()
            Module.searchText = data.expression
            frame.search:SetText(data.expression)
            frame.search:ClearFocus()
            frame.search:HighlightText(0, 0)
            Module:SetBrowseCategory(data.categoryPath)
            Module:SetBrowseOptions(data.options or {})
            if data.options and (data.options.minPrice or data.options.maxPrice) then
                Module:SetSearchHistoryVisible(false)
                Module:SetStatus("Price filter removed. Review filters and click Search.")
                return
            end
            local options, reason = Module:GetBrowseOptionsFromUI()
            if not options then Module:SetStatus(reason); return end
            Module:Search(data.expression, data.categoryPath, options)
        end)
        row:SetScript("OnEnter", function(self)
            if not self.data then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
            GameTooltip:SetText(self.data.displayExpression
                or self.data.expression)
            GameTooltip:AddLine("Left-click to search.")
            GameTooltip:AddLine(self.data.bookmarked
                and "Right-click to remove bookmark." or "Right-click to bookmark.")
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
        row:Hide()
        column.rows[i] = row
    end
    local scrollbar = CreateFrame("Slider", nil, column)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPRIGHT", list, "TOPRIGHT", 8, 0)
    scrollbar:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 8, 0)
    scrollbar:SetMinMaxValues(0, 1)
    scrollbar:SetValueStep(1)
    if scrollbar.SetObeyStepOnDrag then scrollbar:SetObeyStepOnDrag(true) end
    Components:StyleScrollBar(scrollbar)
    scrollbar:SetScript("OnValueChanged", function(_, value)
        if column.syncing then return end
        column.offset = math.floor(value + 0.5)
        RenderSearchColumn(column)
    end)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    column.scrollbar = scrollbar
    column.count = Label(column, 10, Palette.muted)
    column.count:SetPoint("TOPRIGHT", list, "BOTTOMRIGHT", 8, -6)
    return column
end

function Module:CreateSearchHistoryPanel(frame)
    local panel = CreateFrame("Frame", nil, frame)
    -- Results reserve room for the chart and Buy bar; saved searches
    -- use the full content height, including the space below results.
    panel:SetPoint("TOPLEFT", frame.list, "TOPLEFT")
    panel:SetPoint("TOPRIGHT", frame.list, "TOPRIGHT")
    panel:SetHeight(SIDEBAR_HEIGHT)
    frame.searchHistoryPanel = panel
    panel.bookmarks = CreateSearchColumn(frame, panel, "Bookmarks", true)
    panel.recent = CreateSearchColumn(frame, panel, "Recent searches", false)
    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetPoint("TOP", panel, "TOP", 0, 0)
    divider:SetPoint("BOTTOM", panel, "BOTTOM", 0, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(1, 0.84, 0, 0.15)
    panel:Hide()
end

function Module:CreateFrame()
    local frame, header = Components:CreateWindow("KamiUIAuctionsFrame", {
        metallic = true, width = WIDTH, height = HEIGHT,
        backgroundColor = Palette.window.neutral,
        borderColor = GOLD_TINT,
        header = { title = "Auctions", height = 32 },
        onDragStop = function(target)
            UI:SaveFramePosition(target, Module:GetDatabase())
        end,
    })
    self.frame = frame
    local close = Components:CreateHeaderCloseButton(header, {
        metallic = true, frameColor = GOLD_TINT,
        clicks = { "LeftButtonUp" },
        onClick = function() frame:Hide() end,
    })
    frame.nativeButton = Button(header, "Native AH", 90, function()
        Module:ToggleNativeWindow()
    end)
    header:PlaceAction(frame.nativeButton, "right", close, 90)
    frame.nativeButton:SetScript("OnEnter", function(button)
        GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Original Auction House")
        GameTooltip:AddLine("Show or hide the Blizzard auction window.",
            1, 1, 1, true)
        GameTooltip:AddLine("KamiUI searches are paused while it is visible.",
            1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    frame.nativeButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.tabs = {}
    for index, page in ipairs(TABS) do
        local tab = Components:CreateTab(frame, {
            metallic = true, width = 100, height = 22,
            frameColor = GOLD_TINT,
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
    search:SetSize(310, 24)
    search:SetAutoFocus(false)
    search:SetMaxLetters(1024)
    search:SetTextInsets(7, 25, 0, 0)
    Components:StyleInput(search, {
        metallic = true, frameColor = GOLD_TINT,
    })
    frame.search = search
    -- Complete only the active final semicolon-delimited term.
    -- Accepting it adds /exact; rejecting it preserves free text.
    local pending
    local function CancelCompletion()
        if pending and search:GetText() == pending.text then
            search:SetText(pending.typed)
            search:SetCursorPosition(#pending.typed)
            Module.searchText = pending.typed
        end
        pending = nil
        search:HighlightText(0, 0)
    end
    frame.CancelCompletion = CancelCompletion

    local function AcceptCompletion()
        local value = search:GetText()
        if pending and value == pending.text then
            value = value .. "/exact"
        end
        pending = nil
        search:SetText(value)
        search:HighlightText(0, 0)
        search:SetCursorPosition(#value)
        Module.searchText = value
    end

    search:SetScript("OnChar", function(self)
        if Module.page ~= "Browse" then return end
        local typed = self:GetText()
        if self:GetCursorPosition() ~= #typed then return end
        local before, prefix = typed:match("^(.*;[%s]*)([^;]*)$")
        if not before then
            before, prefix = typed:match("^(%s*)(.*)$")
        end
        if #prefix < 2 or prefix:find("/", 1, true) then return end
        local name = Module:GetSuggestions(prefix, 1)[1]
        if not name or #name < #prefix then return end
        local value = before .. name
        if #value + 6 > 1024 then return end
        self:SetText(value)
        self:SetCursorPosition(#value)
        self:HighlightText(#typed, #value)
        pending = { typed = typed, text = value }
    end)
    local function Search()
        if Module.page == "Browse" then
            AcceptCompletion()
            search:ClearFocus()
            local options, reason = Module:GetBrowseOptionsFromUI()
            if not options then Module:SetStatus(reason); return end
            Module.browseOptions = options
            Module:Search(Module.searchText, Module.browseCategoryPath, options)
        elseif Module.page == "History" then
            search:ClearFocus()
            Module:ApplyHistoryFilters()
        end
    end
    frame.clearSearch = Components:CreateWindowCloseButton(search, {
        metallic = true, frameColor = GOLD_TINT,
        width = 19, height = 18, artSize = 18, crossSize = 10,
        point = "RIGHT", x = -3, y = 0,
        clicks = { "LeftButtonUp" },
        onClick = function()
            if Module.page == "Browse" and (Module.job or Module.purchase
                or Module.sniper or Module.sellPost) then return end
            CancelCompletion()
            search:SetText("")
            search:ClearFocus()
            if Module.page == "History" then
                Module.historyFilter = ""
                Module:Refresh()
            else
                Module.searchText = ""
            end
        end,
    })
    search:SetScript("OnEnterPressed", Search)
    search:SetScript("OnTabPressed", function()
        if Module.page == "Browse" then AcceptCompletion() end
    end)
    search:SetScript("OnEscapePressed", function(self)
        CancelCompletion()
        self:ClearFocus()
    end)
    search:SetScript("OnTextChanged", function(self, user)
        if user and Module.page == "History" then
            Module.historyFilter = self:GetText()
            Module:Refresh()
        elseif user and Module.page == "Browse" then
            if Module.sniper then
                Module:StopSniping("Sniping stopped: Search changed.")
            end
            pending = nil
            Module.searchText = self:GetText()
        end
    end)

    frame.searchButton = Button(frame, "Search", 75, Search)
    frame.searchButton:SetPoint("LEFT", search, "RIGHT", 5, 0)
    frame.scanButton = Button(frame, "Full scan", 140,
        function() Module:FullScan() end)
    frame.scanButton:SetPoint("LEFT", frame.searchButton, "RIGHT", 5, 0)
    frame.back = Button(frame, "Back", 65,
        function() Module:BackToBrowse() end)
    frame.back:Hide()
    frame.searchHistoryButton = Button(frame, "Search history", 105, function()
        Module:SetSearchHistoryVisible(not Module.showSearchHistory)
    end)
    frame.searchHistoryButton:SetPoint("LEFT", frame.scanButton, "RIGHT", 5, 0)
    frame.back:SetPoint("LEFT", frame.searchHistoryButton, "RIGHT", 5, 0)

    frame.status = Label(frame, 10, Palette.muted)
    frame.status:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -70)
    frame.status:SetWidth(WIDTH - 2 * INSET)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetWordWrap(false)

    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", frame, "TOPLEFT",
        INSET + SIDEBAR_WIDTH + SIDEBAR_GAP, -91)
    list:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET, -91)
    list:SetHeight(20 + ROWS * ROW_HEIGHT)
    frame.list = list
    -- Thin, subdued gold dividers bound the results vertically.
    local red, green, blue = Styles:GetColorChannels(GOLD_TINT)
    for _, edge in ipairs({ "TOP", "BOTTOM" }) do
        local line = list:CreateTexture(nil, "OVERLAY")
        local y = edge == "TOP" and 3 or -2
        line:SetPoint(edge .. "LEFT", list, edge .. "LEFT", 0, y)
        line:SetPoint(edge .. "RIGHT", list, edge .. "RIGHT", 0, y)
        line:SetHeight(1)
        line:SetColorTexture(red * 0.45, green * 0.45, blue * 0.45, 0.85)
    end
    frame.columnLabels = {}
    for _, column in ipairs(COLUMNS) do
        local heading = CreateFrame("Button", nil, list)
        heading:SetPoint("TOPLEFT", list, "TOPLEFT", column.x, 0)
        heading:SetSize(column.width, 18)
        local text = Label(heading, 10, Palette.gold)
        text:SetAllPoints(heading)
        text:SetJustifyH(column.key == "name" and "LEFT" or "RIGHT")
        text:SetText(column.title)
        local highlight = heading:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 1, 1, 0.08)
        heading.sortKey = column.key
        heading:SetScript("OnClick", function(self)
            Module:SelectSort(self.sortKey)
        end)
        frame.columnLabels[column.key] = text
    end
    local rows = CreateFrame("Frame", nil, list)
    rows:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -20)
    rows:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", -12, 0)
    rows:EnableMouse(true)
    rows:EnableMouseWheel(true)
    rows:SetScript("OnMouseWheel", function(_, delta)
        Module:Scroll(-delta * 3)
    end)
    frame.rows = {}
    for index = 1, ROWS do frame.rows[index] = MakeRow(rows, index) end

    local scrollbar = CreateFrame("Slider", nil, list)
    scrollbar:SetOrientation("VERTICAL")
    scrollbar:SetPoint("TOPRIGHT", rows, "TOPRIGHT", 12, 0)
    scrollbar:SetPoint("BOTTOMRIGHT", rows, "BOTTOMRIGHT", 12, 0)
    scrollbar:SetMinMaxValues(0, 1)
    scrollbar:SetValueStep(1)
    if scrollbar.SetObeyStepOnDrag then
        scrollbar:SetObeyStepOnDrag(true)
    end
    Components:StyleScrollBar(scrollbar)
    scrollbar:SetScript("OnValueChanged", function(_, value)
        if Module.syncingScroll then return end
        Module.offset = math.floor(value + 0.5)
        Module:RenderRows()
    end)
    scrollbar:EnableMouseWheel(true)
    scrollbar:SetScript("OnMouseWheel", function(_, delta)
        Module:Scroll(-delta * 3)
    end)
    frame.scrollbar = scrollbar

    frame.counter = Label(frame, 10, Palette.muted)
    frame.counter:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -INSET, -70)
    frame.counter:SetWidth(COUNTER_WIDTH)
    frame.counter:SetJustifyH("RIGHT")
    frame.counter:SetWordWrap(false)
    -- Keep the filter context visible without reserving a list footer.
    -- The right side of the search row is free even with Back visible.
    frame.filterSummary = Label(frame, 10, Palette.gold)
    frame.filterSummary:SetPoint("RIGHT", frame, "TOPRIGHT", -INSET, -52)
    frame.filterSummary:SetWidth(200)
    frame.filterSummary:SetJustifyH("RIGHT")
    frame.filterSummary:SetWordWrap(false)
    local summaryHover = CreateFrame("Frame", nil, frame)
    summaryHover:SetAllPoints(frame.filterSummary)
    summaryHover:EnableMouse(true)
    summaryHover:SetScript("OnEnter", function(owner)
        local text = frame.filterSummary:GetText()
        if not text or text == "" then return end
        GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
        GameTooltip:SetText("Search filters")
        GameTooltip:AddLine(text, 1, 0.84, 0, true)
        GameTooltip:Show()
    end)
    summaryHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    summaryHover:Hide()
    frame.filterSummaryHover = summaryHover
    self:CreatePriceChart(frame, list, CONTENT_WIDTH)

    local buyBar = CreateFrame("Frame", nil, frame)
    buyBar:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT",
        INSET + SIDEBAR_WIDTH + SIDEBAR_GAP, 8)
    buyBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, 8)
    buyBar:SetHeight(26)
    frame.buyBar = buyBar
    local quantity = CreateFrame("EditBox", nil, buyBar, "InputBoxTemplate")
    quantity:SetSize(64, 24)
    quantity:SetAutoFocus(false)
    quantity:SetNumeric(true)
    quantity:SetMaxLetters(6)
    quantity:SetTextInsets(5, 5, 0, 0)
    Components:StyleInput(quantity, {
        metallic = true, frameColor = GOLD_TINT,
    })
    quantity:SetText("1")
    frame.buyQuantity = quantity
    quantity:SetScript("OnTextChanged", function()
        Module:UpdatePurchaseControls()
    end)
    quantity:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    quantity:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    frame.buyButton = Button(buyBar, "Buy", 92, function()
        if Module.purchase then
            Module:BeginPurchase(nil, nil)
            return
        end
        Module:BeginPurchase(tonumber(quantity:GetText()), Module.selected)
        quantity:ClearFocus()
    end)
    frame.buyButton:RegisterForClicks("LeftButtonUp")
    frame.buyButton:SetPoint("RIGHT", buyBar, "RIGHT", 0, 0)
    quantity:SetPoint("RIGHT", frame.buyButton, "LEFT", -6, 0)
    frame.buyCancel = Button(buyBar, "Cancel", 70, function()
        Module:CancelPurchase()
    end)
    -- Fixed, separate slot to the right of Strict, never over Buy.
    frame.buyUnlock = Button(buyBar, "Unlock", 108, function()
        Module:UnlockPurchase()
    end)
    frame.buyUnlock:Hide()
    frame.buyTotal = Label(buyBar, 10)
    frame.buyTotal:SetPoint("RIGHT", quantity, "LEFT", -8, 0)
    frame.buyTotal:SetJustifyH("RIGHT")
    frame.buyTotal:SetWordWrap(true)
    frame.buyAverage = Label(buyBar, 10, Palette.muted)
    frame.buyAverage:SetPoint("BOTTOMRIGHT", quantity, "TOPLEFT", -8, 2)
    frame.buyAverage:Hide()
    frame.buyNotice = Label(buyBar, 10, { 1, 0.28, 0.28, 1 })
    frame.buyNotice:SetPoint("BOTTOMRIGHT", buyBar, "TOPRIGHT", 0, 16)
    frame.buyNotice:SetPoint("BOTTOMLEFT", buyBar, "TOPLEFT", 0, 16)
    frame.buyNotice:SetJustifyH("RIGHT")
    frame.buyNotice:SetWordWrap(true)
    frame.buyNotice:Hide()

    local snipePrice = CreateFrame("EditBox", nil, buyBar, "InputBoxTemplate")
    snipePrice:SetSize(88, 24)
    snipePrice:SetAutoFocus(false)
    snipePrice:SetMaxLetters(32)
    snipePrice:SetTextInsets(5, 5, 0, 0)
    Components:StyleInput(snipePrice, {
        metallic = true, frameColor = GOLD_TINT,
    })
    snipePrice:SetText("0g 00s 00c")
    frame.snipePrice = snipePrice
    local function NormalizePrice(box)
        local amount = Module:ParseSnipePrice(box:GetText())
        if amount then box:SetText(Module:FormatSnipePrice(amount)) end
    end
    snipePrice:SetScript("OnEditFocusLost", NormalizePrice)
    snipePrice:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    snipePrice:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    frame.snipeButton = Button(buyBar, "Start", 52, function()
        if Module.sniper then
            Module:StopSniping("Sniping stopped.")
        else
            AcceptCompletion()
            search:ClearFocus()
            snipePrice:ClearFocus()
            Module:StartSniping(search:GetText(), snipePrice:GetText(),
                tonumber(quantity:GetText()), frame.snipeStrict:GetChecked() == true)
            quantity:ClearFocus()
        end
    end)
    frame.snipeButton:SetPoint("LEFT", buyBar, "LEFT", 0, 0)
    local maxLabel = Label(buyBar, 10)
    maxLabel:SetText("Max / unit")
    maxLabel:SetPoint("LEFT", frame.snipeButton, "RIGHT", 6, 0)
    snipePrice:SetPoint("LEFT", maxLabel, "RIGHT", 6, 0)
    frame.snipeStrict = Components:CreateCheckbox(buyBar, {
        label = "Strict", width = 54, size = 14, textRole = 10,
        textColor = Palette.text,
    })
    frame.snipeStrict:SetPoint("LEFT", snipePrice, "RIGHT", 8, 0)
    Components:SetToggleState(frame.snipeStrict, true, true)
    frame.snipeStrict:SetScript("OnEnter", function(box)
        GameTooltip:SetOwner(box, "ANCHOR_TOP")
        GameTooltip:SetText("Strict price")
        GameTooltip:AddLine("On: never pay more than the displayed total.", 1, 1, 1, true)
        GameTooltip:AddLine("Off: accept a higher quote only within Max / unit (average). Individual units may cost more.", 1, 0.82, 0, true)
        GameTooltip:Show()
    end)
    frame.snipeStrict:SetScript("OnLeave", function() GameTooltip:Hide() end)
    frame.buyCancel:SetPoint("LEFT", frame.snipeStrict, "RIGHT", 12, 0)
    frame.buyUnlock:SetPoint("LEFT", frame.snipeStrict, "RIGHT", 12, 0)
    frame.buyTotal:SetPoint("LEFT", frame.snipeStrict, "RIGHT", 8, 0)
    frame.snipeNotice = Label(buyBar, 10, Palette.muted)
    frame.snipeNotice:SetPoint("BOTTOMLEFT", buyBar, "TOPLEFT", 0, 3)
    frame.snipeNotice:SetPoint("BOTTOMRIGHT", buyBar, "TOPLEFT", 320, 3)
    frame.snipeNotice:SetJustifyH("LEFT")
    frame.snipeNotice:SetWordWrap(true)
    frame.snipeNotice:Hide()
    buyBar:Hide()

    frame.placeholder = Label(frame, 12, Palette.muted)
    frame.placeholder:SetPoint("CENTER")
    frame.placeholder:SetWidth(WIDTH - 2 * INSET)
    frame.placeholder:SetJustifyH("CENTER")
    self:CreateSellPanel(frame)
    self:CreateOwnedPanel(frame)
    self:CreateWishlistPanel(frame)
    self:CreateSearchHistoryPanel(frame)
    self:CreateFiltersPanel(frame, Search, false)
    self:CreateFiltersPanel(frame, Search, true)

    local elapsed, buyElapsed = 0, 0
    frame:SetScript("OnUpdate", function(_, delta)
        -- UIParent may update panel anchors after AH open or bag layout
        -- changes. Correct the parked anchor before the next render.
        if Module.ahOpen and not Module.nativeMode then
            Module:ParkNativeWindow()
        end
        elapsed = elapsed + delta
        buyElapsed = buyElapsed + delta
        if elapsed >= 1 then
            elapsed, buyElapsed = 0, 0
            Module:UpdateControls()
        elseif buyElapsed >= 0.05 then
            buyElapsed = 0
            -- Ready events remain the fast path. Poll only while a
            -- sniper result can become buyable without a new query.
            if Module.sniper and Module.purchaseSnapshot
                and not Module.job and not Module.purchase then
                Module:UpdatePurchaseControls()
            end
        end
    end)
    frame:SetScript("OnHide", function()
        Module:ClearFilterFocus()
        Module:ClearWishlistFocus()
        frame.buyQuantity:ClearFocus()
        frame.search:ClearFocus()
        CancelCompletion()
        GameTooltip:Hide()
        -- Both the X button and UISpecialFrames/Escape hide this window.
        -- Closing an active visit must end the actual AH interaction,
        -- not reveal the parked Blizzard window. The CLOSED event owns
        -- purchase/post reconciliation, query cleanup and native restore.
        if Module.ahOpen and not Module.closingAH then
            Module.closingAH = true
            if Module.sniper then Module:StopSniping("Sniping stopped.") end
            C_AuctionHouse.CloseAuctionHouse()
        end
    end)
    Components:RegisterEscapeClose(frame)
    UI:ApplyFramePosition(frame, self:GetDatabase(), "position", 210, 0)
end

-- Shared entry point for AH right clicks and external Shift-left
-- clicks. Native mode leaves original inventory interactions available.
-- Do not disturb an in-flight query/purchase.
function Module:SearchClickedItem(link, name)
    if not self.ahOpen or not self.frame or not self.frame:IsShown()
        or (InCombatLockdown and InCombatLockdown()) then
        return false
    end
    if not self:IsString(name) and self:IsString(link) then
        name = link:match("|Hitem:[^|]+|h%[(.-)%]|h")
        if not self:IsString(name) then
            name = UI:SafeCall(GetItemInfo, link)
        end
    end
    if not self:IsString(name) or name:find("[;/]")
        or #name + 6 > 1024 then
        return false
    end
    if self.nativeMode then
        self:SetStatus("Hide the native AH before searching with KamiUI.")
        return true
    end
    if self.purchase or self.job or self.sellPost or self.queryUncertain then
        self:SetStatus(self.queryUncertain
            and "Reopen the auction house before searching again."
            or "Auction house busy. Click again when ready.")
        return true
    end
    if self.sniper then
        self:StopSniping("Sniping stopped: Manual search.")
    end
    local expression = name .. "/exact"
    self.frame.CancelCompletion()
    if self.page ~= "Browse" then self:SetPage("Browse") end
    self.searchText = expression
    self.frame.search:SetText(expression)
    self.frame.search:ClearFocus()
    self.frame.search:HighlightText(0, 0)
    self:SetBrowseCategory(nil)
    self:SetBrowseOptions({})
    self:Search(expression)
    return true
end

function Module:Show(page)
    if self.closingAH then return end
    if not self.frame then self:CreateFrame() end
    self.frame:Show()
    self:SetPage(page or self.page)
end

UI:RegisterCommand("auctions", "show", function()
    Module:Show(Module.ahOpen and "Browse" or "History")
end, "Open Auctions")
UI:RegisterCommand("auctions", "scan", function() Module:FullScan() end,
    "Request full auction scan")


-- Independent, copyable diagnostic window. It does not own the AH
-- interaction and closing it must not close the auctioneer session.
function Module:ShowFullScanLog()
    local log = self.lastFullScanLog
    if type(log) ~= "table" or type(log.lines) ~= "table" then
        print("KamiUI: No full scan diagnostics recorded yet.")
        return
    end
    local dialog = self.fullScanLogFrame
    if not dialog then
        local header
        dialog, header = Components:CreateWindow("KamiUIFullScanLogFrame", {
            metallic = true, width = 680, height = 440, strata = "DIALOG",
            backgroundColor = Palette.window.neutral,
            borderColor = GOLD_TINT,
            header = { title = "Full Scan Diagnostics", height = 32 },
        })
        dialog:SetPoint("CENTER", UIParent, "CENTER")
        Components:CreateHeaderCloseButton(header, {
            metallic = true, frameColor = GOLD_TINT,
            clicks = { "LeftButtonUp" },
            onClick = function() dialog:Hide() end,
        })
        local hint = Label(dialog, 11, Palette.muted)
        hint:SetPoint("TOPLEFT", dialog, "TOPLEFT", 12, -38)
        hint:SetText("Session only. Ctrl+A, Ctrl+C to copy. Reopen to refresh.")
        local scroll = CreateFrame("ScrollFrame", nil, dialog,
            "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", dialog, "TOPLEFT", 12, -61)
        scroll:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -30, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(630)
        edit:SetHeight(1)
        edit:SetTextInsets(3, 3, 3, 3)
        edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
        scroll:SetScrollChild(edit)
        dialog.edit, dialog.scroll = edit, scroll
        dialog:SetScript("OnHide", function() edit:ClearFocus() end)
        Components:RegisterEscapeClose(dialog)
        self.fullScanLogFrame = dialog
    end
    local parts = {}
    if not log.finished then
        parts[#parts + 1] = "Scan still running."
    end
    if (log.omitted or 0) > 0 then
        parts[#parts + 1] = tostring(log.omitted) .. " older log lines omitted."
    end
    for _, line in ipairs(log.lines) do parts[#parts + 1] = line end
    dialog:Show()
    dialog:Raise()
    dialog.edit:SetText(table.concat(parts, "\n"))
    dialog.edit:SetCursorPosition(0)
    dialog.scroll:SetVerticalScroll(0)
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
end

UI:RegisterCommand("auctions", "scanlog", function()
    Module:ShowFullScanLog()
end, "Copy latest full scan diagnostics")
