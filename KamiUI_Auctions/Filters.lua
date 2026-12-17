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
