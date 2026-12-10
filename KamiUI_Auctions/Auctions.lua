local UI = KamiUI
local Module = UI:NewModule("Auctions", "KamiUI_Auctions")

Module.results = {}
Module.status = "Visit an auctioneer to search."
Module.page = "Browse"

function Module:GetDatabase()
    return UI:GetDatabase("auctions", {
        schemaVersion = 1,
        markets = {},
        lastFullRequest = 0,
        searchHistory = {},
    })
end

function Module:IsNumber(value)
    return UI:CanAccessValue(value) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end

function Module:IsString(value)
    return UI:CanAccessValue(value) and type(value) == "string"
        and value ~= ""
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

-- Account-wide explicit search expressions, separate from market prices.
-- Keep bookmarks even when pruning the bounded recent-search history.
local RECENT_SEARCH_LIMIT = 100

function Module:RememberSearch(expression, signature)
    if not self:IsString(expression) or #expression > 1024
        or not self:IsString(signature) then return end
    local history = self:GetDatabase().searchHistory
    local entry = history[signature] or {}
    entry.expression = expression
    entry.lastUsed = self:Now()
    history[signature] = entry
    local recent = {}
    for key, item in pairs(history) do
        if type(item) == "table" and not item.bookmarked then
            recent[#recent + 1] = { key = key, lastUsed = item.lastUsed or 0 }
        end
    end
    table.sort(recent, function(a, b)
        if a.lastUsed ~= b.lastUsed then return a.lastUsed > b.lastUsed end
        if a.key == b.key then return false end
        if a.key == signature then return true end
        if b.key == signature then return false end
        return a.key < b.key
    end)
    for i = RECENT_SEARCH_LIMIT + 1, #recent do
        history[recent[i].key] = nil
    end
end

function Module:ToggleSearchBookmark(signature)
    local entry = self:GetDatabase().searchHistory[signature]
    if type(entry) ~= "table" then return end
    entry.bookmarked = not entry.bookmarked or nil
end

function Module:GetSearchHistoryRows()
    local rows = {}
    for signature, entry in pairs(self:GetDatabase().searchHistory) do
        if type(entry) == "table" and self:IsString(entry.expression) then
            rows[#rows + 1] = {
                signature = signature, expression = entry.expression,
                lastUsed = entry.lastUsed or 0,
                bookmarked = entry.bookmarked == true,
            }
        end
    end
    table.sort(rows, function(a, b)
        if a.bookmarked ~= b.bookmarked then return a.bookmarked end
        if a.lastUsed ~= b.lastUsed then return a.lastUsed > b.lastUsed end
        return a.expression:lower() < b.expression:lower()
    end)
    return rows
end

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
