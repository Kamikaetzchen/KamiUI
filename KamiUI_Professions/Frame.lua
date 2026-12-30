local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components
local Module = UI:GetModule("Professions")

if not Module then
    return
end

local Layout = UI.Layout.Professions

local function GetDatabase()
    return Module:GetDatabase()
end

local function GetCharactersModule()
    return Module:GetCharactersModule()
end

local function GetViewedCharacter()
    return Module:GetViewedCharacter()
end

local function GetLiveProfessionInfo()
    if not C_TradeSkillUI
        or not C_TradeSkillUI.GetBaseProfessionInfo
    then
        return nil
    end

    local baseInfo = UI:SafeCall(
        C_TradeSkillUI.GetBaseProfessionInfo
    )

    if not baseInfo
        or not baseInfo.professionID
        or baseInfo.professionID == 0
    then
        return nil
    end

    local childInfo = C_TradeSkillUI.GetChildProfessionInfo
        and UI:SafeCall(C_TradeSkillUI.GetChildProfessionInfo)
        or nil

    if childInfo
        and childInfo.professionID
        and childInfo.professionID ~= 0
    then
        return childInfo, baseInfo
    end

    return baseInfo, baseInfo
end

local function IsLiveProfessionOpen()
    return GetLiveProfessionInfo() ~= nil
end

local NATIVE_CLOSE_TASK = "professions.closeBackend"

-- The custom window is not protected, but its Blizzard backend can be.
-- Close the backend only outside combat and discard stale close requests.
function Module:CloseNativeFrame()
    UI:RunOutOfCombat(NATIVE_CLOSE_TASK, function()
        if self.frame and self.frame:IsShown() then
            return
        end

        if IsLiveProfessionOpen()
            and C_TradeSkillUI
            and C_TradeSkillUI.CloseTradeSkill
        then
            C_TradeSkillUI.CloseTradeSkill()
        elseif _G.ProfessionsFrame
            and _G.ProfessionsFrame:IsShown()
        then
            _G.ProfessionsFrame:Hide()
        end
    end)
end

local secondaryProfessionIDs = {
    [129] = true, -- First Aid
    [185] = true, -- Cooking
    [356] = true, -- Fishing
    [794] = true, -- Archaeology
}

local secondaryProfessionNames = {
    ["first aid"] = true,
    ["cooking"] = true,
    ["fishing"] = true,
    ["archaeology"] = true,
}

local function IsPrimaryProfession(profession)
    if not profession then
        return false
    end

    if profession.isPrimaryProfession ~= nil then
        return profession.isPrimaryProfession == true
    end

    if C_TradeSkillUI
        and C_TradeSkillUI.GetProfessionInfoBySkillLineID
        and profession.professionID
    then
        local info = UI:SafeCall(
            C_TradeSkillUI.GetProfessionInfoBySkillLineID,
            profession.professionID
        )

        if info and info.isPrimaryProfession ~= nil then
            return info.isPrimaryProfession == true
        end
    end

    if secondaryProfessionIDs[profession.professionID] then
        return false
    end

    local name = string.lower(
        profession.professionName or ""
    )

    return not secondaryProfessionNames[name]
end

local function GetCachedProfessions(character)
    local primary = {}
    local secondary = {}

    for _, profession in pairs(
        character and character.professions or {}
    ) do
        if profession.professionName then
            local target = IsPrimaryProfession(profession)
                and primary
                or secondary

            target[#target + 1] = profession
        end
    end

    table.sort(primary, function(left, right)
        local leftSlot = left.professionSlot or 99
        local rightSlot = right.professionSlot or 99

        if leftSlot ~= rightSlot then
            return leftSlot < rightSlot
        end

        return (left.professionName or "")
            < (right.professionName or "")
    end)

    table.sort(secondary, function(left, right)
        return (left.professionName or "")
            < (right.professionName or "")
    end)

    return primary, secondary
end

local function GetCachedRecipes(profession)
    local recipes = {}

    for recipeID, recipe in pairs(
        profession and profession.recipes or {}
    ) do
        recipes[#recipes + 1] = {
            recipeID = recipeID,
            name = type(recipe) == "table"
                and recipe.name
                or ("Recipe " .. tostring(recipeID)),
            icon = type(recipe) == "table"
                and recipe.icon
                or nil,
            reagents = type(recipe) == "table"
                and recipe.reagents
                or nil,
        }
    end

    table.sort(recipes, function(left, right)
        return (left.name or "") < (right.name or "")
    end)

    return recipes
end

local function GetItemCount(itemID)
    if not itemID then
        return 0
    end

    if C_Item and C_Item.GetItemCount then
        return C_Item.GetItemCount(
            itemID,
            false,
            false,
            true
        ) or 0
    end

    if _G.GetItemCount then
        return _G.GetItemCount(
            itemID,
            false,
            false,
            true
        ) or 0
    end

    return 0
end

local function GetItemDisplayData(itemID, link, fallbackIcon)
    local name
    local itemLink = link
    local quality
    local icon = fallbackIcon
    local vendorSellPrice

    if GetItemInfo and (itemID or link) then
        local infoName,
            infoLink,
            infoQuality,
            _itemLevel,
            _requiredLevel,
            _className,
            _subclassName,
            _stackCount,
            _equipLocation,
            infoIcon,
            infoSellPrice = GetItemInfo(itemID or link)

        vendorSellPrice = infoSellPrice
        name = infoName
        itemLink = itemLink or infoLink
        quality = infoQuality
        icon = icon or infoIcon
    end

    if itemID and C_Item then
        if not name and C_Item.GetItemNameByID then
            name = C_Item.GetItemNameByID(itemID)
        end

        if not icon and C_Item.GetItemIconByID then
            icon = C_Item.GetItemIconByID(itemID)
        end
    end

    return {
        itemID = itemID,
        name = name or (itemID and ("Item " .. itemID) or "Unknown"),
        link = itemLink,
        quality = quality,
        icon = icon,
        vendorSellPrice = vendorSellPrice,
    }
end

local function TooltipHasLines(tooltip)
    return tooltip
        and tooltip.NumLines
        and tooltip:NumLines() > 0
end

local function SetRecipeResultTooltip(tooltip, recipeID)
    if not tooltip or not recipeID then
        return false
    end

    tooltip:ClearLines()

    if tooltip.SetRecipeResultItem then
        local ok = pcall(
            tooltip.SetRecipeResultItem,
            tooltip,
            recipeID
        )

        if ok and TooltipHasLines(tooltip) then
            return true
        end
    end

    tooltip:ClearLines()

    if tooltip.SetSpellByID then
        local ok = pcall(
            tooltip.SetSpellByID,
            tooltip,
            recipeID
        )

        if ok and TooltipHasLines(tooltip) then
            return true
        end
    end

    return false
end

local function SetRecipeReagentTooltip(
    tooltip,
    recipeID,
    dataSlotIndex,
    itemID
)
    if not tooltip then
        return false
    end

    tooltip:ClearLines()

    if recipeID
        and dataSlotIndex
        and tooltip.SetRecipeReagentItem
    then
        local ok = pcall(
            tooltip.SetRecipeReagentItem,
            tooltip,
            recipeID,
            dataSlotIndex
        )

        if ok and TooltipHasLines(tooltip) then
            return true
        end
    end

    tooltip:ClearLines()

    if itemID then
        if tooltip.SetItemByID then
            local ok = pcall(
                tooltip.SetItemByID,
                tooltip,
                itemID
            )

            if ok and TooltipHasLines(tooltip) then
                return true
            end
        elseif tooltip.SetHyperlink then
            local ok = pcall(
                tooltip.SetHyperlink,
                tooltip,
                "item:" .. tostring(itemID)
            )

            if ok and TooltipHasLines(tooltip) then
                return true
            end
        end
    end

    return false
end

local function BuildDefaultCraftingReagents(schematic)
    local craftingReagents = {}

    for _, slot in ipairs(
        schematic and schematic.reagentSlotSchematics or {}
    ) do
        local reagent = slot.reagents and slot.reagents[1]
        local quantity = slot.quantityRequired or 0

        if reagent
            and slot.dataSlotIndex
            and quantity > 0
            and slot.required ~= false
        then
            craftingReagents[#craftingReagents + 1] = {
                reagent = reagent,
                dataSlotIndex = slot.dataSlotIndex,
                quantity = quantity,
            }
        end
    end

    return craftingReagents
end

local RequirementTypeToString = {}

if Enum and Enum.RecipeRequirementType then
    RequirementTypeToString[
        Enum.RecipeRequirementType.SpellFocus
    ] = "SpellFocusRequirement"
    RequirementTypeToString[
        Enum.RecipeRequirementType.Totem
    ] = "TotemRequirement"
    RequirementTypeToString[
        Enum.RecipeRequirementType.Area
    ] = "AreaRequirement"
end

-- Only location requirements need polling. Totem requirements describe
-- inventory tools and are covered by the normal bag refresh.
local function GetLocationRequirementState(requirements)
    local types = Enum and Enum.RecipeRequirementType
    if not types or not UI:CanAccessValue(requirements)
        or type(requirements) ~= "table" then
        return nil
    end

    local state = {}
    for _, requirement in ipairs(requirements) do
        if not UI:CanAccessValue(requirement)
            or type(requirement) ~= "table"
            or not UI:CanAccessValue(requirement.type) then
            return nil
        end

        local kind = requirement.type
        if kind ~= nil and (kind == types.SpellFocus
            or kind == types.Area) then
            if not UI:CanAccessValue(requirement.name)
                or type(requirement.name) ~= "string"
                or not UI:CanAccessValue(requirement.met) then
                return nil
            end
            state[tostring(kind) .. ":" .. requirement.name] =
                requirement.met ~= false
        end
    end
    return state
end

local function LocationRequirementsChanged(previous, current)
    for key, met in pairs(previous) do
        if current[key] ~= met then return true end
    end
    for key in pairs(current) do
        if previous[key] == nil then return true end
    end
    return false
end

function Module:StopLocationRequirementWatch()
    if self.locationRequirementTicker then
        self.locationRequirementTicker:Cancel()
        self.locationRequirementTicker = nil
    end
    self.locationRequirementRecipe = nil
    self.locationRequirementState = nil
end

function Module:WatchLocationRequirements(recipeID, requirements)
    local state = GetLocationRequirementState(requirements)
    if not state or not next(state) or not self.frame:IsShown() then
        self:StopLocationRequirementWatch()
        return
    end

    if self.locationRequirementTicker
        and self.locationRequirementRecipe == recipeID then
        self.locationRequirementState = state
        return
    end

    self:StopLocationRequirementWatch()
    self.locationRequirementRecipe = recipeID
    self.locationRequirementState = state
    self.locationRequirementTicker = C_Timer.NewTicker(0.5, function()
        local frame = self.frame
        local _, _, isCurrent = GetViewedCharacter()
        if not frame or not frame:IsShown()
            or not frame.craftingPage:IsShown()
            or self.selectedRecipeID ~= recipeID
            or not isCurrent or self:GetDisplayedCachedProfession() then
            self:StopLocationRequirementWatch()
            return
        end

        -- This API returns every requirement; only compare the location
        -- subset. No bag scan or UI rebuild on an unchanged result.
        local requirements = UI:SafeCall(
            C_TradeSkillUI.GetRecipeRequirements, recipeID
        )
        local current = GetLocationRequirementState(requirements)
        if current and LocationRequirementsChanged(
            self.locationRequirementState, current
        ) then
            self.locationRequirementState = current
            self:RefreshRecipeDetails()
        end
    end)
end

local function FormatRecipeRequirements(requirements)
    local formatted = {}
    local fallback = {}

    for _, requirement in ipairs(requirements or {}) do
        local name = requirement.name or ""
        local met = requirement.met ~= false
        local linkType = RequirementTypeToString[requirement.type]

        if name ~= "" then
            local displayName = name

            if linkType
                and LinkUtil
                and LinkUtil.FormatLink
            then
                displayName = LinkUtil.FormatLink(linkType, name)
            end

            formatted[#formatted + 1] = displayName
            formatted[#formatted + 1] = met

            local color = met
                and Palette.success
                or Palette.difficulty.veryHard
            local r, g, b = Styles:GetColorChannels(color)

            fallback[#fallback + 1] = string.format(
                "|cff%02x%02x%02x%s|r",
                math.floor(r * 255 + 0.5),
                math.floor(g * 255 + 0.5),
                math.floor(b * 255 + 0.5),
                name
            )
        end
    end

    local text

    if #formatted > 0 and BuildColoredListString then
        text = BuildColoredListString(unpack(formatted))
    elseif #fallback > 0 then
        text = table.concat(fallback, ", ")
    end

    if not text or text == "" then
        return ""
    end

    if PROFESSIONS_REQUIRED_TOOLS then
        return string.format(PROFESSIONS_REQUIRED_TOOLS, text)
    end

    return "Requires: " .. text
end

local function GetDifficultyColor(difficulty)
    if not Enum
        or not Enum.TradeskillRelativeDifficulty
        or difficulty == nil
    then
        return Palette.difficulty.trivial
    end

    local values = Enum.TradeskillRelativeDifficulty

    if difficulty == values.Optimal then
        return Palette.difficulty.hard
    elseif difficulty == values.Medium then
        return Palette.difficulty.normal
    elseif difficulty == values.Easy then
        return Palette.difficulty.easy
    end

    return Palette.difficulty.trivial
end

local function SetScrollHeight(scroll, content, height)
    content:SetHeight(math.max(height, scroll:GetHeight()))
    local maxScroll = math.max(
        0,
        content:GetHeight() - scroll:GetHeight()
    )
    local value = math.min(
        scroll:GetVerticalScroll(),
        maxScroll
    )

    scroll:SetVerticalScroll(value)

    local scrollbar = scroll.KamiScrollBar

    if scrollbar then
        scrollbar:SetMinMaxValues(0, maxScroll)
        scrollbar:SetValue(value)
        scrollbar:SetShown(maxScroll > 0)
    end
end

local function ConfigureMouseWheelScroll(scroll, content, step)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(
            0,
            content:GetHeight() - self:GetHeight()
        )
        local nextScroll =
            self:GetVerticalScroll() - delta * (step or 32)

        local value =
            math.max(0, math.min(maxScroll, nextScroll))

        self:SetVerticalScroll(value)

        if self.KamiScrollBar then
            self.KamiScrollBar:SetValue(value)
        end
    end)
end

-- Share the same live craftable count between recipe rows and details.
local function GetRecipeCraftableCount(recipeID, info)
    local count = C_TradeSkillUI
        and C_TradeSkillUI.GetCraftableCount
        and UI:SafeCall(C_TradeSkillUI.GetCraftableCount, recipeID)
        or 0
    count = math.max(0, count or 0)

    if info and info.canCreateMultiple == false then
        return math.min(1, count)
    end

    return count
end

-- Recipe IDs are spell IDs. Use the actual recipe cast time rather than a
-- fixed per-craft guess; Forever exposes it in milliseconds via C_Spell.
-- Ignore missing/instant times instead of displaying a misleading ETA.
local function GetRecipeCraftDuration(recipeID)
    if not C_Spell or not C_Spell.GetSpellInfo then
        return nil
    end

    local spellInfo = UI:SafeCall(C_Spell.GetSpellInfo, recipeID)
    if not UI:CanAccessValue(spellInfo)
        or type(spellInfo) ~= "table" then
        return nil
    end

    local castTime = spellInfo.castTime
    if not UI:CanAccessValue(castTime)
        or type(castTime) ~= "number"
        or castTime <= 0 then
        return nil
    end

    return castTime / 1000
end

local function FormatCraftDuration(seconds)
    local total = math.ceil(seconds)
    if total >= 3600 then
        return string.format("%dh %dm %ds",
            math.floor(total / 3600),
            math.floor(total % 3600 / 60),
            total % 60)
    elseif total >= 60 then
        return string.format("%dm %ds",
            math.floor(total / 60), total % 60)
    end
    return string.format("%ds", total)
end

-- KamiUI Auctions owns AH prices; ItemDB provides vendor costs.
-- Both modules are optional and may not know every material's price.
local function GetCraftPriceProviders()
    local auctions = UI:GetModule("Auctions")
    if not auctions or type(auctions.GetLatestPrice) ~= "function" then
        auctions = nil
    end

    local itemDB
    if LibStub then
        local ok, library = pcall(LibStub, "LibItemDB-1.0", true)
        if ok and library
            and (type(library.GetVendorBuyPrice) == "function"
                or type(library.GetVendorBasePrice) == "function")
            and (not library.IsReady
                or UI:SafeCall(library.IsReady, library)) then
            itemDB = library
        end
    end

    return auctions, itemDB
end

local function IsValidPrice(price)
    return UI:CanAccessValue(price)
        and type(price) == "number"
        and price > 0 and price < math.huge
end

local function GetCraftReagentPrice(itemID, auctions, itemDB)
    if not itemID or not UI:CanAccessValue(itemID)
        or type(itemID) ~= "number" then
        return nil
    end

    local ahPrice, ahAge
    if auctions then
        ahPrice, ahAge = UI:SafeCall(auctions.GetLatestPrice, auctions, itemID)
        if not IsValidPrice(ahPrice) then ahPrice = nil end
    end

    local vendorPrice
    if itemDB then
        if type(itemDB.GetVendorBuyPrice) == "function" then
            vendorPrice = UI:SafeCall(
                itemDB.GetVendorBuyPrice, itemDB, itemID
            )
        end
        if not IsValidPrice(vendorPrice)
            and type(itemDB.GetVendorBasePrice) == "function" then
            vendorPrice = UI:SafeCall(
                itemDB.GetVendorBasePrice, itemDB, itemID
            )
        end
        if not IsValidPrice(vendorPrice) then vendorPrice = nil end
    end

    -- ItemDB only records unlimited-stock, gold-purchased vendor items.
    -- Prefer that stable vendor source even if a one-off AH listing is cheaper.
    if vendorPrice then
        return math.ceil(vendorPrice), "Vendor"
    end
    if ahPrice then
        return math.ceil(ahPrice), "AH", ahAge
    end
    return nil
end

-- The finished item's vendor price is what a merchant PAYS the player.
-- Do not use the vendor BUY price used for crafting reagents.
local function GetCraftOutputVendorPrice(item, itemDB)
    if not item or not item.itemID then return nil end

    local price = item.vendorSellPrice
    if IsValidPrice(price) then return math.floor(price) end

    if itemDB and type(itemDB.GetVendorSellPrice) == "function" then
        price = UI:SafeCall(
            itemDB.GetVendorSellPrice, itemDB, item.itemID
        )
        if IsValidPrice(price) then return math.floor(price) end
    end
    return nil
end

local function GetCraftOutputAHPrice(item, auctions)
    if not auctions or not item or not item.itemID then return nil end

    local itemKey = item.link or item.itemID
    local price, age = UI:SafeCall(auctions.GetLatestPrice, auctions, itemKey)
    if IsValidPrice(price) then
        return math.ceil(price), age
    end
    return nil
end

local function SetOutputMoney(fields, amount, color, roi)
    local function Coin(value, kind)
        return value .. "|TInterface\\MoneyFrame\\UI-" .. kind
            .. "Icon:10:10:0:0|t"
    end
    local gold, silver, copper
    if amount ~= nil then
        amount = math.ceil(math.abs(amount))
        gold = math.floor(amount / 10000)
        silver = math.floor(amount / 100) % 100
        copper = amount % 100
    end
    local values = {
        gold and gold > 0 and Coin(tostring(gold), "Gold") or "",
        silver and (gold > 0 or silver > 0)
            and Coin(string.format(gold > 0 and "%02d" or "%d", silver),
                "Silver") or "",
        copper and Coin(string.format(
            (gold > 0 or silver > 0) and "%02d" or "%d", copper),
            "Copper") or "?",
        roi and string.format("(%.2f%%)", math.abs(roi)) or "",
    }
    for i, field in ipairs(fields) do
        field:SetText(values[i])
        Styles:SetTextColor(field, color)
        field:Show()
    end
end

local function FormatCraftMoney(copper)
    copper = math.max(0, math.ceil(copper))

    -- Forever has the namespaced API; the old global was removed in 12.1.5.
    -- Request small coin icons to fit the 42px-high reagent rows.
    local formatted
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        formatted = UI:SafeCall(
            C_CurrencyInfo.GetCoinTextureString, copper, 10
        )
    elseif GetCoinTextureString then
        formatted = UI:SafeCall(GetCoinTextureString, copper, 10)
    end
    if type(formatted) == "string"
        and (formatted:find("|T", 1, true)
            or formatted:find("|A", 1, true)) then
        return formatted
    end

    -- Fallback for clients without either helper: always show coin textures.
    local function Coin(value, kind)
        return string.format(
            "%d|TInterface\\MoneyFrame\\UI-%sIcon:10:10:0:0|t",
            value, kind
        )
    end
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local bronze = copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = Coin(gold, "Gold") end
    if silver > 0 then parts[#parts + 1] = Coin(silver, "Silver") end
    if bronze > 0 or #parts == 0 then
        parts[#parts + 1] = Coin(bronze, "Copper")
    end
    return table.concat(parts, " ")
end

-- Match Blizzard's recipe-list modified-click behavior. A chat
-- hyperlink is only available when the client can resolve the recipe;
-- never fabricate links for cached/offline recipes.
local function LinkRecipeInChat(recipeID)
    if not recipeID or not IsModifiedClick
        or not IsModifiedClick("CHATLINK")
        or not C_TradeSkillUI
        or not C_TradeSkillUI.GetRecipeLink then
        return false
    end

    local link = UI:SafeCall(C_TradeSkillUI.GetRecipeLink, recipeID)
    if not UI:CanAccessValue(link)
        or type(link) ~= "string" or link == "" then
        return false
    end

    if HandleModifiedItemClick
        and UI:SafeCall(HandleModifiedItemClick, link) == true then
        return true
    end

    if ChatFrameUtil and ChatFrameUtil.GetActiveWindow
        and ChatFrameUtil.InsertLink
        and ChatFrameUtil.GetActiveWindow() then
        ChatFrameUtil.InsertLink(link)
        return true
    end

    return false
end

local function AcquireRecipeRow(frame, index)
    local row = frame.recipeRows[index]

    if row then
        return row
    end

    row = CreateFrame("Button", nil, frame.recipeContent)
    row:SetHeight(Layout.ROW_HEIGHT)

    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    row.background = background

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", row, "LEFT", 7, 0)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.icon = icon

    local text = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    text:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    text:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    Styles:ApplyText(text, 9, Palette.text)
    row.text = text

    local craftable = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    craftable:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    craftable:SetJustifyH("RIGHT")
    craftable:SetWordWrap(false)
    Styles:ApplyText(craftable, 9, Palette.text)
    row.craftable = craftable

    local cooldown = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    cooldown:SetJustifyH("RIGHT")
    cooldown:SetWordWrap(false)
    Styles:ApplyText(cooldown, 9, Palette.gold)
    cooldown:Hide()
    row.cooldown = cooldown

    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    Styles:SetColor(
        highlight,
        Palette.white,
        Styles.State.hoverAlpha
    )

    local selectionBorder = Styles:CreateBorder(
        row,
        {
            color = { 1, 1, 1, 0.70 },
            size = 1,
        }
    )

    for _, edge in ipairs(selectionBorder or {}) do
        edge:Hide()
    end

    row.selectionBorder = selectionBorder

    row:SetScript("OnClick", function(self)
        Module.pendingTrackedRecipe = nil
        if self.categoryID then
            frame.collapsedCategories[self.categoryID] =
                not frame.collapsedCategories[self.categoryID]
            Module:RefreshRecipeList()
            return
        end

        if self.recipeID then
            -- Shift-click links this recipe in the active chat edit box.
            -- A regular click still selects the recipe for crafting.
            if LinkRecipeInChat(self.recipeID) then
                return
            end

            Module.selectedRecipeID = self.recipeID
            Module:RefreshRecipeList()
            Module:RefreshRecipeDetails()
        end
    end)

    frame.recipeRows[index] = row
    return row
end

local function SetOverviewAbilityTooltip(button)
    if not button or not button.ability then
        return
    end

    GameTooltip:SetOwner(button, "ANCHOR_CURSOR_RIGHT")

    local ability = button.ability
    local shown = false

    if button.isCurrent
        and ability.spellBookIndex
        and GameTooltip.SetSpellBookItem
        and C_SpellBook
        and Enum
        and Enum.SpellBookSpellBank
    then
        shown = GameTooltip:SetSpellBookItem(
            ability.spellBookIndex,
            Enum.SpellBookSpellBank.Player
        ) ~= false
    end

    if not shown
        and ability.spellID
        and GameTooltip.SetSpellByID
    then
        GameTooltip:SetSpellByID(ability.spellID)
        shown = true
    end

    if not shown then
        GameTooltip:SetText(ability.name or "Profession ability")
    end

    if not button.isCurrent then
        GameTooltip:AddLine(
            "Cached character ability",
            0.62,
            0.62,
            0.66
        )
    elseif ability.isPassive then
        GameTooltip:AddLine(
            "Passive",
            0.62,
            0.62,
            0.66
        )
    else
        GameTooltip:AddLine(
            "Drag to an action bar",
            0.62,
            0.62,
            0.66
        )
    end

    GameTooltip:Show()
end

local function UseOverviewAbility(button)
    local ability = button and button.ability

    if not ability
        or not button.isCurrent
        or ability.isPassive
    then
        return
    end

    if ability.spellBookIndex
        and C_SpellBook
        and C_SpellBook.CastSpellBookItem
        and Enum
        and Enum.SpellBookSpellBank
    then
        C_SpellBook.CastSpellBookItem(
            ability.spellBookIndex,
            Enum.SpellBookSpellBank.Player
        )
        return
    end

    if ability.spellID
        and C_Spell
        and C_Spell.CastSpell
    then
        C_Spell.CastSpell(ability.spellID)
    end
end

local function PickupOverviewAbility(button)
    local ability = button and button.ability

    if not ability
        or not button.isCurrent
        or ability.isPassive
    then
        return
    end

    if ability.spellBookIndex
        and C_SpellBook
        and C_SpellBook.PickupSpellBookItem
        and Enum
        and Enum.SpellBookSpellBank
    then
        C_SpellBook.PickupSpellBookItem(
            ability.spellBookIndex,
            Enum.SpellBookSpellBank.Player
        )
        return
    end

    if ability.spellID
        and C_Spell
        and C_Spell.PickupSpell
    then
        C_Spell.PickupSpell(ability.spellID)
    end
end

-- Overview cards are reused for primary and secondary professions.
-- Keep the shared masked icon and its background aligned after resizing.
local function ResizeOverviewIcon(button, size)
    if button:GetWidth() == size and button:GetHeight() == size then
        return
    end

    button:SetSize(size, size)
    local ratio = button.KamiItemMask and Styles.DarkMetallic.slotInsetRatio
        or Styles.DarkMetallic.slotFallbackInsetRatio
    local inset = size * ratio
    for _, texture in ipairs({ button.icon, button.background }) do
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
        texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
    end
end

local function AcquireOverviewAbilityButton(card, index, size)
    card.abilityButtons = card.abilityButtons or {}

    local button = card.abilityButtons[index]

    if button then
        return button
    end

    button = Components:CreateItemSlot(card, {
        size = size,
        metallic = true,
        rarityGlow = false,
        highlightAlpha = Styles.State.hoverAlpha,
    })
    button:RegisterForClicks("LeftButtonUp")
    button:RegisterForDrag("LeftButton")

    button:SetScript("OnEnter", SetOverviewAbilityTooltip)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", UseOverviewAbility)
    button:SetScript("OnDragStart", PickupOverviewAbility)

    card.abilityButtons[index] = button
    return button
end

local function LayoutOverviewAbilities(
    card,
    profession,
    isCurrent,
    isPrimary
)
    local abilities = profession.abilities or {}
    local size = isPrimary and 30 or 24
    local spacing = 4
    local visible = 0

    for index, ability in ipairs(abilities) do
        visible = visible + 1

        local button = AcquireOverviewAbilityButton(card, index, size)
        button.ability = ability
        button.isCurrent = isCurrent
        ResizeOverviewIcon(button, size)
        button:ClearAllPoints()
        button:SetPoint(
            "BOTTOMRIGHT",
            card,
            "BOTTOMRIGHT",
            -8 - (visible - 1) * (size + spacing),
            isPrimary and 8 or 7
        )
        button.icon:SetTexture(ability.icon)
        button:SetAlpha(
            isCurrent and not ability.isPassive
                and 1
                or 0.55
        )
        button:Show()
    end

    for index = visible + 1, #(card.abilityButtons or {}) do
        card.abilityButtons[index]:Hide()
    end

    local reservedWidth = visible > 0
        and (visible * size + (visible - 1) * spacing + 8)
        or 0

    return reservedWidth
end

local function AcquireOverviewCard(frame, index)
    local card = frame.overviewCards[index]

    if card then
        return card
    end

    card = CreateFrame("Button", nil, frame.overviewPage)
    card:RegisterForClicks("LeftButtonUp")

    card.KamiMetallicPanel = Components:ApplyMetallicPanel(card, {
        sliceSize = 12,
        backgroundColor = Palette.panelStrong,
    })

    local iconFrame = Components:CreateItemSlot(card, {
        frameType = "Frame",
        size = 46,
        metallic = true,
        rarityGlow = false,
        highlight = false,
    })
    iconFrame:EnableMouse(false)
    iconFrame:SetPoint("LEFT", card, "LEFT", 8, 0)
    card.iconFrame = iconFrame
    card.icon = iconFrame.icon

    local name = card:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    name:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 8, -1)
    name:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    name:SetJustifyH("LEFT")
    card.name = name

    local rank = card:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    rank:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    rank:SetJustifyH("LEFT")
    card.rank = rank

    local bar = CreateFrame("StatusBar", nil, card)
    bar:SetPoint("RIGHT", card, "RIGHT", -8, 0)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.24, 0.42, 0.72, 0.65)
    Styles:EnsureBackground(
        bar,
        "KamiBackground",
        { 0, 0, 0, 0.55 }
    )
    Styles:CreateBorder(bar)
    card.rankBar = bar

    local highlight = card:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    Styles:SetColor(
        highlight,
        Palette.white,
        Styles.State.hoverAlpha
    )

    card:SetScript("OnClick", function(self)
        if self.profession then
            local _, _, isCurrent = GetViewedCharacter()
            if isCurrent and IsShiftKeyDown() then
                UI:LinkProfession(self.profession.parentProfessionID
                    or self.profession.professionID)
                return
            end
            Module:OpenProfession(self.profession)
        end
    end)

    -- Keep the destructive action separate from the profession card click.
    local unlearn = Components:CreateWindowCloseButton(card, {
        metallic = true,
        frameColor = Palette.gold,
        width = 14.4,
        height = 14.4,
        point = "TOPRIGHT",
        x = -4,
        y = -4,
        frameLevelOffset = 1,
        artSize = 12.8,
        crossSize = 5.6,
    })

    unlearn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(UNLEARN_SKILL_TOOLTIP or "Unlearn profession")
        GameTooltip:Show()
    end)
    unlearn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    unlearn:SetScript("OnClick", function(self)
        local profession = self.profession
        if not profession or not GetProfessions
            or not GetProfessionInfo or not StaticPopup_Show then
            return
        end

        -- Validate against the player's actual two primary professions;
        -- cached characters and secondary professions cannot be unlearned.
        local slots = { GetProfessions() }
        for slot = 1, 2 do
            local index = slots[slot]
            if index then
                local name, _, _, _, _, _, skillLineID =
                    GetProfessionInfo(index)
                if skillLineID == profession.professionID then
                    StaticPopup_Show(
                        "UNLEARN_SKILL", name, nil, skillLineID
                    )
                    return
                end
            end
        end
    end)
    unlearn:Hide()
    card.unlearnButton = unlearn

    card.abilityButtons = {}
    frame.overviewCards[index] = card
    return card
end

local function StyleOverviewCard(card, isPrimary)
    if isPrimary then
        card:SetHeight(68)
        ResizeOverviewIcon(card.iconFrame, 46)
        card.KamiMetallicPanel:SetColors(
            { 0.035, 0.028, 0.008, 0.56 }, Palette.gold
        )
        Components:SetItemSlotFrameColor(card.iconFrame, Palette.gold)
        Styles:ApplyText(card.name, 12, Palette.gold)
        Styles:ApplyText(card.rank, 9, Palette.text)
        card.name:ClearAllPoints()
        card.name:SetPoint(
            "TOPLEFT",
            card.iconFrame,
            "TOPRIGHT",
            8,
            -1
        )
        card.rank:ClearAllPoints()
        card.rank:SetPoint(
            "TOPLEFT",
            card.name,
            "BOTTOMLEFT",
            0,
            -3
        )
        card.rankBar:SetHeight(10)
        card.rankBar:ClearAllPoints()
        card.rankBar:SetPoint(
            "BOTTOMLEFT",
            card,
            "BOTTOMLEFT",
            62,
            8
        )
        card.rankBar:SetPoint(
            "BOTTOMRIGHT",
            card,
            "BOTTOMRIGHT",
            -8,
            8
        )
    else
        card:SetHeight(46)
        ResizeOverviewIcon(card.iconFrame, 30)
        card.KamiMetallicPanel:SetColors(
            Palette.panelStrong, Palette.metallicTint.neutral
        )
        Components:SetItemSlotFrameColor(
            card.iconFrame, Palette.metallicTint.neutral
        )
        Styles:ApplyText(card.name, 10, Palette.text)
        Styles:ApplyText(card.rank, 8, Palette.muted)
        card.name:ClearAllPoints()
        card.name:SetPoint(
            "TOPLEFT",
            card.iconFrame,
            "TOPRIGHT",
            8,
            -1
        )
        card.rank:ClearAllPoints()
        card.rank:SetPoint(
            "TOPLEFT",
            card.name,
            "BOTTOMLEFT",
            0,
            -3
        )
        card.rankBar:SetHeight(6)
        card.rankBar:ClearAllPoints()
        card.rankBar:SetPoint(
            "BOTTOMLEFT",
            card,
            "BOTTOMLEFT",
            46,
            7
        )
        card.rankBar:SetPoint(
            "BOTTOMRIGHT",
            card,
            "BOTTOMRIGHT",
            -8,
            7
        )
    end
end

local function FinishOverviewCardLayout(
    card,
    profession,
    isCurrent,
    isPrimary
)
    local reservedWidth = LayoutOverviewAbilities(
        card,
        profession,
        isCurrent,
        isPrimary
    )

    card.unlearnButton.profession =
        isPrimary and isCurrent and profession or nil
    card.unlearnButton:SetShown(isPrimary and isCurrent)

    -- Leave room for the top-right X even with no profession ability.
    local textReservedWidth = math.max(
        reservedWidth,
        isPrimary and isCurrent and 26 or 0
    )

    card.name:SetPoint(
        "RIGHT",
        card,
        "RIGHT",
        -8 - textReservedWidth,
        0
    )
    card.rank:SetPoint(
        "RIGHT",
        card,
        "RIGHT",
        -8 - textReservedWidth,
        0
    )

    card.rankBar:ClearAllPoints()
    card.rankBar:SetPoint(
        "BOTTOMLEFT",
        card,
        "BOTTOMLEFT",
        isPrimary and 62 or 46,
        isPrimary and 8 or 7
    )
    card.rankBar:SetPoint(
        "BOTTOMRIGHT",
        card,
        "BOTTOMRIGHT",
        -8 - reservedWidth,
        isPrimary and 8 or 7
    )
end

local function AcquireReagentRow(frame, index)
    local row = frame.reagentRows[index]

    if row then
        return row
    end

    row = CreateFrame("Frame", nil, frame.detailContent)
    row:SetHeight(Layout.REAGENT_ROW_HEIGHT)

    local slot = Components:CreateItemDisplayButton(row, {
        size = 36,
        metallic = true,
        count = true,
        countFontSize = 8,
    })
    slot:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.slot = slot

    local name = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    name:SetPoint("BOTTOMLEFT", slot, "RIGHT", 8, 2)
    name:SetPoint("BOTTOMRIGHT", row, "RIGHT", -4, 2)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    Styles:ApplyText(name, 9, Palette.text)
    row.name = name

    local status = row:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    status:SetPoint("TOPLEFT", slot, "RIGHT", 8, -2)
    status:SetPoint("TOPRIGHT", row, "RIGHT", -4, -2)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(false)
    Styles:ApplyText(status, 8, Palette.muted)
    row.status = status

    -- Right-hand price column, sharing the two-line reagent row layout.
    local price = row:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )
    -- Same baseline as reagent name (upper line).
    price:SetPoint("BOTTOMRIGHT", row, "RIGHT", -4, 2)
    price:SetWidth(138)
    price:SetJustifyH("RIGHT")
    price:SetWordWrap(false)
    Styles:ApplyText(price, 9, Palette.text)
    price:Hide()
    row.price = price

    local priceSource = row:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )
    -- Same baseline as availability (lower line).
    priceSource:SetPoint("TOPRIGHT", row, "RIGHT", -4, -2)
    priceSource:SetWidth(138)
    priceSource:SetJustifyH("RIGHT")
    Styles:ApplyText(priceSource, 8, Palette.muted)
    priceSource:Hide()
    row.priceSource = priceSource

    -- A subtle divider groups each price/source pair with its own reagent.
    local separator = row:CreateTexture(nil, "BACKGROUND")
    separator:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    separator:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    -- A UI unit isn't always a physical screen pixel at non-native UI
    -- scales, which made some 1-unit separators render two pixels thick.
    if separator.SetRoundLayoutToNearestPixel
        and not (InCombatLockdown and InCombatLockdown()) then
        separator:SetRoundLayoutToNearestPixel(true)
    end
    if PixelUtil and PixelUtil.SetHeight then
        PixelUtil.SetHeight(separator, 1, 1)
    else
        separator:SetHeight(1)
    end
    separator:SetColorTexture(
        Palette.muted[1], Palette.muted[2], Palette.muted[3], 0.24
    )

    frame.reagentRows[index] = row
    return row
end

local function CreateCharacterMenu(frame, header)
    local characterDropdown =
        Components:CreateCharacterDropdown(
            frame,
            {
                buttonParent = header,
                buttonWidth = header.ActionSize,
                buttonHeight = header.ActionSize,
                styleButton = false,
                metallicIcon = true,
                iconTexCoord = { 0.07, 0.93, 0.07, 0.93 },
                direction = "down",
                align = "left",
                menuParent = frame,
                menuFrameLevel = frame:GetFrameLevel() + 30,
                backgroundColor = { 0, 0, 0, 0.96 },
                borderColor = Palette.border,
                fontSize = 9,
                prepare = function()
                    local characters = GetCharactersModule()

                    if characters
                        and characters.UpdateCurrentCharacter
                    then
                        characters:UpdateCurrentCharacter()
                    end
                end,
                getEntries = function()
                    local characters = GetCharactersModule()

                    return characters
                        and characters:GetSortedCharacters()
                        or {}
                end,
                selectedKey = function()
                    return select(1, GetViewedCharacter())
                end,
                onSelect = function(key)
                    Module:SetViewedCharacter(key)
                end,
            }
        )

    local characterButton = characterDropdown.button
    header:PlaceAction(characterButton, "left")

    frame.characterButton = characterButton
    frame.characterMenu = characterDropdown.menu
    frame.characterDropdown = characterDropdown

    characterButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Characters")
        GameTooltip:Show()
    end)
    characterButton:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
end

local function CreateOverviewPage(frame)
    local page = CreateFrame("Frame", nil, frame)
    page:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        Layout.CONTENT_PADDING,
        -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap
    )
    page:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -Layout.CONTENT_PADDING,
        Layout.CONTENT_PADDING
    )
    page:Hide()
    frame.overviewPage = page

    local empty = page:CreateFontString(nil, "OVERLAY")
    empty:SetPoint("TOPLEFT", 0, 0)
    Styles:ApplyText(empty, 9, Palette.muted)
    empty:SetText("No profession data cached")
    empty:Hide()
    page.empty = empty

    local primaryLabel = page:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    Styles:ApplyText(primaryLabel, 9, Palette.gold)
    primaryLabel:SetText("Primary Professions")
    page.primaryLabel = primaryLabel

    local secondaryLabel = page:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    Styles:ApplyText(secondaryLabel, 9, Palette.muted)
    secondaryLabel:SetText("Secondary Professions")
    page.secondaryLabel = secondaryLabel

    frame.overviewCards = {}
end

local function CreateCraftingPage(frame)
    local page = CreateFrame("Frame", nil, frame)
    page:SetPoint(
        "TOPLEFT",
        frame,
        "TOPLEFT",
        Layout.CONTENT_PADDING,
        -Layout.HEADER_HEIGHT - 1 - Styles.Metrics.windowContentGap
    )
    page:SetPoint(
        "BOTTOMRIGHT",
        frame,
        "BOTTOMRIGHT",
        -Layout.CONTENT_PADDING,
        Layout.CONTENT_PADDING
    )
    page:Hide()
    frame.craftingPage = page

    local left = CreateFrame("Frame", nil, page)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(Layout.RECIPE_PANEL_WIDTH)
    left.KamiMetallicPanel = Components:ApplyMetallicPanel(left, {
        sliceSize = 12,
        backgroundColor = { 0, 0, 0, 0.28 },
    })
    frame.recipePanel = left

    local search = CreateFrame(
        "EditBox",
        nil,
        left,
        "InputBoxTemplate"
    )
    search:SetAutoFocus(false)
    search:SetHeight(24)
    local panelInset = Styles.Metrics.panelContentInset
    search:SetPoint("TOPLEFT", left, "TOPLEFT", panelInset, -panelInset)
    search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -panelInset, -panelInset)
    search:SetTextInsets(6, 6, 0, 0)
    Components:StyleInput(search, {
        metallic = true,
        backgroundColor = Palette.panelStrong,
    })
    search.Instructions = search.Instructions
        or search:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(search.Instructions, 9, Palette.muted)
    search.Instructions:SetPoint("LEFT", search, "LEFT", 7, 0)
    search.Instructions:SetText("Search recipes or reagents")
    search:SetScript("OnTextChanged", function(self)
        if self.Instructions then
            self.Instructions:SetShown(self:GetText() == "")
        end

        if not Module.revealingTrackedRecipe then
            Module.pendingTrackedRecipe = nil
            Module:RefreshRecipeList()
        end
    end)
    frame.searchBox = search

    local recipeScroll = CreateFrame("ScrollFrame", nil, left)
    recipeScroll:SetPoint(
        "TOPLEFT",
        search,
        "BOTTOMLEFT",
        0,
        -5
    )
    recipeScroll:SetPoint(
        "BOTTOMRIGHT",
        left,
        "BOTTOMRIGHT",
        -10,
        1
    )
    frame.recipeScroll = recipeScroll

    local recipeScrollBar = CreateFrame(
        "Slider",
        nil,
        left
    )
    recipeScrollBar:SetOrientation("VERTICAL")
    recipeScrollBar:SetPoint(
        "TOPRIGHT",
        recipeScroll,
        "TOPRIGHT",
        8,
        0
    )
    recipeScrollBar:SetPoint(
        "BOTTOMRIGHT",
        recipeScroll,
        "BOTTOMRIGHT",
        8,
        0
    )
    recipeScrollBar:SetMinMaxValues(0, 0)
    recipeScrollBar:SetValue(0)
    recipeScrollBar:SetValueStep(1)

    if recipeScrollBar.SetObeyStepOnDrag then
        recipeScrollBar:SetObeyStepOnDrag(false)
    end

    local _, recipeThumb = Components:StyleScrollBar(recipeScrollBar)

    if recipeThumb then
        recipeThumb:SetHeight(28)
    end

    recipeScrollBar:SetScript(
        "OnValueChanged",
        function(_, value)
            recipeScroll:SetVerticalScroll(value)
        end
    )

    recipeScroll.KamiScrollBar = recipeScrollBar
    frame.recipeScrollBar = recipeScrollBar

    local recipeContent = CreateFrame("Frame", nil, recipeScroll)
    recipeContent:SetSize(Layout.RECIPE_PANEL_WIDTH - 12, 1)
    recipeScroll:SetScrollChild(recipeContent)
    frame.recipeContent = recipeContent
    frame.recipeRows = {}
    frame.collapsedCategories = {}

    ConfigureMouseWheelScroll(
        recipeScroll,
        recipeContent,
        Layout.ROW_HEIGHT * 2
    )

    local divider = page:CreateTexture(nil, "OVERLAY")
    local panelGap = Styles.Metrics.windowContentGap
    divider:SetPoint("TOPLEFT", left, "TOPRIGHT", panelGap, 0)
    divider:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", panelGap, 0)
    divider:SetWidth(1)
    Styles:SetColor(divider, Palette.border)

    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", panelGap * 2 + 1, 0)
    right:SetPoint("BOTTOMRIGHT")
    frame.detailPanel = right

    local recipeTitle = right:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    recipeTitle:SetPoint("TOPLEFT", 0, -1)
    recipeTitle:SetPoint("RIGHT", right, "RIGHT", -2, 0)
    recipeTitle:SetJustifyH("LEFT")
    Styles:ApplyText(recipeTitle, 13, Palette.text)
    frame.recipeTitle = recipeTitle

    local recipeSubTitle = right:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    recipeSubTitle:SetPoint(
        "TOPLEFT",
        recipeTitle,
        "BOTTOMLEFT",
        0,
        -3
    )
    recipeSubTitle:SetPoint("RIGHT", right, "RIGHT", -2, 0)
    recipeSubTitle:SetJustifyH("LEFT")
    Styles:ApplyText(recipeSubTitle, 9, Palette.muted)
    frame.recipeSubTitle = recipeSubTitle

    local trackRecipe = Components:CreateCheckbox(
        right,
        {
            size = 14,
            width = 116,
            height = 14,
            label = PROFESSIONS_TRACK_RECIPE or "Track Recipe",
            labelSide = "RIGHT",
            labelGap = 5,
        }
    )
    trackRecipe:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 0, 30)
    trackRecipe:RegisterForClicks("LeftButtonUp")

    trackRecipe:SetScript("OnClick", function(self)
        local recipeID = Module.selectedRecipeID

        if not recipeID
            or not C_TradeSkillUI
            or not C_TradeSkillUI.IsRecipeTracked
            or not C_TradeSkillUI.SetRecipeTracked
        then
            return
        end

        local isRecraft = false
        local tracked = UI:SafeCall(
            C_TradeSkillUI.IsRecipeTracked,
            recipeID,
            isRecraft
        ) == true

        C_TradeSkillUI.SetRecipeTracked(
            recipeID,
            not tracked,
            isRecraft
        )

        if SOUNDKIT
            and SOUNDKIT.UI_PROFESSION_TRACK_RECIPE_CHECKBOX
            and PlaySound
        then
            PlaySound(
                SOUNDKIT.UI_PROFESSION_TRACK_RECIPE_CHECKBOX
            )
        end

        Module:RefreshRecipeDetails()
    end)

    trackRecipe:SetScript("OnEnter", function(self)
        if not self:IsShown() then
            return
        end

        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText(
            self:GetChecked()
                and (PROFESSIONS_UNTRACK_RECIPE or "Untrack Recipe")
                or (PROFESSIONS_TRACK_RECIPE or "Track Recipe")
        )
        GameTooltip:Show()
    end)

    trackRecipe:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    trackRecipe:Hide()
    frame.trackRecipe = trackRecipe

    local detailScroll = CreateFrame("ScrollFrame", nil, right)
    detailScroll:SetPoint(
        "TOPLEFT",
        recipeSubTitle,
        "BOTTOMLEFT",
        0,
        -9
    )
    detailScroll:SetPoint(
        "BOTTOMRIGHT",
        right,
        "BOTTOMRIGHT",
        0,
        48
    )
    frame.detailScroll = detailScroll

    local detailContent = CreateFrame("Frame", nil, detailScroll)
    detailContent:SetSize(
        math.max(1, detailScroll:GetWidth()),
        1
    )
    detailScroll:SetScrollChild(detailContent)
    frame.detailContent = detailContent
    frame.reagentRows = {}

    detailScroll:SetScript("OnSizeChanged", function(self, width)
        detailContent:SetWidth(math.max(1, width))
    end)

    ConfigureMouseWheelScroll(
        detailScroll,
        detailContent,
        Layout.REAGENT_ROW_HEIGHT
    )

    local outputSlot = Components:CreateItemDisplayButton(
        detailContent,
        {
            size = 44,
            metallic = true,
            count = true,
            countFontSize = 9,
        }
    )
    outputSlot:SetPoint("TOPLEFT", detailContent, "TOPLEFT", 0, 0)
    frame.outputSlot = outputSlot

    local outputName = detailContent:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormal"
    )
    outputName:SetPoint("TOPLEFT", outputSlot, "TOPRIGHT", 9, -2)
    outputName:SetPoint(
        "RIGHT",
        detailContent,
        "RIGHT",
        -4,
        0
    )
    outputName:SetJustifyH("LEFT")
    Styles:ApplyText(outputName, 11, Palette.text)
    frame.outputName = outputName

    -- Fixed columns: ROI, gold, silver and copper, right to left.
    local function CreateOutputPriceLine(offset, sourceText, sourceColor)
        local function Field(width)
            local field = detailContent:CreateFontString(
                nil, "OVERLAY", "GameFontNormalSmall"
            )
            field:SetWidth(width)
            field:SetJustifyH("RIGHT")
            field:SetWordWrap(false)
            Styles:ApplyText(field, 9, Palette.text)
            field:Hide()
            return field
        end

        local price = Field(25)
        price:SetPoint("TOPRIGHT", detailContent, "TOPRIGHT", -4, offset)
        local silver, gold, roi = Field(25), Field(38), Field(60)
        silver:SetPoint("TOPRIGHT", price, "TOPLEFT", -3, 0)
        gold:SetPoint("TOPRIGHT", silver, "TOPLEFT", -3, 0)
        roi:SetPoint("TOPRIGHT", gold, "TOPLEFT", -3, 0)

        local label = Field(44)
        label:SetPoint("TOPRIGHT", roi, "TOPLEFT", -4, 0)
        Styles:SetTextColor(label, sourceColor)
        label:SetText(sourceText)
        return label, price, { gold, silver, price, roi }
    end

    frame.outputVendorLabel, frame.outputVendorPrice,
        frame.outputVendorFields =
        CreateOutputPriceLine(-3, "Vendor:", Palette.auras.helpful)
    frame.outputAHLabel, frame.outputAHPrice, frame.outputAHFields =
        CreateOutputPriceLine(-20, "AH:", Palette.success)
    frame.outputProfitLabel, frame.outputProfitValue,
        frame.outputProfitFields =
        CreateOutputPriceLine(-37, "Profit:", Palette.gold)

    local description = detailContent:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    description:SetPoint(
        "TOPLEFT",
        outputSlot,
        "BOTTOMLEFT",
        0,
        -10
    )
    description:SetPoint(
        "RIGHT",
        detailContent,
        "RIGHT",
        -4,
        0
    )
    description:SetJustifyH("LEFT")
    description:SetJustifyV("TOP")
    description:SetWordWrap(true)
    Styles:ApplyText(description, 9, Palette.muted)
    frame.description = description

    local cooldownText = detailContent:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )
    cooldownText:SetJustifyH("LEFT")
    Styles:ApplyText(cooldownText, 9, Palette.gold)
    cooldownText:SetHeight(12)
    cooldownText:Hide()
    frame.cooldownText = cooldownText

    local requirementsText = detailContent:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    requirementsText:SetJustifyH("LEFT")
    requirementsText:SetJustifyV("TOP")
    requirementsText:SetWordWrap(true)
    Styles:ApplyText(requirementsText, 9, Palette.gold)
    requirementsText:Hide()
    frame.requirementsText = requirementsText

    local reagentsTitle = detailContent:CreateFontString(
        nil,
        "OVERLAY",
        "GameFontNormalSmall"
    )
    reagentsTitle:SetPoint(
        "TOPLEFT",
        description,
        "BOTTOMLEFT",
        0,
        -12
    )
    Styles:ApplyText(reagentsTitle, 10, Palette.gold)
    reagentsTitle:SetText("Reagents")
    frame.reagentsTitle = reagentsTitle

    -- Total is placed after the last reagent inside the same scroll area.
    local priceTotalLabel = detailContent:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )
    Styles:ApplyText(priceTotalLabel, 9, Palette.gold)
    priceTotalLabel:SetJustifyH("LEFT")
    priceTotalLabel:Hide()
    frame.priceTotalLabel = priceTotalLabel

    local priceTotalValue = detailContent:CreateFontString(
        nil, "OVERLAY", "GameFontNormalSmall"
    )
    Styles:ApplyText(priceTotalValue, 9, Palette.text)
    priceTotalValue:SetJustifyH("RIGHT")
    priceTotalValue:SetWordWrap(false)
    priceTotalValue:SetWidth(150)
    priceTotalValue:Hide()
    frame.priceTotalValue = priceTotalValue

    local craftAll = CreateFrame("Button", nil, right)
    craftAll:SetSize(64, 24)
    craftAll:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 0, 0)
    Components:StyleButton(craftAll, { metallic = true, text = "Craft All" })
    frame.craftAllButton = craftAll

    local minus = CreateFrame("Button", nil, right)
    minus:SetSize(24, 24)
    minus:SetPoint("LEFT", craftAll, "RIGHT", 6, 0)
    Components:StyleButton(minus, { metallic = true, text = "-" })
    frame.quantityMinus = minus

    local quantity = CreateFrame(
        "EditBox",
        nil,
        right,
        "InputBoxTemplate"
    )
    quantity:SetSize(42, 24)
    quantity:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    quantity:SetAutoFocus(false)
    quantity:SetJustifyH("CENTER")
    quantity:SetNumeric(true)
    Components:StyleInput(quantity, {
        metallic = true,
        backgroundColor = Palette.panelStrong,
    })
    frame.quantity = quantity

    local plus = CreateFrame("Button", nil, right)
    plus:SetSize(24, 24)
    plus:SetPoint("LEFT", quantity, "RIGHT", 4, 0)
    Components:StyleButton(plus, { metallic = true, text = "+" })
    frame.quantityPlus = plus

    local craft = CreateFrame("Button", nil, right)
    craft:SetHeight(24)
    craft:SetPoint("LEFT", plus, "RIGHT", 10, 0)
    craft:SetPoint("RIGHT", right, "RIGHT", 0, 0)
    Components:StyleButton(craft, { metallic = true, text = "Craft" })
    frame.craftButton = craft

    minus:SetScript("OnClick", function()
        Module:SetCraftQuantity(
            (tonumber(quantity:GetText()) or 1) - 1
        )
    end)
    plus:SetScript("OnClick", function()
        Module:SetCraftQuantity(
            (tonumber(quantity:GetText()) or 1) + 1
        )
    end)
    quantity:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        Module:SetCraftQuantity(tonumber(self:GetText()) or 1)
    end)

    craftAll:SetScript("OnClick", function()
        Module:CraftSelectedRecipe(Module.maxCraftable)
    end)

    craft:SetScript("OnClick", function()
        Module:CraftSelectedRecipe()
    end)
end

function Module:CreateFrame()
    if self.frame then
        return self.frame
    end

    local frame, header = Components:CreateWindow("KamiUIProfessionFrame", {
        metallic = true,
        width = Layout.FRAME_WIDTH,
        height = Layout.FRAME_HEIGHT,
        toplevel = true,
        backgroundColor = Palette.window.neutral,
        borderColor = Palette.border,
        onDragStop = function(target)
            UI:SaveFramePosition(target, GetDatabase())
        end,
        header = {
            height = Layout.HEADER_HEIGHT,
        },
    })

    CreateCharacterMenu(frame, header)

    local back = CreateFrame("Button", nil, header.LeftActions)
    header:PlaceAction(back, "left", frame.characterButton)
    Components:StyleButton(back, { metallic = true, text = "<" })
    back:Hide()
    back:SetScript("OnClick", function()
        Module.pendingTrackedRecipe = nil
        Module.forceOverview = true
        Module.cachedProfessionID = nil
        Module.selectedRecipeID = nil
        Module:RefreshFrame()
    end)
    frame.backButton = back

    local close = Components:CreateHeaderCloseButton(header, {
        metallic = true,
        onClick = function()
            Module:CloseFrame()
        end,
    })
    frame.closeButton = close
    Components:CreateHeaderCachedIndicator(header, close)

    local link = CreateFrame("Button", nil, header.RightActions)
    header:PlaceAction(link, "right", close)
    Components:StyleButton(link, { metallic = true })
    -- Two interlocking chain links, using the shared gold palette.
    local function Segment(x1, y1, x2, y2)
        local line = link:CreateLine(nil, "OVERLAY")
        line:SetThickness(1.4)
        line:SetColorTexture(Styles:GetColorChannels(Palette.gold))
        line:SetStartPoint("CENTER", link, x1, y1)
        line:SetEndPoint("CENTER", link, x2, y2)
    end
    Segment(-1, 2, 3, 6)
    Segment(3, 6, 6, 6)
    Segment(6, 6, 8, 4)
    Segment(8, 4, 8, 1)
    Segment(8, 1, 4, -3)
    Segment(1, -2, -3, -6)
    Segment(-3, -6, -6, -6)
    Segment(-6, -6, -8, -4)
    Segment(-8, -4, -8, -1)
    Segment(-8, -1, -4, 3)
    Segment(-3, -3, 3, 3)
    link:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Link profession in chat")
        GameTooltip:Show()
    end)
    link:SetScript("OnLeave", function() GameTooltip:Hide() end)
    link:SetScript("OnClick", function(self)
        local _, _, isCurrent = GetViewedCharacter()
        if isCurrent and self.professionID then
            UI:LinkProfession(self.professionID)
        end
    end)
    link:Hide()
    frame.linkButton = link

    CreateOverviewPage(frame)
    CreateCraftingPage(frame)

    frame:SetScript("OnShow", function()
        UI:CancelOutOfCombat(NATIVE_CLOSE_TASK)
        UI:ApplyFramePosition(
            frame,
            GetDatabase(),
            "position",
            0,
            20
        )
        Module:RefreshFrame()
    end)

    frame:SetScript("OnHide", function()
        if not Module.suppressBackendClose then
            Module.pendingTrackedRecipe = nil
        end
        Module:StopLocationRequirementWatch()
        Module:StopRecipeCooldownWatch()
        Module:StopRecipeListCooldownWatch()
        Module.craftBatch = nil
        Module.viewCharacterKey = nil
        Module.cachedProfessionID = nil
        Module.selectedRecipeID = nil
        Module.forceOverview = false

        if frame.characterMenu then
            frame.characterMenu:Hide()
        end
        GameTooltip:Hide()

        if Module.suppressBackendClose then
            return
        end

        Module:CloseNativeFrame()
    end)

    Components:RegisterEscapeClose(frame)

    self.frame = frame
    return frame
end

function Module:SetViewedCharacter(key)
    self.pendingTrackedRecipe = nil
    local characters = GetCharactersModule()

    if not characters then
        return
    end

    local currentKey = characters:GetCurrentCharacterKey()

    self.viewCharacterKey = key == currentKey and nil or key
    self.cachedProfessionID = nil
    self.selectedRecipeID = nil
    self.forceOverview = true

    if self.frame and self.frame.characterMenu then
        self.frame.characterMenu:Hide()
    end

    self:RefreshFrame()
end

-- Account shortcuts toggle the actual open crafting page, including
-- professions opened through the native UI or the profession overview.
function Module:IsViewingProfession(key, profession)
    local frame = self.frame
    if not key or not profession or not frame or not frame:IsShown()
        or not frame.craftingPage:IsShown() or self.forceOverview then
        return false
    end

    local viewedKey, _, isCurrent = GetViewedCharacter()
    if viewedKey ~= key then return false end

    local shown = self:GetDisplayedCachedProfession()
    if not shown and isCurrent then
        shown = GetLiveProfessionInfo()
    end
    if not shown then return false end

    -- Account groups parent and recipe-bearing child skills together.
    local shownID = shown.parentProfessionID or shown.professionID
    local targetID = profession.parentProfessionID
        or profession.professionID
    return shownID ~= nil and shownID == targetID
end

function Module:OpenProfession(profession, trackedRequest)
    if not trackedRequest then
        self.pendingTrackedRecipe = nil
    end
    if not profession then
        return
    end

    local _, _, isCurrent = GetViewedCharacter()

    if not isCurrent then
        self.cachedProfessionID = profession.professionID
        self.forceOverview = false
        self.selectedRecipeID = nil
        self:RefreshFrame()
        return
    end

    local liveInfo = GetLiveProfessionInfo()

    if liveInfo
        and (
            liveInfo.professionID == profession.professionID
            or liveInfo.parentProfessionID == profession.professionID
            or profession.parentProfessionID == liveInfo.professionID
        )
    then
        self.cachedProfessionID = nil
        self.forceOverview = false
        self.selectedRecipeID = nil
        self:RefreshFrame()
        return
    end

    if not C_TradeSkillUI
        or not C_TradeSkillUI.OpenTradeSkill
    then
        return
    end

    local tradeSkillID =
        profession.parentProfessionID
        or profession.professionID

    if tradeSkillID then
        local opened = UI:SafeCall(
            C_TradeSkillUI.OpenTradeSkill,
            tradeSkillID
        )

        if not opened
            and profession.professionID ~= tradeSkillID
        then
            UI:SafeCall(
                C_TradeSkillUI.OpenTradeSkill,
                profession.professionID
            )
        end
    end
end

local function MatchesLiveProfession(profession)
    local live, base = GetLiveProfessionInfo()
    if not live or not profession then return false end

    local id = profession.professionID
    local parent = profession.parentProfessionID
    return id == live.professionID
        or id == (base and base.professionID)
        or id == live.parentProfessionID
        or (parent ~= nil and parent == live.professionID)
end

local function FindTrackedRecipeProfession(recipeID)
    if not C_TradeSkillUI then return nil end

    -- The current character's own recipe cache is valid even while a
    -- different character or profession is displayed.
    local _, character = Module:GetCurrentCharacterData()
    local professions = character and character.professions or {}
    for _, profession in pairs(professions) do
        if profession.recipes and profession.recipes[recipeID] then
            return profession
        end
    end

    -- Native tracking can predate our cache. Prefer the recipe's skill
    -- line when the client exposes it; otherwise check learned skills.
    local info = UI:SafeCall(
        C_TradeSkillUI.GetProfessionInfoByRecipeID, recipeID)
    if type(info) == "table" and type(info.professionID) == "number"
        and info.professionID > 0 then
        return info
    end

    local live, base = GetLiveProfessionInfo()
    for _, profession in pairs(professions) do
        if UI:SafeCall(C_TradeSkillUI.IsRecipeInSkillLine,
            recipeID, profession.professionID) == true then
            return profession
        end
    end
    if live and UI:SafeCall(C_TradeSkillUI.IsRecipeInSkillLine,
        recipeID, live.professionID) == true then
        return live
    end
    if base and UI:SafeCall(C_TradeSkillUI.IsRecipeInSkillLine,
        recipeID, base.professionID) == true then
        return base
    end
end

function Module:OpenTrackedRecipe(recipeID)
    if InCombatLockdown and InCombatLockdown() then
        UI:Print("Cannot open a tracked recipe in combat.")
        return false
    end
    if type(recipeID) ~= "number" or recipeID <= 0 then
        return false
    end

    self.pendingTrackedRecipe = nil
    local profession = FindTrackedRecipeProfession(recipeID)
    if not profession then
        UI:Print("Cannot find the profession for this tracked recipe.")
        return false
    end

    local request = {
        recipeID = recipeID,
        profession = profession,
        waitingForShow = not MatchesLiveProfession(profession),
    }
    self.pendingTrackedRecipe = request
    self.viewCharacterKey = nil
    self.cachedProfessionID = nil
    self.forceOverview = false
    self.selectedRecipeID = nil
    if self.frame and self.frame.characterMenu then
        self.frame.characterMenu:Hide()
    end

    -- Only the actual tracker click may open a native profession.
    -- Subsequent list events select the requested recipe, never cast.
    if request.waitingForShow then
        self:OpenProfession(profession, request)
    else
        self:ShowFrame()
    end

    if self.pendingTrackedRecipe == request then
        C_Timer.After(5, function()
            if self.pendingTrackedRecipe == request then
                self.pendingTrackedRecipe = nil
                UI:Print(
                    "The tracked recipe is not available in the profession."
                )
            end
        end)
    end
    return true
end

function Module:RefreshOverview()
    local frame = self.frame
    if not frame then
        return
    end

    local _, character, isCurrent = GetViewedCharacter()
    local primary, secondary =
        GetCachedProfessions(character)

    frame.header:SetTitle(
        Components:FormatCharacterLabel(
            character or {},
            { showRealm = false }
        ) .. " - Professions"
    )
    frame.overviewPage.empty:SetShown(#primary + #secondary == 0)

    local cardIndex = 0
    local y = 0

    frame.overviewPage.primaryLabel:ClearAllPoints()
    frame.overviewPage.primaryLabel:SetPoint(
        "TOPLEFT",
        frame.overviewPage,
        "TOPLEFT",
        0,
        -y
    )
    frame.overviewPage.primaryLabel:SetShown(#primary > 0)

    if #primary > 0 then
        y = y + 18

        for _, profession in ipairs(primary) do
            cardIndex = cardIndex + 1
            local card = AcquireOverviewCard(frame, cardIndex)

            card.profession = profession
            StyleOverviewCard(card, true)
            card:ClearAllPoints()
            card:SetPoint(
                "TOPLEFT",
                frame.overviewPage,
                "TOPLEFT",
                0,
                -y
            )
            card:SetPoint(
                "TOPRIGHT",
                frame.overviewPage,
                "TOPRIGHT",
                0,
                -y
            )

            card.icon:SetTexture(profession.icon)
            card.name:SetText(
                profession.professionName or "Profession"
            )

            local skill = profession.skillLevel or 0
            local maximum = profession.maxSkillLevel or 0
            local modifier = profession.skillModifier or 0
            local rankText =
                string.format("%d / %d", skill, maximum)

            if modifier ~= 0 then
                rankText = rankText
                    .. string.format("  %+d", modifier)
            end

            if profession.recipesCached then
                local count = 0

                for _ in pairs(profession.recipes or {}) do
                    count = count + 1
                end

                rankText = rankText
                    .. string.format("  -  %d recipes", count)
            end

            card.rank:SetText(rankText)
            card.rankBar:SetMinMaxValues(
                0,
                math.max(1, maximum)
            )
            card.rankBar:SetValue(skill)
            FinishOverviewCardLayout(
                card,
                profession,
                isCurrent,
                true
            )
            card:Enable()
            card:Show()

            y = y + 76
        end
    end

    if #primary > 0 and #secondary > 0 then
        y = y + 10
    end

    frame.overviewPage.secondaryLabel:ClearAllPoints()
    frame.overviewPage.secondaryLabel:SetPoint(
        "TOPLEFT",
        frame.overviewPage,
        "TOPLEFT",
        0,
        -y
    )
    frame.overviewPage.secondaryLabel:SetShown(
        #secondary > 0
    )

    if #secondary > 0 then
        y = y + 18

        for _, profession in ipairs(secondary) do
            cardIndex = cardIndex + 1
            local card = AcquireOverviewCard(frame, cardIndex)

            card.profession = profession
            StyleOverviewCard(card, false)
            card:ClearAllPoints()
            card:SetPoint(
                "TOPLEFT",
                frame.overviewPage,
                "TOPLEFT",
                0,
                -y
            )
            card:SetPoint(
                "TOPRIGHT",
                frame.overviewPage,
                "TOPRIGHT",
                0,
                -y
            )

            card.icon:SetTexture(profession.icon)
            card.name:SetText(
                profession.professionName or "Profession"
            )

            local skill = profession.skillLevel or 0
            local maximum = profession.maxSkillLevel or 0
            local modifier = profession.skillModifier or 0
            local rankText =
                string.format("%d / %d", skill, maximum)

            if modifier ~= 0 then
                rankText = rankText
                    .. string.format("  %+d", modifier)
            end

            if profession.recipesCached then
                local count = 0

                for _ in pairs(profession.recipes or {}) do
                    count = count + 1
                end

                rankText = rankText
                    .. string.format("  -  %d recipes", count)
            end

            card.rank:SetText(rankText)
            card.rankBar:SetMinMaxValues(
                0,
                math.max(1, maximum)
            )
            card.rankBar:SetValue(skill)
            FinishOverviewCardLayout(
                card,
                profession,
                isCurrent,
                false
            )
            card:Enable()
            card:Show()

            y = y + 52
        end
    end

    for index = cardIndex + 1, #frame.overviewCards do
        frame.overviewCards[index]:Hide()
    end
end

-- Only recipe ingredient IDs need to be stored. Resolve item names from
-- the client's item cache so searches work in any client language without
-- maintaining a separate ingredient database.
local requestedReagentInfo = {}

local function GetReagentSearchName(itemID)
    if not itemID then return nil end

    local name
    if C_Item and C_Item.GetItemNameByID then
        name = UI:SafeCall(C_Item.GetItemNameByID, itemID)
    end
    if not name and GetItemInfo then
        name = GetItemInfo(itemID)
    end

    if not name and C_Item and C_Item.RequestLoadItemDataByID
        and not requestedReagentInfo[itemID] then
        requestedReagentInfo[itemID] = true
        UI:SafeCall(C_Item.RequestLoadItemDataByID, itemID)
    end

    return name
end

local function SearchNameMatches(name, search)
    if type(name) ~= "string" then return false end

    local lowerName = string.lower(name)
    if string.find(lowerName, search, 1, true) then
        return true
    end

    -- Also accept searches like "Mage Royal" for "Mageroyal".
    local compactSearch = string.gsub(search, "%s+", "")
    return compactSearch ~= "" and compactSearch ~= search
        and string.find(
            string.gsub(lowerName, "%s+", ""),
            compactSearch, 1, true
        ) ~= nil
end

local function RecipeMatchesSearch(recipeID, name, reagentIDs, search, live)
    if search == "" then return true end

    if SearchNameMatches(name, search) then
        return true
    end

    if not reagentIDs and live and Module.GetRecipeReagentIDs then
        reagentIDs = Module:GetRecipeReagentIDs(recipeID)
    end

    for _, itemID in ipairs(reagentIDs or {}) do
        local reagentName = GetReagentSearchName(itemID)
        if SearchNameMatches(reagentName, search) then
            return true
        end
    end

    return false
end

-- Use the same normalized learned recipe IDs as the visible list.
local function GetListRecipeInfo(recipeID)
    local info = UI:SafeCall(C_TradeSkillUI.GetRecipeInfo, recipeID)
    if info and Professions and Professions.GetFirstRecipe then
        info = Professions.GetFirstRecipe(info)
    end
    return info
end

function Module:ResolveTrackedRecipe(ids)
    local request = self.pendingTrackedRecipe
    if not request or request.waitingForShow
        or not MatchesLiveProfession(request.profession)
        or (InCombatLockdown and InCombatLockdown()) then
        return nil
    end

    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent or self:GetDisplayedCachedProfession() then
        return nil
    end

    -- The backend may still expose the previous or an incomplete list.
    -- Consume the request only when its exact learned row is available.
    for _, id in ipairs(ids) do
        local info = GetListRecipeInfo(id)
        if info and info.learned
            and (info.recipeID or id) == request.recipeID then
            local frame = self.frame
            self.pendingTrackedRecipe = nil
            self.selectedRecipeID = request.recipeID
            frame.collapsedCategories[info.categoryID or 0] = nil
            local search = string.lower(frame.searchBox:GetText() or "")
            if not RecipeMatchesSearch(
                request.recipeID, info.name, nil, search, true
            ) then
                self.revealingTrackedRecipe = true
                frame.searchBox:SetText("")
                self.revealingTrackedRecipe = nil
            end
            return request.recipeID
        end
    end
end

local function BuildLiveRecipeEntries(frame)
    local entries = {}
    local ids = C_TradeSkillUI
        and C_TradeSkillUI.GetAllRecipeIDs
        and UI:SafeCall(C_TradeSkillUI.GetAllRecipeIDs)
        or {}
    local categories = {}
    local seenRecipes = {}

    if type(ids) ~= "table" then
        return entries
    end

    local revealRecipeID = Module:ResolveTrackedRecipe(ids)
    local search = string.lower(frame.searchBox:GetText() or "")

    for _, recipeID in ipairs(ids) do
        local info = GetListRecipeInfo(recipeID)
        local resolvedID = info and info.recipeID or recipeID

        if info
            and info.learned
            and not seenRecipes[resolvedID]
        then
            local name = info.name or ("Recipe " .. resolvedID)
            local matches = RecipeMatchesSearch(
                resolvedID, name, nil, search, true
            )

            if matches then
                seenRecipes[resolvedID] = true
                local categoryID = info.categoryID or 0
                local category = categories[categoryID]

                if not category then
                    local categoryInfo =
                        C_TradeSkillUI.GetCategoryInfo
                        and UI:SafeCall(
                            C_TradeSkillUI.GetCategoryInfo,
                            categoryID
                        )
                        or nil

                    category = {
                        id = categoryID,
                        name = categoryInfo
                            and categoryInfo.name
                            or "Recipes",
                        recipes = {},
                    }
                    categories[categoryID] = category
                end

                category.recipes[#category.recipes + 1] = {
                    recipeID = resolvedID,
                    info = info,
                }
            end
        end
    end

    local orderedCategories = {}

    for _, category in pairs(categories) do
        -- Sort recipes within each category by skill tier, hardest first.
        -- maxTrivialLevel is the profession skill at which the recipe
        -- becomes grey, so it preserves the order even when all recipes
        -- currently share the same color. The relative difficulty
        -- distinguishes recipes with an identical trivial threshold.
        table.sort(category.recipes, function(left, right)
            local leftInfo, rightInfo = left.info, right.info
            local leftLevel = leftInfo.maxTrivialLevel
            local rightLevel = rightInfo.maxTrivialLevel
            leftLevel = type(leftLevel) == "number"
                and UI:CanAccessValue(leftLevel) and leftLevel or -1
            rightLevel = type(rightLevel) == "number"
                and UI:CanAccessValue(rightLevel) and rightLevel or -1
            if leftLevel ~= rightLevel then
                return leftLevel > rightLevel
            end

            local leftDifficulty = leftInfo.relativeDifficulty
            local rightDifficulty = rightInfo.relativeDifficulty
            leftDifficulty = type(leftDifficulty) == "number"
                and UI:CanAccessValue(leftDifficulty)
                and leftDifficulty or 99
            rightDifficulty = type(rightDifficulty) == "number"
                and UI:CanAccessValue(rightDifficulty)
                and rightDifficulty or 99
            if leftDifficulty ~= rightDifficulty then
                return leftDifficulty < rightDifficulty
            end

            local leftName = leftInfo.name or ""
            local rightName = rightInfo.name or ""
            if leftName ~= rightName then
                return leftName < rightName
            end
            return left.recipeID < right.recipeID
        end)
        orderedCategories[#orderedCategories + 1] = category
    end

    table.sort(orderedCategories, function(left, right)
        return (left.name or "") < (right.name or "")
    end)

    for _, category in ipairs(orderedCategories) do
        entries[#entries + 1] = {
            kind = "category",
            categoryID = category.id,
            name = category.name,
        }

        if not frame.collapsedCategories[category.id] then
            for _, recipe in ipairs(category.recipes) do
                entries[#entries + 1] = {
                    kind = "recipe",
                    recipeID = recipe.recipeID,
                    info = recipe.info,
                }
            end
        end
    end

    return entries, revealRecipeID
end

local function BuildCachedRecipeEntries(profession, searchText)
    local entries = {
        {
            kind = "category",
            categoryID = "cached",
            name = "Cached recipes",
        },
    }
    local search = string.lower(searchText or "")

    for _, recipe in ipairs(GetCachedRecipes(profession)) do
        if RecipeMatchesSearch(
            recipe.recipeID, recipe.name, recipe.reagents, search, false
        ) then
            entries[#entries + 1] = {
                kind = "recipe",
                recipeID = recipe.recipeID,
                cached = recipe,
            }
        end
    end

    return entries
end

function Module:GetDisplayedCachedProfession()
    local _, character = GetViewedCharacter()

    if not character or not self.cachedProfessionID then
        return nil
    end

    return character.professions
        and character.professions[self.cachedProfessionID]
        or nil
end

function Module:RefreshRecipeListCooldowns()
    local frame = self.frame
    if not frame or not frame:IsShown()
        or not frame.craftingPage:IsShown() then return false end
    local key, _, current = GetViewedCharacter()
    local live = current and not self:GetDisplayedCachedProfession()
    local active = false
    for _, row in ipairs(frame.recipeRows) do
        if row:IsShown() and row.recipeID then
            local remaining, _, duration = UI.ProfessionCooldowns:GetRecipeStatus(
                key, row.recipeID, row.text:GetText(), live)
            local anchor = row.craftable:IsShown() and row.craftable or row
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
            if remaining and remaining > 0 then
                active = true
                row.cooldown:ClearAllPoints()
                row.cooldown:SetPoint("RIGHT", anchor,
                    anchor == row and "RIGHT" or "LEFT",
                    -6, 0)
                row.cooldown:SetText(FormatCraftDuration(remaining))
                Styles:SetTextColor(row.cooldown,
                    Palette:GetCooldownColor(remaining, duration))
                row.cooldown:Show()
                row.text:SetPoint("RIGHT", row.cooldown, "LEFT", -4, 0)
            else
                row.cooldown:Hide()
                row.text:SetPoint("RIGHT", anchor,
                    anchor == row and "RIGHT" or "LEFT",
                    anchor == row and -6 or -4, 0)
            end
        end
    end
    return active
end

function Module:StopRecipeListCooldownWatch()
    if self.recipeListCooldownTicker then
        self.recipeListCooldownTicker:Cancel()
        self.recipeListCooldownTicker = nil
    end
end

function Module:RefreshRecipeList()
    local frame = self.frame

    if not frame or not frame.craftingPage:IsShown() then
        return
    end

    local _, _, isCurrent = GetViewedCharacter()
    local liveInfo = isCurrent and GetLiveProfessionInfo() or nil
    local cachedProfession = self:GetDisplayedCachedProfession()
    local entries, revealRecipeID

    if liveInfo and not cachedProfession then
        entries, revealRecipeID = BuildLiveRecipeEntries(frame)
    else
        entries = BuildCachedRecipeEntries(
            cachedProfession,
            frame.searchBox:GetText()
        )
    end

    local rowIndex = 0
    local y = 0
    local selectedVisible = false
    local firstRecipeID
    local revealOffset

    for _, entry in ipairs(entries) do
        rowIndex = rowIndex + 1
        local row = AcquireRecipeRow(frame, rowIndex)

        row.categoryID = nil
        row.recipeID = nil
        row.cachedRecipe = nil
        row.cooldown:Hide()
        row:ClearAllPoints()
        row:SetPoint(
            "TOPLEFT",
            frame.recipeContent,
            "TOPLEFT",
            0,
            -y
        )
        row:SetPoint(
            "TOPRIGHT",
            frame.recipeContent,
            "TOPRIGHT",
            0,
            -y
        )

        if entry.kind == "category" then
            row.categoryID = entry.categoryID
            row.icon:Hide()
            row.craftable:Hide()
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row, "LEFT", 7, 0)
            row.text:SetPoint("RIGHT", row, "RIGHT", -6, 0)

            local collapsed =
                frame.collapsedCategories[entry.categoryID] == true
            row.text:SetText(entry.name or "Recipes")
            Styles:ApplyText(row.text, 9, Palette.gold)
            Components:SetHeaderExpandIcon(row, row.text, not collapsed, 7)
            Styles:SetColor(
                row.background,
                Palette.white,
                Styles.State.sectionAlpha
            )

            for _, edge in ipairs(row.selectionBorder or {}) do
                edge:Hide()
            end
        else
            Components:HideHeaderExpandIcon(row)
            row.recipeID = entry.recipeID
            row.cachedRecipe = entry.cached
            row.icon:Show()
            row.text:ClearAllPoints()
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)

            local info = entry.info
            local craftable = info
                and GetRecipeCraftableCount(entry.recipeID, info) or 0
            if craftable > 0 then
                row.craftable:SetText(string.format("[%d]", craftable))
                row.craftable:Show()
                row.text:SetPoint(
                    "RIGHT", row.craftable, "LEFT", -4, 0)
            else
                -- Hide zero counts and counts for cached/offline recipes.
                row.craftable:Hide()
                row.text:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            end

            local name = info
                and info.name
                or entry.cached
                and entry.cached.name
                or ("Recipe " .. tostring(entry.recipeID))
            local icon = info
                and info.icon
                or entry.cached
                and entry.cached.icon

            row.icon:SetTexture(icon)
            row.text:SetText(name)
            Styles:ApplyText(row.text, 9, Palette.text)

            local color = GetDifficultyColor(
                info and info.relativeDifficulty
            )
            local selected =
                Module.selectedRecipeID == entry.recipeID

            Styles:SetColor(
                row.background,
                color,
                0.24
            )

            for _, edge in ipairs(row.selectionBorder or {}) do
                edge:SetShown(selected)
            end

            if selected then
                selectedVisible = true
                if revealRecipeID == entry.recipeID then
                    revealOffset = y
                end
            end

            firstRecipeID = firstRecipeID or entry.recipeID
        end

        row:Show()
        y = y + Layout.ROW_HEIGHT
    end

    for index = rowIndex + 1, #frame.recipeRows do
        frame.recipeRows[index]:Hide()
    end

    self:StopRecipeListCooldownWatch()
    if self:RefreshRecipeListCooldowns() then
        self.recipeListCooldownTicker = C_Timer.NewTicker(1, function()
            if not self:RefreshRecipeListCooldowns() then
                self:StopRecipeListCooldownWatch()
            end
        end)
    end

    frame.recipeContent:SetWidth(
        math.max(1, frame.recipeScroll:GetWidth())
    )
    SetScrollHeight(frame.recipeScroll, frame.recipeContent, y)

    if revealOffset then
        local scroll = frame.recipeScroll
        local height = scroll:GetHeight()
        local value = scroll:GetVerticalScroll()
        if revealOffset < value then
            value = revealOffset
        elseif revealOffset + Layout.ROW_HEIGHT > value + height then
            value = revealOffset + Layout.ROW_HEIGHT - height
        end
        value = math.max(0, math.min(value, math.max(0, y - height)))
        scroll:SetVerticalScroll(value)
        if scroll.KamiScrollBar then
            scroll.KamiScrollBar:SetValue(value)
        end
    end

    if not Module.selectedRecipeID or not selectedVisible then
        Module.selectedRecipeID = firstRecipeID
    end
end

-- Blizzard exposes the remaining repetitions, excluding the active
-- craft. Read its queue rather than counting bag items or spell casts.
function Module:SyncCraftQuantity()
    local batch = self.craftBatch
    if not batch or batch.recipeID ~= self.selectedRecipeID
        or not C_TradeSkillUI or not C_TradeSkillUI.GetRemainingRecasts then
        return false
    end

    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent then return false end

    local remaining = UI:SafeCall(C_TradeSkillUI.GetRemainingRecasts)
    if not UI:CanAccessValue(remaining) or type(remaining) ~= "number"
        or remaining < 0 then return false end

    -- Never display more than originally requested, even if another
    -- source changes the native recast queue.
    self:SetCraftQuantity(math.min(batch.quantity, remaining + 1))
    return true
end

function Module:FinishCraftBatch()
    local batch = self.craftBatch
    self.craftBatch = nil
    if not batch or batch.recipeID ~= self.selectedRecipeID then return end

    local _, _, isCurrent = GetViewedCharacter()
    if isCurrent then
        -- Like Blizzard, return to one ready-to-craft operation.
        self:SetCraftQuantity(1)
    end
end

function Module:SetCraftQuantity(value)
    local frame = self.frame

    if not frame then
        return
    end

    local maximum = math.max(1, self.maxCraftable or 1)
    value = math.floor(tonumber(value) or 1)
    value = math.max(1, math.min(maximum, value))

    self.craftQuantity = value
    frame.quantity:SetText(tostring(value))
end

local function ClearReagentRows(frame)
    for _, row in ipairs(frame.reagentRows) do
        row:Hide()
    end
end

function Module:StopRecipeCooldownWatch()
    if self.recipeCooldownTicker then
        self.recipeCooldownTicker:Cancel()
        self.recipeCooldownTicker = nil
    end
end

local function SelectedCooldown(recipeID, name)
    local key, _, current = GetViewedCharacter()
    return UI.ProfessionCooldowns:GetRecipeStatus(key, recipeID, name,
        current and not Module:GetDisplayedCachedProfession())
end

function Module:WatchRecipeCooldown(recipeID, name)
    local frame = self.frame
    local function Update()
        local remaining, tracked, duration = SelectedCooldown(recipeID, name)
        if not tracked then return false end
        local status = remaining == nil and "Unknown"
            or remaining == 0 and "Ready"
            or FormatCraftDuration(remaining)
        local color = Palette:GetCooldownColor(remaining, duration)
        frame.cooldownText:SetText(string.format(
            "Cooldown: |cff%02x%02x%02x%s|r",
            math.floor(color[1] * 255 + 0.5),
            math.floor(color[2] * 255 + 0.5),
            math.floor(color[3] * 255 + 0.5), status))
        frame.cooldownText:Show()
        return true, remaining
    end
    local tracked, previous = Update()
    if not tracked then return previous end
    self.recipeCooldownTicker = C_Timer.NewTicker(1, function()
        if not frame:IsShown() or not frame.craftingPage:IsShown()
            or self.selectedRecipeID ~= recipeID then
            self:StopRecipeCooldownWatch()
            return
        end
        local _, remaining = Update()
        if (previous and previous > 0) ~= (remaining and remaining > 0) then
            self:RefreshRecipeDetails()
        else
            previous = remaining
        end
    end)
    return previous
end

function Module:RefreshRecipeDetails()
    self:StopRecipeCooldownWatch()
    local frame = self.frame

    if not frame or not frame.craftingPage:IsShown() then
        self:StopLocationRequirementWatch()
        return
    end

    local recipeID = self.selectedRecipeID
    local _, _, isCurrent = GetViewedCharacter()
    local cachedProfession = self:GetDisplayedCachedProfession()
    local readOnly = cachedProfession ~= nil or not isCurrent
    local cached = cachedProfession and cachedProfession.recipes
        and cachedProfession.recipes[recipeID] or nil

    ClearReagentRows(frame)
    frame.priceTotalLabel:Hide()
    frame.priceTotalValue:Hide()
    frame.outputSlot:Hide()
    frame.outputName:SetText("")
    frame.outputVendorLabel:Hide()
    frame.outputVendorPrice:Hide()
    frame.outputAHLabel:Hide()
    frame.outputAHPrice:Hide()
    frame.outputProfitLabel:Hide()
    frame.outputProfitValue:Hide()
    for _, fields in ipairs({ frame.outputVendorFields,
        frame.outputAHFields, frame.outputProfitFields }) do
        for _, field in ipairs(fields) do field:Hide() end
    end
    frame.description:SetText("")
    frame.cooldownText:Hide()
    frame.cooldownText:SetText("")
    frame.requirementsText:Hide()
    frame.requirementsText:SetText("")
    frame.reagentsTitle:Hide()
    frame.recipeSubTitle:SetText("")

    if frame.trackRecipe then
        Components:SetToggleState(
            frame.trackRecipe,
            false,
            true
        )
        frame.trackRecipe:Hide()
    end

    frame.craftAllButton:Show()
    frame.quantityMinus:Show()
    frame.quantity:Show()
    frame.quantityPlus:Show()

    frame.craftButton:ClearAllPoints()
    frame.craftButton:SetPoint(
        "LEFT",
        frame.quantityPlus,
        "RIGHT",
        10,
        0
    )
    frame.craftButton:SetPoint(
        "RIGHT",
        frame.detailPanel,
        "RIGHT",
        0,
        0
    )

    frame.quantityMinus:Disable()
    frame.quantityPlus:Disable()
    frame.quantity:Disable()
    frame.craftAllButton:Disable()
    frame.craftButton:Disable()
    Components:SetButtonText(frame.craftButton, "Craft")
    self.maxCraftable = 0
    self.craftingReagents = nil

    if not recipeID then
        self:StopLocationRequirementWatch()
        frame.recipeTitle:SetText("Select a recipe")
        SetScrollHeight(
            frame.detailScroll,
            frame.detailContent,
            frame.detailScroll:GetHeight()
        )
        return
    end

    -- Offline recipe metadata is addressed by spell ID, not by opening
    -- the alt's profession. Do not use current-player crafting state.
    if readOnly then
        self:StopLocationRequirementWatch()
    end

    local info = C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo
        and UI:SafeCall(C_TradeSkillUI.GetRecipeInfo, recipeID)
        or nil

    if not UI:CanAccessValue(info) or type(info) ~= "table" then
        if not readOnly then
            self:StopLocationRequirementWatch()
            frame.recipeTitle:SetText("Recipe " .. tostring(recipeID))
            return
        end
        info = {}
    end

    local recipeName = (readOnly and cached and cached.name)
        or info.name or ("Recipe " .. tostring(recipeID))
    frame.recipeTitle:SetText(recipeName)

    if not readOnly and frame.trackRecipe
        and C_TradeSkillUI.IsRecipeTracked
        and C_TradeSkillUI.SetRecipeTracked
    then
        local isRecraft = false
        local tracked = UI:SafeCall(
            C_TradeSkillUI.IsRecipeTracked,
            recipeID,
            isRecraft
        ) == true

        Components:SetToggleState(
            frame.trackRecipe,
            tracked,
            true
        )
        frame.trackRecipe:Show()
    end

    if not readOnly then
        self.maxCraftable = GetRecipeCraftableCount(recipeID, info)
    end

    local durationText = ""
    if self.maxCraftable > 0 then
        local secondsPerCraft = GetRecipeCraftDuration(recipeID)
        if secondsPerCraft then
            durationText = string.format(
                "  (%s)",
                FormatCraftDuration(secondsPerCraft * self.maxCraftable)
            )
        end
    end

    if readOnly then
        frame.recipeSubTitle:SetText("Cached recipe - read only")
        Components:SetButtonText(frame.craftButton, "Read only")
    else
        frame.recipeSubTitle:SetText(
            string.format(
                "Craftable: %d%s%s",
                self.maxCraftable,
                durationText,
                info.disabledReason
                    and ("  -  " .. info.disabledReason)
                    or ""
            )
        )
    end

    local cooldown = self:WatchRecipeCooldown(recipeID, recipeName)

    local schematic = C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic
        and UI:SafeCall(
            C_TradeSkillUI.GetRecipeSchematic,
            recipeID,
            false
        )
        or nil
    if not UI:CanAccessValue(schematic)
        or type(schematic) ~= "table" then
        schematic = nil
    end

    local reagentSlots = schematic and schematic.reagentSlotSchematics
    if not UI:CanAccessValue(reagentSlots)
        or type(reagentSlots) ~= "table" then
        reagentSlots = nil
    end
    local missingSchematic = readOnly and (not reagentSlots
        or (#reagentSlots == 0 and cached and cached.reagents
            and #cached.reagents > 0))
    local craftingReagents = BuildDefaultCraftingReagents(
        reagentSlots and schematic or nil
    )
    if not readOnly then
        self.craftingReagents = craftingReagents
    end

    -- Fall back only to existing cached ingredient IDs. Quantities are
    -- deliberately unknown, so never calculate costs from these rows.
    if missingSchematic then
        reagentSlots = {}
        for _, itemID in ipairs(cached and cached.reagents or {}) do
            reagentSlots[#reagentSlots + 1] = {
                reagents = { { itemID = itemID } },
            }
        end
        frame.recipeSubTitle:SetText("Cached recipe - incomplete details")
    end

    local output = C_TradeSkillUI and C_TradeSkillUI.GetRecipeOutputItemData
        and UI:SafeCall(
            C_TradeSkillUI.GetRecipeOutputItemData,
            recipeID,
            craftingReagents
        )
        or nil
    if not UI:CanAccessValue(output) or type(output) ~= "table" then
        output = nil
    end
    local outputItemID = output and output.itemID
        or schematic and schematic.outputItemID
        or nil

    local outputData = GetItemDisplayData(
        outputItemID,
        output and output.hyperlink,
        output and output.icon
            or schematic and schematic.icon
            or info.icon or (cached and cached.icon)
    )
    local outputName = outputData.itemID
        and outputData.name
        or schematic and schematic.name
        or recipeName
        or outputData.name
    local quantityText = ""

    if schematic then
        local minQuantity = schematic.quantityMin or 1
        local maxQuantity = schematic.quantityMax or minQuantity

        if maxQuantity > 1 or minQuantity > 1 then
            quantityText = minQuantity == maxQuantity
                and tostring(minQuantity)
                or string.format("%d-%d", minQuantity, maxQuantity)
        end
    end

    frame.recipeTitle:SetText(outputName or "Recipe")

    Components:SetItemSlotData(frame.outputSlot, {
        itemID = outputData.itemID,
        icon = outputData.icon,
        link = outputData.link,
        quality = outputData.quality,
        countText = quantityText,
        tooltip = function(tooltip)
            if readOnly and outputData.itemID
                and SetRecipeReagentTooltip(
                    tooltip, nil, nil, outputData.itemID
                ) then
                return true
            end
            return SetRecipeResultTooltip(tooltip, recipeID)
        end,
    })
    frame.outputSlot:Show()
    frame.outputName:SetText("")

    local auctions, itemDB = GetCraftPriceProviders()
    local vendorPrice = GetCraftOutputVendorPrice(outputData, itemDB)
    local ahPrice, ahAge = GetCraftOutputAHPrice(outputData, auctions)

    -- Compare proceeds from the whole craft with materials / craft. Most
    -- recipes make one item; some produce a fixed batch instead.
    local outputCount = schematic and schematic.quantityMin or 1
    local maxOutputCount = schematic and schematic.quantityMax or outputCount
    local knownOutput = not readOnly
        or (schematic and type(schematic.quantityMin) == "number"
            and schematic.quantityMin >= 1)
    local fixedOutput = knownOutput and type(outputCount) == "number"
        and type(maxOutputCount) == "number"
        and outputCount >= 1 and outputCount == maxOutputCount
    local vendorValue = knownOutput and vendorPrice
        and vendorPrice * outputCount
    local ahValue = knownOutput and ahPrice and ahPrice * outputCount

    if vendorValue then
        SetOutputMoney(frame.outputVendorFields, vendorValue, Palette.text)
        frame.outputVendorLabel:Show()
        frame.outputVendorPrice:Show()
    end

    if ahValue then
        SetOutputMoney(frame.outputAHFields, ahValue, Palette.text)
        if UI:CanAccessValue(ahAge)
            and type(ahAge) == "number" then
            Styles:SetTextColor(
                frame.outputAHLabel,
                ahAge == 0 and Palette.success
                    or ahAge == 1 and Palette.gold
                    or Palette.difficulty.veryHard
            )
        else
            Styles:SetTextColor(frame.outputAHLabel, Palette.muted)
        end
        -- Without vendor value, occupy the upper line.
        local offset = vendorValue and -20 or -3
        -- The label is anchored to the fixed-width price field and
        -- follows it automatically when the AH line moves up.
        frame.outputAHPrice:ClearAllPoints()
        frame.outputAHPrice:SetPoint(
            "TOPRIGHT", frame.detailContent, "TOPRIGHT", -4, offset
        )
        frame.outputAHLabel:Show()
        frame.outputAHPrice:Show()
    end

    local description = C_TradeSkillUI and C_TradeSkillUI.GetRecipeDescription
        and UI:SafeCall(
            C_TradeSkillUI.GetRecipeDescription,
            recipeID,
            craftingReagents
        )
        or nil

    if not UI:CanAccessValue(description)
        or type(description) ~= "string" then
        description = nil
    end
    if readOnly and (not description or description == "")
        and C_Spell and C_Spell.GetSpellDescription then
        local spellText = UI:SafeCall(C_Spell.GetSpellDescription, recipeID)
        if UI:CanAccessValue(spellText)
            and type(spellText) == "string" then
            description = spellText
        end
    end
    if readOnly and missingSchematic then
        description = (description and description ~= ""
            and (description .. "\n\n") or "")
            .. "Material quantities unavailable."
    end

    frame.description:SetText(description or "")
    frame.description:SetHeight(
        math.max(1, frame.description:GetStringHeight() or 0)
    )

    local requirements = C_TradeSkillUI and C_TradeSkillUI.GetRecipeRequirements
        and UI:SafeCall(
            C_TradeSkillUI.GetRecipeRequirements,
            recipeID
        )
        or {}
    if not UI:CanAccessValue(requirements)
        or type(requirements) ~= "table" then
        requirements = {}
    end

    local requirementsMet = true
    local requirementsText
    if readOnly then
        local names = {}
        for _, requirement in ipairs(requirements) do
            local name = requirement.name
            if UI:CanAccessValue(name) and type(name) == "string"
                and name ~= "" then
                names[#names + 1] = name
            end
        end
        requirementsText = #names > 0
            and ("Requires: " .. table.concat(names, ", ")) or ""
    else
        for _, requirement in ipairs(requirements) do
            if requirement.met == false then
                requirementsMet = false
                break
            end
        end
        self:WatchLocationRequirements(recipeID, requirements)
        requirementsText = FormatRecipeRequirements(requirements)
    end
    local hasRequirements = requirementsText ~= ""
    local detailAnchor = frame.description
    local hasCooldown = frame.cooldownText:IsShown()
    if hasCooldown then
        frame.cooldownText:ClearAllPoints()
        frame.cooldownText:SetPoint("TOPLEFT", detailAnchor,
            "BOTTOMLEFT", 0, -12)
        frame.cooldownText:SetPoint("TOPRIGHT", detailAnchor,
            "BOTTOMRIGHT", 0, -12)
        detailAnchor = frame.cooldownText
    end

    if hasRequirements then
        frame.requirementsText:ClearAllPoints()
        frame.requirementsText:SetPoint(
            "TOPLEFT",
            detailAnchor,
            "BOTTOMLEFT",
            0,
            -12
        )
        frame.requirementsText:SetPoint(
            "TOPRIGHT",
            detailAnchor,
            "BOTTOMRIGHT",
            0,
            -12
        )
        frame.requirementsText:SetText(requirementsText)
        frame.requirementsText:SetHeight(
            math.max(
                12,
                frame.requirementsText:GetStringHeight() or 0
            )
        )
        frame.requirementsText:Show()
    end

    frame.reagentsTitle:ClearAllPoints()
    frame.reagentsTitle:SetPoint(
        "TOPLEFT",
        hasRequirements and frame.requirementsText
            or detailAnchor,
        "BOTTOMLEFT",
        0,
        -12
    )
    frame.reagentsTitle:Show()

    local reagentIndex = 0
    local y = 44 + 10
    y = y + math.max(
        18,
        frame.description:GetStringHeight() or 0
    )

    if hasCooldown then y = y + 24 end
    if hasRequirements then
        y = y
            + 12
            + math.max(
                12,
                frame.requirementsText:GetStringHeight() or 0
            )
    end

    y = y + 22

    local hasUnsupportedSelection = false
    local showPrices = auctions ~= nil or itemDB ~= nil
    local totalMaterialCost, pricedCount, missingPrices = 0, 0, 0

    for _, slot in ipairs(
        reagentSlots or {}
    ) do
        if not slot.hiddenInCraftingForm then
            reagentIndex = reagentIndex + 1
            local row = AcquireReagentRow(frame, reagentIndex)
            local reagent = slot.reagents and slot.reagents[1]
            local itemID = reagent and reagent.itemID
            local item = GetItemDisplayData(itemID)
            local required = slot.quantityRequired or 0
            local owned = not readOnly and itemID
                and GetItemCount(itemID) or 0
            local sufficient = required == 0 or owned >= required
            local countColor = readOnly and Palette.text
                or sufficient and Palette.success
                or Palette.difficulty.veryHard
            local countText
            if readOnly then
                countText = missingSchematic and "?"
                    or tostring(required)
            else
                countText = required > 0
                    and string.format("%d/%d", owned, required)
                    or tostring(owned)
            end

            row:ClearAllPoints()
            row:SetPoint(
                "TOPLEFT",
                frame.detailContent,
                "TOPLEFT",
                0,
                -y
            )
            row:SetPoint(
                "TOPRIGHT",
                frame.detailContent,
                "TOPRIGHT",
                0,
                -y
            )

            Components:SetItemSlotData(row.slot, {
                itemID = itemID,
                icon = item.icon,
                link = item.link,
                quality = item.quality,
                countText = countText,
                countColor = countColor,
                tooltip = function(tooltip)
                    return SetRecipeReagentTooltip(
                        tooltip,
                        not readOnly and recipeID or nil,
                        slot.dataSlotIndex,
                        itemID
                    )
                end,
            })

            local slotText = slot.slotInfo
                and slot.slotInfo.slotText
            local optional = slot.required == false

            row.name:SetText(
                itemID
                    and item.name
                    or slotText
                    or "Reagent"
            )

            -- Restore full-width names when neither pricing addon is ready.
            local hasRowPrice = showPrices and not optional
                and required > 0
            local rightInset = hasRowPrice and 146 or 4
            row.name:ClearAllPoints()
            row.name:SetPoint("BOTTOMLEFT", row.slot, "RIGHT", 8, 2)
            row.name:SetPoint("BOTTOMRIGHT", row, "RIGHT", -rightInset, 2)
            row.status:ClearAllPoints()
            row.status:SetPoint("TOPLEFT", row.slot, "RIGHT", 8, -2)
            row.status:SetPoint("TOPRIGHT", row, "RIGHT", -rightInset, -2)

            row.price:Hide()
            row.priceSource:Hide()
            if hasRowPrice then
                -- Alternative reagents are not supported by our crafting form,
                -- so a first-choice price would misrepresent the real cost.
                local hasAlternatives = slot.reagents
                    and #slot.reagents > 1
                local unitPrice, source, age
                if not hasAlternatives then
                    unitPrice, source, age =
                        GetCraftReagentPrice(itemID, auctions, itemDB)
                end

                if unitPrice then
                    local cost = unitPrice * required
                    totalMaterialCost = totalMaterialCost + cost
                    pricedCount = pricedCount + 1
                    row.price:SetText(FormatCraftMoney(cost))
                    if source == "Vendor" then
                        row.priceSource:SetText("Vendor")
                        Styles:SetTextColor(
                            row.priceSource, Palette.auras.helpful
                        )
                    elseif source == "AH" and UI:CanAccessValue(age)
                        and type(age) == "number" then
                        if age == 0 then
                            row.priceSource:SetText("AH · today")
                            Styles:SetTextColor(
                                row.priceSource, Palette.success
                            )
                        elseif age == 1 then
                            row.priceSource:SetText("AH · yesterday")
                            Styles:SetTextColor(
                                row.priceSource, Palette.gold
                            )
                        else
                            row.priceSource:SetText(
                                string.format("AH · %dd ago", age)
                            )
                            Styles:SetTextColor(
                                row.priceSource, Palette.difficulty.veryHard
                            )
                        end
                    else
                        row.priceSource:SetText("AH · age unknown")
                        Styles:SetTextColor(
                            row.priceSource, Palette.muted
                        )
                    end
                    Styles:SetTextColor(row.price, Palette.text)
                else
                    missingPrices = missingPrices + 1
                    row.price:SetText("?")
                    row.priceSource:SetText("No price")
                    Styles:SetTextColor(row.price, Palette.muted)
                    Styles:SetTextColor(row.priceSource, Palette.muted)
                end
                row.price:Show()
                row.priceSource:Show()
            end

            row.status:SetText(
                missingSchematic and "Quantity unknown"
                    or optional and "Optional"
                    or readOnly and "Required"
                    or sufficient and "Available"
                    or "Missing"
            )
            Styles:SetTextColor(
                row.status,
                (readOnly or sufficient) and Palette.muted
                    or Palette.difficulty.veryHard
            )

            if slot.reagents
                and #slot.reagents > 1
                and slot.required ~= false
            then
                hasUnsupportedSelection = true
                row.status:SetText(readOnly and "Alternative reagents"
                    or "Select reagent - not yet supported")
            end

            row:Show()
            y = y + Layout.REAGENT_ROW_HEIGHT
        end
    end

    -- Color only the sale amounts, not their source labels. A comparison
    -- needs complete material prices and a guaranteed output quantity.
    -- AH is compared at the displayed market price, before auction fees.
    local canCompare = not missingSchematic
        and showPrices and pricedCount > 0
        and missingPrices == 0 and fixedOutput
    local function ProfitColor(saleValue)
        if not canCompare or not saleValue then return Palette.text end
        if saleValue > totalMaterialCost then return Palette.success end
        if saleValue < totalMaterialCost then
            return Palette.difficulty.veryHard
        end
        return Palette.gold
    end
    if vendorValue then
        SetOutputMoney(frame.outputVendorFields, vendorValue,
            ProfitColor(vendorValue))
    end
    if ahValue then
        SetOutputMoney(frame.outputAHFields, ahValue, ProfitColor(ahValue))
        local value = frame.outputProfitValue
        value:ClearAllPoints()
        value:SetPoint("TOPRIGHT", frame.outputAHPrice,
            "TOPRIGHT", 0, -17)
        local profit, roi
        local color = Palette.muted
        if canCompare then
            local fee = math.floor(ahValue * 0.05)
            profit = ahValue - fee - totalMaterialCost
            if totalMaterialCost > 0 then
                roi = profit / totalMaterialCost * 100
            end
            color = profit > 0 and Palette.success
                or profit < 0 and Palette.difficulty.veryHard
                or Palette.text
        end
        SetOutputMoney(frame.outputProfitFields, profit, color, roi)
        frame.outputProfitLabel:Show()
        value:Show()
    end

    if showPrices and (pricedCount > 0 or missingPrices > 0) then
        local totalLabel = missingPrices > 0
            and "Known materials / craft:"
            or "Materials / craft:"
        local totalValue = pricedCount > 0
            and FormatCraftMoney(totalMaterialCost) or "?"
        if missingPrices > 0 and pricedCount > 0 then
            totalValue = totalValue .. " + ?"
        end

        frame.priceTotalLabel:ClearAllPoints()
        frame.priceTotalLabel:SetPoint(
            "TOPLEFT", frame.detailContent, "TOPLEFT", 0, -y - 7
        )
        frame.priceTotalLabel:SetPoint(
            "TOPRIGHT", frame.priceTotalValue, "TOPLEFT", -4, 0
        )
        frame.priceTotalLabel:SetText(totalLabel)

        frame.priceTotalValue:ClearAllPoints()
        frame.priceTotalValue:SetPoint(
            "TOPRIGHT", frame.detailContent, "TOPRIGHT", -4, -y - 7
        )
        frame.priceTotalValue:SetText(totalValue)
        frame.priceTotalLabel:Show()
        frame.priceTotalValue:Show()
        y = y + 27
    end

    SetScrollHeight(
        frame.detailScroll,
        frame.detailContent,
        math.max(y + 10, frame.detailScroll:GetHeight())
    )

    if readOnly then return end

    local isEnchantingRecipe = info.isEnchantingRecipe == true
    local unsupportedRecipe =
        info.isRecraft
        or info.isSalvageRecipe
        or hasUnsupportedSelection

    local canCraft =
        info.learned
        and not info.disabled
        and requirementsMet
        and self.maxCraftable > 0
        and not (cooldown and cooldown > 0)
        and not unsupportedRecipe

    if isEnchantingRecipe then
        frame.craftAllButton:Hide()
        frame.quantityMinus:Hide()
        frame.quantity:Hide()
        frame.quantityPlus:Hide()

        frame.craftButton:ClearAllPoints()
        frame.craftButton:SetPoint(
            "BOTTOMLEFT",
            frame.detailPanel,
            "BOTTOMLEFT",
            0,
            0
        )
        frame.craftButton:SetPoint(
            "BOTTOMRIGHT",
            frame.detailPanel,
            "BOTTOMRIGHT",
            0,
            0
        )

        Components:SetButtonText(
            frame.craftButton,
            CREATE_PROFESSION_ENCHANT or "Enchant"
        )

        if canCraft and C_TradeSkillUI.CraftEnchant then
            frame.craftButton:Enable()
        end
    elseif canCraft then
        frame.quantityMinus:Enable()
        frame.quantityPlus:Enable()
        frame.quantity:Enable()
        frame.craftAllButton:Enable()
        frame.craftButton:Enable()
        Components:SetButtonText(
            frame.craftButton,
            info.alternateVerb
                or info.abilityVerb
                or "Craft"
        )
    elseif info.isRecraft then
        Components:SetButtonText(frame.craftButton, "Recraft not supported")
    elseif info.isSalvageRecipe then
        Components:SetButtonText(frame.craftButton, "Salvage not supported")
    elseif hasUnsupportedSelection then
        Components:SetButtonText(frame.craftButton, "Select reagent")
    end

    if not self:SyncCraftQuantity() then
        self:SetCraftQuantity(
            math.min(self.craftQuantity or 1, math.max(1, self.maxCraftable))
        )
    end
end

function Module:CraftSelectedRecipe(quantityOverride)
    local _, _, isCurrent = GetViewedCharacter()
    if not isCurrent or self:GetDisplayedCachedProfession()
        or not self.selectedRecipeID
        or not C_TradeSkillUI
        or (self.maxCraftable or 0) <= 0
    then
        return
    end

    local info = C_TradeSkillUI.GetRecipeInfo
        and UI:SafeCall(
            C_TradeSkillUI.GetRecipeInfo,
            self.selectedRecipeID
        )
        or nil
    if type(info) == "table" and UI:CanAccessValue(info) then
        local remaining = SelectedCooldown(self.selectedRecipeID, info.name)
        if remaining and remaining > 0 then return end
    end

    if info
        and info.isEnchantingRecipe
        and C_TradeSkillUI.CraftEnchant
    then
        C_TradeSkillUI.CraftEnchant(
            self.selectedRecipeID,
            1,
            self.craftingReagents or {}
        )
        return
    end

    if not C_TradeSkillUI.CraftRecipe then
        return
    end

    local quantity = math.max(
        1,
        math.min(
            self.maxCraftable,
            tonumber(quantityOverride)
                or tonumber(self.frame.quantity:GetText())
                or 1
        )
    )

    quantity = math.floor(quantity)
    self:SetCraftQuantity(quantity)

    if C_TradeSkillUI.GetRemainingRecasts then
        self.craftBatch = {
            recipeID = self.selectedRecipeID,
            quantity = quantity,
        }
    end

    C_TradeSkillUI.CraftRecipe(
        self.selectedRecipeID,
        quantity
    )
end

function Module:RefreshCrafting()
    local frame = self.frame

    if not frame then
        return
    end

    local _, character, isCurrent = GetViewedCharacter()
    local liveInfo, baseInfo =
        isCurrent and GetLiveProfessionInfo() or nil
    local cachedProfession = self:GetDisplayedCachedProfession()
    local profession = cachedProfession or liveInfo

    if not profession then
        self.forceOverview = true
        self:RefreshFrame()
        return
    end

    local skill = profession.skillLevel or 0
    local maximum = profession.maxSkillLevel or 0
    frame.header:SetTitle(string.format(
        "%s - %s - %d / %d",
        Components:FormatCharacterLabel(
            character or {}, { showRealm = false }
        ),
        profession.professionName or "Profession",
        skill, maximum
    ))

    frame.backButton:Show()
    frame.linkButton.professionID = isCurrent
        and (profession.parentProfessionID or profession.professionID) or nil
    frame.linkButton:SetShown(frame.linkButton.professionID ~= nil)
    self:RefreshRecipeList()
    self:RefreshRecipeDetails()
end

function Module:RefreshFrame()
    local frame = self.frame

    if not frame or not frame:IsShown() then
        return
    end

    local _, _, isCurrent = GetViewedCharacter()
    frame.header:SetCached(not isCurrent)
    local liveInfo = isCurrent and GetLiveProfessionInfo() or nil
    local cachedProfession = self:GetDisplayedCachedProfession()
    local showCrafting =
        not self.forceOverview
        and (liveInfo or cachedProfession)

    frame.overviewPage:SetShown(not showCrafting)
    frame.craftingPage:SetShown(showCrafting)
    frame.backButton:SetShown(showCrafting)
    frame.linkButton:Hide()
    frame.linkButton.professionID = nil

    if showCrafting then
        self:RefreshCrafting()
    else
        self:StopLocationRequirementWatch()
        self:RefreshOverview()
    end
end

function Module:ShowFrame()
    UI:CancelOutOfCombat(NATIVE_CLOSE_TASK)
    local frame = self:CreateFrame()

    UI:ApplyFramePosition(
        frame,
        GetDatabase(),
        "position",
        0,
        20
    )

    if not self.forceOverview and IsLiveProfessionOpen() then
        self.cachedProfessionID = nil
    end

    frame:Show()
    self:RefreshFrame()
end

function Module:CloseFrame()
    self.pendingTrackedRecipe = nil
    if self.frame and self.frame:IsShown() then
        self.frame:Hide()
        return
    end

    self:CloseNativeFrame()
end

-- The native profession UI must stay shown to provide its backend,
-- but alpha 0 alone leaves its invisible buttons and tooltips interactive.
-- Avoid protected descendants: modifying their mouse state taints Blizzard.
local function DisableUnprotectedProfessionMouse(frame)
    if not frame then return end

    -- Protection belongs to this frame, not necessarily its children.
    -- Still traverse a protected parent: the recipe buttons below it
    -- may be ordinary mouse-enabled widgets.
    local protected = frame.IsProtected and frame:IsProtected()
    if not protected then
        if frame.EnableMouse and frame.IsMouseEnabled
            and frame:IsMouseEnabled() then
            frame:EnableMouse(false)
        end
        if frame.EnableMouseWheel and frame.IsMouseWheelEnabled
            and frame:IsMouseWheelEnabled() then
            frame:EnableMouseWheel(false)
        end
    end

    if frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do
            DisableUnprotectedProfessionMouse(child)
        end
    end
end

-- Root-level mouse hit testing can survive even after all recipe
-- controls have been made non-interactive. Pass mouse input through the
-- invisible Blizzard panel instead of modifying protected child widgets.
local function MakeNativeProfessionRootClickThrough(frame)
    if frame.SetPropagateMouseClicks then
        frame:SetPropagateMouseClicks(true)
    end
    if frame.SetPropagateMouseMotion then
        frame:SetPropagateMouseMotion(true)
    end
end

local function SuppressNativeProfessionVisuals(frame)
    if InCombatLockdown and InCombatLockdown() then
        Module.pendingNativeVisualSuppression = true
        return
    end

    -- Keep UIPanel layout and protected Blizzard controls untouched.
    UI:SuppressFrame(frame, { disableInput = false })
    Module.pendingNativeVisualSuppression = nil

    if frame:IsShown() and not Module.nativeInputSuppressionPending then
        -- Delay until Blizzard has finished constructing/showing its pages.
        Module.nativeInputSuppressionPending = true
        C_Timer.After(0, function()
            Module.nativeInputSuppressionPending = nil
            if InCombatLockdown and InCombatLockdown() then
                Module.pendingNativeVisualSuppression = true
            elseif frame:IsShown() then
                DisableUnprotectedProfessionMouse(frame)
                MakeNativeProfessionRootClickThrough(frame)
            end
        end)
    end
end

function Module:SuppressNativeFrame()
    local frame = _G.ProfessionsFrame

    if not frame then
        return
    end

    SuppressNativeProfessionVisuals(frame)

    if not frame.KamiProfessionSuppressed then
        frame.KamiProfessionSuppressed = true

        frame:HookScript("OnShow", function(self)
            SuppressNativeProfessionVisuals(self)
            Module:ShowFrame()
        end)

        frame:HookScript("OnHide", function()
            if not IsLiveProfessionOpen()
                and Module.frame
                and not (Module.pendingTrackedRecipe
                    and Module.pendingTrackedRecipe.waitingForShow)
            then
                Module.frame:Hide()
            end
        end)
    end
end

function Module:InitializeFrame()
    if self.frameInitialized then
        return
    end

    self.frameInitialized = true
    self:CreateFrame()
    self:SuppressNativeFrame()

    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_Professions" then
            Module:SuppressNativeFrame()
        end
    end)

    UI:RegisterEvent("TRADE_SKILL_SHOW", function()
        Module.craftBatch = nil
        Module.forceOverview = false
        Module.cachedProfessionID = nil
        Module.selectedRecipeID = nil
        if Module.pendingTrackedRecipe then
            Module.pendingTrackedRecipe.waitingForShow = false
        end

        Module:SuppressNativeFrame()
        Module:ShowFrame()

        -- Profession data can finish populating after TRADE_SKILL_SHOW.
        -- Keep that data refresh deferred, but do not defer suppression
        -- or positioning behind Blizzard's UI lifecycle.
        C_Timer.After(0, function()
            Module:SnapshotCurrentProfession()

            if Module.frame and Module.frame:IsShown() then
                Module:RefreshFrame()
            end
        end)
    end)

    -- Blizzard can rebuild its recipe rows after the initial show.
    -- Reapply click-through to newly created, non-protected children.
    for _, event in ipairs({
        "TRADE_SKILL_LIST_UPDATE",
        "TRADE_SKILL_DATA_SOURCE_CHANGED",
    }) do
        UI:RegisterEvent(event, function()
            local native = _G.ProfessionsFrame
            if native and native:IsShown() then
                SuppressNativeProfessionVisuals(native)
            end
            -- LIST_UPDATE already schedules a refresh in InitializeData.
            -- A data-source change can also complete the pending list.
            local request = Module.pendingTrackedRecipe
            if event == "TRADE_SKILL_DATA_SOURCE_CHANGED" and request
                and not request.waitingForShow then
                C_Timer.After(0, function()
                    if Module.pendingTrackedRecipe == request then
                        Module:RefreshFrame()
                    end
                end)
            end
        end)
    end

    UI:RegisterEvent("UPDATE_TRADESKILL_CAST_STOPPED", function(_, isScrapping)
        if UI:CanAccessValue(isScrapping) and not isScrapping then
            Module:FinishCraftBatch()
        end
    end)

    for _, event in ipairs({
        "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED",
    }) do
        UI:RegisterEvent(event, function(_, unit, _, spellID)
            if Module.craftBatch
                and UI:CanAccessValue(unit) and unit == "player"
                and UI:CanAccessValue(spellID)
                and spellID == Module.craftBatch.recipeID then
                Module:FinishCraftBatch()
            end
        end)
    end

    UI:RegisterEvent("TRADE_SKILL_CLOSE", function()
        Module.craftBatch = nil
        if not (Module.pendingTrackedRecipe
            and Module.pendingTrackedRecipe.waitingForShow) then
            Module.pendingTrackedRecipe = nil
        end
        if Module.frame and Module.frame:IsShown() then
            Module.suppressBackendClose = true
            Module.frame:Hide()
            Module.suppressBackendClose = false
        end
    end)

    -- ItemDB captures actual (reputation-discounted) prices at merchants.
    -- Refresh after its merchant handlers have populated the price cache.
    local merchantPriceRefreshQueued = false
    local function QueueMerchantPriceRefresh()
        local frame = Module.frame
        if not frame or not frame:IsShown()
            or not frame.craftingPage:IsShown()
            or merchantPriceRefreshQueued then
            return
        end

        merchantPriceRefreshQueued = true
        C_Timer.After(0.1, function()
            merchantPriceRefreshQueued = false

            local current = Module.frame
            if current and current:IsShown()
                and current.craftingPage:IsShown() then
                Module:RefreshRecipeDetails()
            end
        end)
    end

    UI:RegisterEvent("MERCHANT_SHOW", QueueMerchantPriceRefresh)
    UI:RegisterEvent("MERCHANT_UPDATE", QueueMerchantPriceRefresh)

    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if Module.pendingNativeVisualSuppression then
            Module:SuppressNativeFrame()
        end
        if Module.frame and Module.frame:IsShown() then
            Module:RefreshFrame()
        end
    end)

    -- Re-check text search when an uncached reagent name finishes loading.
    -- Coalesce simultaneous item loads into a single list rebuild.
    UI:RegisterEvent("GET_ITEM_INFO_RECEIVED", function()
        local frame = Module.frame
        if not frame or not frame:IsShown()
            or not frame.craftingPage:IsShown()
            or not frame.searchBox
            or frame.searchBox:GetText() == ""
            or Module.reagentSearchRefreshPending then
            return
        end

        Module.reagentSearchRefreshPending = true
        C_Timer.After(0, function()
            Module.reagentSearchRefreshPending = nil
            if Module.frame and Module.frame:IsShown() then
                Module:RefreshRecipeList()
            end
        end)
    end)

    -- Spell descriptions can arrive after the initial offline selection.
    -- Use a validated event, never a polling loop.
    if C_EventUtils and C_EventUtils.IsEventValid
        and UI:SafeCall(C_EventUtils.IsEventValid, "SPELL_TEXT_UPDATE")
            == true then
        UI:RegisterEvent("SPELL_TEXT_UPDATE", function(_, spellID)
            if UI:CanAccessValue(spellID)
                and spellID == Module.selectedRecipeID
                and Module:GetDisplayedCachedProfession()
                and Module.frame and Module.frame:IsShown() then
                Module:RefreshRecipeDetails()
            end
        end)
    end

    for _, event in ipairs({
        "BAG_UPDATE_DELAYED",
        "CURRENCY_DISPLAY_UPDATE",
        "GET_ITEM_INFO_RECEIVED",
        "TRACKED_RECIPE_UPDATE",
    }) do
        UI:RegisterEvent(event, function()
            if Module.frame and Module.frame:IsShown() then
                if event == "BAG_UPDATE_DELAYED"
                    or event == "CURRENCY_DISPLAY_UPDATE" then
                    Module:RefreshRecipeList()
                end
                Module:RefreshRecipeDetails()
            end
        end)
    end
end

Module:InitializeFrame()
