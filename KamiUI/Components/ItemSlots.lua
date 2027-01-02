local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Media = UI.Media
local Components = UI.Components

-- One dimming value for live and cached bags/bank items.
Components.SEARCH_DIM_ALPHA = 0.20

local function GetItemSlotIcon(button)
    return button and (button.icon or button.Icon) or nil
end

local RARITY_GLOW_TEXTURE =
    "Interface\\AddOns\\KamiUI\\Media\\ItemRarityGlow_16x16.tga"

-- The same sharp-edged 9-slice mask is used for rarity and quest glow.
-- Keep quest highlighting independent so Blizzard's round quest item
-- border never covers the custom square glow.
local QUEST_GLOW_COLOR = { 1.00, 0.80, 0.20 }

local RARITY_GLOW_TEXCOORDS = {
    topLeft = { 0.0000, 0.4375, 0.0000, 0.4375 },
    top = { 0.4375, 0.5625, 0.0000, 0.4375 },
    topRight = { 0.5625, 1.0000, 0.0000, 0.4375 },
    left = { 0.0000, 0.4375, 0.4375, 0.5625 },
    right = { 0.5625, 1.0000, 0.4375, 0.5625 },
    bottomLeft = { 0.0000, 0.4375, 0.5625, 1.0000 },
    bottom = { 0.4375, 0.5625, 0.5625, 1.0000 },
    bottomRight = { 0.5625, 1.0000, 0.5625, 1.0000 },
}

local function CreateRarityGlowController(textures)
    local glow = {
        textures = textures,
    }

    function glow:Show()
        for _, texture in ipairs(self.textures) do
            texture:Show()
        end
    end

    function glow:Hide()
        for _, texture in ipairs(self.textures) do
            texture:Hide()
        end
    end

    function glow:SetVertexColor(r, g, b, a)
        for _, texture in ipairs(self.textures) do
            texture:SetVertexColor(r, g, b, a)
        end
    end

    function glow:SetAlpha(alpha)
        for _, texture in ipairs(self.textures) do
            texture:SetAlpha(alpha)
        end
    end

    return glow
end

local function CreateRarityGlowSlice(button, coords, alpha)
    local texture = button:CreateTexture(
        nil,
        "OVERLAY",
        nil,
        1
    )

    texture:SetTexture(RARITY_GLOW_TEXTURE)
    texture:SetTexCoord(
        coords[1],
        coords[2],
        coords[3],
        coords[4]
    )
    texture:SetBlendMode("ADD")
    texture:SetAlpha(alpha)
    texture:Hide()

    return texture
end

local function CreateRarityGlow(
    button,
    size,
    iconInset,
    options
)
    if options.metallic then
        local texture = button:CreateTexture(nil, "OVERLAY", nil, 1)
        texture:SetTexture(
            Media:GetDarkMetallicTexture(Media.DarkMetallic.itemGlow)
        )
        texture:SetPoint("TOPLEFT", button, "TOPLEFT", iconInset, -iconInset)
        texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT",
            -iconInset, iconInset)
        texture:SetBlendMode("ADD")
        texture:SetAlpha(options.rarityAlpha or 1)
        texture:Hide()
        return CreateRarityGlowController({ texture })
    end

    local innerSize = math.max(1, size - iconInset * 2)
    local glowDepth = math.max(
        3,
        math.floor(size * 0.17 + 0.5)
    )
    glowDepth = math.min(
        glowDepth,
        math.max(1, math.floor(innerSize / 2))
    )

    local alpha = options.rarityAlpha or 1
    local parts = {}

    local function AddSlice(key)
        local texture = CreateRarityGlowSlice(
            button,
            RARITY_GLOW_TEXCOORDS[key],
            alpha
        )
        parts[#parts + 1] = texture
        return texture
    end

    local topLeft = AddSlice("topLeft")
    topLeft:SetPoint(
        "TOPLEFT",
        button,
        "TOPLEFT",
        iconInset,
        -iconInset
    )
    topLeft:SetSize(glowDepth, glowDepth)

    local topRight = AddSlice("topRight")
    topRight:SetPoint(
        "TOPRIGHT",
        button,
        "TOPRIGHT",
        -iconInset,
        -iconInset
    )
    topRight:SetSize(glowDepth, glowDepth)

    local bottomLeft = AddSlice("bottomLeft")
    bottomLeft:SetPoint(
        "BOTTOMLEFT",
        button,
        "BOTTOMLEFT",
        iconInset,
        iconInset
    )
    bottomLeft:SetSize(glowDepth, glowDepth)

    local bottomRight = AddSlice("bottomRight")
    bottomRight:SetPoint(
        "BOTTOMRIGHT",
        button,
        "BOTTOMRIGHT",
        -iconInset,
        iconInset
    )
    bottomRight:SetSize(glowDepth, glowDepth)

    local top = AddSlice("top")
    top:SetPoint(
        "TOPLEFT",
        button,
        "TOPLEFT",
        iconInset + glowDepth,
        -iconInset
    )
    top:SetPoint(
        "TOPRIGHT",
        button,
        "TOPRIGHT",
        -iconInset - glowDepth,
        -iconInset
    )
    top:SetHeight(glowDepth)

    local bottom = AddSlice("bottom")
    bottom:SetPoint(
        "BOTTOMLEFT",
        button,
        "BOTTOMLEFT",
        iconInset + glowDepth,
        iconInset
    )
    bottom:SetPoint(
        "BOTTOMRIGHT",
        button,
        "BOTTOMRIGHT",
        -iconInset - glowDepth,
        iconInset
    )
    bottom:SetHeight(glowDepth)

    local left = AddSlice("left")
    left:SetPoint(
        "TOPLEFT",
        button,
        "TOPLEFT",
        iconInset,
        -iconInset - glowDepth
    )
    left:SetPoint(
        "BOTTOMLEFT",
        button,
        "BOTTOMLEFT",
        iconInset,
        iconInset + glowDepth
    )
    left:SetWidth(glowDepth)

    local right = AddSlice("right")
    right:SetPoint(
        "TOPRIGHT",
        button,
        "TOPRIGHT",
        -iconInset,
        -iconInset - glowDepth
    )
    right:SetPoint(
        "BOTTOMRIGHT",
        button,
        "BOTTOMRIGHT",
        -iconInset,
        iconInset + glowDepth
    )
    right:SetWidth(glowDepth)

    return CreateRarityGlowController(parts)
end

-- Independent of quality/quest glow and search opacity.
function Components:SetItemSlotFrameColor(button, color)
    if not button or not button.KamiMetallicSlot then return end
    local r, g, b = Styles:GetColorChannels(color)
    button.KamiMetallicSlot:SetVertexColor(r, g, b, 1)
end

function Components:SetItemSlotBorderColor(button, color)
    if not button then
        return
    end

    if button.KamiBagFamilyFrameTint then
        self:SetItemSlotFrameColor(button, Palette:GetBagFrameTint(
            color, button.KamiBagFamilyFrameTint
        ))
        return
    end

    Styles:SetBorderColor(button.KamiBorders, color or Palette.slotBorder)

    for _, corner in ipairs(button.KamiBorderCorners or {}) do
        Styles:SetColor(corner, color or Palette.slotBorder)
    end
end

function Components:SetItemSlotQuality(button, quality)
    local glow = button and button.KamiRarityGlow

    if not glow then
        return
    end

    if button.KamiQuestItem then
        -- Quest items have their own gold mask, not the quality glow.
        glow:Hide()
        return
    end

    if quality == nil or quality <= 1 then
        glow:Hide()
        return
    end

    local color = ITEM_QUALITY_COLORS
        and ITEM_QUALITY_COLORS[quality]

    if color then
        glow:SetVertexColor(color.r, color.g, color.b, 1)
        -- Quality can load asynchronously after the slot was filtered.
        -- Preserve the active search opacity when repainting its glow.
        glow:SetAlpha(button.KamiSearchAlpha or 1)
        glow:Show()
    else
        glow:Hide()
    end
end

-- Item class is independent of the current quest log. Cache only readable
-- results by item ID; unavailable data can be retried on later refreshes.
local questClassCache = {}
local function IsQuestItemClass(item)
    if not UI:CanAccessValue(item) then return false end
    local id = type(item) == "number" and item
        or (type(item) == "string" and tonumber(item:match("item:(%d+)")))
    if not id or id <= 0 then return false end

    local cached = questClassCache[id]
    if cached ~= nil then return cached end
    if InCombatLockdown and InCombatLockdown() then return false end

    local instant = GetItemInfoInstant
        or (C_Item and C_Item.GetItemInfoInstant)
    local _, _, _, _, _, classID = UI:SafeCall(instant, id)
    if not UI:CanAccessValue(classID)
        or type(classID) ~= "number" then return false end

    local isQuest = classID == 12
    questClassCache[id] = isQuest
    return isQuest
end

-- ContainerFrameItemButtonTemplate provides an IconQuestTexture with
-- a pre-rendered *rounded* gold frame. Disable that texture entirely:
-- KamiUI uses its own sharp-edged 9-slice quest glow instead.
local function UpdateQuestItemDecoration(button, data)
    local questID = data.questID
    local isQuestItem = data.isQuestItem == true
        or (questID ~= nil and questID ~= 0)
        or IsQuestItemClass(data.questItemID or data.itemID or data.link)
    local startsQuest = questID ~= nil
        and questID ~= 0
        and not data.questActive

    button.KamiQuestItem = isQuestItem

    if button.IconQuestTexture then
        button.IconQuestTexture:SetAlpha(0)
        button.IconQuestTexture:Hide()
    end

    -- Allocate the 8-slice mask only for buttons that actually hold
    -- quest items, rather than duplicating all textures for every slot.
    if isQuestItem
        and not button.KamiQuestGlow
        and button.KamiRarityGlow
        and not (InCombatLockdown and InCombatLockdown())
    then
        local glow = CreateRarityGlow(
            button,
            button.KamiGlowSize or button:GetWidth(),
            button.KamiGlowIconInset or 1,
            { rarityAlpha = 1, metallic = button.KamiMetallicGlow }
        )
        glow:SetVertexColor(
            QUEST_GLOW_COLOR[1],
            QUEST_GLOW_COLOR[2],
            QUEST_GLOW_COLOR[3],
            1
        )
        button.KamiQuestGlow = glow
    end

    if button.KamiQuestGlow then
        if isQuestItem then
            button.KamiQuestGlow:Show()
        else
            button.KamiQuestGlow:Hide()
        end
    end

    -- The native quest bang is baked into the rounded-border image.
    -- Draw a larger, heavier standalone ! so it remains visible on bright
    -- item art without restoring Blizzard's rounded quest border.
    if startsQuest and not button.KamiQuestBang
        and not (InCombatLockdown and InCombatLockdown())
    then
        local bang = button:CreateFontString(
            nil, "OVERLAY", "GameFontNormalLarge"
        )
        bang:SetFont(
            "Fonts\\FRIZQT__.TTF",
            math.max(18, math.floor(button:GetWidth() * 0.70 + 0.5)),
            "THICKOUTLINE"
        )
        bang:SetDrawLayer("OVERLAY", 5)
        bang:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 3, 3)
        bang:SetTextColor(1, 0.88, 0.05)
        bang:SetShadowColor(0, 0, 0, 1)
        bang:SetShadowOffset(1, -1)
        bang:SetText("!")
        button.KamiQuestBang = bang
    end

    if button.KamiQuestBang then
        button.KamiQuestBang:SetShown(startsQuest)
    end
end

local function GetItemSlotQuality(data)
    if data.quality ~= nil then
        return data.quality
    end

    local item = data.itemID or data.link

    if item
        and C_Item
        and C_Item.GetItemQualityByID
    then
        return UI:SafeCall(
            C_Item.GetItemQualityByID,
            item
        )
    end

    return nil
end

function Components:RefreshItemSlotQuality(button, data)
    if not button then
        return
    end

    data = data or {}

    button.KamiQualityLoadToken =
        (button.KamiQualityLoadToken or 0) + 1

    local loadToken = button.KamiQualityLoadToken
    local quality = GetItemSlotQuality(data)

    self:SetItemSlotQuality(button, quality)

    if quality ~= nil
        or not data.itemID
        or not Item
        or not Item.CreateFromItemID
    then
        return
    end

    local item = data.link
        and Item.CreateFromItemLink
        and Item:CreateFromItemLink(data.link)
        or Item:CreateFromItemID(data.itemID)

    if not item or not item.ContinueOnItemLoad then
        return
    end

    item:ContinueOnItemLoad(function()
        if button.KamiQualityLoadToken ~= loadToken
            or button.itemID ~= data.itemID
        then
            return
        end

        local loadedQuality = item.GetItemQuality
            and item:GetItemQuality()
            or GetItemSlotQuality(data)

        Components:SetItemSlotQuality(
            button,
            loadedQuality
        )
    end)
end

function Components:SuppressItemButtonFlash(button)
    if not button then
        return
    end

    if button.NewItemTexture then
        button.NewItemTexture:Hide()
    end

    if button.BattlepayItemTexture then
        button.BattlepayItemTexture:Hide()
    end

    if button.flashAnim and button.flashAnim:IsPlaying() then
        button.flashAnim:Stop()
    end

    if button.newitemglowAnim
        and button.newitemglowAnim:IsPlaying()
    then
        button.newitemglowAnim:Stop()
    end
end

function Components:StyleItemSlot(button, options)
    if not button then
        return nil
    end

    options = options or {}

    if button.KamiItemSlotStyled then
        if options.borderColor then
            self:SetItemSlotBorderColor(button, options.borderColor)
        end

        return button
    end

    button.KamiItemSlotStyled = true

    local size = options.size or Styles.Metrics.itemSlotSize
    local icon = GetItemSlotIcon(button)
    if not icon and options.createIcon ~= false then
        icon = button:CreateTexture(nil, "ARTWORK")
        button.icon = icon
    end

    local mask
    if options.metallic and icon and button.CreateMaskTexture
        and icon.AddMaskTexture
    then
        mask = button:CreateMaskTexture()
        mask:SetTexture(
            Media:GetDarkMetallicTexture(Media.DarkMetallic.itemMask),
            "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE"
        )
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)
        button.KamiItemMask = mask
    end

    local iconInset = options.iconInset or 1
    if options.metallic and not options.iconInset then
        local ratio = mask and Styles.DarkMetallic.slotInsetRatio
            or Styles.DarkMetallic.slotFallbackInsetRatio
        iconInset = size * ratio
    end

    button:SetSize(size, size)

    for _, texture in ipairs({
        button.NormalTexture,
        button.IconBorder,
        button.IconQuestTexture,
        button.NewItemTexture,
        button.BattlepayItemTexture,
    }) do
        if texture then
            if texture.SetAlpha then
                texture:SetAlpha(0)
            end

            if texture.Hide then
                texture:Hide()
            end
        end
    end

    local background = button.KamiBackground or button.background

    if not background then
        background = button:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
    end

    Styles:SetColor(
        background,
        options.backgroundColor or Palette.slot
    )
    button.KamiBackground = background
    button.background = background

    if options.metallic then
        -- The artwork supplies the neutral border; quality/quest colors
        -- remain independent on the existing additive glow.
        button.KamiMetallicSlot = self:CreateMetallicIconFrame(button)
        self:SetItemSlotFrameColor(button, options.frameColor)
        if options.bagFamilyTint then
            button.KamiBagFamilyFrameTint = options.frameColor
                or Palette.metallicTint.neutral
        end
        background:ClearAllPoints()
        background:SetPoint("TOPLEFT", button, "TOPLEFT",
            iconInset, -iconInset)
        background:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT",
            -iconInset, iconInset)
        if mask and background.AddMaskTexture then
            background:AddMaskTexture(mask)
        end
    elseif options.border ~= false then
        button.KamiBorders = Styles:CreateBorder(button, {
            color = options.borderColor or Palette.slotBorder,
        })
    end

    if options.corners and not options.metallic then
        local corners = {}

        for _, point in ipairs({
            "TOPLEFT",
            "TOPRIGHT",
            "BOTTOMLEFT",
            "BOTTOMRIGHT",
        }) do
            local corner = button:CreateTexture(
                nil,
                "OVERLAY",
                nil,
                2
            )
            corner:SetSize(1, 1)
            corner:SetPoint(point)
            Styles:SetColor(
                corner,
                options.borderColor or Palette.slotBorder
            )
            corners[#corners + 1] = corner
        end

        button.KamiBorderCorners = corners
    end

    if options.rarityGlow ~= false then
        button.KamiGlowSize = size
        button.KamiGlowIconInset = iconInset
        button.KamiMetallicGlow = options.metallic and mask ~= nil
        button.KamiRarityGlow = CreateRarityGlow(
            button,
            size,
            iconInset,
            {
                metallic = button.KamiMetallicGlow,
                rarityAlpha = options.rarityAlpha,
            }
        )
    end

    if icon then
        icon:ClearAllPoints()
        icon:SetPoint(
            "TOPLEFT",
            button,
            "TOPLEFT",
            iconInset,
            -iconInset
        )
        icon:SetPoint(
            "BOTTOMRIGHT",
            button,
            "BOTTOMRIGHT",
            -iconInset,
            iconInset
        )
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end

    if options.highlight ~= false then
        local highlight = button.GetHighlightTexture
            and button:GetHighlightTexture()
            or nil

        if not highlight then
            highlight = button:CreateTexture(nil, "HIGHLIGHT")
            button.KamiItemHighlight = highlight
        end

        highlight:SetAllPoints()
        if mask and highlight.AddMaskTexture then
            highlight:AddMaskTexture(mask)
        end
        Styles:SetColor(
            highlight,
            Palette.white,
            options.highlightAlpha or 0.12
        )
    end

    local count = button.Count

    if not count and options.count then
        count = button:CreateFontString(nil, "OVERLAY")
        button.Count = count
    end

    if count then
        count:SetFont(
            "Fonts\\FRIZQT__.TTF",
            options.countFontSize or 10,
            "OUTLINE"
        )
        count:ClearAllPoints()
        count:SetPoint(
            "BOTTOMRIGHT",
            button,
            "BOTTOMRIGHT",
            -2,
            2
        )
        -- Blizzard uses lowercase count for a numeric stack size
        -- (including merchant refunds). Only custom slots use the alias.
        if not button.KamiNativeContainerSlot then
            button.count = count
        end
    end

    if options.label ~= nil then
        local label = button.KamiItemLabel

        if not label then
            label = button:CreateFontString(nil, "OVERLAY")
            label:SetPoint("CENTER")
            button.KamiItemLabel = label
            button.label = label
        end

        Styles:ApplyText(
            label,
            options.labelFontSize or 8,
            options.labelColor or Palette.muted
        )
        label:SetText(options.label or "")
    end

    return button
end

function Components:CreateItemSlot(parent, options)
    options = options or {}

    local button = CreateFrame(
        options.frameType or "Button",
        options.name,
        parent,
        options.template
    )

    self:StyleItemSlot(button, options)

    return button
end

-- Shared optional Auctions shortcut. Only plain Shift-left-click while
-- our AH is visible; never take over active chat, spell/cursor targeting
-- or combat interactions. Resolve the module at click time.
function UI:CanAuctionItemSearch(mouseButton)
    local auctions = self:GetModule("Auctions")
    if mouseButton ~= "LeftButton" or not auctions
        or not auctions.SearchClickedItem or not auctions.ahOpen
        or auctions.nativeMode
        or not auctions.frame or not auctions.frame:IsShown()
        or not IsShiftKeyDown()
        or IsControlKeyDown() or IsAltKeyDown()
        or InCombatLockdown()
        or SpellIsTargeting() then
        return false
    end
    local cursor = self:SafeCall(GetCursorInfo)
    if not self:CanAccessValue(cursor) or cursor then return false end
    local chat = ChatFrameUtil and ChatFrameUtil.GetActiveWindow
        and ChatFrameUtil.GetActiveWindow()
        or (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow())
    if chat and chat.HasFocus and chat:HasFocus() then return false end
    return true
end

function UI:TryAuctionItemSearch(mouseButton, link, itemID)
    if not self:CanAuctionItemSearch(mouseButton) then return false end
    local auctions = self:GetModule("Auctions")
    if auctions.page == "Sell" and auctions.SelectSellItem then
        return auctions:SelectSellItem(link, itemID)
    end
    if auctions:IsString(link) then
        return auctions:SearchClickedItem(link)
    end
    if auctions:IsNumber(itemID) and itemID > 0 then
        local name = self:SafeCall(GetItemInfo, itemID)
        if not auctions:IsString(name) and C_Item then
            name = self:SafeCall(C_Item.GetItemNameByID, itemID)
        end
        return auctions:SearchClickedItem(nil, name)
    end
    return false
end

-- Separate right-button shield only while the original AH is parked.
-- Blizzard regards that frame as shown and would otherwise issue a
-- hidden native sell query. Left clicks and mouse motion pass through
-- to the untouched native ItemButton (including spell targeting).
local auctionContainerButtons = setmetatable({}, { __mode = "k" })
local auctionContainerGuards = setmetatable({}, { __mode = "k" })

local function RefreshAuctionContainerGuard(button)
    local auctions = UI:GetModule("Auctions")
    local active = auctions and auctions.ahOpen and auctions.nativeParking
        and not auctions.nativeMode
    local guard = auctionContainerGuards[button]
    if active and guard == nil and not InCombatLockdown() then
        guard = CreateFrame("Button", nil, button)
        guard:Hide()
        guard:SetAllPoints(button)
        guard:SetFrameLevel(button:GetFrameLevel() + 4)
        guard:RegisterForClicks("RightButtonUp")
        guard:EnableMouse(true)
        guard:EnableMouseMotion(false)
        -- Forever exposes SetPassThroughButtons. If configuration fails,
        -- leave the overlay hidden, never swallow native left clicks.
        local ok = guard.SetPassThroughButtons and pcall(
            guard.SetPassThroughButtons, guard,
            "LeftButton", "MiddleButton", "Button4", "Button5")
        if not ok then
            auctionContainerGuards[button] = false
            return
        end
        guard:SetScript("OnClick", function()
            local module = UI:GetModule("Auctions")
            if module and module.ahOpen and not module.nativeMode then
                module:SetStatus("Shift-click to search/select, or use Native AH.")
            end
        end)
        auctionContainerGuards[button] = guard
    end
    if guard then guard:SetShown(active and true or false) end
end

function Components:RefreshAuctionContainerGuards()
    UI:RunOutOfCombat("auction-container-guards", function()
        for button in pairs(auctionContainerButtons) do
            RefreshAuctionContainerGuard(button)
        end
    end)
end

function Components:CreateContainerItemButton(parent, options)
    options = options or {}

    local button = CreateFrame(
        "ItemButton",
        options.name,
        parent,
        options.template or "ContainerFrameItemButtonTemplate"
    )
    button.KamiNativeContainerSlot = true

    button:UnregisterAllEvents()

    if options.draggable ~= false then
        button:RegisterForDrag("LeftButton")
    end

    if options.onDragStart then
        button:HookScript("OnDragStart", options.onDragStart)
    end

    -- Never replace or call the native OnClick from addon Lua.
    -- The template must retain its secure spell/item action path.
    -- PreClick only records eligibility; PostClick handles the AH
    -- shortcut after Blizzard finishes its original action.
    local shiftSearch
    button:HookScript("PreClick", function(slot, mouseButton)
        shiftSearch = UI:CanAuctionItemSearch(mouseButton)
            and slot.KamiBoundBagID ~= nil and slot.KamiBoundSlotID ~= nil
    end)
    button:HookScript("PostClick", function(slot, mouseButton)
        local eligible = shiftSearch
        shiftSearch = nil
        if not eligible or not UI:CanAuctionItemSearch(mouseButton) then return end
        local auctions = UI:GetModule("Auctions")
        local handled
        if auctions.page == "Sell" and auctions.SelectSellSlot then
            handled = auctions:SelectSellSlot(
                slot.KamiBoundBagID, slot.KamiBoundSlotID)
        else
            local link = UI:SafeCall(C_Container.GetContainerItemLink,
                slot.KamiBoundBagID, slot.KamiBoundSlotID)
            handled = UI:TryAuctionItemSearch(mouseButton, link)
        end
        -- The native modified click can open StackSplit for this slot.
        -- Dismiss only its own popup when the AH handled the shortcut.
        if handled and StackSplitFrame and StackSplitFrame:IsShown()
            and StackSplitFrame.owner == slot then
            StackSplitFrame:Hide()
        end
    end)
    auctionContainerButtons[button] = true
    RefreshAuctionContainerGuard(button)

    button.KamiContainerTooltipAnchor =
        options.tooltipAnchor or "ANCHOR_CURSOR_RIGHT"

    if not Components.containerTooltipAnchorHookInstalled
        and hooksecurefunc
        and ContainerFrameItemButton_CalculateItemTooltipAnchors
    then
        Components.containerTooltipAnchorHookInstalled = true

        hooksecurefunc(
            "ContainerFrameItemButton_CalculateItemTooltipAnchors",
            function(itemButton, mainTooltip)
                local anchor = itemButton
                    and itemButton.KamiContainerTooltipAnchor

                if not anchor
                    or not mainTooltip
                    or mainTooltip ~= GameTooltip
                then
                    return
                end

                mainTooltip:SetOwner(itemButton, anchor)
            end
        )
    end

    self:StyleItemSlot(button, options)

    return button
end

function Components:CreateItemDisplayButton(parent, options)
    options = options or {}
    options.count = options.count ~= false
    options.createIcon = true

    local button = self:CreateItemSlot(parent, options)
    if button.RegisterForClicks then
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", function(slot, mouseButton)
            UI:TryAuctionItemSearch(mouseButton, slot.itemLink, slot.itemID)
        end)
    end

    button:SetScript("OnEnter", function(self)
        if not self.itemTooltip
            and not self.itemLink
            and not self.itemID
        then
            return
        end

        GameTooltip:SetOwner(
            self,
            options.tooltipAnchor or "ANCHOR_CURSOR_RIGHT"
        )

        local handled = false

        if self.itemTooltip then
            local ok, result = pcall(
                self.itemTooltip,
                GameTooltip,
                self
            )

            handled = ok and result ~= false
        end

        if not handled and self.itemLink then
            GameTooltip:SetHyperlink(self.itemLink)
            handled = true
        elseif not handled and self.itemID then
            if GameTooltip.SetItemByID then
                GameTooltip:SetItemByID(self.itemID)
            else
                GameTooltip:SetHyperlink(
                    "item:" .. tostring(self.itemID)
                )
            end

            handled = true
        end

        if handled then
            GameTooltip:Show()
        end
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    return button
end

-- Do not rely on ItemButton:SetAlpha() for search highlighting: Blizzard
-- may reset the parent alpha during ContainerFrameItemButton_Update. Apply
-- the same opacity to each KamiUI visual, including additive rarity/quest
-- glows, and restore them all to full opacity when the query clears.
local function SetItemSlotVisualAlpha(button, alpha)
    local icon = GetItemSlotIcon(button)

    if icon then icon:SetAlpha(alpha) end
    if button.Count then button.Count:SetAlpha(alpha) end
    if button.label then button.label:SetAlpha(alpha) end
    if button.KamiQuestBang then button.KamiQuestBang:SetAlpha(alpha) end
    if button.KamiBackground then button.KamiBackground:SetAlpha(alpha) end
    if button.KamiMetallicSlot then button.KamiMetallicSlot:SetAlpha(alpha) end
    if button.KamiRarityGlow then button.KamiRarityGlow:SetAlpha(alpha) end
    if button.KamiQuestGlow then button.KamiQuestGlow:SetAlpha(alpha) end
    if button.Cooldown then button.Cooldown:SetAlpha(alpha) end

    for _, edge in ipairs(button.KamiBorders or {}) do
        edge:SetAlpha(alpha)
    end
    for _, corner in ipairs(button.KamiBorderCorners or {}) do
        corner:SetAlpha(alpha)
    end

    local highlight = button.KamiItemHighlight
        or (button.GetHighlightTexture and button:GetHighlightTexture())
    if highlight then
        -- Preserve the native/KamiUI highlight's original transparency.
        if button.KamiSearchHighlightBaseAlpha == nil then
            button.KamiSearchHighlightBaseAlpha = highlight:GetAlpha()
        end
        highlight:SetAlpha(button.KamiSearchHighlightBaseAlpha * alpha)
    end
end

function Components:SetItemSlotData(button, data)
    if not button then
        return
    end

    data = data or {}

    local icon = GetItemSlotIcon(button)
    local alpha = data.alpha or 1

    button.KamiSearchAlpha = alpha
    button.itemID = data.itemID
    button.itemLink = data.link
    button.itemTooltip = data.tooltip
    -- Keep the parent neutral: live Blizzard item buttons may reset its alpha.
    -- The individual textures are dimmed explicitly below instead.
    button:SetAlpha(1)

    if icon then
        icon:SetTexture(data.icon)

        if icon.SetDesaturated then
            icon:SetDesaturated(data.desaturated == true)
        end
    end

    if button.Count then
        local count = data.count or 0
        local countText = data.countText

        if countText == nil then
            countText = count > 1 and tostring(count) or ""
        end

        button.Count:SetText(countText)

        if data.countColor then
            Styles:SetTextColor(button.Count, data.countColor)
        else
            Styles:SetTextColor(button.Count, Palette.text)
        end

        button.Count:Show()
    end

    if button.label then
        button.label:SetShown(not data.icon)
    end

    if data.borderColor then
        self:SetItemSlotBorderColor(button, data.borderColor)
    end

    UpdateQuestItemDecoration(button, data)
    self:RefreshItemSlotQuality(button, data)
    -- Apply last, after all native and custom slot decorations are updated.
    SetItemSlotVisualAlpha(button, alpha)
end

function Components:CreateCarrier(parent, id, shown)
    local carrier = CreateFrame("Frame", nil, parent)

    carrier:SetAllPoints(parent)

    if id ~= nil then
        carrier:SetID(id)
    end

    carrier:SetShown(shown ~= false)

    return carrier
end

-- Blizzard's name-only search can leave its own overlay on matching items,
-- even when KamiUI has already decided they should be fully visible.
-- Keep native search empty and handle highlighting entirely in KamiUI.
function Components:ClearNativeContainerSearch()
    if C_Container and C_Container.SetItemSearch then
        C_Container.SetItemSearch("")
    elseif SetItemSearch then
        SetItemSearch("")
    end
end

-- Search uses Blizzard's item name, class, subclass and equipment slot.
-- Item links work for live inventory and cached characters; the instant
-- API supplies category and slot data even without cached GetItemInfo.
local function SearchFieldMatches(value, needle)
    return UI:CanAccessValue(value)
        and type(value) == "string"
        and string.find(string.lower(value), needle, 1, true) ~= nil
end

-- Equip locations are tokens such as INVTYPE_HAND, not display text.
-- Resolve the native label (e.g. Hands) without matching raw token names.
local function SearchEquipSlotMatches(equipLoc, needle)
    if not UI:CanAccessValue(equipLoc) or type(equipLoc) ~= "string"
        or equipLoc == "INVTYPE_NON_EQUIP"
        or not equipLoc:match("^INVTYPE_[A-Z0-9_]+$") then
        return false
    end
    return SearchFieldMatches(_G[equipLoc], needle)
end

-- Cached item info can be absent even when an inventory snapshot still
-- contains the full hyperlink with the displayed item name.
local function GetItemLinkName(link)
    if type(link) ~= "string" or not UI:CanAccessValue(link) then
        return nil
    end

    return string.match(link, "|h%[([^%]]+)%]|h")
end

function Components:ItemMatchesSearch(itemName, itemLink, search)
    if type(search) ~= "string" or search == "" then
        return true
    end

    local needle = string.lower(search)
    if SearchFieldMatches(itemName, needle)
        or SearchFieldMatches(GetItemLinkName(itemLink), needle)
    then
        return true
    end

    local item = itemLink or itemName
    if not item or not UI:CanAccessValue(item) then
        return false
    end

    local getInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
    if getInfo then
        local ok, name, _, _, _, _, itemType, itemSubType, _, equipLoc =
            pcall(getInfo, item)
        if ok and (
            SearchFieldMatches(name, needle)
            or SearchFieldMatches(itemType, needle)
            or SearchFieldMatches(itemSubType, needle)
            or SearchEquipSlotMatches(equipLoc, needle)
        ) then
            return true
        end
    end

    local getInstant = GetItemInfoInstant
        or (C_Item and C_Item.GetItemInfoInstant)
    if getInstant then
        local ok, _, itemType, itemSubType, equipLoc =
            pcall(getInstant, item)
        if ok and (
            SearchFieldMatches(itemType, needle)
            or SearchFieldMatches(itemSubType, needle)
            or SearchEquipSlotMatches(equipLoc, needle)
        ) then
            return true
        end
    end

    -- Match display text only, not IDs, raw slot tokens or hyperlink codes.
    return false
end

-- Structural operation: establish a native container button's identity.
-- Assign secure attributes only once (or when genuinely rebinding OOC).
function Components:BindContainerSlot(button, bagID, slotID)
    if not button then return false end

    if button.KamiBoundBagID == bagID
        and button.KamiBoundSlotID == slotID
    then
        return true
    end

    if InCombatLockdown and InCombatLockdown() then
        return false
    end

    if button.SetBagID then
        button:SetBagID(bagID)
    elseif button.SetAttribute then
        button:SetAttribute("bagid", bagID)
    end
    button:SetID(slotID)

    if ContainerFrameItemButton_Update then
        ContainerFrameItemButton_Update(button)
    end

    button.KamiBoundBagID = bagID
    button.KamiBoundSlotID = slotID
    return true
end

-- Content-only operation: never changes bag/slot binding or geometry.
-- Safe to request during combat provided the item API exposes readable data.
function Components:RefreshContainerSlot(button, bagID, slotID, options)
    if not button
        or button.KamiBoundBagID ~= bagID
        or button.KamiBoundSlotID ~= slotID
    then
        return nil
    end

    options = options or {}
    self:SuppressItemButtonFlash(button)


    -- Avoid secret values in combat; leave the old visuals intact if
    -- the client does not expose this item's data to addon code.
    local ok, info = pcall(UI.GetContainerItemInfo, UI, bagID, slotID)
    if not ok or not UI:CanAccessValue(info)
        or (issecrettable and info and issecrettable(info))
    then
        return nil
    end

    if info then
        for _, key in ipairs({
            "itemName", "hyperlink", "itemID", "iconFileID",
            "stackCount", "quality", "isLocked",
        }) do
            if not UI:CanAccessValue(info[key]) then
                return nil
            end
        end
    end
    local questInfo

    if info
        and C_Container
        and C_Container.GetContainerItemQuestInfo
    then
        questInfo = UI:SafeCall(
            C_Container.GetContainerItemQuestInfo,
            bagID,
            slotID
        )
        if questInfo then
            if not UI:CanAccessValue(questInfo)
                or (issecrettable and issecrettable(questInfo))
            then
                questInfo = nil
            else
                for _, key in ipairs({
                    "isQuestItem", "questID", "isActive",
                }) do
                    if not UI:CanAccessValue(questInfo[key]) then
                        questInfo = nil
                        break
                    end
                end
            end
        end
    end

    -- Native tooltip/modified-click logic still depends on HasItem().
    -- Reconcile its ordinary Lua flag, without changing secure attributes.
    if button.SetHasItem then
        button:SetHasItem(info ~= nil)
    end
    -- Visual-only refreshes do not call the native container update.
    -- Keep its numeric count current independently of the Count widget.
    local stackCount = info and (info.stackCount or 1) or 0
    button.count = stackCount

    -- The Blizzard filter flag may remain set after Escape clears the
    -- search and only considers names. Use our own current query exclusively.
    local search = options.search or ""
    local filtered = info and search ~= ""
        and not self:ItemMatchesSearch(
            info.itemName,
            info.hyperlink or info.itemID,
            search
        ) or false

    self:SetItemSlotData(button, {
        link = info and info.hyperlink or nil,
        icon = info and info.iconFileID or nil,
        count = stackCount,
        quality = info and info.quality or nil,
        -- Keep the native button's itemID field unchanged by classification.
        questItemID = info and info.itemID,
        isQuestItem = questInfo and questInfo.isQuestItem,
        questID = questInfo and questInfo.questID,
        questActive = questInfo and questInfo.isActive,
        borderColor = options.borderColor,
        alpha = filtered and Components.SEARCH_DIM_ALPHA or 1.00,
        desaturated = info and info.isLocked == true or false,
    })

    if button.Cooldown then
        if info
            and C_Container
            and C_Container.GetContainerItemCooldown
        then
            local start, duration, enable =
                UI:SafeCall(
                    C_Container.GetContainerItemCooldown, bagID, slotID
                )

            if UI:CanAccessValue(start)
                and UI:CanAccessValue(duration)
                and UI:CanAccessValue(enable)
            then
                CooldownFrame_Set(
                    button.Cooldown,
                    start or 0,
                    duration or 0,
                    enable or 0
                )
            end
        else
            button.Cooldown:Clear()
        end
    end

    return info
end

-- Backwards-compatible entry point for any callers not yet migrated.
function Components:SetContainerItemSlotData(button, bagID, slotID, options)
    options = options or {}
    if not options.visualOnly
        and not self:BindContainerSlot(button, bagID, slotID)
    then
        return nil
    end
    return self:RefreshContainerSlot(button, bagID, slotID, options)
end

function Components:SetContainerSlotHighlight(
    buttons,
    bagID,
    shown
)
    for _, button in ipairs(buttons or {}) do
        if not button.KamiBagHighlight then
            local highlight = button:CreateTexture(
                nil,
                "ARTWORK",
                nil,
                7
            )
            highlight:SetPoint(
                "TOPLEFT",
                button,
                "TOPLEFT",
                1,
                -1
            )
            highlight:SetPoint(
                "BOTTOMRIGHT",
                button,
                "BOTTOMRIGHT",
                -1,
                1
            )
            highlight:SetColorTexture(1, 1, 1, 0.14)
            if button.KamiItemMask and highlight.AddMaskTexture then
                highlight:AddMaskTexture(button.KamiItemMask)
            end
            highlight:Hide()
            button.KamiBagHighlight = highlight
        end

        local buttonBagID = button.GetBagID
            and button:GetBagID()
            or button.bagID

        button.KamiBagHighlight:SetShown(
            shown and buttonBagID == bagID
        )
    end
end

function Components:LayoutItemGrid(buttons, parent, options)
    options = options or {}
    buttons = buttons or {}

    local columns = options.columns or 1
    local slotSize = options.slotSize or Styles.Metrics.itemSlotSize
    local spacing = options.spacing or 0
    local rows = math.max(1, math.ceil(#buttons / columns))

    for index, button in ipairs(buttons) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)

        button:ClearAllPoints()
        button:SetPoint(
            "TOPLEFT",
            parent,
            "TOPLEFT",
            column * (slotSize + spacing),
            -row * (slotSize + spacing)
        )
    end

    local width = columns * slotSize
        + (columns - 1) * spacing
    local height = rows * slotSize
        + (rows - 1) * spacing

    return width, height, rows
end

