local Components = KamiUI.Components

-- Equipped bags are already stored separately from their contents for
-- account searches. Index those records by the actual container ID.
function Components:GetCachedBagItems(equippedBags, bankTabs)
    local byBagID = {}
    local hasExplicitIDs = false
    for _, item in ipairs(equippedBags or {}) do
        if type(item.bagID) == "number" then
            byBagID[item.bagID] = item
            hasExplicitIDs = true
        end
    end

    if not bankTabs or hasExplicitIDs then
        return byBagID
    end

    -- Older bank snapshots recorded equipped bags in tab order but did
    -- not save their IDs. Reconstruct only a complete, matching sequence.
    -- The base tab and empty purchased slots have no equipped bag.
    local occupied = {}
    for _, tab in ipairs(bankTabs) do
        if tab.index and tab.index > 1 and not tab.emptyBagSlot
            and (tab.slotCount or 0) > 0 then
            occupied[#occupied + 1] = tab
        end
    end

    if #occupied ~= #(equippedBags or {}) then
        return byBagID
    end

    for index, tab in ipairs(occupied) do
        local item = equippedBags[index]
        if not tab.icon or tab.icon ~= item.icon then
            return byBagID
        end
    end

    for index, tab in ipairs(occupied) do
        byBagID[tab.bagID] = equippedBags[index]
    end
    return byBagID
end

-- Cached views cannot use the live player's inventory or bank location.
-- Prefer the actual saved hyperlink, then the saved item ID.
function Components:ShowCachedBagTooltip(tooltip, item)
    if not item then return false end

    if type(item.link) == "string" and item.link ~= ""
        and pcall(tooltip.SetHyperlink, tooltip, item.link) then
        return true
    end

    if type(item.itemID) == "number" and item.itemID > 0 then
        if tooltip.SetItemByID
            and pcall(tooltip.SetItemByID, tooltip, item.itemID) then
            return true
        end
        return pcall(tooltip.SetHyperlink, tooltip, "item:" .. item.itemID)
    end

    return false
end
