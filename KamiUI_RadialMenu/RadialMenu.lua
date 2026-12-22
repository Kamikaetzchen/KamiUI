local UI = KamiUI
local Module = UI:NewModule("RadialMenu", "KamiUI_RadialMenu")
local L = UI.Layout.RadialMenu

-- The number of icons is determined by inventory. Limit variant rings
-- to 16 entries to keep crowded consumable categories manageable.
local MAX_VISIBLE = 16

-- Stable Classic item IDs are a fallback if the client exposes incomplete
-- tooltip text (common just after login on fresh Forever clients).
-- Other / custom drinks are still detected by their mana tooltip.
local KNOWN_DRINK_IDS = {
    [159] = true,  -- Refreshing Spring Water
    [1179] = true, -- Ice Cold Milk
    [1205] = true, -- Melon Juice
    [1708] = true, -- Sweet Nectar
    [1645] = true, -- Moonberry Juice
    [8766] = true, -- Morning Glory Dew
}

-- Prefer free conjured mana gems, then bound runes, tradeable runes
-- and finally the Felwood consumable.
local MANA_RECOVERY_PRIORITY = {
    [8008] = 700,  -- Mana Ruby
    [8007] = 600,  -- Mana Citrine
    [5513] = 500,  -- Mana Jade
    [5514] = 400,  -- Mana Agate
    [12662] = 300, -- Demonic Rune
    [20520] = 200, -- Dark Rune
    [11952] = 100, -- Night Dragon's Breath
}

local CONFIG = {
    Q = {
        {"food", "Food", "INV_Misc_Food_15"},
        {"drink", "Drink", "INV_Drink_07"},
        {"bufffood", "Buff Food", "INV_Misc_Food_64"},
        {"elixir", "Elixirs", "INV_Potion_20"},
        {"hearthstone", "Hearthstone", "INV_Misc_Rune_01"},
    },
    E = {
        {"health", "Healing Potions", "INV_Potion_54"},
        {"mana", "Mana Potions", "INV_Potion_76"},
        {"manarecovery", "Mana Recovery", "INV_Misc_Rune_04"},
        {"rage", "Rage Potions", "INV_Potion_24"},
        {"utility", "Utility Potions", "INV_Potion_52"},
        {"bandage", "Bandages", "INV_Misc_Bandage_15"},
    },
}

-- Mana consumables have no use for classes without a mana pool.
-- Filter before creating secure wheel buttons so remaining slots
-- redistribute evenly rather than leaving an empty gap.
local _, playerClass = UnitClass("player")
if playerClass == "WARRIOR" or playerClass == "ROGUE" then
    for _, categories in pairs(CONFIG) do
        for index = #categories, 1, -1 do
            local category = categories[index][1]
            if category == "drink" or category == "mana" or category == "manarecovery" then
                table.remove(categories, index)
            end
        end
    end
end

-- Tint only the circular outlines; icons and their backgrounds stay intact.
-- Use the same colors for category buttons and their variant submenus.
local BORDER_COLORS = {
    health = {1, 0.25, 0.25},
    food = {1, 0.25, 0.25},
    mana = {0.25, 0.55, 1},
    manarecovery = {0.25, 0.55, 1},
    drink = {0.25, 0.55, 1},
}

local function Locked()
    return InCombatLockdown and InCombatLockdown()
end

local function Has(text, ...)
    for i = 1, select("#", ...) do
        if string.find(text, select(i, ...), 1, true) then
            return true
        end
    end
    return false
end

local function GetDB()
    if Module.db then return Module.db end
    local db = UI:GetDatabase("radialMenu", { characters = {} })
    local key = UI:GetCurrentCharacterKey()
    db.characters[key] = db.characters[key] or { favorites = {} }
    Module.db = db.characters[key]
    Module.db.favorites = Module.db.favorites or {}
    return Module.db
end

local scanner

local function TooltipText(bag, slot)
    local text = {}

    -- In newer clients C_TooltipInfo is more reliable than a hidden
    -- GameTooltip; include both left/right columns where available.
    if C_TooltipInfo and C_TooltipInfo.GetBagItem then
        local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
        if ok and type(data) == "table" and UI:CanAccessValue(data)
            and type(data.lines) == "table"
            and UI:CanAccessValue(data.lines) then
            for i = 2, #data.lines do
                local line = data.lines[i]
                if type(line) == "table" and UI:CanAccessValue(line) then
                    for _, field in ipairs({"leftText", "rightText"}) do
                        local value = line[field]
                        if type(value) == "string"
                            and UI:CanAccessValue(value) then
                            text[#text + 1] = string.lower(value)
                        end
                    end
                end
            end
        end
    end

    -- Keep the original scanner as a second source for Classic and
    -- incomplete structured tooltips.
    if not scanner then
        scanner = CreateFrame("GameTooltip", "KamiUIRadialScanner",
            UIParent, "GameTooltipTemplate")
        scanner:SetOwner(UIParent, "ANCHOR_NONE")
    end
    scanner:ClearLines()
    if pcall(scanner.SetBagItem, scanner, bag, slot) then
        for i = 2, scanner:NumLines() do
            for _, side in ipairs({"Left", "Right"}) do
                local font = _G["KamiUIRadialScannerText" .. side .. i]
                local value = font and font:GetText()
                if type(value) == "string"
                    and UI:CanAccessValue(value) then
                    text[#text + 1] = string.lower(value)
                end
            end
        end
    end

    return table.concat(text, " ")
end

-- The item level of Classic bandages is always 1, so the generic item
-- score would pick whichever stack is larger. Rank bandages by the amount
-- they actually heal. These Classic values are a fallback when a tooltip
-- has not populated yet; current tooltip healing takes precedence and
-- works for additional / custom bandages too.
local BANDAGE_HEAL_FALLBACK = {
    [1251] = 66,     -- Linen
    [2581] = 114,    -- Heavy Linen
    [3530] = 161,    -- Wool
    [3531] = 301,    -- Heavy Wool
    [6450] = 400,    -- Silk
    [6451] = 640,    -- Heavy Silk
    [8544] = 800,    -- Mageweave
    [8545] = 1104,   -- Heavy Mageweave
    [14529] = 1360,  -- Runecloth
    [14530] = 2000,  -- Heavy Runecloth
    [21990] = 2800,  -- Netherweave
    [21991] = 3400,  -- Heavy Netherweave
}

local function GetBandageStrength(bag, slot, id)
    local description = TooltipText(bag, slot)
    -- English tooltip: "Heals 301 damage over 7 sec."
    -- Include "heals the target for X damage" and "restores X health".
    local amount = description:match("heals?%s+([%d,]+)%s+damage")
        or description:match("heals?.-([%d,]+)%s+damage")
        or description:match("restores?%s+([%d,]+)%s+health")

    if amount then
        local value = tonumber((amount:gsub("[,.]", "")))
        if value and value > 0 then return value end
    end

    return BANDAGE_HEAL_FALLBACK[id]
end

local function Add(catalog, category, id, name, icon, score, quantity,
    kind, conjured)
    catalog[category] = catalog[category] or {}
    kind = kind or "item"
    local key = kind .. ":" .. id
    local exists = catalog[category][key]
    if exists then
        exists.quantity = exists.quantity + (quantity or 1)
        return
    end
    catalog[category][key] = {
        id = id, key = key, kind = kind, name = name, icon = icon,
        score = score or 0, quantity = quantity or 1,
        conjured = conjured == true,
    }
end

local function ScanItem(catalog, bag, slot, id, count)
    -- Forever exposes item APIs through C_Item; the legacy globals may be nil.
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local instant = (C_Item and C_Item.GetItemInfoInstant)
        or GetItemInfoInstant
    local name, _, _, itemLevel, requiredLevel, _, subtype, _, _, icon,
        _, classID, subclassID
    if info then
        name, _, _, itemLevel, requiredLevel, _, subtype, _, _, icon,
            _, classID, subclassID = info(id)
    end
    if (classID == nil or subclassID == nil or not icon) and instant then
        local _, _, instantSub, _, instantIcon, instantClass, instantSubclass =
            instant(id)
        classID = classID or instantClass
        subclassID = subclassID or instantSubclass
        subtype = subtype or instantSub
        icon = icon or instantIcon
    end
    if not name then
        -- The Hearthstone is known even when its item cache isn't populated.
        if id == 6948 then
            Add(catalog, "hearthstone", id, "Hearthstone",
                icon or "Interface\\Icons\\INV_Misc_Rune_01", 0, count)
        elseif C_Item and C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(id)
        end
        return
    end
    if requiredLevel and UnitLevel and requiredLevel > UnitLevel("player") then
        return
    end
    local n, sub = string.lower(name), string.lower(subtype or "")
    local score = (requiredLevel or 0) * 1000 + (itemLevel or 0)
    icon = icon
        or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id))
        or (GetItemIcon and GetItemIcon(id))

    if id == 6948 or Has(n, "hearthstone") then
        Add(catalog, "hearthstone", id, name, icon, score, count)
        return
    end
    if (classID == 15 and subclassID == 5)
        or Has(n, "reins of", "mechanostrider", "riding kodo",
            "riding ram", "raptor whistle", "horn of the")
    then
        -- Mount learning items are not consumables. Mount summoning
        -- is handled by the user's normal action bars, not this wheel.
        return
    end
    -- Common drinks must not vanish if a fresh client has not yet
    -- populated item subclass or item-use tooltip data.
    if KNOWN_DRINK_IDS[id] then
        Add(catalog, "drink", id, name, icon, score, count)
        return
    end

    local recoveryPriority = MANA_RECOVERY_PRIORITY[id]
    if recoveryPriority then
        if playerClass ~= "WARRIOR" and playerClass ~= "ROGUE"
            and (recoveryPriority < 400 or playerClass == "MAGE") then
            Add(catalog, "manarecovery", id, name, icon, recoveryPriority, count)
        end
        return
    end

    if classID ~= 0 then return end

    local food = subclassID == 5 or Has(sub, "food", "drink")
    local potion = subclassID == 1 or Has(sub, "potion")
    local elixir = subclassID == 2 or subclassID == 3
        or Has(n, "elixir", "flask")
    local bandage = subclassID == 7 or Has(n, "bandage")
    if bandage then
        -- Stronger healing always outranks stack size or alphabetical order.
        -- Preserve the generic score only for an unrecognized bandage.
        Add(catalog, "bandage", id, name, icon,
            GetBandageStrength(bag, slot, id) or score, count)
    elseif elixir then
        Add(catalog, "elixir", id, name, icon, score, count)
    elseif food or potion then
        local t = TooltipText(bag, slot)
        local health = Has(t, "health", "hit points")
            or Has(n, "healing")
        local mana = Has(t, "mana")
            or Has(n, "mana")
        -- Check the item name, never arbitrary tooltip text: "storage"
        -- contains "rage", which misclassified regular healing potions.
        -- Covers Rage Potion, Great Rage Potion, and Mighty Rage Potion.
        local rage = Has(n, "rage potion")
        if food then
            -- Conjured food and water expire and are free to replace.
            -- Prefer them regardless of level, but preserve manual favorites.
            local conjured = Has(n, "conjured ", "herbeigezaubert")
                or Has(t, "conjured item", "herbeigezauberter gegenstand")
            if type(ITEM_CONJURED) == "string" and ITEM_CONJURED ~= "" then
                conjured = conjured or Has(t, string.lower(ITEM_CONJURED))
            end

            if Has(t, "well fed", "well-fed") then
                Add(catalog, "bufffood", id, name, icon, score, count)
            elseif mana and not health then
                Add(catalog, "drink", id, name, icon, score, count,
                    nil, conjured)
            elseif health then
                Add(catalog, "food", id, name, icon, score, count,
                    nil, conjured)
            end
        elseif rage then
            Add(catalog, "rage", id, name, icon, score, count)
        elseif health or mana then
            if health then Add(catalog, "health", id, name, icon, score, count) end
            if mana then Add(catalog, "mana", id, name, icon, score, count) end
        else
            Add(catalog, "utility", id, name, icon, score, count)
        end
    end
end

local function ScanInventory()
    local catalog = {}
    for bag = 0, 4 do
        for slot = 1, UI:GetContainerNumSlots(bag) do
            local info = UI:GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
                or (C_Container and C_Container.GetContainerItemID
                    and C_Container.GetContainerItemID(bag, slot))
                or (GetContainerItemID and GetContainerItemID(bag, slot))
            if UI:CanAccessValue(id) and id then
                local count = info and info.stackCount
                if not UI:CanAccessValue(count) then count = 1 end
                ScanItem(catalog, bag, slot, id, count or 1)
            end
        end
    end
    local lists = {}
    for key, entries in pairs(catalog) do
        local list = {}
        for _, entry in pairs(entries) do list[#list + 1] = entry end
        table.sort(list, function(a, b)
            if a.conjured ~= b.conjured then return a.conjured end
            if a.score ~= b.score then return a.score > b.score end
            if a.quantity ~= b.quantity then return a.quantity > b.quantity end
            return a.name < b.name
        end)
        lists[key] = list
    end
    return lists
end

local function Choose(category, list)
    local favorite = GetDB().favorites[category]
    if favorite then
        for _, entry in ipairs(list) do
            if entry.key == favorite then return entry end
        end
    end
    return list[1]
end

local function Action(button, entry)
    -- Reassign only if the actual secure action changed. This also
    -- preserves item-ID actions as stacks move between bag slots.
    local key = entry and entry.key
    if button.actionKey == key then return end
    button:SetAttribute("type1", entry and entry.kind or nil)
    button:SetAttribute("item1", entry and entry.kind == "item"
        and ("item:" .. entry.id) or nil)
    button:SetAttribute("spell1", entry and entry.kind == "spell"
        and entry.id or nil)
    button.actionKey = key
end

-- Keep the native cooldown widget responsible for its countdown. On modern
-- clients item cooldown timestamps can be secret in combat, so never do
-- arithmetic on them in Lua.
local function UpdateButtonCooldown(button)
    local cooldown = button.cooldown
    if not cooldown then return end
    local entry = button.entry
    if not entry then
        cooldown:Clear()
        return
    end

    if entry.kind == "item" and C_Container
        and C_Container.GetItemCooldown then
        -- Forever can return no values during instance transitions or
        -- inventory sync. Never pass nil to SetTimeFromStart().
        local start, duration = C_Container.GetItemCooldown(entry.id)
        if not UI:CanAccessValue(start)
            or not UI:CanAccessValue(duration)
            or type(start) ~= "number"
            or type(duration) ~= "number"
            or start <= 0 or duration <= 0 then
            cooldown:Clear()
            return
        end

        if C_DurationUtil and C_DurationUtil.CreateDuration
            and cooldown.SetCooldownFromDurationObject then
            local timer = C_DurationUtil.CreateDuration()
            timer:SetTimeFromStart(start, duration, 1)
            cooldown:SetCooldownFromDurationObject(timer, true)
        else
            -- Fallback for older clients without native duration objects.
            cooldown:SetCooldown(start, duration)
        end
    elseif entry.kind == "spell" and C_Spell
        and C_Spell.GetSpellCooldownDuration
        and cooldown.SetCooldownFromDurationObject then
        local timer = C_Spell.GetSpellCooldownDuration(entry.id)
        if timer then
            cooldown:SetCooldownFromDurationObject(timer, true)
        else
            cooldown:Clear()
        end
    else
        cooldown:Clear()
    end
end

local function IconButton(button, size, category)
    button:SetSize(size, size)
    button:RegisterForClicks("AnyUp", "AnyDown")
    -- Consumables should fire on mouse release, regardless of global
    -- ActionButtonUseKeyDown. The secure use action remains hardware-driven.
    button:SetAttribute("useOnKeyDown", false)
    local media = "Interface\\AddOns\\KamiUI_RadialMenu\\Media\\"
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetTexture(media .. "RadialFrame.tga")
    local image = button:CreateTexture(nil, "ARTWORK")
    image:SetPoint("TOPLEFT", 6, -6)
    image:SetPoint("BOTTOMRIGHT", -6, 6)
    image:SetTexCoord(.04, .96, .04, .96)
    -- Round item icons with a real alpha mask, not a square atlas border.
    if button.CreateMaskTexture and image.AddMaskTexture then
        local mask = button:CreateMaskTexture()
        mask:SetAllPoints(image)
        mask:SetTexture(media .. "RadialMask.tga")
        image:AddMaskTexture(mask)
        button.iconMask = mask
    end
    -- Cooldown swipes/countdowns sit on the item icon without capturing
    -- mouse clicks. The border, quantity, and favorite star stay above them.
    local cooldown = CreateFrame("Cooldown", nil, button,
        "CooldownFrameTemplate")
    cooldown:SetAllPoints(image)
    cooldown:SetFrameLevel(button:GetFrameLevel() + 1)
    cooldown:EnableMouse(false)
    cooldown:SetDrawSwipe(true)
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawBling(false)
    cooldown:SetHideCountdownNumbers(false)
    if cooldown.SetSwipeColor then
        cooldown:SetSwipeColor(0, 0, 0, 0.65)
    end
    if cooldown.GetCountdownFontString then
        local countdown = cooldown:GetCountdownFontString()
        if countdown then
            local font, _, flags = GameFontNormalSmall:GetFont()
            if font then
                countdown:SetFont(font,
                    size == L.ICON_SIZE and 11 or 10, flags)
            end
        end
    end

    local overlay = CreateFrame("Frame", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    overlay:EnableMouse(false)
    local border = overlay:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    border:SetTexture(media .. "RadialOutline.tga")
    local color = BORDER_COLORS[category]
    if color then
        border:SetVertexColor(color[1], color[2], color[3])
    end
    local count = overlay:CreateFontString(nil, "OVERLAY",
        "NumberFontNormalSmall")
    count:SetPoint("BOTTOMRIGHT", -2, 3)
    local star = overlay:CreateFontString(nil, "OVERLAY",
        "GameFontNormalSmall")
    star:SetPoint("TOPRIGHT", -2, -2)
    star:SetText("*")
    star:Hide()
    button.icon, button.count, button.star = image, count, star
    button.cooldown = cooldown
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.entry then
            if self.entry.kind == "item" then
                GameTooltip:SetHyperlink("item:" .. self.entry.id)
            elseif GameTooltip.SetSpellByID then
                GameTooltip:SetSpellByID(
                    self.entry.spellID or self.entry.id
                )
            else
                GameTooltip:SetText(self.entry.name)
            end
        else
            GameTooltip:SetText(self.categoryName or "Unavailable")
            GameTooltip:AddLine("No matching item available", .7, .7, .7)
        end
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

end

local function Display(button, entry, placeholder, favorite)
    button.icon:SetTexture(entry and entry.icon
        or ("Interface\\Icons\\" .. placeholder))
    button.icon:SetDesaturated(not entry)
    button.icon:SetAlpha(entry and 1 or .3)
    button.count:SetText(entry and entry.kind == "item"
        and entry.quantity > 1 and entry.quantity or "")
    button.star:SetShown(favorite == true)
    button.entry = entry
    UpdateButtonCooldown(button)
end

local function CreateVariantButton(root, submenu, category)
    local item = CreateFrame("Button", nil, submenu, "SecureActionButtonTemplate")
    item:SetFrameLevel(root:GetFrameLevel() + 5)
    item.categoryName = category[2]
    item.category = category[1]
    IconButton(item, L.SUB_ICON_SIZE, category[1])
    item:Hide()

    root:WrapScript(item, "OnClick", [[return nil, "clicked"]], [[
        if button == "LeftButton" and not down then
            control:Hide()
        end
    ]])
    item:HookScript("PostClick", function(self, mouseButton, down)
        if mouseButton ~= "RightButton" or down or not self.entry then
            return
        end
        if Locked() then
            UI:Print("Favorites can only be changed out of combat.")
            return
        end
        local favorites = GetDB().favorites
        -- Click the same favorite again to return to automatic
        -- strongest-first selection for this category.
        if favorites[self.category] == self.entry.key then
            favorites[self.category] = nil
        else
            favorites[self.category] = self.entry.key
        end
        Module:Refresh()
    end)
    return item
end

local function VariantRadius(count)
    if count <= 1 then return 0 end
    if count == 2 then return L.SUB_ICON_SIZE / 2 + 12 end
    local minimumSeparation = L.SUB_ICON_SIZE + (L.SUB_GAP or 7)
    return math.max(L.SUB_MIN_RADIUS,
        math.ceil(minimumSeparation / (2 * math.sin(math.pi / count))))
end

-- Start each wheel on its inward-facing side, towards screen center.
-- Q (left): 3 o'clock, clockwise. E (right): 9 o'clock, counterclockwise.
-- Apply the same order to category wheels and their variant rings.
local function WheelAngle(key, index, count)
    local start = key == "Q" and 0 or 180
    local direction = key == "Q" and -1 or 1
    return math.rad(start + direction * (index - 1) * 360 / count)
end

-- Give crowded variant rings enough room to stay clear of their parent icon.
local function SubmenuOffset(radius)
    return math.max(L.SUB_OFFSET,
        radius + (L.SUB_ICON_SIZE + L.ICON_SIZE) / 2 + (L.SUB_GAP or 7))
end

local function CreateWheel(key, categories)
    local root = CreateFrame("Frame", "KamiUIRadial" .. key, UIParent,
        "SecureHandlerBaseTemplate")
    -- Keep the secure root small. The click catcher covers only the wheel,
    -- allowing normal world mouse input everywhere else.
    root:SetSize(1, 1)
    root:SetPoint("CENTER", UIParent, "CENTER")
    root:SetFrameStrata("DIALOG")
    root:Hide()
    root:HookScript("OnShow", function()
        -- Re-read current item cooldowns when opened, even if a cooldown
        -- event was missed while the wheel was closed.
        Module:UpdateCooldowns()
    end)
    root:SetFrameRef("root", root)
    root.buttons, root.submenus = {}, {}
    -- Protected cleanup works even if the menu is hidden during combat.
    root:WrapScript(root, "OnHide", string.format([[
        for i = 1, %d do
            local submenu = control:GetFrameRef("sub" .. i)
            if submenu then submenu:Hide() end
        end
    ]], #categories))

    local bg = root:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(L.CENTER_SIZE, L.CENTER_SIZE)
    bg:SetPoint("CENTER")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetAlpha(.72)
    local title = root:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("CENTER")
    title:SetText(key)

    -- Only intercept clicks in the primary wheel's bounding square.
    -- Full-screen catching prevented mouse-look and world interactions.
    -- Q/E still close the wheel from anywhere, including during combat.
    local catcher = CreateFrame("Button", nil, root, "SecureHandlerClickTemplate")
    local hitSize = L.RADIUS * 2 + L.ICON_SIZE + 12
    catcher:SetSize(hitSize, hitSize)
    catcher:SetPoint("CENTER", root, "CENTER")
    catcher:SetFrameLevel(root:GetFrameLevel() + 1)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetFrameRef("root", root)
    catcher:SetAttribute("_onclick", [[self:GetFrameRef("root"):Hide()]])

    for index, category in ipairs(categories) do
        local theta = WheelAngle(key, index, #categories)
        local x, y = math.cos(theta) * L.RADIUS, math.sin(theta) * L.RADIUS
        local main = CreateFrame("Button", nil, root, "SecureActionButtonTemplate")
        main:SetFrameLevel(root:GetFrameLevel() + 3)
        main:SetPoint("CENTER", root, "CENTER", x, y)
        main.categoryName = category[2]
        IconButton(main, L.ICON_SIZE, category[1])
        -- Wrapped snippets use 'control' for the secure root handler.

        local sub = CreateFrame("Frame", nil, root, "SecureHandlerBaseTemplate")
        sub:SetSize(L.SUB_ICON_SIZE, L.SUB_ICON_SIZE)
        sub:SetFrameLevel(root:GetFrameLevel() + 4)
        sub:SetPoint("CENTER", main, "CENTER",
            math.cos(theta) * L.SUB_OFFSET,
            math.sin(theta) * L.SUB_OFFSET)
        sub:Hide()
        sub.buttons = {}
        local label = sub:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        label:SetPoint("CENTER")
        label:SetText(category[2])
        sub.label = label
        root:SetFrameRef("sub" .. index, sub)
        root:WrapScript(main, "OnClick", [[return nil, "clicked"]],
            string.format([[
                if button == "RightButton" and not down then
                    local target = control:GetFrameRef("sub%d")
                    if not target or not target:GetAttribute("hasVariants") then
                        return
                    end
                    for i = 1, %d do
                        local other = control:GetFrameRef("sub" .. i)
                        if other and other ~= target then other:Hide() end
                    end
                    if target:IsShown() then
                        target:Hide()
                    else
                        target:Show()
                    end
                elseif button == "LeftButton" and not down then
                    control:Hide()
                end
            ]], index, #categories))
        root.buttons[index], root.submenus[index] = main, sub
    end
    return root
end

-- Apply the secure bindings/layout only outside combat. The last catalog
-- is rescanned immediately during combat; a pending binding is never
-- advertised as usable until the secure action matches it.
function Module:ApplySecureCatalog(catalog)
    if Locked() then
        UI:RunOutOfCombat("radial.secureCatalog", function()
            Module:Refresh()
        end)
        return
    end
    UI:CancelOutOfCombat("radial.secureCatalog")
    for key, categories in pairs(CONFIG) do
        local wheel = self.wheels[key]
        for index, category in ipairs(categories) do
            local entries = catalog[category[1]] or {}
            local selected = Choose(category[1], entries)
            local main = wheel.buttons[index]
            Action(main, selected)
            Display(main, selected, category[3],
                selected and GetDB().favorites[category[1]] == selected.key)
            local sub = wheel.submenus[index]
            local count = math.min(#entries, MAX_VISIBLE)
            local radius = VariantRadius(count)
            local theta = WheelAngle(key, index, #categories)
            local offset = SubmenuOffset(radius)
            if sub.layoutCount ~= count then
                sub:ClearAllPoints()
                sub:SetPoint("CENTER", main, "CENTER",
                    math.cos(theta) * offset, math.sin(theta) * offset)
                sub:SetSize(radius * 2 + L.SUB_ICON_SIZE + 12,
                    radius * 2 + L.SUB_ICON_SIZE + 12)
                sub.layoutCount = count
            end
            if sub.hasVariants ~= (count > 0) then
                sub:SetAttribute("hasVariants", count > 0)
                sub.hasVariants = count > 0
            end
            sub.label:SetShown(count == 0)

            for slot = 1, count do
                if not sub.buttons[slot] then
                    sub.buttons[slot] = CreateVariantButton(wheel, sub, category)
                end
                local button = sub.buttons[slot]
                if button.layoutCount ~= count or button.layoutSlot ~= slot then
                    local angle = WheelAngle(key, slot, count)
                    button:ClearAllPoints()
                    button:SetPoint("CENTER", sub, "CENTER",
                        math.cos(angle) * radius, math.sin(angle) * radius)
                    button.layoutCount, button.layoutSlot = count, slot
                end
                local entry = entries[slot]
                Action(button, entry)
                Display(button, entry, category[3],
                    GetDB().favorites[category[1]] == entry.key)
                button:Show()
            end
            for slot = count + 1, #sub.buttons do
                local button = sub.buttons[slot]
                Action(button, nil)
                button:Hide()
            end
        end
    end
end

function Module:UpdateCooldowns()
    for _, wheel in pairs(self.wheels or {}) do
        for _, button in ipairs(wheel.buttons) do
            UpdateButtonCooldown(button)
        end
        for _, submenu in ipairs(wheel.submenus) do
            for _, button in ipairs(submenu.buttons) do
                UpdateButtonCooldown(button)
            end
        end
    end
end

function Module:Refresh()
    -- The inventory can expose secret values during certain encounters.
    -- Keep existing secure assignments intact if the scan is restricted.
    local ok, catalog = pcall(ScanInventory)
    if not ok then
        if Locked() then
            UI:RunOutOfCombat("radial.secureCatalog", function()
                Module:Refresh()
            end)
        else
            UI:Print("Radial inventory scan failed:", tostring(catalog))
        end
        return
    end
    if Locked() then
        -- Existing bindings remain executable. Update their quantities
        -- and icons from inventory, never show an unbound new item as usable.
        for key, categories in pairs(CONFIG) do
            local wheel = self.wheels[key]
            for index, category in ipairs(categories) do
                local entries = catalog[category[1]] or {}
                local byKey = {}
                for _, entry in ipairs(entries) do byKey[entry.key] = entry end
                local main = wheel.buttons[index]
                local bound = main.actionKey and byKey[main.actionKey]
                Display(main, bound, category[3],
                    bound and GetDB().favorites[category[1]] == bound.key)
                local sub = wheel.submenus[index]
                for _, button in ipairs(sub.buttons) do
                    local active = button.actionKey and byKey[button.actionKey]
                    Display(button, active, category[3],
                        active and GetDB().favorites[category[1]] == active.key)
                end
            end
        end
        UI:RunOutOfCombat("radial.secureCatalog", function()
            Module:Refresh()
        end)
        return
    end
    self:ApplySecureCatalog(catalog)
end
-- Q and E are deliberately overridden without adding separate entries to
-- WoW's Key Bindings menu.
local function BindKeys()
    if Locked() then
        Module.bindingsPending = true
        return
    end
    Module.bindingsPending = false
    if not ClearOverrideBindings or not SetOverrideBindingClick then
        return
    end
    ClearOverrideBindings(Module.bindingOwner)
    for key in pairs(CONFIG) do
        SetOverrideBindingClick(Module.bindingOwner, true, key,
            "KamiUIRadialToggle" .. key, "LeftButton")
    end
end

-- Q/E sit at 35% and 65% of the screen width. Protected frames
-- are never repositioned by insecure Lua in combat.
function Module:PositionWheels()
    if Locked() then
        self.positionsPending = true
        return
    end

    self.positionsPending = nil
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if not width or not height or width <= 0 or height <= 0 then
        return
    end

    -- Account for secondary wheels now extending along each icon's angle.
    local maxRadius = VariantRadius(MAX_VISIBLE)
    local maxExtent = L.RADIUS + SubmenuOffset(maxRadius)
        + maxRadius + L.SUB_ICON_SIZE / 2
    local minX = math.min(maxExtent, width / 2)
    local minY = math.min(maxExtent, height / 2)
    for key, wheel in pairs(self.wheels) do
        local fractionX = key == "Q" and L.Q_SCREEN_X or L.E_SCREEN_X
        local x = math.max(minX, math.min(width - minX, width * fractionX))
        local y = math.max(minY, math.min(height - minY,
            height * L.SCREEN_Y))
        wheel:ClearAllPoints()
        wheel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    end
end

function Module:Initialize()
    self.wheels = {}
    GetDB()
    for key, categories in pairs(CONFIG) do
        self.wheels[key] = CreateWheel(key, categories)
    end
    self:PositionWheels()
    -- Both menus use exactly the same hardware-driven secure toggle,
    -- whether the player is in combat or not. A single key release produces
    -- one click; no keyboard listener, polling or combat-specific modes.
    for key in pairs(CONFIG) do
        local button = CreateFrame("Button", "KamiUIRadialToggle" .. key,
            UIParent, "SecureHandlerClickTemplate")
        button:RegisterForClicks("AnyUp")
        button:SetFrameRef("menu", self.wheels[key])
        button:SetFrameRef("other", self.wheels[key == "Q" and "E" or "Q"])
        button:SetAttribute("_onclick", [[
            local menu = self:GetFrameRef("menu")
            local other = self:GetFrameRef("other")
            if not menu or not other then return end
            other:Hide()
            if menu:IsShown() then
                menu:Hide()
            else
                menu:Show()
            end
        ]])

    end
    self.bindingOwner = CreateFrame("Frame", nil, UIParent)
    BindKeys()
    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        Module:Refresh()
        BindKeys()
    end)
    UI:RegisterEvent("BAG_UPDATE_DELAYED", function() Module:Refresh() end)
    -- Only redraw cooldowns on timer events; never rescan bags or rewrite
    -- secure action attributes, including while in combat.
    UI:RegisterEvent("BAG_UPDATE_COOLDOWN", function()
        Module:UpdateCooldowns()
    end)
    UI:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", function()
        Module:UpdateCooldowns()
    end)
    UI:RegisterEvent("SPELL_UPDATE_COOLDOWN", function()
        Module:UpdateCooldowns()
    end)
    UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        Module:Refresh()
    end)
    UI:RegisterEvent("UPDATE_BINDINGS", BindKeys)
    UI:RegisterEvent("DISPLAY_SIZE_CHANGED", function()
        Module:PositionWheels()
    end)
    UI:RegisterEvent("UI_SCALE_CHANGED", function()
        Module:PositionWheels()
    end)
    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if Module.positionsPending then Module:PositionWheels() end
        if Module.bindingsPending then BindKeys() end
    end)
    UI:RegisterCommand("radial", "refresh", function()
        Module:Refresh()
        UI:Print("Radial inventory refreshed.")
    end, "Refresh consumable wheels")
    UI:RegisterCommand("radial", "reset", function()
        if Locked() then return end
        GetDB().favorites = {}
        Module:Refresh()
        UI:Print("Radial favorites reset.")
    end, "Reset radial favorites")
    self:Refresh()
end

Module:Initialize()
