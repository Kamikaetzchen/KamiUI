local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components
local Module = UI:NewModule("Account", "KamiUI_Account")

local INSET = Styles.Metrics.windowContentInset
local CONTENT_TOP = 32 + 1 + Styles.Metrics.windowContentGap
local WIDTH = 756
local HEIGHT = 540
local SLOT_SIZE = 36
local SLOT_GAP = 3
local GRID_COLUMNS = 19
local GRID_ROWS = 9
local ROW_HEIGHT = 43
local ROW_GAP = 2
local CHARACTER_ROWS = 10
local MAX_LEVEL = 60
local XP_BAR_HEIGHT = 3
local XP_BAR_BOTTOM = 4
local MONEY_ICON_SIZE = 12
local MONEY_ICON_GAP = 2
local XP_BAR_TRACK_COLOR = { 0.65, 0.65, 0.67, 1 }

local function GetDatabase()
    return UI:GetDatabase("account", {})
end

local function GetBagCharacters()
    local bags = KamiUIDB and KamiUIDB.bags
    return bags and bags.characters or {}
end

local function GetCharacterEntries()
    local byKey = {}
    local characters = UI:GetCharactersModule()
    if characters and characters.GetSortedCharacters then
        for _, entry in ipairs(characters:GetSortedCharacters()) do
            byKey[entry.key] = entry.character
        end
    end
    for key, data in pairs(GetBagCharacters()) do
        if not byKey[key] then
            byKey[key] = UI:GetCharacterProfile(key, data)
        end
    end

    local entries = {}
    for key, profile in pairs(byKey) do
        entries[#entries + 1] = {
            key = key,
            character = profile or {},
        }
    end
    return UI:SortCharacterEntries(entries)
end

-- Account-wide daily OHLC snapshots, in copper.
function Module:CaptureGoldHistory()
    if not self.goldHistoryReady then return end
    local currentKey = UI:GetCurrentCharacterKey()
    local money = GetMoney and GetMoney()
    if not currentKey or not UI:CanAccessValue(money)
        or type(money) ~= "number" then return end

    local total = money
    for _, entry in ipairs(GetCharacterEntries()) do
        if entry.key ~= currentKey then
            local amount = entry.character.money
            if type(amount) == "number" then
                total = total + amount
            end
        end
    end

    local db = GetDatabase()
    db.goldHistory = db.goldHistory or {}
    local day = date("%Y-%m-%d")
    local candle = db.goldHistory[day]
    if not candle then
        db.goldHistory[day] = {
            open = total, high = total, low = total, close = total,
        }
    else
        candle.high = math.max(candle.high, total)
        candle.low = math.min(candle.low, total)
        candle.close = total
    end
end

function Module:GetGoldHistory()
    return GetDatabase().goldHistory or {}
end

local function ItemID(data)
    if not data then return nil end
    if data.itemID then return tonumber(data.itemID) end
    if type(data.link) == "string" then
        return tonumber(string.match(data.link, "item:(%d+)"))
    end
    return nil
end

-- Inventory and equipped bags use separate caches. Equipment is read
-- directly from the Characters module to avoid duplicating its snapshots.
local function BuildItems()
    local items = {}
    local bagCharacters = GetBagCharacters()
    local profiles = GetCharacterEntries()

    local aux = AuxForeverAPI
    local ready = aux and type(aux.GetLatestPrice) == "function"
        and UI:SafeCall(aux.IsReady)
    local valuation = {
        available = UI:CanAccessValue(ready) and ready == true,
        total = 0,
        priced = 0,
        unpriced = 0,
        unknown = 0,
    }
    local prices = {}

    local function AddValue(item, slot, id, count)
        -- Binding belongs to a physical item instance, not its item ID.
        if slot.isBound == true then
            item.bound = item.bound + count
            return
        elseif slot.isBound ~= false then
            item.unknownBound = item.unknownBound + count
            valuation.unknown = valuation.unknown + count
            return
        end
        item.unbound = item.unbound + count
        if not valuation.available then return end

        -- Full links preserve random suffixes in Aux's price lookup.
        local key = slot.link or id
        local price = prices[key]
        if price == nil then
            price = UI:SafeCall(aux.GetLatestPrice, key)
            if not UI:CanAccessValue(price) or type(price) ~= "number"
                or not (price > 0 and price < math.huge) then
                price = false
            end
            prices[key] = price
        end
        if price then
            valuation.total = valuation.total + count * price
            valuation.priced = valuation.priced + count
        else
            valuation.unpriced = valuation.unpriced + count
        end
    end

    local function Add(slot, location)
        local id = ItemID(slot)
        if not id then return end

        local item = items[id]
        if not item then
            item = {
                id = id,
                link = slot.link,
                name = slot.name,
                icon = slot.icon,
                quality = slot.quality,
                count = 0,
                bags = 0,
                bank = 0,
                equipped = 0,
                bound = 0,
                unbound = 0,
                unknownBound = 0,
            }
            items[id] = item
        end

        if slot.link and not item.link then item.link = slot.link end
        if slot.icon and not item.icon then item.icon = slot.icon end
        if slot.name and not item.name then item.name = slot.name end
        if slot.quality and not item.quality then item.quality = slot.quality end

        local count = slot.count or 1
        if count <= 0 then return end
        item.count = item.count + count
        item[location] = item[location] + count
        AddValue(item, slot, id, count)
    end

    for _, entry in ipairs(profiles) do
        local cached = bagCharacters[entry.key] or {}
        local profile = entry.character or {}

        for _, bag in ipairs(cached.bags or {}) do
            for _, slot in pairs(bag.slots or {}) do
                Add(slot, "bags")
            end
        end

        for _, tab in ipairs(cached.bank and cached.bank.tabs or {}) do
            for _, slot in pairs(tab.slots or {}) do
                Add(slot, "bank")
            end
        end

        for _, slot in ipairs(cached.equippedBags or {}) do
            Add(slot, "equipped")
        end

        for _, slot in ipairs(
            cached.bank and cached.bank.equippedBags or {}
        ) do
            Add(slot, "bank")
        end

        for _, slot in pairs(profile.equipment or {}) do
            Add(slot, "equipped")
        end
    end

    local result = {}
    for id, item in pairs(items) do
        if GetItemInfo then
            local name, _, quality, _, _, _, _, _, _, icon =
                GetItemInfo(item.link or id)
            if name then item.name = name end
            if quality ~= nil then item.quality = quality end
            if icon then item.icon = icon end
        end
        if not item.icon then
            if C_Item and C_Item.GetItemIconByID then
                item.icon = C_Item.GetItemIconByID(id)
            elseif GetItemIcon then
                item.icon = GetItemIcon(id)
            end
        end
        -- GetItemInfo is not guaranteed to have cached every alt's item
        -- yet. Saved hyperlinks still contain the display name, which must
        -- remain searchable while the item cache populates.
        local linkName = type(item.link) == "string"
            and string.match(item.link, "|h%[([^%]]+)%]|h")
        item.name = item.name or linkName or tostring(id)
        result[#result + 1] = item
    end

    table.sort(result, function(a, b)
        local an, bn = string.lower(a.name), string.lower(b.name)
        if an == bn then return a.id < b.id end
        return an < bn
    end)
    return result, valuation
end

local function MatchesSearch(item, search)
    search = string.lower(string.match(search or "", "^%s*(.-)%s*$"))
    if search == "" then return true end

    -- Location searches are intentionally distinct from the item's
    -- class/subclass name search. 'bag' still finds bag-type items.
    if search == "equipped" or search == "location:equipped" then
        return item.equipped > 0
    elseif search == "location:bank" then
        return item.bank > 0
    elseif search == "location:bags" then
        return item.bags > 0
    end

    return Components:ItemMatchesSearch(
        item.name,
        item.link or item.id,
        search
    )
end

local function CreateLabel(parent, size, color)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetFont("Fonts\\FRIZQT__.TTF", size or 11, "OUTLINE")
    local c = color or Palette.text
    label:SetTextColor(c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1)
    return label
end

local function SetClassColor(text, classFile)
    local c = classFile and Palette:GetClassColor(classFile)
    if c then
        text:SetTextColor(c.r or c[1] or 1, c.g or c[2] or 1, c.b or c[3] or 1)
    else
        text:SetTextColor(0.93, 0.93, 0.93)
    end
end

local ITEM_LEVEL_X = 293
local ITEM_LEVEL_WIDTH = 57
local GOLD_X = ITEM_LEVEL_X + ITEM_LEVEL_WIDTH + 3
local PROFESSION_COUNT = 5
local PROFESSION_ICON_SIZE = 32
local PROFESSION_ICON_GAP = 3
local PROFESSION_WIDTH = PROFESSION_COUNT * PROFESSION_ICON_SIZE
    + (PROFESSION_COUNT - 1) * PROFESSION_ICON_GAP
local STORAGE_ICON_SIZE = 32
local STORAGE_ICON_GAP = 3
local STORAGE_WIDTH = STORAGE_ICON_SIZE * 2 + STORAGE_ICON_GAP
local STORAGE_RIGHT_INSET = 9
local STORAGE_X = WIDTH - 2 * INSET - STORAGE_RIGHT_INSET
    - STORAGE_WIDTH
local PROFESSION_X = STORAGE_X - 13 - PROFESSION_WIDTH
local GOLD_WIDTH = PROFESSION_X - GOLD_X - 15
local SECONDARY_PROFESSIONS = { 185, 129, 356 } -- Cooking, First Aid, Fishing
local SECONDARY_SLOTS = {}
for index, id in ipairs(SECONDARY_PROFESSIONS) do
    SECONDARY_SLOTS[id] = index + 2
end
local CHARACTER_COLUMNS = {
    { key = "name", label = "Character", x = 3, width = 174 },
    { key = "level", label = "Level", x = 180, width = 53,
        digits = 2 },
    { key = "xp", label = "XP", x = 236, width = 54,
        digits = 3, suffix = "%" },
    { key = "ilvl", label = "iLvl", x = ITEM_LEVEL_X,
        width = ITEM_LEVEL_WIDTH, digits = 3, suffix = ".0" },
    { key = "gold", label = "Gold", x = GOLD_X, width = GOLD_WIDTH },
    { key = "professions", label = "Professions", x = PROFESSION_X,
        width = PROFESSION_WIDTH, sortable = false },
    { key = "storage", label = "Storage", x = STORAGE_X,
        width = STORAGE_WIDTH, sortable = false },
}

local STORAGE_SHORTCUTS = {
    {
        module = "Bags",
        label = "Bags",
        icon = "Interface\\Buttons\\Button-Backpack-Up",
    },
    {
        module = "Bank",
        label = "Bank",
        icon = 132594, -- INV_Box_01 (locked chest)
    },
}

-- Center a fixed-width number block in each column, then align the
-- integer to its right edge. Separate suffixes keep decimal points and
-- percent signs at the same x-coordinate, even with proportional fonts.
local function LayoutNumberField(row, field, column)
    local digitWidth = 0
    for digit = 0, 9 do
        field:SetText(tostring(digit))
        digitWidth = math.max(digitWidth, field:GetStringWidth())
    end
    local integerWidth = math.ceil(digitWidth * column.digits) + 1
    local suffixWidth = 0
    if column.suffix then
        if column.suffix == ".0" then
            field:SetText(".")
            suffixWidth = math.ceil(field:GetStringWidth() + digitWidth) + 1
        else
            field:SetText(column.suffix)
            suffixWidth = math.ceil(field:GetStringWidth()) + 1
        end
        local suffix = CreateLabel(row, 10)
        suffix:SetPoint("LEFT", field, "RIGHT", 0, 0)
        suffix:SetWidth(suffixWidth)
        suffix:SetJustifyH("LEFT")
        suffix:SetWordWrap(false)
        field.numberSuffix = suffix
    end

    field.integerWidth = integerWidth
    field.numberWidth = integerWidth + suffixWidth
    field:SetText("")
    field:SetWidth(integerWidth)
    field:SetWordWrap(false)
    field:SetJustifyH("RIGHT")
    field:SetPoint("LEFT", row, "LEFT",
        column.x + (column.width - field.numberWidth) / 2, 0)
end

local function SetNumberText(field, text)
    local integer, suffix = text:match("^(%d+)(.*)$")
    if integer then
        field:SetWidth(field.integerWidth)
        field:SetJustifyH("RIGHT")
        field:SetText(integer)
    else
        field:SetWidth(field.numberWidth)
        field:SetJustifyH("CENTER")
        field:SetText(text)
    end
    if field.numberSuffix then
        field.numberSuffix:SetText(integer and suffix or "")
        field.numberSuffix:SetShown(integer ~= nil)
    end
end

local function IsPrimaryProfession(profession, id)
    if id == 129 or id == 185 or id == 356 or id == 794 then
        return false
    end
    if profession.professionSlot then
        return profession.professionSlot <= 2
    end
    return profession.isPrimaryProfession == true
end

-- Use the existing character snapshot. A base skill and its recipe-bearing
-- child skill are one profession, not two icons.
local function GetRowProfessions(character)
    local saved = character.professions or {}
    local groups = {}
    local professions = UI:GetModule("Professions")
    for key, profession in pairs(saved) do
        local id = profession.parentProfessionID or profession.professionID
            or key
        local display = saved[id] or profession
        if display.professionName and
            (SECONDARY_SLOTS[id] or IsPrimaryProfession(display, id)) then
            local group = groups[id]
            if not group then
                group = { id = id, display = display, target = display }
                groups[id] = group
            end

            local complete = professions and professions.IsRecipeCacheComplete
                and professions:IsRecipeCacheComplete(profession)
                or profession.recipesCached == true
            local targetComplete = professions
                and professions.IsRecipeCacheComplete
                and professions:IsRecipeCacheComplete(group.target)
                or group.target.recipesCached == true
            if complete and (not targetComplete
                or (profession.updated or 0) > (group.target.updated or 0)) then
                group.target = profession
            end
            if not saved[id] and (profession.updated or 0)
                > (group.display.updated or 0) then
                group.display = profession
            end
        end
    end

    local primary = {}
    for id, group in pairs(groups) do
        if not SECONDARY_SLOTS[id] then
            primary[#primary + 1] = group
        end
    end
    table.sort(primary, function(a, b)
        local left = a.display.professionSlot or 99
        local right = b.display.professionSlot or 99
        if left ~= right then return left < right end
        if a.display.professionName ~= b.display.professionName then
            return a.display.professionName < b.display.professionName
        end
        return tostring(a.id) < tostring(b.id)
    end)
    local entries = { [1] = primary[1], [2] = primary[2] }
    for id, slot in pairs(SECONDARY_SLOTS) do
        entries[slot] = groups[id]
    end
    return entries
end

local function RenderRowProfessions(row, character)
    local entries = GetRowProfessions(character)
    for index, button in ipairs(row.professionButtons) do
        local entry = entries[index]
        button.profession = entry
        if entry then
            local profession = entry.display
            button.icon:SetTexture(profession.icon or entry.target.icon
                or "Interface\\Icons\\INV_Misc_QuestionMark")
            local rank = button.rank
            rank:SetText(string.format("%s/%s",
                tostring(profession.skillLevel or "?"),
                tostring(profession.maxSkillLevel or "?")))
            -- Start at eight pixels and fit wider values such as 300/300.
            local font = "Fonts\\FRIZQT__.TTF"
            for size = 8, 6, -1 do
                rank:SetFont(font, size, "OUTLINE")
                if rank:GetStringWidth() <= PROFESSION_ICON_SIZE - 4 then
                    break
                end
            end
            button:Show()
        else
            if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
            button:Hide()
        end
    end
end

local function CreateProfessionButton(row, index)
    local button = Components:CreateItemSlot(row, {
        size = PROFESSION_ICON_SIZE,
        metallic = true,
        rarityGlow = false,
        count = false,
        highlight = true,
    })
    button:SetPoint("LEFT", row, "LEFT",
        PROFESSION_X + (index - 1)
            * (PROFESSION_ICON_SIZE + PROFESSION_ICON_GAP), 0)
    button:SetFrameLevel(row:GetFrameLevel() + 2)
    button:RegisterForClicks("LeftButtonUp")

    -- Place the skill label over the icon, like an item stack count.
    local rank = CreateLabel(button, 8)
    rank:SetDrawLayer("OVERLAY", 7)
    rank:SetPoint("BOTTOM", button, "BOTTOM", 0, 3)
    rank:SetJustifyH("CENTER")
    rank:SetTextColor(1, 1, 1)
    button.rank = rank

    button:SetScript("OnEnter", function(self)
        local entry = self.profession
        if not entry then return end
        local profession = entry.display
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(profession.professionName)
        GameTooltip:AddLine(string.format("Skill: %s / %s",
            tostring(profession.skillLevel or "?"),
            tostring(profession.maxSkillLevel or "?")), 1, 1, 1)
        local module = UI:GetModule("Professions")
        if module and module.OpenProfession then
            local action = module.IsViewingProfession
                and module:IsViewingProfession(row.entryKey, entry.target)
                and "close" or "open"
            GameTooltip:AddLine("Click to " .. action .. " profession",
                0.7, 0.85, 0.7)
        else
            GameTooltip:AddLine("Professions addon unavailable", 0.7, 0.7, 0.7)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:SetScript("OnHide", function(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    button:SetScript("OnClick", function(self)
        local entry = self.profession
        local module = UI:GetModule("Professions")
        if not entry or not row.entryKey or not module
            or not module.SetViewedCharacter or not module.ShowFrame
            or not module.OpenProfession then return end
        GameTooltip:Hide()
        if module.IsViewingProfession and module.CloseFrame
            and module:IsViewingProfession(row.entryKey, entry.target) then
            module:CloseFrame()
            return
        end
        module:SetViewedCharacter(row.entryKey)
        module:ShowFrame()
        module:OpenProfession(entry.target)
        if module.frame and module.frame.Raise then
            module.frame:Raise()
        end
    end)
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel", function(_, delta)
        local pane = row:GetParent()
        local scroll = pane:GetScript("OnMouseWheel")
        if scroll then scroll(pane, delta) end
    end)
    button:Hide()
    return button
end

local function HasStorageView(key, definition)
    if not key then return false end
    -- Without an alt inventory snapshot the existing Bags view can
    -- fall back to the current player's live slots. Do not open it.
    if definition.module == "Bags" and key ~= UI:GetCurrentCharacterKey()
    then
        local cached = GetBagCharacters()[key]
        return cached ~= nil and type(cached.bags) == "table"
    end
    return true
end

local function IsViewingStorage(module, key)
    return module and module.frame and module.frame:IsShown()
        and (module.viewCharacterKey or UI:GetCurrentCharacterKey()) == key
end

local function OpenStorage(key, definition)
    if not HasStorageView(key, definition) then return end

    -- Do not switch a live/cached container grid during combat. Queue
    -- the selected GUID, not the recyclable row or a native slot.
    UI:RunOutOfCombat("account.storage." .. definition.module, function()
        if not Module.frame or not Module.frame:IsShown()
            or Module.frame.page ~= "characters"
            or not HasStorageView(key, definition) then return end
        local module = UI:GetModule(definition.module)
        if not module or not module.frame or not module.Show
            or not module.Hide or not module.SetViewedCharacter then return end

        if IsViewingStorage(module, key) then
            module:Hide()
            return
        end

        -- Bank:Show resets the view to the current player, so select
        -- the requested character after showing a closed window.
        if not module.frame:IsShown() then
            module:Show()
        end
        module:SetViewedCharacter(key)
        if module.frame.Raise then module.frame:Raise() end
    end)
end

local function CreateStorageButton(row, index, definition)
    local button = Components:CreateItemSlot(row, {
        size = STORAGE_ICON_SIZE,
        metallic = true,
        rarityGlow = false,
        count = false,
        highlight = true,
    })
    button:SetPoint("LEFT", row, "LEFT",
        STORAGE_X + (index - 1) * (STORAGE_ICON_SIZE + STORAGE_ICON_GAP),
        0)
    button:SetFrameLevel(row:GetFrameLevel() + 2)
    button:RegisterForClicks("LeftButtonUp")
    button.icon:SetTexture(definition.icon)

    button:SetScript("OnEnter", function(self)
        if not row.entryKey then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(definition.label)
        if HasStorageView(row.entryKey, definition) then
            local module = UI:GetModule(definition.module)
            local action = IsViewingStorage(module, row.entryKey)
                and "Close " or "Open "
            GameTooltip:AddLine(action .. row.name:GetText()
                .. "'s " .. definition.label, 1, 1, 1)
        else
            GameTooltip:AddLine("No cached inventory.", 0.65, 0.69, 0.76)
        end
        GameTooltip:Show()
    end)
    local function HideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnHide", HideTooltip)
    button:SetScript("OnClick", function(self)
        if not row.entryKey then return end
        HideTooltip(self)
        OpenStorage(row.entryKey, definition)
    end)
    button:EnableMouseWheel(true)
    button:SetScript("OnMouseWheel", function(_, delta)
        local pane = row:GetParent()
        local scroll = pane:GetScript("OnMouseWheel")
        if scroll then scroll(pane, delta) end
    end)
    return button
end

local function GetXPPercent(profile)
    local level = tonumber(profile.level)
    local xp = tonumber(profile.xp)
    local xpMax = tonumber(profile.xpMax)
    if not level or level <= 0 or level >= MAX_LEVEL
        or not xp or not xpMax or xpMax <= 0 then
        return nil
    end
    return math.max(0, math.min(100, xp / xpMax * 100))
end

local function GetRestedPercent(key, profile)
    local level = tonumber(profile.level)
    local maxXP = tonumber(profile.xpMax)
    if not level or level >= MAX_LEVEL or not maxXP or maxXP <= 0 then
        return nil
    end

    -- InfoPanel owns the offline rested-XP model and snapshots.
    if UI.RestedXP and UI.RestedXP.GetCharacterPercent then
        return UI.RestedXP:GetCharacterPercent(key, level, maxXP)
    end

    -- Keep live XP functional if the optional InfoPanel is disabled.
    if key == UI:GetCurrentCharacterKey() and GetXPExhaustion then
        local rested = UI:SafeCall(GetXPExhaustion)
        if UI:CanAccessValue(rested) then
            if rested == nil then rested = 0 end
            if type(rested) == "number" then
                return math.max(0, rested) / maxXP * 100, false
            end
        end
    end
    return nil
end

local function ShowXPTooltip(row)
    if not row.xpBar:IsShown() or not row.xpCurrent
        or not row.xpMaximum then
        if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        return
    end

    GameTooltip:SetOwner(row, "ANCHOR_CURSOR_RIGHT")
    GameTooltip:SetText("Experience", 1, 0.82, 0)
    local text = string.format(
        "%s/%s (%.1f%%)",
        UI:FormatNumber(row.xpCurrent),
        UI:FormatNumber(row.xpMaximum),
        row.xpCurrent / row.xpMaximum * 100
    )
    if row.restedPercent and row.restedPercent > 0 then
        text = string.format("%s (+%.1f%% rested, %s XP)", text,
            row.restedPercent,
            UI:FormatNumber(math.floor(
                row.xpMaximum * row.restedPercent / 100 + 0.5)))
    end
    GameTooltip:AddLine(text, 1, 1, 1)
    if row.restedEstimated then
        GameTooltip:AddLine("Rested XP is estimated while offline.",
            0.65, 0.69, 0.76)
    elseif row.restedPercent == nil then
        GameTooltip:AddLine("Rested XP unavailable.", 0.65, 0.69, 0.76)
    end
    GameTooltip:Show()
end

local function HideXPTooltip(row)
    if GameTooltip:IsOwned(row) then GameTooltip:Hide() end
end

local function FormatItemLevel(value)
    return type(value) == "number" and string.format("%.1f", value) or "--"
end

local function ShowItemLevelTooltip(cell)
    local row = cell:GetParent()
    if not row.entryKey then return end
    local sets = {}
    for id, set in pairs(row.equipmentSetItemLevels or {}) do
        if type(set.name) == "string" then
            sets[#sets + 1] = { id = id, data = set }
        end
    end
    table.sort(sets, function(a, b)
        local left, right = a.data, b.data
        if left.isEquipped ~= right.isEquipped then
            return left.isEquipped == true
        end
        local an, bn = left.name:lower(), right.name:lower()
        if an ~= bn then return an < bn end
        return tostring(a.id) < tostring(b.id)
    end)

    GameTooltip:SetOwner(cell, "ANCHOR_CURSOR_RIGHT")
    GameTooltip:SetText("Equipment Sets", 1, 0.82, 0)
    if #sets == 0 then
        GameTooltip:AddLine("No cached equipment sets.", 0.65, 0.69, 0.76)
    end
    for _, entry in ipairs(sets) do
        local set = entry.data
        local r, g, b = 0.93, 0.93, 0.93
        if set.isEquipped then r, g, b = 0.25, 0.9, 0.4 end
        GameTooltip:AddDoubleLine(
            set.name .. (set.isEquipped and " (Equipped)" or ""),
            FormatItemLevel(set.itemLevel), r, g, b, r, g, b
        )
    end
    GameTooltip:Show()
end

local function HideItemLevelTooltip(cell)
    if GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
end

local function SortCharacterEntries(entries, pane)
    local key = pane.sortKey or "level"
    local ascending = pane.sortAscending == true
    local currentKey = UI:GetCurrentCharacterKey()

    table.sort(entries, function(left, right)
        local a = left.character or {}
        local b = right.character or {}
        local aBank = UI:IsBankCharacter(a, left.key)
        local bBank = UI:IsBankCharacter(b, right.key)

        -- Keep bank alts below regular characters for every sort column.
        if aBank ~= bBank then
            return not aBank
        end

        local av, bv

        if key == "name" then
            av = string.lower(a.name or select(2, UI:ParseCharacterKey(left.key)))
            bv = string.lower(b.name or select(2, UI:ParseCharacterKey(right.key)))
        elseif key == "xp" then
            av = GetXPPercent(a) or -1
            bv = GetXPPercent(b) or -1
        elseif key == "ilvl" then
            av = left.itemLevel
            bv = right.itemLevel
            if (av == nil) ~= (bv == nil) then return av ~= nil end
        elseif key == "gold" then
            av = tonumber(a.money) or 0
            bv = tonumber(b.money) or 0
        else
            av = tonumber(a.level) or 0
            bv = tonumber(b.level) or 0
        end

        if av ~= bv then
            if ascending then return av < bv end
            return av > bv
        end

        -- Deterministic ordering for equal values.
        if left.key == right.key then return false end
        if left.key == currentKey then return true end
        if right.key == currentKey then return false end
        return left.key < right.key
    end)
end

local function RenderCharacters()
    local frame = Module.frame
    if not frame then return end

    local pane = frame.charactersPane
    local entries = GetCharacterEntries()
    local currentKey = UI:GetCurrentCharacterKey()
    local characters = UI:GetCharactersModule()
    local liveItemLevel = characters and characters.GetLiveEquippedItemLevel
        and characters:GetLiveEquippedItemLevel()
    for _, entry in ipairs(entries) do
        -- The current character is live; offline characters use snapshots.
        entry.itemLevel = tonumber(entry.character.equippedItemLevel)
        if entry.key == currentKey and liveItemLevel ~= nil then
            entry.itemLevel = liveItemLevel
        end
    end
    SortCharacterEntries(entries, pane)

    local maxOffset = math.max(0, #entries - CHARACTER_ROWS)
    pane.offset = math.min(maxOffset, math.max(0, pane.offset or 0))
    local totalGold = 0
    for _, entry in ipairs(entries) do
        totalGold = totalGold + (tonumber(entry.character
            and entry.character.money) or 0)
    end
    pane.count:SetText(
        #entries .. " characters  |  Total: "
        .. UI:FormatMoney(totalGold, { iconSize = 11 })
    )

    for _, heading in ipairs(pane.headings) do
        local active = heading.sortKey == pane.sortKey
        local arrow = active and (pane.sortAscending and " ^" or " v") or ""
        heading:SetText(heading.label .. arrow)
    end

    for index, row in ipairs(pane.rows) do
        local entry = entries[pane.offset + index]
        if entry then
            local profile = entry.character or {}
            row.entryKey = entry.key
            row.equipmentSetItemLevels = profile.equipmentSetItemLevels
            SetNumberText(row.ilvl, FormatItemLevel(entry.itemLevel))
            row.name:SetText(
                profile.name or select(2, UI:ParseCharacterKey(entry.key))
            )
            SetClassColor(row.name, profile.classFile)
            local tint = Palette:GetClassTint(profile.classFile)
            row.metallicFrame:SetVertexColor(unpack(tint))
            RenderRowProfessions(row, profile)
            for index, button in ipairs(row.storageButtons) do
                button.icon:SetDesaturated(not HasStorageView(
                    entry.key, STORAGE_SHORTCUTS[index]
                ))
            end

            local level = tonumber(profile.level)
            SetNumberText(row.level,
                level and level > 0 and tostring(level) or "-")
            local xpPercent = GetXPPercent(profile)
            SetNumberText(row.xp,
                xpPercent and string.format("%.0f%%", xpPercent) or "-")
            -- Offline characters use their last recorded XP snapshot.
            -- A missing snapshot is unknown, not zero progress.
            row.xpBar:SetShown(xpPercent ~= nil)
            row.xpBar:SetValue(xpPercent or 0)
            row.xpCurrent = xpPercent and tonumber(profile.xp) or nil
            row.xpMaximum = xpPercent and tonumber(profile.xpMax) or nil
            row.restedPercent, row.restedEstimated = nil, nil
            if xpPercent ~= nil then
                row.restedPercent, row.restedEstimated =
                    GetRestedPercent(entry.key, profile)
            end
            row.restedBar:SetShown(xpPercent ~= nil)
            row.restedBar:SetValue(math.min(100,
                (xpPercent or 0) + (row.restedPercent or 0)))
            local money = UI:FormatMoney(profile.money or 0, {
                iconSize = MONEY_ICON_SIZE,
            })
            -- The last coin has its own fixed anchor at the XP track end.
            row.money:SetText((money:gsub(" |T[^|]+|t$", "")))
            row:Show()
            if GameTooltip:IsOwned(row) then ShowXPTooltip(row) end
            if GameTooltip:IsOwned(row.itemLevelCell) then
                ShowItemLevelTooltip(row.itemLevelCell)
            end
        else
            row.entryKey = nil
            row.equipmentSetItemLevels = nil
            HideItemLevelTooltip(row.itemLevelCell)
            row.xpCurrent, row.xpMaximum = nil, nil
            row.restedPercent, row.restedEstimated = nil, nil
            HideXPTooltip(row)
            row.xpBar:Hide()
            row.restedBar:Hide()
            RenderRowProfessions(row, {})
            row:Hide()
        end
    end

    pane.pageLabel:SetText(
        #entries == 0 and "No characters recorded"
        or (math.min(#entries, pane.offset + 1)
            .. "-" .. math.min(#entries, pane.offset + CHARACTER_ROWS)
            .. " of " .. #entries)
    )
end

-- The native hyperlink describes the item's static bind type. Append
-- the actual saved counts without altering Blizzard's tooltip lines.
local function ShowAccountItemTooltip(tooltip, button)
    local item = button.KamiAccountItem
    if not item then return false end

    if item.link then
        tooltip:SetHyperlink(item.link)
    elseif tooltip.SetItemByID then
        tooltip:SetItemByID(item.id)
    else
        tooltip:SetHyperlink("item:" .. item.id)
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("Account binding status", 1, 0.82, 0)
    if item.bound > 0 then
        tooltip:AddDoubleLine("Soulbound / bound", tostring(item.bound),
            1, 0.82, 0, 1, 1, 1)
    end
    if item.unbound > 0 then
        tooltip:AddDoubleLine("Unbound", tostring(item.unbound),
            0.3, 0.9, 0.4, 1, 1, 1)
    end
    if item.unknownBound > 0 then
        tooltip:AddDoubleLine("Unknown", tostring(item.unknownBound),
            0.65, 0.69, 0.76, 1, 1, 1)
    end
    return true
end

local function RenderItems()
    local frame = Module.frame
    if not frame then return end
    local pane = frame.itemsPane
    local matches = {}

    for _, item in ipairs(Module.allItems or {}) do
        if MatchesSearch(item, pane.search:GetText()) then
            matches[#matches + 1] = item
        end
    end

    local maxRow = math.max(0, math.ceil(#matches / GRID_COLUMNS) - GRID_ROWS)
    pane.firstRow = math.min(maxRow, math.max(0, pane.firstRow or 0))
    local start = pane.firstRow * GRID_COLUMNS

    for index, button in ipairs(pane.buttons) do
        local item = matches[start + index]
        button.KamiAccountItem = item
        if item then
            Components:SetItemSlotData(button, {
                tooltip = ShowAccountItemTooltip,
                itemID = item.id,
                link = item.link,
                icon = item.icon,
                quality = item.quality,
                count = item.count,
            })
            button:Show()
        else
            button:Hide()
        end
    end

    pane.matchCount:SetText(#matches .. " / " .. #(Module.allItems or {}) .. " items")
    local value = Module.itemValuation
    local money = value and value.available
        and UI:FormatMoney(math.floor(value.total + 0.5), {
            iconSize = 11,
            showAll = true,
        }) or "--"
    pane.ahValue:SetText("Total AH Value: " .. money)
    if #matches == 0 then
        pane.pageLabel:SetText("No matching items")
    else
        pane.pageLabel:SetText(
            (start + 1) .. "-" .. math.min(#matches, start + #pane.buttons)
            .. " of " .. #matches
        )
    end
end

local GOLD_HISTORY_ROWS = 18
local GOLD_HISTORY_COLUMNS = {
    { key = "date", label = "Date", width = 112 },
    { key = "open", label = "Open", width = 148 },
    { key = "high", label = "High", width = 148 },
    { key = "low", label = "Low", width = 148 },
    { key = "close", label = "Close", width = 148 },
}

local function RenderGoldHistory()
    local pane = Module.frame.goldPane
    local history = Module:GetGoldHistory()
    local dates = {}
    for day in pairs(history) do
        dates[#dates + 1] = day
    end
    table.sort(dates, function(a, b) return a > b end)
    pane.offset = math.min(pane.offset,
        math.max(0, #dates - GOLD_HISTORY_ROWS))

    for i, row in ipairs(pane.rows) do
        local day = dates[pane.offset + i]
        row:SetShown(day ~= nil)
        if day then
            local candle = history[day]
            row.date:SetText(day)
            for _, column in ipairs(GOLD_HISTORY_COLUMNS) do
                local key = column.key
                if key ~= "date" then
                    row[key]:SetText(UI:FormatMoney(candle[key], {
                        iconSize = 12, showAll = true,
                    }))
                end
            end
        end
    end
    pane.pageLabel:SetText(#dates == 0 and "No gold history yet"
        or string.format("%d-%d / %d days", pane.offset + 1,
            math.min(#dates, pane.offset + GOLD_HISTORY_ROWS), #dates))
end

local CONSUMABLE_ROWS = 13
local CONSUMABLE_ROW_HEIGHT = 30
local CONSUMABLE_COLUMNS = 5
local CONSUMABLE_ICON_SIZE = 24
local CONSUMABLE_LABEL_WIDTH = 106
local CONSUMABLE_SELECTED = { 0.25, 0.90, 0.40 }
local CONSUMABLE_WARNING = { 1, 0.72, 0.27 }

local function GetConsumableDatabase()
    local db = GetDatabase()
    if type(db.consumables) ~= "table" then db.consumables = {} end
    local planner = db.consumables
    if type(planner.profiles) ~= "table" then planner.profiles = {} end
    return planner
end

-- Profiles are shared; only the selected profile belongs to the character.
-- Retain the former global selection as a migration default for characters
-- that have not yet chosen their own profile.
local function GetConsumableCharacter(db)
    local key = UI:GetCharacterGUIDKey()
    if not key then return nil end
    if type(db.characters) ~= "table" then db.characters = {} end
    if type(db.characters[key]) ~= "table" then db.characters[key] = {} end
    return db.characters[key]
end

local function GetConsumableFilter(db)
    local character = GetConsumableCharacter(db)
    local mode = character and character.filter
    return (mode == "all" or mode == "usable") and mode or "best"
end

local function ResolveConsumableProfile(db)
    local character = GetConsumableCharacter(db)
    local label = character and character.activeProfile or db.activeProfile
    local profile = db.profiles[1]
    for _, candidate in ipairs(db.profiles) do
        if candidate.label == label then
            profile = candidate
            break
        end
    end
    if character then
        character.activeProfile = profile and profile.label or nil
    end
    return profile
end

local function SelectConsumableProfile(db, profile)
    local character = GetConsumableCharacter(db)
    if character then
        character.activeProfile = profile and profile.label or nil
    end
end

local function ReplaceConsumableProfileReferences(db, oldLabel, newLabel)
    if db.activeProfile == oldLabel then db.activeProfile = newLabel end
    for _, character in pairs(db.characters or {}) do
        if type(character) == "table" and character.activeProfile == oldLabel then
            character.activeProfile = newLabel
        end
    end
end

function Module:GetActiveConsumableSelection()
    local profile = ResolveConsumableProfile(GetConsumableDatabase())
    return profile and profile.selected or {}
end

local function NotifyConsumableSelection()
    local bar = UI:GetModule("ConsumableBar")
    if bar and bar.Refresh then bar:Refresh() end
end

local function GetConsumableSelection(profile)
    return profile and profile.selected or {}
end

local function ShowConsumableTooltip(tooltip, button)
    local id = button.itemID
    local catalogue = UI.Consumables
    local item = catalogue.items[id]
    if not item then return false end
    if button.itemLink then
        tooltip:SetHyperlink(button.itemLink)
    elseif tooltip.SetItemByID then
        tooltip:SetItemByID(id)
    else
        tooltip:SetHyperlink("item:" .. id)
    end
    local pane = Module.frame.consumablesPane
    local selected = GetConsumableSelection(pane.profile)
    tooltip:AddLine(" ")
    tooltip:AddLine(not pane.profile and "Create a profile first" or selected[id] and "Selected - click to remove"
        or "Click to select", 0.25, 0.90, 0.40)
    for _, other in ipairs(catalogue.itemOrder) do
        local kind, reason = catalogue:GetConflict(id, other)
        if selected[other] and kind then
            local name = catalogue.items[other].name
            tooltip:AddLine(name .. ": " .. reason, 1, 0.72, 0.27, true)
        end
    end
    local required = catalogue:GetRequiredLevel(id)
    if required and not catalogue:IsUsable(id, catalogue:GetPlayerLevel()) then
        tooltip:AddLine("Requires level " .. required, 1, 0.3, 0.3)
    end
    if item.classNote then
        tooltip:AddLine(item.classNote, 1, 0.72, 0.27, true)
    end
    return true
end

local function RenderConsumables()
    local pane = Module.frame.consumablesPane
    local catalogue = UI.Consumables
    local selected = GetConsumableSelection(pane.profile)
    local mode = GetConsumableFilter(GetConsumableDatabase())
    local level = catalogue:GetPlayerLevel()
    local groups = catalogue:GetRows(CONSUMABLE_COLUMNS, mode, level, selected)
    for key, filter in pairs(pane.filters) do
        Components:SetTabState(filter, mode == key, true)
    end
    local usable, unavailable = {}, 0
    for id, active in pairs(selected) do
        if active and catalogue.items[id] then
            if catalogue:IsUsable(id, level) then
                usable[id] = true
            else
                unavailable = unavailable + 1
            end
        end
    end
    pane.offset = math.min(pane.offset,
        math.max(0, #groups - #pane.rows))
    local cache = {}

    for index, row in ipairs(pane.rows) do
        local group = groups[pane.offset + index]
        row:SetShown(group ~= nil)
        if group then
            row.label:SetText(group.label)
            row.separator:SetShown(group.start and index > 1)
            row.background:SetColorTexture(1, 1, 1,
                group.groupIndex % 2 == 0 and 0.045 or 0)
            local cellWidth = math.floor((WIDTH - 2 * INSET
                - CONSUMABLE_LABEL_WIDTH) / CONSUMABLE_COLUMNS)
            for column, cell in ipairs(row.cells) do
                local id = group.items[column]
                cell.itemID = id
                cell:SetShown(id ~= nil)
                if id then
                    local item = catalogue.items[id]
                    local data = cache[id]
                    if not data then
                        local name, link, quality, _, _, _, _, _, _, icon =
                            C_Item.GetItemInfo(id)
                        if not icon and C_Item.GetItemIconByID then
                            icon = C_Item.GetItemIconByID(id)
                        end
                        local count = UI:SafeCall(C_Item.GetItemCount,
                            id, false, false, false, false)
                        if not UI:CanAccessValue(count)
                            or type(count) ~= "number" then count = nil end
                        data = { name = name or item.name, link = link,
                            quality = quality, icon = icon or 134400,
                            count = count }
                        cache[id] = data
                    end
                    local active = selected[id] == true
                    local usableItem = catalogue:IsUsable(id, level)
                    local blocked, uncertain = false, false
                    for _, other in ipairs(catalogue.itemOrder) do
                        if selected[other] then
                            local kind = catalogue:GetConflict(id, other)
                            if kind == "exclusive" then blocked = true end
                            if kind == "unknown" or kind == "partial" then
                                uncertain = true
                            end
                        end
                    end
                    cell:SetWidth(cellWidth - 3)
                    cell:ClearAllPoints()
                    cell:SetPoint("LEFT", row, "LEFT",
                        CONSUMABLE_LABEL_WIDTH + (column - 1) * cellWidth, 0)
                    cell.name:SetText(data.name)
                    local detail = catalogue:GetDetail(item)
                    cell.detail:SetText(detail or "")
                    cell.detail:SetShown(detail ~= nil)
                    cell.name:ClearAllPoints()
                    if detail then
                        cell.name:SetPoint("TOPLEFT", cell.icon, "TOPRIGHT", 4, 1)
                        cell.name:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -2, -2)
                        cell.name:SetHeight(18)
                        cell.name:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
                    else
                        cell.name:SetPoint("LEFT", cell.icon, "RIGHT", 4, 0)
                        cell.name:SetPoint("RIGHT", cell, "RIGHT", -2, 0)
                        cell.name:SetHeight(CONSUMABLE_ROW_HEIGHT - 2)
                        cell.name:SetFont("Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
                    end
                    local color = active and CONSUMABLE_SELECTED
                        or (blocked or not usableItem) and Palette.muted
                        or uncertain and CONSUMABLE_WARNING or Palette.text
                    Styles:SetTextColor(cell.name, color)
                    Styles:SetTextColor(cell.detail, active and CONSUMABLE_SELECTED or Palette.muted)
                    local count = data.count
                    Components:SetItemSlotData(cell.icon, {
                        itemID = id, link = data.link,
                        quality = data.quality, icon = data.icon,
                        countText = count and tostring(count) or "?",
                        countColor = count == 0 and {1, 0.3, 0.3} or nil,
                        desaturated = not usableItem or (blocked and not active),
                        tooltip = ShowConsumableTooltip,
                    })
                    Components:SetItemSlotFrameColor(cell.icon,
                        active and CONSUMABLE_SELECTED
                        or Palette.metallicTint.neutral)
                    cell.selected:SetShown(active)
                    cell.warning:SetShown(uncertain)
                end
            end
        end
    end

    local totals, count, warnings, incomplete =
        catalogue:Summarize(usable)
    local parts = {}
    for _, stat in ipairs(catalogue.statOrder) do
        local value = totals[stat[1]]
        if value then
            parts[#parts + 1] = "+" .. value .. (stat[3] or "")
                .. " " .. stat[2]
        end
    end
    pane.summary:SetText(#parts > 0 and table.concat(parts, "   ")
        or "No modeled buff bonuses")
    local notes = { (count + unavailable) .. " selected" }
    if unavailable > 0 then
        notes[#notes + 1] = unavailable .. " above level"
    end
    if warnings > 0 then notes[#notes + 1] = warnings .. " overlap(s)" end
    if incomplete then notes[#notes + 1] = "Some effects not modeled" end
    pane.status:SetText(table.concat(notes, "  |  "))
    Styles:SetTextColor(pane.status,
        (warnings > 0 or incomplete) and CONSUMABLE_WARNING or Palette.muted)
    pane.pageLabel:SetText(#groups == 0 and "No groups"
        or string.format("%d-%d / %d rows", pane.offset + 1,
            math.min(pane.offset + #pane.rows, #groups), #groups))
end

function Module:RefreshCharacterRows()
    if self.frame and self.frame:IsShown()
        and self.frame.charactersPane:IsShown() then
        RenderCharacters()
    end
end

function Module:Refresh()
    if not self.frame then return end
    self.allItems, self.itemValuation = BuildItems()
    RenderCharacters()
    RenderItems()
    RenderGoldHistory()
    if self.frame.page == "consumables" then
        RenderConsumables()
    end
end

function Module:SetPage(page)
    if not self.frame then return end
    if page ~= "characters" and page ~= "items"
        and page ~= "gold" and page ~= "consumables" then return end

    self.frame.page = page
    self.frame.charactersPane:SetShown(page == "characters")
    self.frame.itemsPane:SetShown(page == "items")
    self.frame.goldPane:SetShown(page == "gold")
    self.frame.consumablesPane:SetShown(page == "consumables")
    for _, tab in ipairs(self.frame.tabs) do
        Components:SetTabState(tab, tab.page == page, true)
    end
    if page == "characters" then
        RenderCharacters()
    elseif page == "gold" then
        RenderGoldHistory()
    elseif page == "consumables" then
        self.frame.consumablesPane.profile =
            ResolveConsumableProfile(GetConsumableDatabase())
        Components:RefreshDropdown(self.frame.consumablesPane.dropdown)
        RenderConsumables()
    else
        self.allItems, self.itemValuation = BuildItems()
        RenderItems()
    end
end

function Module:Show()
    if not self.frame then return end
    local bags = UI:GetModule("Bags")
    if bags and bags.SaveCurrentCharacter then
        bags:SaveCurrentCharacter()
    end
    local characters = UI:GetCharactersModule()
    if characters and characters.Refresh then
        characters:Refresh()
    end
    local professions = UI:GetModule("Professions")
    if professions and professions.SnapshotProfessionSkills then
        professions:SnapshotProfessionSkills()
    end
    self:Refresh()
    self.frame:Show()
end

function Module:Hide()
    if self.frame then self.frame:Hide() end
end

function Module:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then self:Hide() else self:Show() end
end

local function CreateCharactersPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -CONTENT_TOP)
    pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, 26)
    pane.rows = {}
    pane.headings = {}
    pane.offset = 0
    pane.sortKey = "level"
    pane.sortAscending = false
    frame.charactersPane = pane

    local count = CreateLabel(pane, 10, Palette.muted)
    count:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -3, -1)
    pane.count = count

    -- A proper sortable table: click a column to sort ascending or
    -- descending. No row data is duplicated; only the view order changes.
    for _, column in ipairs(CHARACTER_COLUMNS) do
        local heading = CreateFrame("Button", nil, pane)
        heading:SetSize(column.width, 23)
        heading:SetPoint("TOPLEFT", pane, "TOPLEFT", column.x, -15)
        heading.label = column.label
        heading.sortKey = column.sortable ~= false and column.key or nil
        heading:SetNormalFontObject("GameFontNormalSmall")
        heading:SetHighlightFontObject("GameFontHighlightSmall")
        local headingText = heading:GetFontString()
        if headingText then
            headingText:SetJustifyH(
                column.key == "gold" and "RIGHT"
                    or (column.digits or column.sortable == false)
                        and "CENTER" or "LEFT"
            )
        end

        local h = heading:CreateTexture(nil, "HIGHLIGHT")
        h:SetAllPoints()
        h:SetColorTexture(1, 1, 1, 0.08)
        heading:SetScript("OnClick", function(self)
            if pane.sortKey == self.sortKey then
                pane.sortAscending = not pane.sortAscending
            else
                pane.sortKey = self.sortKey
                pane.sortAscending = self.sortKey == "name"
            end
            pane.offset = 0
            RenderCharacters()
        end)
        if column.sortable == false then
            heading:EnableMouse(false)
        end
        pane.headings[#pane.headings + 1] = heading
    end

    for i = 1, CHARACTER_ROWS do
        local row = CreateFrame("Button", nil, pane)
        row:SetPoint("TOPLEFT", pane, "TOPLEFT",
            0, -43 - (i - 1) * ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", pane, "TOPRIGHT",
            0, -43 - (i - 1) * ROW_HEIGHT)
        row:SetHeight(ROW_HEIGHT - ROW_GAP)

        -- Flat metallic card: retain the existing row geometry and actions.
        local metal = UI.Media.DarkMetallic
        Components:CreateMetallicButtonSlice(row, {
            asset = metal.inputFill,
            color = Palette.panel,
            sublevel = -7,
        })
        row.metallicFrame = Components:CreateMetallicButtonSlice(row, {
            asset = metal.textButtonFrame .. "normal",
            color = Palette.metallicTint.neutral,
            sublevel = -6,
        })

        row.name = CreateLabel(row, 11)
        row.level = CreateLabel(row, 10)
        row.xp = CreateLabel(row, 10)
        row.ilvl = CreateLabel(row, 10)
        row.money = CreateLabel(row, 10)
        local copper = row:CreateTexture(nil, "ARTWORK")
        copper:SetTexture("Interface\\MoneyFrame\\UI-CopperIcon")
        copper:SetSize(MONEY_ICON_SIZE, MONEY_ICON_SIZE)
        copper:SetPoint("RIGHT", row, "LEFT", GOLD_X + GOLD_WIDTH, 0)

        for _, column in ipairs(CHARACTER_COLUMNS) do
            local field = column.key == "gold"
                and row.money or row[column.key]
            if field and column.digits then
                LayoutNumberField(row, field, column)
            elseif field then
                if column.key == "gold" then
                    field:SetPoint("RIGHT", copper, "LEFT", -MONEY_ICON_GAP, 0)
                    field:SetWidth(column.width - MONEY_ICON_SIZE
                        - MONEY_ICON_GAP - 4)
                    field:SetJustifyH("RIGHT")
                else
                    field:SetPoint("LEFT", row, "LEFT", column.x, 0)
                    field:SetWidth(column.width - 4)
                    field:SetJustifyH("LEFT")
                end
                if field.SetMaxLines then field:SetMaxLines(1) end
            end
        end

        -- A separate mouse target lets iLvl show its own tooltip while
        -- preserving the character row click and mouse-wheel navigation.
        local cell = CreateFrame("Button", nil, row)
        cell:SetPoint("TOPLEFT", row, "TOPLEFT", ITEM_LEVEL_X, 0)
        cell:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT",
            ITEM_LEVEL_X + ITEM_LEVEL_WIDTH, XP_BAR_BOTTOM + XP_BAR_HEIGHT)
        cell:SetFrameLevel(row:GetFrameLevel() + 2)
        cell:RegisterForClicks("LeftButtonUp")
        cell:SetScript("OnEnter", ShowItemLevelTooltip)
        cell:SetScript("OnLeave", HideItemLevelTooltip)
        cell:SetScript("OnHide", HideItemLevelTooltip)
        cell:SetScript("OnClick", function()
            local click = row:GetScript("OnClick")
            if click then click(row) end
        end)
        cell:EnableMouseWheel(true)
        cell:SetScript("OnMouseWheel", function(_, delta)
            local scroll = pane:GetScript("OnMouseWheel")
            if scroll then scroll(pane, delta) end
        end)
        row.itemLevelCell = cell

        row.professionButtons = {}
        for index = 1, PROFESSION_COUNT do
            row.professionButtons[index] = CreateProfessionButton(row, index)
        end
        row.storageButtons = {}
        for index, definition in ipairs(STORAGE_SHORTCUTS) do
            row.storageButtons[index] =
                CreateStorageButton(row, index, definition)
        end

        -- Use the XPBar module's colors without requiring that addon.
        -- The track and copper icon share the same right-edge coordinate.
        local restedBar = CreateFrame("StatusBar", nil, row)
        restedBar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 3, XP_BAR_BOTTOM)
        restedBar:SetPoint("BOTTOMRIGHT", row, "BOTTOMLEFT",
            GOLD_X + GOLD_WIDTH, XP_BAR_BOTTOM)
        restedBar:SetHeight(XP_BAR_HEIGHT)
        restedBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        local r, g, b = unpack(Palette.xpBar.rested)
        restedBar:SetStatusBarColor(r, g, b, 1)
        restedBar:SetMinMaxValues(0, 100)
        restedBar:SetValue(0)
        restedBar:EnableMouse(false)

        local background = restedBar:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(unpack(XP_BAR_TRACK_COLOR))

        local xpBar = CreateFrame("StatusBar", nil, row)
        xpBar:SetAllPoints(restedBar)
        xpBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        xpBar:SetStatusBarColor(unpack(Palette.xpBar.experience))
        xpBar:SetFrameLevel(restedBar:GetFrameLevel() + 1)
        xpBar:SetMinMaxValues(0, 100)
        xpBar:SetValue(0)
        xpBar:EnableMouse(false)
        xpBar:Hide()
        restedBar:Hide()
        row.xpBar = xpBar
        row.restedBar = restedBar

        Components:CreateMetallicButtonSlice(row, {
            asset = metal.inputFill,
            layer = "HIGHLIGHT",
            color = { 1, 1, 1, Styles.State.hoverAlpha },
        })

        -- The bar is non-interactive so the entire row stays clickable.
        -- Hovering the row, including its XP bar, shows exact XP values.
        row:SetScript("OnEnter", ShowXPTooltip)
        row:SetScript("OnLeave", HideXPTooltip)
        row:SetScript("OnHide", HideXPTooltip)
        row:SetScript("OnClick", function(self)
            if not self.entryKey then return end
            local characters = UI:GetCharactersModule()
            if characters and characters.Show then
                characters:Show()
                characters:SetViewedCharacter(self.entryKey)
            end
        end)
        pane.rows[i] = row
    end

    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, delta)
        pane.offset = math.max(0, pane.offset - delta * 2)
        RenderCharacters()
    end)

    local pageLabel = CreateLabel(pane, 10, Palette.muted)
    pageLabel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET)
    pane.pageLabel = pageLabel
    return pane
end

local function CreateItemsPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetAllPoints(frame)
    pane.buttons = {}
    pane.firstRow = 0
    frame.itemsPane = pane

    local search = CreateFrame("EditBox", nil, pane, "InputBoxTemplate")
    search:SetPoint("TOPLEFT", pane, "TOPLEFT", INSET, -CONTENT_TOP)
    search:SetSize(370, 23)
    search:SetAutoFocus(false)
    search:SetTextInsets(7, 7, 0, 0)
    if search.SetPropagateKeyboardInput then
        search:SetPropagateKeyboardInput(false)
    end
    Components:StyleInput(search)
    pane.search = search

    local hint = CreateLabel(pane, 10, Palette.muted)
    hint:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0,
        -Styles.Metrics.windowContentGap)
    hint:SetText("Search by name, type, subclass or 'equipped'")

    local matchCount = CreateLabel(pane, 10, Palette.muted)
    matchCount:SetPoint("RIGHT", pane, "TOPRIGHT", -INSET,
        -CONTENT_TOP - 12)
    pane.matchCount = matchCount

    local ahValue = CreateLabel(pane, 10, Palette.gold)
    ahValue:SetPoint("TOPRIGHT", matchCount, "BOTTOMRIGHT", 0,
        -Styles.Metrics.windowContentGap)
    pane.ahValue = ahValue

    for row = 1, GRID_ROWS do
        for column = 1, GRID_COLUMNS do
            local button = Components:CreateItemDisplayButton(pane, {
                size = SLOT_SIZE,
                metallic = true,
            })
            button:SetPoint(
                "TOPLEFT", pane, "TOPLEFT",
                INSET + (column - 1) * (SLOT_SIZE + SLOT_GAP),
                -CONTENT_TOP - 60 - (row - 1) * (SLOT_SIZE + SLOT_GAP)
            )
            button:Hide()
            pane.buttons[#pane.buttons + 1] = button
        end
    end

    search:SetScript("OnTextChanged", function()
        pane.firstRow = 0
        RenderItems()
    end)
    search:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    search:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
        RenderItems()
    end)

    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, delta)
        pane.firstRow = math.max(0, pane.firstRow - delta * 2)
        RenderItems()
    end)

    local pageLabel = CreateLabel(pane, 10, Palette.muted)
    pageLabel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET)
    pane.pageLabel = pageLabel
    return pane
end

local function CreateGoldPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -CONTENT_TOP)
    pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, 26)
    pane.rows = {}
    pane.offset = 0
    frame.goldPane = pane

    local function CreateColumns(parent, heading)
        local x = 0
        for _, column in ipairs(GOLD_HISTORY_COLUMNS) do
            local label = CreateLabel(parent, 11,
                heading and Palette.gold or nil)
            label:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 4, -4)
            label:SetWidth(column.width - 8)
            label:SetJustifyH(column.key == "date" and "LEFT" or "RIGHT")
            if heading then label:SetText(column.label) end
            parent[column.key] = label
            x = x + column.width
        end
    end

    local heading = CreateFrame("Frame", nil, pane)
    heading:SetPoint("TOPLEFT", pane)
    heading:SetPoint("TOPRIGHT", pane)
    heading:SetHeight(22)
    CreateColumns(heading, true)

    for i = 1, GOLD_HISTORY_ROWS do
        local row = CreateFrame("Frame", nil, pane)
        row:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -24 - (i - 1) * 22)
        row:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, -24 - (i - 1) * 22)
        row:SetHeight(22)
        local background = row:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        background:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
        CreateColumns(row, false)
        pane.rows[i] = row
    end

    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(_, delta)
        pane.offset = math.max(0, pane.offset - delta * 2)
        RenderGoldHistory()
    end)
    pane.pageLabel = CreateLabel(pane, 10, Palette.muted)
    pane.pageLabel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT",
        -INSET, INSET)
end

local function CreateConsumablesPane(frame)
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", frame, "TOPLEFT", INSET, -CONTENT_TOP)
    pane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, 26)
    local db = GetConsumableDatabase()
    local catalogue = UI.Consumables
    pane.profile = ResolveConsumableProfile(db)
    pane.offset = 0
    pane.rows = {}
    frame.consumablesPane = pane

    local profileLabel = CreateLabel(pane, 11)
    profileLabel:SetPoint("LEFT", pane, "TOPLEFT", 0, -12)
    profileLabel:SetText("Profile")
    local button = CreateFrame("Button", nil, pane)
    button:SetSize(150, 23)
    button:SetPoint("LEFT", profileLabel, "RIGHT", 6, 0)
    Components:StyleButton(button, { metallic = true, text = " " })
    local DeleteProfile
    pane.dropdown = Components:CreateDropdown(pane, {
        button = button, metallicMenu = true, menuParent = frame,
        closeWith = pane, menuFrameStrata = "DIALOG",
        minWidth = 150, rowHeight = 22,
        getEntries = function() return db.profiles end,
        styleRow = function(row, profile, _, _, dropdown)
            if not row.profileDelete then
                local close = CreateFrame("Button", nil, row)
                close:SetSize(16, 16)
                close:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                close:SetFrameLevel(row:GetFrameLevel() + 2)
                Components:StyleCloseButton(close, { metallic = true })
                row.profileDelete = close
                row.text:ClearAllPoints()
                row.text:SetPoint("LEFT", row, "LEFT", 3, 0)
                row.text:SetPoint("RIGHT", close, "LEFT", -4, 0)
            end
            row.profileDelete:SetScript("OnClick", function()
                Components:CloseDropdown(dropdown)
                DeleteProfile(profile)
            end)
        end,
        getText = function(profile) return profile.label end,
        getButtonText = function() return pane.profile and pane.profile.label or "No profile" end,
        isSelected = function(profile) return profile == pane.profile end,
        onSelect = function(profile)
            pane.profile = profile
            SelectConsumableProfile(db, profile)
            pane.offset = 0
            RenderConsumables()
            NotifyConsumableSelection()
        end,
    })
    local function RefreshProfile()
        SelectConsumableProfile(db, pane.profile)
        pane.offset = 0
        Components:RefreshDropdown(pane.dropdown)
        RenderConsumables()
        NotifyConsumableSelection()
    end
    local function ProfileName(name, except)
        name = (name or ""):match("^%s*(.-)%s*$")
        if name == "" then return nil end
        for _, profile in ipairs(db.profiles) do
            if profile ~= except and profile.label:lower() == name:lower() then
                return nil
            end
        end
        return name
    end
    local function OpenNameDialog(rename)
        if rename and not pane.profile then return end
        local target = rename and pane.profile or nil
        StaticPopupDialogs["KAMIUI_CONSUMABLE_PROFILE_NAME"] = {
            text = rename and "Rename consumable profile" or "New consumable profile",
            button1 = "Save", button2 = "Cancel", hasEditBox = true,
            maxLetters = 40, timeout = 0, whileDead = true, hideOnEscape = true,
            OnShow = function(self)
                local edit = self.EditBox or self.editBox
                edit:SetText(target and target.label or "")
                edit:SetFocus()
                edit:HighlightText()
            end,
            OnAccept = function(self)
                local edit = self.EditBox or self.editBox
                local name = ProfileName(edit:GetText(), target)
                if not name then
                    UI:Print("Profile name must be nonempty and unique.")
                    return
                end
                if target then
                    ReplaceConsumableProfileReferences(db, target.label, name)
                    target.label = name
                    pane.profile = target
                else
                    pane.profile = { label = name, selected = {} }
                    db.profiles[#db.profiles + 1] = pane.profile
                end
                RefreshProfile()
            end,
        }
        StaticPopup_Show("KAMIUI_CONSUMABLE_PROFILE_NAME")
    end
    local function Action(label, width, anchor, click)
        local action = CreateFrame("Button", nil, pane)
        action:SetSize(width, 23)
        action:SetPoint("LEFT", anchor, "RIGHT", 4, 0)
        Components:StyleButton(action, { metallic = true, text = label })
        action:SetScript("OnClick", click)
        return action
    end
    pane.newProfile = Action("New", 48, button, function() OpenNameDialog(false) end)
    pane.renameProfile = Action("Rename", 62, pane.newProfile, function() OpenNameDialog(true) end)
    DeleteProfile = function(target)
        if not target then return end
        StaticPopupDialogs["KAMIUI_CONSUMABLE_PROFILE_DELETE"] = {
            text = "Delete consumable profile %s?",
            button1 = "Delete", button2 = "Cancel",
            timeout = 0, whileDead = true, hideOnEscape = true,
            OnAccept = function()
                for index, profile in ipairs(db.profiles) do
                    if profile == target then table.remove(db.profiles, index) break end
                end
                local fallback = db.profiles[1]
                ReplaceConsumableProfileReferences(db, target.label,
                    fallback and fallback.label or nil)
                if pane.profile == target then pane.profile = fallback end
                RefreshProfile()
            end,
        }
        StaticPopup_Show("KAMIUI_CONSUMABLE_PROFILE_DELETE", target.label)
    end
    -- Mutually exclusive metallic tabs behave like a radio group.
    pane.filters = {}
    local anchor
    for _, option in ipairs({
        {"all", "All consumables", 112},
        {"usable", "All usable", 85},
        {"best", "Best available", 105},
    }) do
        local mode = option[1]
        local filter = Components:CreateTab(pane, {
            metallic = true, text = option[2],
            width = option[3], height = 23, orientation = "top",
        })
        if anchor then
            filter:SetPoint("RIGHT", anchor, "LEFT", -3, 0)
        else
            filter:SetPoint("RIGHT", pane, "TOPRIGHT", 0, -12)
        end
        anchor = filter
        pane.filters[mode] = filter
        filter:SetScript("OnClick", function()
            local character = GetConsumableCharacter(db)
            if character then character.filter = mode end
            pane.offset = 0
            RenderConsumables()
        end)
    end

    local function Scroll(_, delta)
        pane.offset = math.max(0, pane.offset - delta)
        RenderConsumables()
    end
    local function Toggle(id)
        if not id or not pane.profile then return end
        catalogue:Toggle(GetConsumableSelection(pane.profile), id)
        RenderConsumables()
        NotifyConsumableSelection()
    end

    for index = 1, CONSUMABLE_ROWS do
        local row = CreateFrame("Frame", nil, pane)
        local y = -32 - (index - 1) * CONSUMABLE_ROW_HEIGHT
        row:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", pane, "TOPRIGHT", 0, y)
        row:SetHeight(CONSUMABLE_ROW_HEIGHT)
        row.background = row:CreateTexture(nil, "BACKGROUND")
        row.background:SetAllPoints()
        row.separator = row:CreateTexture(nil, "OVERLAY")
        row.separator:SetPoint("TOPLEFT", row, "TOPLEFT")
        row.separator:SetPoint("TOPRIGHT", row, "TOPRIGHT")
        row.separator:SetHeight(1)
        row.separator:SetColorTexture(0.55, 0.55, 0.58, 0.55)
        row.label = CreateLabel(row, 11, Palette.gold)
        row.label:SetPoint("LEFT", row, "LEFT", 3, 0)
        row.label:SetWidth(CONSUMABLE_LABEL_WIDTH - 8)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(true)
        row.cells = {}

        for column = 1, CONSUMABLE_COLUMNS do
            local cell = CreateFrame("Button", nil, row)
            cell:SetHeight(CONSUMABLE_ROW_HEIGHT)
            cell:RegisterForClicks("LeftButtonUp")
            cell.icon = Components:CreateItemDisplayButton(cell, {
                size = CONSUMABLE_ICON_SIZE, metallic = true, count = true,
            })
            cell.icon:SetPoint("LEFT", cell, "LEFT", 2, 0)
            cell.name = CreateLabel(cell, 10)
            cell.name:SetPoint("LEFT", cell.icon, "RIGHT", 4, 0)
            cell.name:SetPoint("RIGHT", cell, "RIGHT", -2, 0)
            cell.name:SetJustifyH("LEFT")
            cell.name:SetWordWrap(true)
            if cell.name.SetMaxLines then cell.name:SetMaxLines(2) end
            cell.detail = CreateLabel(cell, 9, Palette.muted)
            cell.detail:SetPoint("BOTTOMLEFT", cell.icon, "BOTTOMRIGHT", 4, -1)
            cell.detail:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 1)
            cell.detail:SetJustifyH("LEFT")
            cell.detail:SetWordWrap(false)
            if cell.detail.SetMaxLines then cell.detail:SetMaxLines(1) end

            cell.selected = cell:CreateTexture(nil, "BACKGROUND")
            cell.selected:SetAllPoints()
            cell.selected:SetColorTexture(0.13, 0.42, 0.20, 0.40)
            cell.selected:Hide()
            cell.warning = cell:CreateTexture(nil, "OVERLAY")
            cell.warning:SetHeight(2)
            cell.warning:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 2, 0)
            cell.warning:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 0)
            cell.warning:SetColorTexture(1, 0.72, 0.27, 0.8)
            cell.warning:Hide()

            cell:SetScript("OnClick", function(self)
                Toggle(self.itemID)
            end)
            cell.icon:SetScript("OnClick", function(self, mouseButton)
                if IsShiftKeyDown() then
                    UI:TryAuctionItemSearch(mouseButton, self.itemLink, self.itemID)
                    return
                end
                Toggle(cell.itemID)
            end)
            cell:SetScript("OnEnter", function()
                local enter = cell.icon:GetScript("OnEnter")
                if enter then enter(cell.icon) end
            end)
            cell:SetScript("OnLeave", function()
                if GameTooltip:IsOwned(cell.icon) then GameTooltip:Hide() end
            end)
            cell.icon:HookScript("OnHide", function(self)
                if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            end)
            cell:EnableMouseWheel(true)
            cell:SetScript("OnMouseWheel", Scroll)
            cell.icon:EnableMouseWheel(true)
            cell.icon:SetScript("OnMouseWheel", Scroll)
            cell:Hide()
            row.cells[column] = cell
        end
        row:Hide()
        pane.rows[index] = row
    end

    local summaryLabel = CreateLabel(pane, 11, Palette.gold)
    summaryLabel:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 3, 37)
    summaryLabel:SetText("Estimated buff bonuses")
    pane.summary = CreateLabel(pane, 11)
    pane.summary:SetPoint("BOTTOMLEFT", pane, "BOTTOMLEFT", 3, 5)
    pane.summary:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", -3, 5)
    pane.summary:SetJustifyH("LEFT")
    pane.summary:SetWordWrap(true)
    if pane.summary.SetMaxLines then pane.summary:SetMaxLines(2) end
    pane.status = CreateLabel(pane, 10, Palette.muted)
    pane.status:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", INSET, INSET)
    pane.pageLabel = CreateLabel(pane, 10, Palette.muted)
    pane.pageLabel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, INSET)
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", Scroll)
end

local function CreateAccountFrame()
    local frame, header = Components:CreateWindow("KamiUIAccountFrame", {
        metallic = true,
        width = WIDTH,
        height = HEIGHT,
        backgroundColor = Palette.window.neutral,
        borderColor = Palette.metallicTint.neutral,
        header = {
            height = 32,
            title = "Account",
        },
        onDragStop = function(target)
            UI:SaveFramePosition(target, GetDatabase())
        end,
    })
    Module.frame = frame
    local close = Components:CreateHeaderCloseButton(header, {
        metallic = true,
        clicks = { "LeftButtonUp" },
        onClick = function() Module:Hide() end,
    })
    frame.close = close

    CreateCharactersPane(frame)
    CreateItemsPane(frame)
    CreateGoldPane(frame)
    CreateConsumablesPane(frame)

    frame.tabs = {}
    for index, definition in ipairs({
        { label = "Characters", page = "characters" },
        { label = "Items", page = "items" },
        { label = "Gold", page = "gold" },
        { label = "Consumables", page = "consumables" },
    }) do
        local tab = Components:CreateTab(frame, {
            metallic = true,
            width = 100,
            height = 22,
            text = definition.label,
            orientation = "bottom",
            joinLeft = index > 1,
        })
        tab:SetPoint(
            "TOPLEFT", frame, "BOTTOMLEFT",
            INSET + (index - 1) * 100, 1
        )
        tab.page = definition.page
        tab:SetScript("OnClick", function(self)
            Module:SetPage(self.page)
        end)
        frame.tabs[#frame.tabs + 1] = tab
    end

    frame:SetScript("OnShow", function()
        Module:Refresh()
    end)
    Components:RegisterEscapeClose(frame)
    UI:ApplyFramePosition(frame, GetDatabase(), "position", 0, 0)
    Module:SetPage("characters")
    return frame
end

local function QueueRefresh()
    if not Module.frame or not Module.frame:IsShown() then return end
    if Module.refreshQueued then return end
    Module.refreshQueued = true
    C_Timer.After(0.25, function()
        Module.refreshQueued = false
        if Module.frame and Module.frame:IsShown() then
            Module:Refresh()
        end
    end)
end

-- Forever's XML loader does not accept the attributes from Bindings.xml.
-- Bind a normal click action instead: the button is a plain, named UI
-- button, and the saved key can be changed without a binding XML file.
local ACCOUNT_CLICK_ACTION = "CLICK KamiUIAccountHotkeyButton:LeftButton"
local LEGACY_BINDING_ACTION = "KAMIUIACCOUNTTOGGLE"

-- The saved initialization flag is not reliable: key bindings may be
-- reset independently of SavedVariables. Check the actual binding on every
-- login/reload and only restore it when the desired key is available.
local function EnsureAccountHotkey()
    if not GetBindingKey or not GetBindingAction or not SetBinding then
        return
    end

    -- Preserve an existing custom binding instead of forcing backslash.
    if GetBindingKey(ACCOUNT_CLICK_ACTION) then
        return
    end

    -- Preserve keys previously assigned to the old XML binding, when any.
    local oldKey = GetBindingKey(LEGACY_BINDING_ACTION)
    local key = oldKey or "\\"
    local action = GetBindingAction(key)

    if action ~= nil and action ~= ""
        and action ~= LEGACY_BINDING_ACTION
        and action ~= ACCOUNT_CLICK_ACTION
    then
        -- Never replace another action assigned to the key.
        return
    end

    local success
    if SetBindingClick then
        success = SetBindingClick(
            key, "KamiUIAccountHotkeyButton", "LeftButton"
        )
    else
        success = SetBinding(key, ACCOUNT_CLICK_ACTION)
    end

    if success and SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
end


function Module:Initialize()
    GetDatabase()
    CreateAccountFrame()
    self:Refresh()

    local hotkeyButton = CreateFrame(
        "Button", "KamiUIAccountHotkeyButton", UIParent
    )
    hotkeyButton:RegisterForClicks("LeftButtonUp")
    hotkeyButton:SetScript("OnClick", function()
        Module:Toggle()
    end)
    self.hotkeyButton = hotkeyButton

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        EnsureAccountHotkey()
        local pane = Module.frame.consumablesPane
        pane.profile = ResolveConsumableProfile(GetConsumableDatabase())
        Components:RefreshDropdown(pane.dropdown)
        if Module.frame.page == "consumables" then RenderConsumables() end
        NotifyConsumableSelection()
        C_Timer.After(0, function()
            Module.goldHistoryReady = true
            Module:CaptureGoldHistory()
            if Module.frame:IsShown() then RenderGoldHistory() end
        end)
    end)
    UI:RegisterEvent("PLAYER_LOGOUT", function()
        Module:CaptureGoldHistory()
    end)
    -- Capture quiet days and sessions that span local midnight.
    self.goldHistoryTicker = C_Timer.NewTicker(60, function()
        Module:CaptureGoldHistory()
        if Module.frame:IsShown() and Module.frame.page == "gold" then
            RenderGoldHistory()
        end
    end)

    UI:RegisterEvent("BAG_UPDATE_DELAYED", QueueRefresh)
    local function RefreshEquipmentRows()
        Module:RefreshCharacterRows()
        QueueRefresh()
    end
    UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", RefreshEquipmentRows)
    UI:RegisterEvent("EQUIPMENT_SETS_CHANGED", RefreshEquipmentRows)
    UI:RegisterEvent("EQUIPMENT_SWAP_FINISHED", RefreshEquipmentRows)
    UI:RegisterEvent("PLAYER_MONEY", function()
        Module:CaptureGoldHistory()
        QueueRefresh()
    end)
    UI:RegisterEvent("PLAYER_LEVEL_UP", QueueRefresh)
    UI:RegisterEvent("UPDATE_EXHAUSTION", QueueRefresh)
    UI:RegisterEvent("SKILL_LINES_CHANGED", QueueRefresh)
    UI:RegisterEvent("TRADE_SKILL_LIST_UPDATE", QueueRefresh)
    UI:RegisterEvent("NEW_RECIPE_LEARNED", QueueRefresh)
    UI:RegisterEvent("PLAYER_XP_UPDATE", function(_, unit)
        if unit == "player" then QueueRefresh() end
    end)
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", QueueRefresh)
    UI:RegisterEvent("BANKFRAME_OPENED", QueueRefresh)
    UI:RegisterEvent("BANKFRAME_CLOSED", QueueRefresh)
    UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", QueueRefresh)

    UI:RegisterCommand("account", "toggle", function()
        Module:Toggle()
    end, "Toggle account overview")
    UI:RegisterCommand("account", "reset", function()
        GetDatabase().position = nil
        UI:ApplyFramePosition(Module.frame, GetDatabase(), "position", 0, 0)
    end, "Reset account window position")
end

Module:Initialize()
