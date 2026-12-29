local UI = KamiUI
local Module = UI:NewModule("Auctions", "KamiUI_Auctions")

Module.results = {}
Module.status = "Visit an auctioneer to search."
Module.page = "Browse"

function Module:IsNumber(value)
    return UI:CanAccessValue(value) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end

function Module:IsString(value)
    return UI:CanAccessValue(value) and type(value) == "string"
        and value ~= ""
end

-- Consume modified clicks even if the native action cannot be performed.
-- Never let a failed chat link or dressing-room action select an auction.
function Module:HandleItemRowModifier(data)
    if not IsModifiedClick() and not IsShiftKeyDown()
        and not IsControlKeyDown() and not IsAltKeyDown() then
        return false
    end
    if not data then return true end
    local link = self:IsString(data.link) and data.link or nil
    if not link and self:IsNumber(data.itemID) and data.itemID > 0 then
        local _, cachedLink = UI:SafeCall(
            (C_Item and C_Item.GetItemInfo) or GetItemInfo, data.itemID)
        if self:IsString(cachedLink) then link = cachedLink end
    end
    if link and HandleModifiedItemClick then
        UI:SafeCall(HandleModifiedItemClick, link)
    end
    return true
end

function Module:Now()
    return GetServerTime and GetServerTime() or time()
end

-- Forever's backend subrealm is not the auction market. Require readable
-- region/ruleset/faction rather than placing all unknown markets together.
function Module:GetMarketKey()
    local region = UI:SafeCall(GetCurrentRegionName)
    if not self:IsString(region) then
        local id = UI:SafeCall(GetCurrentRegion)
        if not self:IsNumber(id) or id <= 0 then return nil end
        region = ({ "US", "KR", "EU", "TW", "CN" })[id]
    end
    if not self:IsString(region) then return nil end

    local faction = UI:SafeCall(UnitFactionGroup, "player")
    if not self:IsString(faction)
        or (faction ~= "Horde" and faction ~= "Alliance") then
        return nil
    end

    local rules = Enum and Enum.GameRule
    local getRule = C_GameRules and C_GameRules.IsGameRuleActive
    if not rules or not getRule then return nil end

    local function Active(rule)
        if rule == nil then return nil end
        local value = UI:SafeCall(getRule, rule)
        if UI:CanAccessValue(value) and type(value) == "boolean" then
            return value
        end
    end

    local hardcore = Active(rules.HardcoreRuleset)
    local pvp = Active(rules.PvPRuleset)
    local rp = Active(rules.RPRuleset)
    if hardcore == nil or pvp == nil or rp == nil then return nil end
    local mode = rp and (pvp and "RPPvP" or "RP")
        or (pvp and "PvP" or "Normal")
    if hardcore then mode = "Hardcore-" .. mode end
    return region:upper() .. "|" .. mode .. "|" .. faction
end

function Module:SetStatus(message)
    self.status = message
    if self.UpdateControls then self:UpdateControls() end
end

function Module:Money(value)
    if not self:IsNumber(value) or value <= 0 then return "-" end
    value = math.floor(value + 0.5)
    local g = math.floor(value / 10000)
    local s = math.floor(value / 100) % 100
    local c = value % 100
    -- Keep amounts in the caller's text color; tint only the suffix.
    local gold = "|cffffd700g|r"
    local silver = "|cffc7c7cfs|r"
    local copper = "|cffeda55fc|r"
    if g > 0 then
        return string.format("%d%s %02d%s %02d%s",
            g, gold, s, silver, c, copper)
    end
    if s > 0 then
        return string.format("%d%s %02d%s", s, silver, c, copper)
    end
    return c .. copper
end

-- Evenly spaced price comparison gradient, clamped outside 25-175%.
-- Use the same rounded percentage for the displayed number and color.
local PRICE_COLOR_STOPS = {
    { 41 / 255, 146 / 255, 1, 1 }, -- Blue at 25%.
    UI.Palette.difficulty.easy,    -- Green at 62.5%.
    UI.Palette.difficulty.normal,  -- Yellow at 100%.
    UI.Palette.difficulty.hard,    -- Orange at 137.5%.
    UI.Palette.difficulty.veryHard, -- Red at 175%.
}

function Module:PricePercentColor(percent)
    if not self:IsNumber(percent) then return UI.Palette.muted end
    local position = math.max(0, math.min(4, (percent - 25) / 37.5))
    local index = math.min(4, math.floor(position) + 1)
    local fraction = position - (index - 1)
    local ar, ag, ab = UI.Styles:GetColorChannels(PRICE_COLOR_STOPS[index])
    local br, bg, bb = UI.Styles:GetColorChannels(PRICE_COLOR_STOPS[index + 1])
    return {
        ar + (br - ar) * fraction,
        ag + (bg - ag) * fraction,
        ab + (bb - ab) * fraction,
        1,
    }
end

-- Use native quality colors, falling back to the shared text color.
-- Cached imported history may not contain quality metadata yet.
function Module:ItemRarityColor(quality, item)
    if not self:IsNumber(quality) and item then
        local _, _, value = UI:SafeCall(
            (C_Item and C_Item.GetItemInfo) or GetItemInfo, item)
        quality = value
    end
    return self:IsNumber(quality) and ITEM_QUALITY_COLORS
        and ITEM_QUALITY_COLORS[quality] or UI.Palette.text
end

-- Account-wide explicit search expressions, separate from market prices.
-- Keep bookmarks even when pruning the bounded recent-search history.
local RECENT_SEARCH_LIMIT = 100

-- Recency needs an order, not a calendar timestamp. Migrate existing
-- saved searches once, retaining the relative order and all bookmarks.
local function SearchDatabase()
    local db = Module:GetDatabase()
    if db.searchOrderVersion ~= 1 then
        local old = {}
        for key, entry in pairs(db.searchHistory) do
            if type(entry) == "table" then
                old[#old + 1] = {
                    key = key, entry = entry,
                    time = Module:IsNumber(entry.lastUsed) and entry.lastUsed or 0,
                }
            end
        end
        table.sort(old, function(a, b)
            if a.time ~= b.time then return a.time < b.time end
            return a.key < b.key
        end)
        for i, item in ipairs(old) do
            item.entry.order, item.entry.lastUsed = i, nil
        end
        db.searchSerial = #old
        db.searchOrderVersion = 1
    end
    return db
end

local function TouchSearch(db, entry)
    db.searchSerial = (db.searchSerial or 0) + 1
    entry.order = db.searchSerial
end

local function PruneSearches(history)
    local recent = {}
    for key, entry in pairs(history) do
        if type(entry) == "table" and not entry.bookmarked then
            recent[#recent + 1] = { key = key, order = entry.order or 0 }
        end
    end
    table.sort(recent, function(a, b)
        if a.order ~= b.order then return a.order > b.order end
        return a.key < b.key
    end)
    for i = RECENT_SEARCH_LIMIT + 1, #recent do
        history[recent[i].key] = nil
    end
end

function Module:RememberSearch(expression, signature, categoryPath, options)
    if type(expression) ~= "string" or #expression > 1024
        or (expression == "" and not self:IsString(categoryPath)
            and self:BrowseOptionsSignature(options) == "")
        or not self:IsString(signature) then return end
    local db = SearchDatabase()
    local history = db.searchHistory
    local entry = history[signature] or {}
    entry.expression = expression
    entry.categoryPath = categoryPath
    entry.options = options
    TouchSearch(db, entry)
    history[signature] = entry
    PruneSearches(history)
end

function Module:ToggleSearchBookmark(signature)
    local db = SearchDatabase()
    local entry = db.searchHistory[signature]
    if type(entry) ~= "table" then return end
    entry.bookmarked = not entry.bookmarked or nil
    -- Moving an old bookmark back to Recent should not immediately
    -- evict it because its last search was outside the recent cap.
    if not entry.bookmarked then TouchSearch(db, entry) end
    PruneSearches(db.searchHistory)
end

function Module:GetSearchHistoryRows()
    local rows = {}
    for signature, entry in pairs(SearchDatabase().searchHistory) do
        if type(entry) == "table" and type(entry.expression) == "string"
            and (entry.expression ~= "" or self:IsString(entry.categoryPath)
                or self:BrowseOptionsSignature(entry.options) ~= "") then
            rows[#rows + 1] = {
                signature = signature, expression = entry.expression,
                categoryPath = entry.categoryPath, options = entry.options,
                order = entry.order or 0,
                bookmarked = entry.bookmarked == true,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.bookmarked ~= b.bookmarked then return a.bookmarked end
        if a.order ~= b.order then return a.order > b.order end
        return a.expression:lower() < b.expression:lower()
    end)
    return rows
end

UI:RegisterEvent("PLAYER_LOGIN", function() SearchDatabase() end)

-- Flat, alternating rows for market tables and saved searches.
function Module:StyleListRow(row)
    row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -2)
    row.stripe:SetAllPoints()
    row.stripe:SetColorTexture(1, 1, 1, 0.055)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.08)
end

function Module:SetListRowStripe(row, index)
    row.stripe:SetShown(index % 2 == 0)
end

-- Anchor item tooltips below and to the right of the current cursor.
function Module:PositionItemTooltip()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
        x / scale + 12, y / scale - 12)
end
