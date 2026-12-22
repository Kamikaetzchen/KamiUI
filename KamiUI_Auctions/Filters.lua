local UI = KamiUI
local Module = UI:GetModule("Auctions")

-- Read the native Forever category tree without changing its selection.
-- Save a name path, not a transient table or an index into that tree.
local function CopyFilters(category)
    local filters, seen = {}, {}
    for _, filter in ipairs(category.filters or {}) do
        if Module:IsNumber(filter.classID)
            and (filter.subClassID == nil
                or Module:IsNumber(filter.subClassID))
            and (filter.inventoryType == nil
                or Module:IsNumber(filter.inventoryType)) then
            local key = tostring(filter.classID) .. ":"
                .. tostring(filter.subClassID) .. ":"
                .. tostring(filter.inventoryType)
            if not seen[key] then
                seen[key] = true
                filters[#filters + 1] = {
                    classID = filter.classID,
                    subClassID = filter.subClassID,
                    inventoryType = filter.inventoryType,
                }
            end
        end
    end
    return filters
end

function Module:GetBrowseCategories()
    if self.browseCategories then return self.browseCategories end
    if type(AuctionCategories) ~= "table" and self.page == "History"
        and not self.ahOpen and not InCombatLockdown() then
        -- Load only the native category definitions; do not open the AH.
        UI:SafeCall(C_AddOns and C_AddOns.LoadAddOn, "Blizzard_AuctionHouseUI")
    end
    if type(AuctionCategories) ~= "table" or #AuctionCategories == 0 then
        return nil
    end
    local tree, byPath = {}, {}
    local function Add(categories, output, parent)
        for _, category in ipairs(categories) do
            if Module:IsString(category.name)
                and not (category.flags and category.flags.WOW_TOKEN_FLAG) then
                local filters = CopyFilters(category)
                if #filters > 0 then
                    local path = parent and (parent.path .. " > " .. category.name)
                        or category.name
                    local node = {
                        name = category.name, path = path, parent = parent,
                        children = {}, classFilters = filters,
                        implicitFilter = category.implicitFilter,
                    }
                    output[#output + 1] = node
                    byPath[path] = node
                    Add(category.subCategories or {}, node.children, node)
                end
            end
        end
    end
    Add(AuctionCategories, tree)
    if #tree == 0 then return nil end
    self.browseCategories, self.browseCategoriesByPath = tree, byPath
    return tree
end

function Module:GetBrowseCategory(path)
    if not self:IsString(path) or not self:GetBrowseCategories() then
        return nil
    end
    return self.browseCategoriesByPath[path]
end

-- Generic browse updates have no request token. Require the current
-- category as well as the search text before accepting nonempty results.
-- A missing item type is not evidence that a row matches the category.
function Module:MatchesBrowseCategory(category, itemID)
    if not category then return true end
    local instant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
    local _, _, _, _, _, classID, subClassID = UI:SafeCall(instant, itemID)
    if not self:IsNumber(classID) then return false end
    local inventoryType
    for _, filter in ipairs(category.classFilters) do
        if classID == filter.classID and (filter.subClassID == nil
            or self:IsNumber(subClassID) and subClassID == filter.subClassID)
        then
            if filter.inventoryType == nil then return true end
            if inventoryType == nil then
                inventoryType = UI:SafeCall(
                    C_Item and C_Item.GetItemInventoryTypeByID, itemID)
            end
            if self:IsNumber(inventoryType)
                and inventoryType == filter.inventoryType then
                return true
            end
        end
    end
    return false
end

-- Keep normalized scalar options separate from the native category tree.
Module.browseRanges = {
    { label = "Required level", min = "minLevel", max = "maxLevel" },
    { label = "Item level", min = "minItemLevel", max = "maxItemLevel" },
    { label = "% of Usual", min = "minPercent", max = "maxPercent",
        decimal = true },
    { label = "Bag slots", min = "minSlots", max = "maxSlots" },
}

function Module:NormalizeBrowseOptions(source)
    if source == nil then return {} end
    if type(source) ~= "table" then return nil, "Invalid saved filters." end
    local options = {}
    for _, range in ipairs(self.browseRanges) do
        for _, key in ipairs({ range.min, range.max }) do
            local raw = source[key]
            if raw ~= nil and raw ~= "" then
                local value = tonumber(raw)
                if not self:IsNumber(value) or value < 0
                    or (not range.decimal and value % 1 ~= 0)
                    or value > 100000000 then
                    return nil, "Invalid " .. range.label .. " range."
                end
                options[key] = value
            end
        end
        if options[range.min] and options[range.max]
            and options[range.min] > options[range.max] then
            return nil, "Min exceeds max: " .. range.label .. "."
        end
    end
    if source.quality ~= nil then
        local quality = source.quality
        if not self:IsNumber(quality) or quality % 1 ~= 0
            or quality < 1 or quality > 5 then
            return nil, "Invalid minimum quality."
        end
        options.quality = quality
    end
    if source.usable == true then
        if not (Enum and Enum.AuctionHouseFilter
            and Enum.AuctionHouseFilter.UsableOnly) then
            return nil, "Native usable filter unavailable."
        end
        options.usable = true
    end
    -- Native Browse uses zero as its sentinel for an unset level bound.
    if options.minLevel == 0 then options.minLevel = nil end
    if options.maxLevel == 0 then
        return nil, "Maximum required level must be at least 1."
    end
    return options
end

function Module:BrowseOptionsSignature(options)
    local parts = {}
    for _, range in ipairs(self.browseRanges) do
        for _, key in ipairs({ range.min, range.max }) do
            if options and options[key] ~= nil then
                parts[#parts + 1] = key .. "=" .. tostring(options[key])
            end
        end
    end
    if options and options.quality then
        parts[#parts + 1] = "quality=" .. options.quality
    end
    if options and options.usable then parts[#parts + 1] = "usable" end
    -- Keep old bookmarks identifiable; never silently replay removed bounds.
    if options and (options.minPrice or options.maxPrice) then
        parts[#parts + 1] = "legacyPrice=" .. tostring(options.minPrice)
            .. ":" .. tostring(options.maxPrice)
    end
    return table.concat(parts, ",")
end

function Module:BrowseOptionsText(options)
    local parts = {}
    for _, range in ipairs(self.browseRanges) do
        local low, high = options and options[range.min],
            options and options[range.max]
        if low ~= nil or high ~= nil then
            parts[#parts + 1] = range.label .. " "
                .. (low ~= nil and tostring(low) or "*") .. "-"
                .. (high ~= nil and tostring(high) or "*")
        end
    end
    if options and options.quality then
        parts[#parts + 1] = ({"Common", "Uncommon", "Rare",
            "Epic", "Legendary"})[options.quality] .. "+"
    end
    if options and options.usable then parts[#parts + 1] = "Usable" end
    if options and (options.minPrice or options.maxPrice) then
        parts[#parts + 1] = "Legacy price filter"
    end
    return table.concat(parts, "; ")
end

function Module:IsBagCategory(path, options)
    if options and (options.minSlots or options.maxSlots) then return true end
    local category = self:GetBrowseCategory(path)
    local classes = Enum and Enum.ItemClass
    if not category or not classes then return false end
    for _, f in ipairs(category.classFilters) do
        if f.classID ~= classes.Container and f.classID ~= classes.Quiver then
            return false
        end
    end
    return #category.classFilters > 0
end

-- The native Forever browse table uses GetExtraBrowseInfo for capacity.
-- Only interpret this value as slots for actual container/quiver items.
function Module:ResolveBagSlots(row)
    if row.bagSlots ~= nil or row.notContainer then return true end
    local instant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
    local _, _, _, _, _, classID = UI:SafeCall(instant, row.itemID)
    local classes = Enum and Enum.ItemClass
    if not classes or not self:IsNumber(classID) then return false end
    if classID ~= classes.Container and classID ~= classes.Quiver then
        row.notContainer = true
        return true
    end
    local slots = UI:SafeCall(C_AuctionHouse
        and C_AuctionHouse.GetExtraBrowseInfo, row.itemKey)
    if self:IsNumber(slots) and slots > 0 and slots % 1 == 0 then
        row.bagSlots = slots
        return true
    end
    return false
end

-- Return nil for a missing value required by an active local filter.
-- Never treat unknown price, quality, capacity or reference as zero.
function Module:MatchesBrowseOptions(row, options, scope, nativeQuality)
    if not options then return true end
    local function Range(value, low, high)
        if low == nil and high == nil then return true end
        if not Module:IsNumber(value) then return nil end
        return (low == nil or value >= low) and (high == nil or value <= high)
    end
    local function Positive(value)
        return self:IsNumber(value) and value > 0 and value or nil
    end
    local level = row.itemKey and Positive(row.itemKey.itemLevel)
    if (options.minItemLevel or options.maxItemLevel) and not level then
        local value = UI:SafeCall(C_Item and C_Item.GetDetailedItemLevelInfo,
            row.link or row.itemID)
        level = Positive(value)
    end
    local usual
    if options.minPercent or options.maxPercent then
        usual = Positive(self:GetUsual(self:GetHistoryItem(row, scope)))
    end
    local price = Positive(row.price)
    if (options.minSlots or options.maxSlots) and row.notContainer then
        return false
    end
    local values = {
        { level, options.minItemLevel, options.maxItemLevel },
        { price and usual and math.floor(price / usual * 100 + 0.5),
            options.minPercent, options.maxPercent },
        { row.bagSlots, options.minSlots, options.maxSlots },
        { row.quality, not nativeQuality and options.quality or nil, nil },
    }
    local missing = false
    for _, v in ipairs(values) do
        local result = Range(v[1], v[2], v[3])
        if result == false then return false end
        if result == nil then missing = true end
    end
    if missing then return nil end
    return true
end

function Module:ResolveRequiredLevel(row, historical)
    if self:IsNumber(row.requiredLevel) then return row.requiredLevel end
    local level
    if not historical and row.itemKey then
        level = UI:SafeCall(C_AuctionHouse
            and C_AuctionHouse.GetItemKeyRequiredLevel, row.itemKey)
    end
    if not self:IsNumber(level) then
        local getInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
        local _, _, _, _, required = UI:SafeCall(getInfo, row.link or row.itemID)
        level = required
    end
    if self:IsNumber(level) and level >= 0 and level % 1 == 0 then
        row.requiredLevel = level
        return level
    end
end

-- Historical rows have no live native ItemKey. Use saved capacity or
-- readable local item tooltip data, never issue a Browse query.
function Module:ResolveHistoryBagSlots(row)
    if self:IsNumber(row.bagSlots) then return row.bagSlots end
    local instant = GetItemInfoInstant or (C_Item and C_Item.GetItemInfoInstant)
    local _, _, _, _, _, classID = UI:SafeCall(instant, row.itemID)
    local classes = Enum and Enum.ItemClass
    if not classes or not self:IsNumber(classID) then return end
    if classID ~= classes.Container and classID ~= classes.Quiver then
        row.notContainer = true
        return
    end
    local data = UI:SafeCall(C_TooltipInfo and C_TooltipInfo.GetItemByID,
        row.itemID)
    if not UI:CanAccessValue(data) or type(data) ~= "table"
        or not UI:CanAccessValue(data.lines)
        or type(data.lines) ~= "table" then return end
    for _, line in ipairs(data.lines) do
        local value = line.leftText
        if self:IsString(value) then
            local slots = tonumber(value:match("(%d+)%s+[Ss]lot"))
            if slots and slots > 0 then
                row.bagSlots = slots
                return slots
            end
        end
    end
end

function Module:MatchesHistoryFilters(row, category, options, scope)
    if not self:MatchesBrowseCategory(category, row.itemID) then return false end
    if not options then return true end
    if options.minLevel or options.maxLevel then
        local level = self:ResolveRequiredLevel(row, true)
        if not self:IsNumber(level)
            or (options.minLevel and level < options.minLevel)
            or (options.maxLevel and level > options.maxLevel) then
            return false
        end
    end
    if options.usable then
        local usable = UI:SafeCall(C_Item and C_Item.IsUsableItem,
            row.link or row.itemID)
        if not UI:CanAccessValue(usable) or usable ~= true then return false end
        local required = self:ResolveRequiredLevel(row, true)
        local level = UI:SafeCall(UnitLevel, "player")
        if not self:IsNumber(required) or not self:IsNumber(level)
            or required > level then return false end
    end
    if options.minSlots or options.maxSlots then self:ResolveHistoryBagSlots(row) end
    if options.quality and not self:IsNumber(row.quality) then
        local _, _, quality = UI:SafeCall(GetItemInfo
            or (C_Item and C_Item.GetItemInfo), row.link or row.itemID)
        if self:IsNumber(quality) then row.quality = quality end
    end
    return self:MatchesBrowseOptions(row, options, scope) == true
end
