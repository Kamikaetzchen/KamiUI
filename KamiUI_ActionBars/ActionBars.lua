local UI = KamiUI
local Styles = UI.Styles
local LAB = LibStub("LibActionButton-1.0")

local Module = UI:NewModule("ActionBars", "KamiUI_ActionBars")

local Layout = UI.Layout.ActionBars

Module.bottomInset = UI:GetBottomInset()
Module.bars = {}
Module.layoutPending = false
Module.bindingsPending = false
Module.blizzardHiddenFrames = setmetatable({}, { __mode = "k" })
local _, playerClass = UnitClass("player")

local cooldownFont = CreateFont("KamiUIActionBarCooldownFont")
local cooldownFontSmall = CreateFont("KamiUIActionBarCooldownFontSmall")
local cooldownFontPath, _, cooldownFontFlags = GameFontNormalLarge:GetFont()

cooldownFont:SetFont(cooldownFontPath, Styles.FontSize.ActionBars.cooldown, "THICKOUTLINE")
cooldownFont:SetTextColor(1.00, 0.12, 0.12, 1)
cooldownFont:SetShadowColor(1, 1, 1, 0.85)
cooldownFont:SetShadowOffset(1, -1)

cooldownFontSmall:SetFont(cooldownFontPath, Styles.FontSize.ActionBars.cooldownSmall, "THICKOUTLINE")
cooldownFontSmall:SetTextColor(1.00, 0.12, 0.12, 1)
cooldownFontSmall:SetShadowColor(1, 1, 1, 0.85)
cooldownFontSmall:SetShadowOffset(1, -1)

local BAR_DEFS = {
    {
        id = 1,
        page = 1,
        count = 12,
        binding = "ACTIONBUTTON%d",
        layout = "primary",
        row = 1,
        paged = true,
    },
    {
        id = 2,
        page = 6,
        count = 12,
        binding = "MULTIACTIONBAR1BUTTON%d",
        layout = "primary",
        row = 2,
    },
    {
        id = 3,
        page = 5,
        count = 12,
        binding = "MULTIACTIONBAR2BUTTON%d",
        layout = "primary",
        row = 3,
    },
    {
        id = 4,
        page = 3,
        count = 12,
        binding = "MULTIACTIONBAR3BUTTON%d",
        layout = "primary",
        row = 4,
    },
    {
        id = 5,
        page = 4,
        count = 12,
        binding = "MULTIACTIONBAR4BUTTON%d",
        layout = "secondaryGrid",
    },
    {
        id = 6,
        page = 13,
        count = 8,
        binding = "MULTIACTIONBAR5BUTTON%d",
        layout = "secondaryRow",
    },
}

local function HideTexture(texture)
    if texture then
        texture:SetAlpha(0)
    end
end

local function CreateButtonChrome(button)
    if button.KamiBackground then
        return
    end

    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetDrawLayer("BACKGROUND", -8)
    background:SetAllPoints()
    background:SetColorTexture(0.025, 0.025, 0.025, 0.30)
    button.KamiBackground = background

    Styles:CreateBorder(button, {
        key = "KamiBorder",
        color = { 0, 0, 0, 1 },
    })
end

local function GetButtonIcon(button)
    return button.icon
        or button.Icon
        or _G[button:GetName() .. "Icon"]
end

local function StyleIcon(button)
    local icon = GetButtonIcon(button)
    if not icon then
        return
    end

    if button.IconMask and icon.RemoveMaskTexture then
        icon:RemoveMaskTexture(button.IconMask)
    end

    icon:SetDrawLayer("ARTWORK", 0)
    icon:ClearAllPoints()
    icon:SetAllPoints(button)
    icon:SetTexCoord(
        Layout.ICON_ZOOM,
        1 - Layout.ICON_ZOOM,
        Layout.ICON_ZOOM,
        1 - Layout.ICON_ZOOM
    )
end

local function StyleCooldown(cooldown, button)
    if not cooldown then
        return
    end

    cooldown:ClearAllPoints()
    cooldown:SetAllPoints(button)
    cooldown:SetHideCountdownNumbers(false)

    if cooldown.SetCountdownFont then
        cooldown:SetCountdownFont(
            button:GetWidth() <= Layout.SECONDARY_BUTTON_SIZE
                and "KamiUIActionBarCooldownFontSmall"
                or "KamiUIActionBarCooldownFont"
        )
    end
end

-- Display the GCD above the normal action cooldown. Forever does not
-- provide the GCD through spell 61304, so real action slots are the fallback.
-- Never perform arithmetic on protected cooldown timestamps.
local GCD_SPELL_ID = 61304

local function SetupGCDSwipe(button)
    if button.KamiGCDSwipe then return end

    local swipe = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    swipe:SetAllPoints(button)
    swipe:SetFrameLevel(button:GetFrameLevel() + 5)
    swipe:SetDrawSwipe(true)
    swipe:SetDrawEdge(false)
    swipe:SetDrawBling(false)
    swipe:SetSwipeColor(0, 0, 0, 0.65)
    swipe:SetHideCountdownNumbers(true)
    swipe:EnableMouse(false)
    swipe:Hide()
    button.KamiGCDSwipe = swipe

    -- Keep cooldown text above Spell Metrics (+20), which remains visible
    -- beneath it. The separate GCD swipe stays behind both at +5.
    if button.cooldown then
        button.cooldown:SetFrameLevel(button:GetFrameLevel() + 21)
    end
end

-- Only use an actual GCD. Other spells may have much longer
-- cooldowns, which must not be drawn over the entire action bar.
local function ReadGCDCooldown(info, durationObject)
    if not info or info.isActive == false then
        return nil
    end

    local start, seconds
    if UI:CanAccessValue(info.startTime)
        and UI:CanAccessValue(info.duration)
    then
        start, seconds = info.startTime, info.duration
    end

    local shortCooldown = type(start) == "number" and start > 0
        and type(seconds) == "number" and seconds > 0
        and seconds <= 2.5

    if info.isOnGCD == false
        or (info.isOnGCD ~= true and not shortCooldown)
        or (type(seconds) == "number" and seconds > 2.5)
    then
        return nil
    end

    if not durationObject and not shortCooldown then
        return nil
    end

    return true, durationObject, start, seconds
end

local lastCastSpellID

local function GetGCDState()
    -- Blizzard's GCD dummy spell 61304 returns nil on this Forever build.
    -- Keep it for clients where it is implemented, then try real actions.
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(GCD_SPELL_ID)
        local durationObject = C_Spell.GetSpellCooldownDuration
            and C_Spell.GetSpellCooldownDuration(GCD_SPELL_ID)
        if info and info.isActive == true then
            local start, seconds
            if UI:CanAccessValue(info.startTime)
                and UI:CanAccessValue(info.duration)
            then
                start, seconds = info.startTime, info.duration
            end
            return true, durationObject, start, seconds
        end
    end

    -- A real action's cooldown includes the GCD by default. Prefer the
    -- engine-provided DurationObject, so secret timestamps are never used
    -- for addon-side arithmetic.
    if C_ActionBar and C_ActionBar.GetActionCooldown then
        for _, bar in pairs(Module.bars) do
            for _, button in ipairs(bar.buttons) do
                local slot = button._state_action
                if type(slot) == "number" and UI:CanAccessValue(slot)
                    and slot > 0
                then
                    local info = C_ActionBar.GetActionCooldown(slot)
                    local durationObject
                    if info and C_ActionBar.GetActionCooldownDuration then
                        durationObject =
                            C_ActionBar.GetActionCooldownDuration(slot)
                    end
                    local active, object, start, seconds =
                        ReadGCDCooldown(info, durationObject)
                    if active then
                        return true, object, start, seconds
                    end
                end
            end
        end
    end

    -- A cast need not occupy an action bar slot (e.g. spellbook casting).
    if lastCastSpellID and C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(lastCastSpellID)
        local durationObject = info and C_Spell.GetSpellCooldownDuration
            and C_Spell.GetSpellCooldownDuration(lastCastSpellID)
        local active, object, start, seconds =
            ReadGCDCooldown(info, durationObject)
        if active then
            return true, object, start, seconds
        end
    end

    return false
end

-- Share Forever's action-based GCD fallback with Auto Equip.
-- Do not expose cooldown timestamps: some are secret in combat.
function Module:IsGlobalCooldownActive()
    return select(1, GetGCDState()) == true
end

local spellGCDCache = {}

local function UsesSpellGCD(spellID)
    if not UI:CanAccessValue(spellID) or type(spellID) ~= "number"
        or spellID <= 0 then return true end
    local usesGCD = spellGCDCache[spellID]
    if usesGCD == nil then
        local _, gcd = UI:SafeCall(GetSpellBaseCooldown, spellID)
        if not UI:CanAccessValue(gcd) or type(gcd) ~= "number"
            or gcd < 0 then return true end
        usesGCD = gcd > 0
        spellGCDCache[spellID] = usesGCD
    end
    return usesGCD
end

local function ActionUsesGCD(button)
    local slot = button._state_action
    if not UI:CanAccessValue(slot) or type(slot) ~= "number"
        or slot <= 0 then return true end
    local kind, id = UI:SafeCall(GetActionInfo, slot)
    if UI:CanAccessValue(kind) and kind == "spell" then
        return UsesSpellGCD(id)
    end
    -- Preserve existing behavior for macros, items and unknown actions.
    return true
end

local function UpdateGCDSwipes()
    local active, durationObject, start, seconds = GetGCDState()
    for _, bar in pairs(Module.bars) do
        for _, button in ipairs(bar.buttons) do
            local swipe = button.KamiGCDSwipe
            if swipe then
                local showGCD = active and ActionUsesGCD(button)
                if showGCD and durationObject then
                    swipe:SetCooldownFromDurationObject(durationObject, true)
                    swipe:Show()
                elseif showGCD and type(start) == "number"
                    and type(seconds) == "number"
                then
                    -- The cooldown values have already passed access checks.
                    swipe:SetCooldown(start, seconds)
                    swipe:Show()
                else
                    swipe:Clear()
                    swipe:Hide()
                end
            end
        end
    end
end

local function FitStateTexture(texture, button)
    if not texture then
        return
    end

    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
    texture:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
end

local function StyleButton(button, size)
    button:SetSize(size, size)

    CreateButtonChrome(button)

    HideTexture(button.NormalTexture or button:GetNormalTexture())
    HideTexture(button.SlotBackground)
    HideTexture(button.SlotArt)
    HideTexture(button.Border)
    HideTexture(button.IconBorder)
    HideTexture(button.NewActionTexture)
    HideTexture(button.SpellHighlightTexture)

    FitStateTexture(
        button.HighlightTexture or button:GetHighlightTexture(),
        button
    )
    local pushed = button.PushedTexture or button:GetPushedTexture()
    FitStateTexture(pushed, button)

    if pushed and pushed.SetAtlas then
        pushed:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover", false)
        pushed:SetVertexColor(1, 0.82, 0.20, 1)
    end

    FitStateTexture(
        button.CheckedTexture or button:GetCheckedTexture(),
        button
    )

    StyleIcon(button)
    StyleCooldown(button.cooldown, button)
    -- Preserve the clock-like GCD / spell cooldown animation.
    if button.cooldown then
        button.cooldown:SetDrawSwipe(true)
        button.cooldown:SetSwipeColor(0, 0, 0, 0.65)
    end
    StyleCooldown(button.lossOfControlCooldown, button)
    StyleCooldown(button.chargeCooldown, button)
end

-- Blizzard Quick Keybind Mode only listens to buttons exposing a binding
-- commandName and a hover target. LAB provides neither integration.
-- Use an input-only overlay while the editor is open, so mouse clicks
-- cannot accidentally activate the underlying secure action button.
local quickKeybindOverlays = {}

local function QuickKeybindOpen()
    return QuickKeybindFrame and QuickKeybindFrame:IsShown()
end

local function ShowQuickKeybindOverlays(show)
    if InCombatLockdown and InCombatLockdown() then return end

    for _, overlay in ipairs(quickKeybindOverlays) do
        overlay:SetShown(show)
    end
end

local function AttachQuickKeybindFrame()
    local frame = QuickKeybindFrame

    if not frame or Module.quickKeybindFrame == frame then return end

    Module.quickKeybindFrame = frame
    frame:HookScript("OnShow", function()
        ShowQuickKeybindOverlays(true)
    end)
    frame:HookScript("OnHide", function()
        ShowQuickKeybindOverlays(false)
    end)

    if frame:IsShown() then
        ShowQuickKeybindOverlays(true)
    end
end

local function CreateQuickKeybindOverlay(button, command)
    local overlay = CreateFrame("Button", nil, button)
    overlay:SetAllPoints(button)
    overlay:SetFrameLevel(button:GetFrameLevel() + 20)
    overlay:EnableMouse(true)
    overlay:EnableMouseWheel(true)
    overlay:RegisterForClicks("AnyUp")
    overlay.commandName = command

    local highlight = overlay:CreateTexture(nil, "OVERLAY")
    highlight:SetAllPoints(overlay)
    highlight:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.65)

    -- QuickKeybindFrame:OnKeyDown calls this on its selected button.
    -- Reuse Blizzard's tooltip implementation without replacing any of
    -- the secure LAB button's existing scripts or methods.
    function overlay:QuickKeybindButtonSetTooltip(...)
        local mixin = QuickKeybindButtonTemplateMixin
        if mixin and mixin.QuickKeybindButtonSetTooltip then
            mixin.QuickKeybindButtonSetTooltip(self, ...)
        end
    end

    overlay:SetScript("OnEnter", function(self)
        if not QuickKeybindOpen() then return end
        GameTooltip:Hide()
        QuickKeybindFrame:SetSelected(self.commandName, self)
        self:QuickKeybindButtonSetTooltip()
    end)
    overlay:SetScript("OnLeave", function(self)
        if QuickKeybindFrame
            and QuickKeybindFrame.mouseOverButton == self then
            QuickKeybindFrame:SetSelected(nil, nil)
        end
        if QuickKeybindTooltip then QuickKeybindTooltip:Hide() end
    end)
    overlay:SetScript("OnClick", function(_, mouseButton)
        if QuickKeybindOpen()
            and mouseButton ~= "LeftButton"
            and mouseButton ~= "RightButton" then
            QuickKeybindFrame:OnKeyDown(mouseButton)
        end
    end)
    overlay:SetScript("OnMouseWheel", function(_, delta)
        if QuickKeybindOpen() then
            QuickKeybindFrame:OnMouseWheel(delta)
        end
    end)

    overlay:Hide()
    quickKeybindOverlays[#quickKeybindOverlays + 1] = overlay
end

local function NewLABConfig(binding)
    return {
        showGrid = false,
        tooltip = "enabled",
        flyoutDirection = "UP",
        -- These buttons always represent real action slots, including
        -- paged druid/rogue/warrior bars. Register them with Blizzard so
        -- the native cooldown/GCD swipe is driven for every visible action.
        actionButtonUI = true,
        spellCastVFX = false,
        cooldownCount = true,
        keyBoundTarget = binding,
        keyBoundClickButton = "Keybind",
        hideElements = {
            macro = false,
            hotkey = false,
            equipped = true,
            border = true,
            borderIfEmpty = true,
        },
    }
end

local function BuildMainPageDriver()
    local _, class = UnitClass("player")
    local states = {
        "[overridebar][possessbar][shapeshift]possess",
        "[bar:2]2",
        "[bar:3]3",
        "[bar:4]4",
        "[bar:5]5",
        "[bar:6]6",
    }

    if class == "DRUID" then
        table.insert(states, "[bonusbar:1]7")
        table.insert(states, "[bonusbar:3]9")
    elseif class == "ROGUE" then
        table.insert(states, "[bonusbar:1]7")
    elseif class == "WARRIOR" then
        table.insert(states, "[bonusbar:1]7")
        table.insert(states, "[bonusbar:2]8")
        table.insert(states, "[bonusbar:3]9")
    end

    table.insert(states, "1")
    return table.concat(states, ";")
end

local function ConfigurePagedHeader(header)
    header:SetAttribute("_onstate-page", [[
        if newstate == "possess" then
            if HasVehicleActionBar() then
                newstate = GetVehicleBarIndex()
            elseif HasOverrideActionBar() then
                newstate = GetOverrideBarIndex()
            elseif HasTempShapeshiftActionBar() then
                newstate = GetTempShapeshiftBarIndex()
            elseif HasBonusActionBar() then
                newstate = GetBonusBarIndex()
            else
                newstate = 1
            end
        end

        self:SetAttribute("state", newstate)
        control:ChildUpdate("state", newstate)
    ]])

    RegisterStateDriver(header, "page", BuildMainPageDriver())
end

local function UpdateEquippedIndicator(button)
    local indicator = button.KamiEquippedIndicator
    if indicator then
        indicator:SetShown(button:IsEquipped() and true or false)
    end
end

local function UpdateEquippedIndicators()
    for _, bar in pairs(Module.bars) do
        for _, button in ipairs(bar.buttons) do
            UpdateEquippedIndicator(button)
        end
    end
end

local function CreateActionBar(def)
    local header = CreateFrame(
        "Frame",
        "KamiUIActionBar" .. def.id,
        UIParent,
        "SecureHandlerStateTemplate"
    )
    header:SetSize(1, 1)

    local bar = {
        def = def,
        frame = header,
        buttons = {},
    }

    for index = 1, def.count do
        local name = string.format("KamiUIActionBar%dButton%d", def.id, index)
        local button = LAB:CreateButton(
            def.id * 100 + index,
            name,
            header,
            NewLABConfig(string.format(def.binding, index))
        )

        if def.paged then
            button:SetState(0, "action", index)

            for page = 1, 18 do
                button:SetState(
                    page,
                    "action",
                    (page - 1) * 12 + index
                )
            end
        else
            button:SetState(
                0,
                "action",
                (def.page - 1) * 12 + index
            )
        end

        button:SetAttribute("buttonlock", false)
        button:SetAttribute("unlockedpreventdrag", true)

        StyleButton(
            button,
            def.layout == "primary"
                and Layout.BUTTON_SIZE
                or Layout.SECONDARY_BUTTON_SIZE
        )
        -- Independent of the native border hidden by KamiUI's skin.
        local indicator = CreateFrame("Frame", nil, button)
        indicator:SetAllPoints(button)
        indicator:SetFrameLevel(button:GetFrameLevel() + 5)
        Styles:CreateBorder(indicator, {
            color = { 0, 1, 0, 1 },
        })
        indicator:Hide()
        button.KamiEquippedIndicator = indicator
        SetupGCDSwipe(button)
        CreateQuickKeybindOverlay(
            button, string.format(def.binding, index))

        -- StyleButton must not force empty LAB buttons visible.
        button:UpdateAction(true)
        UpdateEquippedIndicator(button)

        bar.buttons[index] = button
    end

    if def.paged then
        ConfigurePagedHeader(header)
    end

    Module.bars[def.id] = bar
    return bar
end

local function LayoutPrimaryBar(bar)
    local nextButton
    local y = Layout.OFFSET_Y
        + Module.bottomInset
        + ((bar.def.row - 1) * Layout.BUTTON_SIZE)

    for index = #bar.buttons, 1, -1 do
        local button = bar.buttons[index]
        button:ClearAllPoints()

        if nextButton then
            button:SetPoint(
                "RIGHT",
                nextButton,
                "LEFT",
                -Layout.BUTTON_SPACING,
                0
            )
        else
            button:SetPoint(
                "BOTTOMRIGHT",
                UIParent,
                "BOTTOMRIGHT",
                Layout.OFFSET_X,
                y
            )
        end

        nextButton = button
    end
end

local function LayoutBar5(bar)
    local bar4 = Module.bars[4]
    if not bar4 then
        return
    end

    local bar4Right = bar4.buttons[12]

    for row = 1, 2 do
        local rightIndex = row * 6
        local nextButton

        for index = rightIndex, rightIndex - 5, -1 do
            local button = bar.buttons[index]
            button:ClearAllPoints()

            if nextButton then
                button:SetPoint("RIGHT", nextButton, "LEFT", 0, 0)
            elseif row == 1 then
                button:SetPoint(
                    "BOTTOMRIGHT",
                    bar4Right,
                    "TOPRIGHT",
                    0,
                    0
                )
            else
                button:SetPoint(
                    "BOTTOMRIGHT",
                    bar.buttons[6],
                    "TOPRIGHT",
                    0,
                    0
                )
            end

            nextButton = button
        end
    end
end

local function LayoutBar6(bar)
    local bar4 = Module.bars[4]
    if not bar4 then
        return
    end

    local previous
    local bar4Left = bar4.buttons[1]

    for index, button in ipairs(bar.buttons) do
        button:ClearAllPoints()

        if previous then
            button:SetPoint("LEFT", previous, "RIGHT", 0, 0)
        else
            button:SetPoint(
                "BOTTOMLEFT",
                bar4Left,
                "TOPLEFT",
                0,
                0
            )
        end

        previous = button
    end
end

local function AnchorSecondaryTooltip(button)
    if not GameTooltip:IsForbidden() and GameTooltip:IsOwned(button) then
        GameTooltip:SetAnchorType(Styles.Tooltip.anchor)
    end
end

local function CreatePetBar()
    if Module.petBar or not PetActionButtonMixin then
        return
    end

    local frame = CreateFrame(
        "Frame",
        "KamiUIPetActionBar",
        UIParent,
        "SecureHandlerStateTemplate"
    )
    frame:SetSize(Layout.SECONDARY_BUTTON_SIZE * 10, Layout.SECONDARY_BUTTON_SIZE)

    local buttons = {}

    for index = 1, 10 do
        local button = CreateFrame(
            "CheckButton",
            "KamiUIPetActionButton" .. index,
            frame,
            "PetActionButtonTemplate"
        )
        button:SetID(index)
        button.index = index
        button:SetSize(Layout.SECONDARY_BUTTON_SIZE, Layout.SECONDARY_BUTTON_SIZE)

        -- Preserve the native tooltip content and re-anchor after hover
        -- and native tooltip refreshes, without calling SetOwner again.
        button:HookScript("OnEnter", AnchorSecondaryTooltip)
        if type(button.OnEnter) == "function" then
            hooksecurefunc(button, "OnEnter", AnchorSecondaryTooltip)
        end

        button:RegisterForDrag("LeftButton", "RightButton")
        button:SetScript("OnDragStart", function(self)
            if InCombatLockdown and InCombatLockdown() then
                return
            end

            -- Match our unlocked regular action bars.
            self:SetChecked(false)
            PickupPetAction(self:GetID())
        end)

        button:SetScript("OnReceiveDrag", function(self)
            if InCombatLockdown and InCombatLockdown() then
                return
            end

            if GetCursorInfo() == "petaction" then
                self:SetChecked(false)
                PickupPetAction(self:GetID())
            end
        end)

        if button.AutoCastOverlay then
            local autoCast = button.AutoCastOverlay
            autoCast:ClearAllPoints()
            autoCast:SetPoint("TOPLEFT", button, "TOPLEFT", 1, -1)
            autoCast:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
            autoCast:SetFrameLevel(button:GetFrameLevel() + 5)

            if autoCast.Shine then
                autoCast.Shine:ClearAllPoints()
                autoCast.Shine:SetPoint(
                    "TOPLEFT",
                    autoCast,
                    "TOPLEFT",
                    -4,
                    4
                )
                autoCast.Shine:SetPoint(
                    "BOTTOMRIGHT",
                    autoCast,
                    "BOTTOMRIGHT",
                    4,
                    -4
                )
            end

            if autoCast.Mask then
                autoCast.Mask:ClearAllPoints()
                autoCast.Mask:SetPoint(
                    "TOPLEFT",
                    autoCast,
                    "TOPLEFT",
                    2,
                    -2
                )
                autoCast.Mask:SetPoint(
                    "BOTTOMRIGHT",
                    autoCast,
                    "BOTTOMRIGHT",
                    -2,
                    2
                )
            end

            if autoCast.Corners then
                autoCast.Corners:ClearAllPoints()
                autoCast.Corners:SetAllPoints(autoCast)
            end

            autoCast:Hide()
        end

        StyleButton(button, Layout.SECONDARY_BUTTON_SIZE)

        local checked = button.CheckedTexture or button:GetCheckedTexture()
        if checked then
            checked:ClearAllPoints()
            checked:SetPoint("TOPLEFT", button, "TOPLEFT", -1, 1)
            checked:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
        end

        if index == 1 then
            button:SetPoint("LEFT", frame, "LEFT", 0, 0)
        else
            button:SetPoint("LEFT", buttons[index - 1], "RIGHT", 0, 0)
        end

        buttons[index] = button
    end

    frame.buttons = buttons
    RegisterStateDriver(frame, "visibility", "[nopet]hide;show")

    Module.petBar = frame
end

local function UpdatePetBar()
    local frame = Module.petBar
    if not frame then
        return
    end

    local cursorType = UI:SafeCall(GetCursorInfo)
    local showGrid = UI:CanAccessValue(cursorType)
        and cursorType == "petaction"
        and not (InCombatLockdown and InCombatLockdown())

    for index, button in ipairs(frame.buttons) do
        local name, texture, isToken, isActive, autoCastAllowed,
            autoCastEnabled = GetPetActionInfo(index)

        if isToken then
            button.icon:SetTexture(texture and _G[texture])
            button.tooltipName = name and _G[name]
        else
            button.icon:SetTexture(texture)
            button.tooltipName = name
        end

        button.icon:SetShown(texture ~= nil)
        -- Alpha keeps empty slots available as drop targets without
        -- changing protected button visibility or layout in combat.
        if UI:CanAccessValue(texture) then
            button:SetAlpha((texture ~= nil or showGrid) and 1 or 0)
        end
        button:SetChecked(isActive and true or false)
        if button.AutoCastOverlay then
            button.AutoCastOverlay:SetShown(autoCastAllowed and true or false)
            button.AutoCastOverlay:ShowAutoCastEnabled(
                autoCastEnabled and true or false
            )
        end

        if texture then
            local usable = not GetPetActionSlotUsable
                or GetPetActionSlotUsable(index)
            button.icon:SetVertexColor(
                usable and 1 or 0.4,
                usable and 1 or 0.4,
                usable and 1 or 0.4
            )
        end

        local start, duration, enable = GetPetActionCooldown(index)
        CooldownFrame_Set(button.cooldown, start, duration, enable)

        -- Match Blizzard's pet bar cooldown refresh for the hovered
        -- button. Its existing OnEnter hook preserves the cursor anchor.
        if not GameTooltip:IsForbidden()
            and GameTooltip:IsShown()
            and GameTooltip:IsOwned(button)
            and type(button.OnEnter) == "function" then
            button:OnEnter(button)
        end
    end
end

local function LayoutPetBar()
    if not Module.petBar then
        return
    end

    Module.petBar:ClearAllPoints()

    if KamiUIPlayerFrame then
        Module.petBar:SetPoint(
            "TOPLEFT",
            KamiUIPlayerFrame,
            "BOTTOMLEFT",
            51,
            -2
        )
    else
        Module.petBar:SetPoint(
            "TOP",
            UIParent,
            "CENTER",
            0,
            -260
        )
    end
end

-- Forever ships the Wrath-style MultiCast bar. Reuse its native buttons,
-- pages, flyouts and secure casting rather than recreating totem actions.
-- Blizzard's default parent (MainMenuBar) is hidden by KamiUI, so the
-- native bar must be detached before it can appear.
local function CreateTotemBar()
    if playerClass ~= "SHAMAN" or Module.totemBar then return end
    local native = MultiCastActionBarFrame
    if not native or not MultiCastSummonSpellButton
        or not MultiCastRecallSpellButton then
        return
    end

    -- Blizzard's root is Edit Mode-managed and may move during combat.
    -- Move only its native secure buttons/pages to a stationary holder.
    -- Leave the Blizzard backend alive to manage spells and page changes.
    local visual = CreateFrame("Frame", "KamiUITotemBar", UIParent)
    visual:SetSize(Layout.SECONDARY_BUTTON_SIZE * 6,
        Layout.SECONDARY_BUTTON_SIZE)
    visual:Hide()

    for page = 1, 3 do
        local pageFrame = _G["MultiCastActionPage" .. page]
        if pageFrame then pageFrame:SetParent(visual) end
    end
    for index = 1, 4 do
        local slot = _G["MultiCastSlotButton" .. index]
        if slot then slot:SetParent(visual) end
    end
    MultiCastRecallSpellButton:SetParent(visual)
    MultiCastSummonSpellButton:SetParent(visual)
    if MultiCastFlyoutFrame then
        MultiCastFlyoutFrame:SetParent(visual)
    end
    if MultiCastFlyoutFrameOpenButton then
        MultiCastFlyoutFrameOpenButton:SetParent(visual)
    end

    -- Native frame stays visible for Blizzard's update logic, but its
    -- own coordinates and animations no longer move the visible buttons.
    native:SetAlpha(0)
    native:EnableMouse(false)
    Module.totemBar = native
    Module.totemVisual = visual

    local function StyleNative(button)
        if not button or button.KamiTotemStyled then return end
        button.KamiTotemStyled = true
        StyleButton(button, Layout.SECONDARY_BUTTON_SIZE)
        HideTexture(button.overlayTex)
        HideTexture(button.Overlay)
    end

    StyleNative(MultiCastSummonSpellButton)
    StyleNative(MultiCastRecallSpellButton)
    for index = 1, 12 do
        StyleNative(_G["MultiCastActionButton" .. index])
    end
    for index = 1, 4 do
        local slot = _G["MultiCastSlotButton" .. index]
        if slot and not slot.KamiTotemStyled then
            slot.KamiTotemStyled = true
            slot:SetSize(Layout.SECONDARY_BUTTON_SIZE,
                Layout.SECONDARY_BUTTON_SIZE)
            CreateButtonChrome(slot)
            HideTexture(slot.overlay)
            -- The slot's native background is visible when no totem is
            -- selected. Keep that indicator and Blizzard's flyout handling.
        end
    end
end

local function LayoutTotemBar()
    local visual = Module.totemVisual
    local bar4 = Module.bars[4]
    if not visual or not bar4 then return end
    local size = Layout.SECONDARY_BUTTON_SIZE

    -- Never position Blizzard's Edit Mode root here.
    visual:ClearAllPoints()
    visual:SetSize(size * 6, size)
    visual:SetPoint("BOTTOMLEFT", bar4.buttons[1], "TOPLEFT", 0, 0)

    -- F1-F4: totems; F5: Recall; F6: Call (with Blizzard's set flyout).
    for index = 1, 4 do
        local slot = _G["MultiCastSlotButton" .. index]
        if slot then
            slot:ClearAllPoints()
            slot:SetPoint("BOTTOMLEFT", visual, "BOTTOMLEFT",
                size * (index - 1), 0)
        end
    end

    for page = 1, 3 do
        local pageFrame = _G["MultiCastActionPage" .. page]
        if pageFrame then
            pageFrame:ClearAllPoints()
            pageFrame:SetSize(size * 4, size)
            pageFrame:SetPoint("BOTTOMLEFT", visual, "BOTTOMLEFT",
                0, 0)
        end
        for slot = 1, 4 do
            local button = _G["MultiCastActionButton" ..
                ((page - 1) * 4 + slot)]
            if button and pageFrame then
                button:ClearAllPoints()
                button:SetPoint("BOTTOMLEFT", pageFrame,
                    "BOTTOMLEFT", (slot - 1) * size, 0)
            end
        end
    end

    MultiCastRecallSpellButton:ClearAllPoints()
    MultiCastRecallSpellButton:SetPoint("BOTTOMLEFT",
        visual, "BOTTOMLEFT", size * 4, 0)

    MultiCastSummonSpellButton:ClearAllPoints()
    MultiCastSummonSpellButton:SetPoint("BOTTOMLEFT",
        visual, "BOTTOMLEFT", size * 5, 0)
end

local function TotemBarAvailable()
    if not Module.totemBar then return false end
    if HasMultiCastActionBar then
        return HasMultiCastActionBar() and true or false
    end
    return (Module.totemBar.numActiveSlots or 0) > 0
end

local function CreateStanceBar()
    if Module.stanceBar or not StanceButtonMixin then
        return
    end

    local frame = CreateFrame("Frame", "KamiUIStanceBar", UIParent)
    frame:SetSize(Layout.SECONDARY_BUTTON_SIZE * 10, Layout.SECONDARY_BUTTON_SIZE)
    frame.buttons = {}

    for index = 1, 10 do
        local button = CreateFrame(
            "CheckButton",
            "KamiUIStanceButton" .. index,
            frame,
            "StanceButtonTemplate"
        )
        button:SetID(index)
        button.index = index
        button:SetSize(Layout.SECONDARY_BUTTON_SIZE, Layout.SECONDARY_BUTTON_SIZE)

        -- Native stance hover and UpdateTooltip use this mixin method.
        -- Keep the content and only replace the anchor after refresh.
        button:HookScript("OnEnter", AnchorSecondaryTooltip)
        if type(button.StanceButtonMixin_OnEnter) == "function" then
            hooksecurefunc(
                button,
                "StanceButtonMixin_OnEnter",
                AnchorSecondaryTooltip
            )
        end

        -- Keep Blizzard's inherited StanceButtonTemplate click handler.
        -- Replacing it with addon Lua taints CastShapeshiftForm.
        StyleButton(button, Layout.SECONDARY_BUTTON_SIZE)

        frame.buttons[index] = button
    end

    Module.stanceBar = frame
end

local function UpdateStanceState()
    local frame = Module.stanceBar
    if not frame then
        return
    end

    local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0

    -- These are visual state updates only. Blizzard updates the same properties
    -- on StanceButtonTemplate in combat, so keep them separate from protected
    -- layout/show/hide changes.
    for index, button in ipairs(frame.buttons) do
        if index <= count then
            local texture, isActive, isCastable = GetShapeshiftFormInfo(index)

            button.icon:SetTexture(texture)
            button.icon:SetShown(texture ~= nil)
            button.icon:SetVertexColor(
                isCastable and 1 or 0.4,
                isCastable and 1 or 0.4,
                isCastable and 1 or 0.4
            )
            button:SetChecked(isActive and true or false)

            local start, duration, enable = GetShapeshiftFormCooldown(index)
            CooldownFrame_Set(button.cooldown, start, duration, enable)
        end
    end
end

local function UpdateStanceBar()
    local frame = Module.stanceBar
    if not frame then
        return
    end

    UpdateStanceState()

    if InCombatLockdown and InCombatLockdown() then
        Module.layoutPending = true
        return
    end

    local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    local previous

    for index, button in ipairs(frame.buttons) do
        if index <= count then
            button:ClearAllPoints()
            if previous then
                button:SetPoint("LEFT", previous, "RIGHT", 0, 0)
            else
                local bar4 = Module.bars[4]
                if bar4 then
                    button:SetPoint(
                        "BOTTOMLEFT",
                        bar4.buttons[1],
                        "TOPLEFT",
                        0,
                        0
                    )
                end
            end

            button:Show()
            previous = button
        else
            button:Hide()
        end
    end

    local totems = count == 0 and playerClass == "SHAMAN"
        and TotemBarAvailable()
    frame:SetShown(count > 0)

    local bar6 = Module.bars[6]
    if bar6 then
        bar6.frame:SetShown(count == 0 and not totems)
    end
    if Module.totemVisual then
        Module.totemVisual:SetShown(totems)
    end
    Module.secondaryMode = count > 0 and "stance"
        or totems and "totem" or "bar6"
end

local function LayoutBars()
    for _, bar in pairs(Module.bars) do
        if bar.def.layout == "primary" then
            LayoutPrimaryBar(bar)
        elseif bar.def.layout == "secondaryGrid" then
            LayoutBar5(bar)
        elseif bar.def.layout == "secondaryRow" then
            LayoutBar6(bar)
        end
    end

    LayoutPetBar()
    LayoutTotemBar()
    UpdateStanceBar()
end

local function PurgeSecureKey(frame, key)
    if not frame or not issecurevariable then
        return
    end

    frame[key] = nil
    local index = 42

    while not issecurevariable(frame, key) do
        frame[index] = nil
        index = index + 1
    end
end

local function HideBlizzardFrame(frame, clearEvents)
    if not frame or Module.blizzardHiddenFrames[frame] then
        return
    end

    if clearEvents then
        frame:UnregisterAllEvents()
    end

    if frame.system then
        PurgeSecureKey(frame, "isShownExternal")
    end

    if frame.HideBase then
        frame:HideBase()
    else
        frame:Hide()
    end

    UI:KeepFrameHidden(frame)
    Module.blizzardHiddenFrames[frame] = true
end

-- Blizzard's Request Stop / Leave Vehicle button is parented to
-- MainActionBar, which KamiUI hides. Keep the native button and its
-- visibility/click handling, but move it outside that hidden parent.
local function PositionVehicleLeaveButton()
    local button = MainMenuBarVehicleLeaveButton
    if not button then return end

    if InCombatLockdown and InCombatLockdown() then
        Module.vehicleButtonPending = true
        return
    end

    Module.vehicleButtonPending = false

    if button:GetParent() ~= UIParent then
        button:SetParent(UIParent)
    end

    button:ClearAllPoints()
    if KamiUITargetFrame then
        button:SetPoint("LEFT", KamiUITargetFrame, "RIGHT", 16, 200)
    elseif KamiUIPlayerFrame then
        button:SetPoint("LEFT", KamiUIPlayerFrame, "RIGHT", 16, 0)
    else
        button:SetPoint("CENTER", UIParent, "CENTER", 250, -80)
    end
end

local function SetupVehicleLeaveButton()
    local button = MainMenuBarVehicleLeaveButton
    if not button then return end

    if not Module.vehicleButtonHooked then
        Module.vehicleButtonHooked = true

        -- Blizzard's flight/vehicle update explicitly clears and resets
        -- this button's anchor (often to the hidden StanceBar beside chat).
        -- Reposition after Blizzard has finished its own update.
        if MainMenuBarVehicleLeaveButton_Update then
            hooksecurefunc(
                "MainMenuBarVehicleLeaveButton_Update",
                PositionVehicleLeaveButton
            )
        end
        if button.UpdatePosition then
            hooksecurefunc(button, "UpdatePosition", PositionVehicleLeaveButton)
        end
        button:HookScript("OnShow", function()
            PositionVehicleLeaveButton()
            C_Timer.After(0, PositionVehicleLeaveButton)
        end)
    end

    PositionVehicleLeaveButton()
end

local function HideBlizzardBars()
    if InCombatLockdown and InCombatLockdown() then
        Module.layoutPending = true
        return
    end

    SetupVehicleLeaveButton()
    HideBlizzardFrame(MainActionBar, false)
    HideBlizzardFrame(MultiBarBottomLeft, true)
    HideBlizzardFrame(MultiBarBottomRight, true)
    HideBlizzardFrame(MultiBarRight, true)
    HideBlizzardFrame(MultiBarLeft, true)
    HideBlizzardFrame(MultiBar5, true)
    HideBlizzardFrame(MultiBar6, true)
    HideBlizzardFrame(MultiBar7, true)
    if Module.stanceBar then
        HideBlizzardFrame(StanceBar, true)
    end

    if Module.petBar then
        HideBlizzardFrame(PetActionBar, true)
    end

    HideBlizzardFrame(MicroButtonAndBagsBar, false)
    HideBlizzardFrame(MicroMenuContainer, true)
    HideBlizzardFrame(MicroMenu, true)
    HideBlizzardFrame(BagsBar, true)
end

-- These F-keys belong to whichever bar currently occupies the shared
-- secondary position. A single owner avoids conflicts between hidden bars.
-- Priority is intentional: F1 normally targets the player in WoW.
local function LabelFunctionKey(button, index)
    if not button or button.KamiFunctionKey then return end
    local label = button:CreateFontString(nil, "OVERLAY")
    label:SetFont("Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    label:SetTextColor(1, 1, 1)
    label:SetShadowColor(0, 0, 0, 1)
    label:SetShadowOffset(1, -1)
    label:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -1)
    label:SetText("F" .. index)
    button.KamiFunctionKey = label
end

local function LabelSecondaryBarButtons()
    local bar6 = Module.bars[6]
    if bar6 then
        for index, button in ipairs(bar6.buttons) do
            LabelFunctionKey(button, index)
        end
    end
    if Module.stanceBar then
        for index = 1, 8 do
            LabelFunctionKey(Module.stanceBar.buttons[index], index)
        end
    end
    if Module.totemBar then
        LabelFunctionKey(MultiCastRecallSpellButton, 5)
        LabelFunctionKey(MultiCastSummonSpellButton, 6)
        for page = 1, 3 do
            for index = 1, 4 do
                LabelFunctionKey(_G["MultiCastActionButton" ..
                    ((page - 1) * 4 + index)], index)
            end
        end
    end
end

local function BindFunctionKeys()
    local owner = Module.functionKeyOwner
    if not owner then return end
    ClearOverrideBindings(owner)

    local mode = Module.secondaryMode
    if mode == "totem" then
        local native = Module.totemBar
        local page = native and native.currentPage or 1
        if type(page) ~= "number" then page = 1 end
        local names = {
            "MultiCastActionButton" .. ((page - 1) * 4 + 1),
            "MultiCastActionButton" .. ((page - 1) * 4 + 2),
            "MultiCastActionButton" .. ((page - 1) * 4 + 3),
            "MultiCastActionButton" .. ((page - 1) * 4 + 4),
            "MultiCastRecallSpellButton",
            "MultiCastSummonSpellButton",
        }
        for index, name in ipairs(names) do
            if _G[name] then
                SetOverrideBindingClick(owner, true, "F" .. index,
                    name, "LeftButton")
            end
        end
    else
        local buttons = mode == "stance"
            and Module.stanceBar and Module.stanceBar.buttons
            or Module.bars[6] and Module.bars[6].buttons
        local count = mode == "stance"
            and (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0)
            or 8
        if buttons then
            for index = 1, math.min(8, count) do
                local button = buttons[index]
                if button then
                    SetOverrideBindingClick(owner, true, "F" .. index,
                        button:GetName(),
                        mode == "stance" and "LeftButton" or "Keybind")
                end
            end
        end
    end
end

local function BindFrameButtons(owner, buttons, bindingPattern, clickButton)
    ClearOverrideBindings(owner)

    for index, button in ipairs(buttons) do
        local binding = string.format(bindingPattern, index)

        for keyIndex = 1, select("#", GetBindingKey(binding)) do
            local key = select(keyIndex, GetBindingKey(binding))

            if key and key ~= "" then
                SetOverrideBindingClick(
                    owner,
                    false,
                    key,
                    button:GetName(),
                    clickButton
                )
            end
        end
    end
end

function Module:ReassignBindings()
    if InCombatLockdown and InCombatLockdown() then
        self.bindingsPending = true
        return
    end

    self.bindingsPending = false

    for _, def in ipairs(BAR_DEFS) do
        local bar = self.bars[def.id]

        if bar then
            BindFrameButtons(
                bar.frame,
                bar.buttons,
                def.binding,
                "Keybind"
            )
        end
    end

    if self.petBar then
        BindFrameButtons(
            self.petBar,
            self.petBar.buttons,
            "BONUSACTIONBUTTON%d",
            "LeftButton"
        )
    end

    if self.stanceBar then
        BindFrameButtons(
            self.stanceBar,
            self.stanceBar.buttons,
            "SHAPESHIFTBUTTON%d",
            "LeftButton"
        )
    end

    BindFunctionKeys()
end

local function CreateBars()
    if not next(Module.bars) then
        for _, def in ipairs(BAR_DEFS) do
            CreateActionBar(def)
        end
    end

    CreatePetBar()
    CreateStanceBar()
    CreateTotemBar()
    LabelSecondaryBarButtons()
    if not Module.functionKeyOwner then
        Module.functionKeyOwner = CreateFrame(
            "Frame", "KamiUISecondaryFunctionKeys", UIParent)
    end
end

function Module:Apply()
    if InCombatLockdown and InCombatLockdown() then
        self.layoutPending = true
        return
    end

    self.layoutPending = false

    CreateBars()
    LayoutBars()
    HideBlizzardBars()
    UpdatePetBar()
    self:ReassignBindings()
    UpdateGCDSwipes()
    UpdateEquippedIndicators()
end

function Module:Initialize()
    LAB.RegisterCallback(Module, "OnButtonUpdate", function(_, button)
        UpdateEquippedIndicator(button)
    end)
    UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", UpdateEquippedIndicators)
    self:Apply()
    AttachQuickKeybindFrame()

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(0, function()
            Module:Apply()
        end)
    end)

    UI:RegisterEvent("UPDATE_BINDINGS", function()
        Module:ReassignBindings()
    end)

    -- Refresh on cooldown changes and shortly after a successful cast;
    -- spell cooldown information can lag the cast event by a frame.
    UI:RegisterEvent("SPELLS_CHANGED", function()
        wipe(spellGCDCache)
        UpdateGCDSwipes()
    end)
    UI:RegisterEvent("PLAYER_TALENT_UPDATE", function()
        wipe(spellGCDCache)
        UpdateGCDSwipes()
    end)
    UI:RegisterEvent("ACTIONBAR_SLOT_CHANGED", UpdateGCDSwipes)
    UI:RegisterEvent("ACTIONBAR_PAGE_CHANGED", UpdateGCDSwipes)
    UI:RegisterEvent("SPELL_UPDATE_COOLDOWN", UpdateGCDSwipes)
    UI:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", UpdateGCDSwipes)
    UI:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
        if unit == "player" then
            if type(spellID) == "number"
                and UI:CanAccessValue(spellID)
            then
                lastCastSpellID = spellID
            end
            UpdateGCDSwipes()
            C_Timer.After(0.06, UpdateGCDSwipes)
            C_Timer.After(0.16, UpdateGCDSwipes)
        end
    end)

    UI:RegisterEvent("UPDATE_SHAPESHIFT_FORMS", function()
        UpdateStanceState()

        if InCombatLockdown and InCombatLockdown() then
            Module.layoutPending = true
            return
        end

        UpdateStanceBar()
        Module:ReassignBindings()
    end)

    -- A learned Call spell unlocks the native bar; a changed totem set
    -- swaps the four page buttons. Relayout/rebind only out of combat.
    local function QueueTotemRefresh()
        if playerClass ~= "SHAMAN" then return end
        if Module.totemRefreshQueued then return end
        Module.totemRefreshQueued = true
        C_Timer.After(0, function()
            Module.totemRefreshQueued = false
            if InCombatLockdown and InCombatLockdown() then
                Module.layoutPending = true
            else
                Module:Apply()
            end
        end)
    end

    if playerClass == "SHAMAN" then
        UI:RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR", QueueTotemRefresh)
        UI:RegisterEvent("SPELLS_CHANGED", QueueTotemRefresh)
        if ChangeMultiCastActionPage then
            hooksecurefunc("ChangeMultiCastActionPage", QueueTotemRefresh)
        end
    end

    UI:RegisterEvent("UPDATE_SHAPESHIFT_FORM", function()
        UpdateStanceState()
    end)

    UI:RegisterEvent("UPDATE_SHAPESHIFT_USABLE", function()
        UpdateStanceState()
    end)

    UI:RegisterEvent("UPDATE_SHAPESHIFT_COOLDOWN", function()
        UpdateStanceState()
    end)

    for _, event in ipairs({
        "PLAYER_CONTROL_LOST",
        "PLAYER_CONTROL_GAINED",
        "PLAYER_FARSIGHT_FOCUS_CHANGED",
        "PET_BAR_UPDATE",
        "PET_BAR_UPDATE_COOLDOWN",
        "PET_BAR_UPDATE_USABLE",
        "PET_UI_UPDATE",
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        "PLAYER_TARGET_CHANGED",
        "PLAYER_MOUNT_DISPLAY_CHANGED",
    }) do
        UI:RegisterEvent(event, UpdatePetBar)
    end

    UI:RegisterEvent("UNIT_PET", function(_, unit)
        if unit == "player" then
            UpdatePetBar()
        end
    end)

    UI:RegisterEvent("UNIT_FLAGS", function(_, unit)
        if unit == "pet" then
            UpdatePetBar()
        end
    end)

    UI:RegisterEvent("UNIT_AURA", function(_, unit)
        if unit == "pet" then
            UpdatePetBar()
        end
    end)

    UI:RegisterEvent("ADDON_LOADED", function(_, addonName)
        if addonName == "Blizzard_QuickKeybind" then
            AttachQuickKeybindFrame()
        elseif addonName == "Blizzard_ActionBar"
            or addonName == "Blizzard_EditMode"
            or addonName == "Blizzard_MicroMenu"
            or addonName == "Blizzard_MainMenuBarBagButtons"
        then
            C_Timer.After(0, function()
                Module:Apply()
            end)
        end
    end)

    UI:RegisterBottomInsetCallback(function(inset)
        Module.bottomInset = inset

        if InCombatLockdown and InCombatLockdown() then
            Module.layoutPending = true
            return
        end

        LayoutBars()
    end)

    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if Module.vehicleButtonPending then
            PositionVehicleLeaveButton()
        end

        if Module.layoutPending then
            Module:Apply()
        elseif Module.bindingsPending then
            Module:ReassignBindings()
        end
    end)
end

Module:Initialize()
