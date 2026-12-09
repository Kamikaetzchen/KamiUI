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
