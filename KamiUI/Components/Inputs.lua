local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components
local Media = UI.Media

local function StyleMetallicInput(input, options)
    if input.KamiInputBackground then
        input.KamiInputBackground:Hide()
    end
    for _, edge in ipairs(input.KamiInputBorder or {}) do
        edge:Hide()
    end

    if not input.KamiMetallicInputFill then
        input.KamiMetallicInputFill = Components:CreateMetallicButtonSlice(
            input, { asset = Media.DarkMetallic.inputFill }
        )
        input.KamiMetallicInputFrame = Components:CreateMetallicButtonSlice(
            input, {
                asset = Media.DarkMetallic.textButtonFrame .. "normal",
                sublevel = -6,
            }
        )
    end

    input.KamiMetallicInputFill:SetVertexColor(
        Styles:GetColorChannels(options.backgroundColor or Palette.panelStrong)
    )
    local r, g, b = Styles:GetColorChannels(
        options.frameColor or Palette.metallicTint.neutral
    )
    input.KamiMetallicInputFrame:SetVertexColor(r, g, b, 1)
end

function Components:StyleInput(input, options)
    if not input then
        return nil
    end

    options = options or {}

    local function ClearNativeInputArt()
        for _, key in ipairs({
            "Left",
            "Middle",
            "Right",
            "FocusLeft",
            "FocusMiddle",
            "FocusMid",
            "FocusRight",
        }) do
            Components:_NeutralizeTexture(input[key])
        end
    end

    ClearNativeInputArt()

    if options.metallic or input.KamiMetallicInputFrame then
        StyleMetallicInput(input, options)
    else
        Styles:EnsureBackground(
            input,
            "KamiInputBackground",
            options.backgroundColor or Palette.panelStrong,
            "BACKGROUND",
            -7
        )

        Styles:CreateBorder(input, {
            key = "KamiInputBorder",
            color = options.borderColor or Palette.border,
        })
    end

    Styles:ApplyText(
        input,
        options.textRole or "normal",
        options.textColor or Palette.text
    )

    if input.Instructions then
        Styles:ApplyText(
            input.Instructions,
            "muted",
            Palette.muted
        )
    end

    if not input.KamiInputStyleHooked then
        input.KamiInputStyleHooked = true

        for _, script in ipairs({
            "OnShow",
            "OnEnable",
            "OnDisable",
            "OnEditFocusGained",
            "OnEditFocusLost",
        }) do
            input:HookScript(script, function()
                ClearNativeInputArt()
            end)
        end
    end

    return input
end

-- A nested panel may be neutral while its owning window has a tint.
-- Prefer the actual window; fall back to the nearest standalone panel.
local function FindScrollBarPanel(scrollbar)
    local parent = scrollbar:GetParent()
    local fallback
    while parent do
        local panel = parent.KamiMetallicPanel
        if panel and panel.scrollTint then
            if parent.KamiWindowPanel == panel then return panel end
            fallback = fallback or panel
        end
        parent = parent:GetParent()
    end
    return fallback
end

function Components:RefreshScrollBarTint(scrollbar)
    local thumb = scrollbar.KamiStyledScrollThumb
    if not thumb then return end

    local options = scrollbar.KamiScrollBarOptions or {}
    local panel = FindScrollBarPanel(scrollbar)
    local previous = scrollbar.KamiScrollTintPanel
    if previous ~= panel then
        if previous and previous.scrollbars then
            previous.scrollbars[scrollbar] = nil
        end
        scrollbar.KamiScrollTintPanel = panel
        if panel then
            panel.scrollbars = panel.scrollbars
                or setmetatable({}, { __mode = "k" })
            panel.scrollbars[scrollbar] = true
        end
    end

    local r, g, b, a = Styles:GetColorChannels(Palette.scrollbar.thumb)
    local tr, tg, tb = Styles:GetColorChannels(panel and panel.scrollTint)
    Styles:SetColor(thumb, options.thumbColor
        or { r * tr, g * tg, b * tb, a })
end

function Components:StyleScrollBar(scrollbar, options)
    if not scrollbar then
        return nil
    end

    options = options or {}

    local width = options.width or Palette.scrollbar.width
    local hitPadding = Palette.scrollbar.hitPadding or 2
    local function ExpandHitRect(target)
        if target and target.SetHitRectInsets and not InCombatLockdown()
            and not (target.IsForbidden and target:IsForbidden()) then
            target:SetHitRectInsets(-hitPadding, -hitPadding, 0, 0)
        end
    end
    local trackColor = options.trackColor
        or Palette.scrollbar.track
    local thumb

    if scrollbar.SetWidth then
        scrollbar:SetWidth(width)
    end

    ExpandHitRect(scrollbar)
    local nativeTrack = scrollbar.Track
    local nativeThumb = nativeTrack and nativeTrack.Thumb
    ExpandHitRect(nativeTrack)
    ExpandHitRect(nativeThumb)

    if nativeTrack and nativeThumb then
        -- MinimalScrollBar's thumb mixin reads the current atlas in
        -- OnSizeChanged(). Do not replace these textures with color
        -- textures; keeping the atlases intact avoids breaking Blizzard's
        -- size calculations while alpha 0 removes the native art.
        for _, texture in pairs({
            nativeTrack.Begin,
            nativeTrack.Middle,
            nativeTrack.End,
            nativeThumb.Begin,
            nativeThumb.Middle,
            nativeThumb.End,
            scrollbar.Back and scrollbar.Back.Texture,
            scrollbar.Forward and scrollbar.Forward.Texture,
        }) do
            if texture and texture.SetAlpha then
                texture:SetAlpha(0)
            end
        end

        nativeTrack:ClearAllPoints()
        nativeTrack:SetPoint("TOP", scrollbar, "TOP", 0, 0)
        nativeTrack:SetPoint("BOTTOM", scrollbar, "BOTTOM", 0, 0)
        nativeTrack:SetWidth(width)

        local track = scrollbar.KamiScrollTrack

        if not track then
            track = nativeTrack:CreateTexture(nil, "BACKGROUND")
            track:SetAllPoints(nativeTrack)
            scrollbar.KamiScrollTrack = track
        end

        Styles:SetColor(track, trackColor)

        nativeThumb:SetWidth(width)

        thumb = scrollbar.KamiScrollThumb

        if not thumb then
            thumb = nativeThumb:CreateTexture(nil, "ARTWORK")
            thumb:SetAllPoints(nativeThumb)
            scrollbar.KamiScrollThumb = thumb
        end

    elseif scrollbar.SetThumbTexture then
        local track = scrollbar.KamiScrollTrack

        if not track then
            track = scrollbar:CreateTexture(nil, "BACKGROUND")
            track:SetAllPoints(scrollbar)
            scrollbar.KamiScrollTrack = track
        end

        Styles:SetColor(track, trackColor)

        scrollbar:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
        thumb = scrollbar:GetThumbTexture()

        if thumb then
            thumb:SetWidth(width)
        end
    end

    if not scrollbar.KamiScrollBarStyleHooked
        and scrollbar.HookScript
    then
        scrollbar.KamiScrollBarStyleHooked = true

        scrollbar:HookScript("OnShow", function(self)
            Components:StyleScrollBar(
                self,
                self.KamiScrollBarOptions
            )
        end)
    end

    scrollbar.KamiScrollBarOptions = options
    scrollbar.KamiStyledScrollThumb = thumb
    self:RefreshScrollBarTint(scrollbar)

    return scrollbar, thumb
end

local RADIO_CIRCLE_MASK =
    "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local function CreateSmoothCircle(parent, size, layer, color, alpha)
    local texture = parent:CreateTexture(nil, layer)
    texture:SetSize(size, size)
    texture:SetColorTexture(1, 1, 1, 1)
    Styles:SetColor(texture, color, alpha)

    local mask = parent:CreateMaskTexture()
    mask:SetTexture(
        RADIO_CIRCLE_MASK,
        "CLAMPTOBLACKADDITIVE",
        "CLAMPTOBLACKADDITIVE"
    )
    mask:SetAllPoints(texture)
    texture:AddMaskTexture(mask)

    return texture
end

-- Shared chamfered checkbox masks keep colors independent of geometry.
local function ApplyCheckboxMask(texture, asset, color, alpha)
    texture:SetTexture(Media:GetDarkMetallicTexture(asset))
    local r, g, b, a = Styles:GetColorChannels(color)
    texture:SetVertexColor(r, g, b, alpha or a)
end

local function CreateToggleControl(parent, kind, options)
    options = options or {}

    local button = CreateFrame("CheckButton", nil, parent)
    local size = options.size or 14
    local labelSide = options.labelSide or "RIGHT"
    local labelGap = options.labelGap or 6

    button:SetSize(
        options.width or size,
        options.height or size
    )
    button.KamiToggleKind = kind
    button.KamiToggleOptions = options

    local art = CreateFrame("Frame", nil, button)
    art:SetSize(size, size)
    art:EnableMouse(false)

    if options.label then
        if labelSide == "LEFT" then
            art:SetPoint("RIGHT", button, "RIGHT", 0, 0)
        else
            art:SetPoint("LEFT", button, "LEFT", 0, 0)
        end
    else
        art:SetPoint("CENTER", button, "CENTER", 0, 0)
    end

    button.KamiToggleArt = art

    local checked
    local highlight

    if kind == "radio" then
        local border = CreateSmoothCircle(
            art,
            size,
            "BACKGROUND",
            options.borderColor
                or { 0.22, 0.22, 0.24, 1 }
        )
        border:SetPoint("CENTER")

        local innerSize = math.max(4, size - 2)
        local background = CreateSmoothCircle(
            art,
            innerSize,
            "BORDER",
            options.backgroundColor
                or { 0, 0, 0, 0.55 }
        )
        background:SetPoint("CENTER")

        local checkedSize = math.max(4, size - 8)
        checked = CreateSmoothCircle(
            art,
            checkedSize,
            "ARTWORK",
            options.checkedColor or Palette.highlight
        )
        checked:SetPoint("CENTER")

        highlight = CreateSmoothCircle(
            art,
            size,
            "HIGHLIGHT",
            Palette.white,
            options.hoverAlpha or 0.08
        )
        highlight:SetPoint("CENTER")
    else
        local assets = Media.DarkMetallic
        local background = art:CreateTexture(nil, "BACKGROUND")
        background:SetAllPoints()
        ApplyCheckboxMask(background, assets.checkboxFill,
            { 0, 0, 0, 0.55 })

        local border = art:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints()
        ApplyCheckboxMask(border, assets.checkboxBorder,
            options.borderColor or { 0.22, 0.22, 0.24, 1 })

        checked = art:CreateTexture(nil, "ARTWORK")
        checked:SetPoint("TOPLEFT", art, "TOPLEFT", 4, -4)
        checked:SetPoint(
            "BOTTOMRIGHT",
            art,
            "BOTTOMRIGHT",
            -4,
            4
        )
        ApplyCheckboxMask(checked, assets.checkboxFill,
            options.checkedColor or Palette.highlight)

        highlight = button:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints(art)
        ApplyCheckboxMask(highlight, assets.checkboxFill,
            Palette.white, options.hoverAlpha or 0.08)
    end

    checked:Hide()
    button.KamiToggleChecked = checked
    button.KamiToggleHighlight = highlight

    if options.label then
        local label = button:CreateFontString(
            nil,
            "OVERLAY",
            "GameFontNormalSmall"
        )

        if labelSide == "LEFT" then
            label:SetPoint(
                "RIGHT",
                art,
                "LEFT",
                -labelGap,
                0
            )
            label:SetPoint("LEFT", button, "LEFT", 0, 0)
            label:SetJustifyH("RIGHT")
        else
            label:SetPoint(
                "LEFT",
                art,
                "RIGHT",
                labelGap,
                0
            )
            label:SetPoint("RIGHT", button, "RIGHT", 0, 0)
            label:SetJustifyH("LEFT")
        end

        Styles:ApplyText(
            label,
            options.textRole or "normal",
            options.textColor or Palette.muted
        )
        label:SetText(options.label)
        button.KamiToggleLabel = label
        button.label = label
    end

    function button:RefreshKamiToggleStyle()
        local config = self.KamiToggleOptions or {}
        local isChecked = self.GetChecked and self:GetChecked()
        local enabled = not self.IsEnabled or self:IsEnabled()

        self.KamiToggleChecked:SetShown(isChecked == true)
        self:SetAlpha(
            enabled
                and 1
                or Styles.State.disabledAlpha
        )

        if self.KamiToggleLabel then
            Styles:ApplyText(
                self.KamiToggleLabel,
                config.textRole or "normal",
                enabled
                    and (config.textColor or Palette.muted)
                    or (config.disabledTextColor or Palette.muted)
            )
        end
    end

    button:HookScript("OnClick", function(self)
        self:RefreshKamiToggleStyle()
    end)
    button:HookScript("OnEnable", function(self)
        self:RefreshKamiToggleStyle()
    end)
    button:HookScript("OnDisable", function(self)
        self:RefreshKamiToggleStyle()
    end)
    button:HookScript("OnShow", function(self)
        self:RefreshKamiToggleStyle()
    end)

    button:RefreshKamiToggleStyle()

    return button
end

function Components:CreateCheckbox(parent, options)
    return CreateToggleControl(parent, "checkbox", options)
end

function Components:CreateRadioButton(parent, options)
    return CreateToggleControl(parent, "radio", options)
end

function Components:SetToggleState(button, checked, enabled)
    if not button then
        return
    end

    if button.SetChecked then
        button:SetChecked(checked == true)
    end

    if enabled == false then
        button:Disable()
    else
        button:Enable()
    end

    if button.RefreshKamiToggleStyle then
        button:RefreshKamiToggleStyle()
    end
end

local function ConfigureCheckboxTexture(
    texture,
    button,
    size,
    color,
    alpha
)
    if not texture then
        return
    end

    texture:ClearAllPoints()
    texture:SetPoint("CENTER", button, "CENTER", 0, 0)
    texture:SetSize(size, size)
    ApplyCheckboxMask(texture, Media.DarkMetallic.checkboxFill, color, alpha)
end

function Components:StyleCheckbox(button, options)
    if not button then
        return nil
    end

    options = options or {}
    local texturePath = Media:GetDarkMetallicTexture(
        Media.DarkMetallic.checkboxFill
    )

    local function SetTexture(setterName, getterName, size, color, alpha)
        local setter = button[setterName]
        local getter = button[getterName]

        if not setter or not getter then
            return
        end

        pcall(setter, button, texturePath)

        local ok, texture = pcall(getter, button)

        if ok then
            ConfigureCheckboxTexture(
                texture,
                button,
                size,
                color,
                alpha
            )
        end
    end

    SetTexture(
        "SetNormalTexture",
        "GetNormalTexture",
        14,
        options.backgroundColor or Palette.panelStrong
    )
    SetTexture(
        "SetPushedTexture",
        "GetPushedTexture",
        14,
        Palette.white,
        0.08
    )
    SetTexture(
        "SetHighlightTexture",
        "GetHighlightTexture",
        14,
        Palette.white,
        options.hoverAlpha or Styles.State.hoverAlpha
    )
    SetTexture(
        "SetDisabledTexture",
        "GetDisabledTexture",
        14,
        Palette.panelStrong,
        Styles.State.disabledAlpha
    )
    SetTexture(
        "SetCheckedTexture",
        "GetCheckedTexture",
        6,
        options.checkedColor or Palette.gold
    )

    if not button.KamiCheckboxBorder then
        local border = CreateFrame("Frame", nil, button)
        border:SetSize(14, 14)
        border:SetPoint("CENTER")
        border:SetFrameLevel(button:GetFrameLevel() + 1)
        border:EnableMouse(false)
        local rim = border:CreateTexture(nil, "OVERLAY")
        rim:SetAllPoints()
        ApplyCheckboxMask(rim, Media.DarkMetallic.checkboxBorder,
            Palette.border)
        button.KamiCheckboxBorder = border
    end

    local label = button.text or button.Text

    if label then
        Styles:ApplyText(
            label,
            options.textRole or "normal",
            options.textColor or Palette.muted
        )
    end

    return button
end

