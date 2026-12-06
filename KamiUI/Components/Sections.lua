local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components
local Media = UI.Media

-- A square glyph has identical bounds in both states. Keep its texture
-- separate from text and native click handlers.
function Components:SetExpandIcon(icon, expanded)
    local assets = Media.DarkMetallic
    icon:SetTexture(Media:GetDarkMetallicTexture(
        expanded and assets.collapse or assets.expand
    ))
end

-- SetColorTexture replaces the artwork; use vertex tint for alpha masks.
local function TintExpandIcon(icon, label, fallback)
    local r, g, b, a
    if label and label.GetTextColor then
        r, g, b, a = label:GetTextColor()
    else
        r, g, b, a = Styles:GetColorChannels(fallback or Palette.gold)
    end
    icon:SetVertexColor(r, g, b, a or 1)
end

function Components:CreateExpandIcon(parent, size, color)
    local icon = parent:CreateTexture(nil, "OVERLAY")
    icon:SetSize(size or Styles.Metrics.sectionExpandIconSize,
        size or Styles.Metrics.sectionExpandIconSize)
    self:SetExpandIcon(icon, true)
    TintExpandIcon(icon, nil, color)
    return icon
end

-- Reuse an icon on custom or recycled category rows.
function Components:SetHeaderExpandIcon(row, label, expanded, inset)
    local icon = row.KamiExpandIcon
    if not icon then
        icon = self:CreateExpandIcon(row)
        row.KamiExpandIcon = icon
    end
    icon:ClearAllPoints()
    icon:SetPoint("LEFT", row, "LEFT", inset or 0, 0)
    self:SetExpandIcon(icon, expanded)
    TintExpandIcon(icon, label)
    icon:Show()
    label:ClearAllPoints()
    label:SetPoint("LEFT", icon, "RIGHT",
        Styles.Metrics.sectionExpandIconGap, 0)
    label:SetPoint("RIGHT", row, "RIGHT", -(inset or 0), 0)
end

function Components:HideHeaderExpandIcon(row)
    if row.KamiExpandIcon then row.KamiExpandIcon:Hide() end
end

-- Icon-only window controls use the square itself as their border.
-- Labeled bag-bar controls keep the existing metallic button.
function Components:StyleExpandButton(button, expanded, labeled, label)
    if label then button.KamiExpandColorLabel = label end
    local icon = button.KamiExpandIcon
    if not icon then
        icon = self:CreateExpandIcon(button,
            Styles.Metrics.windowExpandIconSize)
        button.KamiExpandIcon = icon
        if labeled then
            icon:SetPoint("RIGHT", button, "RIGHT", -4, 0)
            local label = button:GetFontString() or button.KamiButtonText
            if label then
                label:ClearAllPoints()
                label:SetPoint("LEFT", button, "LEFT", 4, 0)
                label:SetPoint("RIGHT", icon, "LEFT", -2, 0)
                label:SetJustifyH("CENTER")
            end
        else
            icon:SetPoint("CENTER")
            button:HookScript("OnEnter", function()
                icon:SetAlpha(0.8)
            end)
            button:HookScript("OnLeave", function()
                icon:SetAlpha(1)
            end)
        end
    end
    self:SetExpandIcon(icon, expanded)
    local colorLabel = button.KamiExpandColorLabel
    if labeled then
        colorLabel = button:GetFontString() or button.KamiButtonText
    end
    TintExpandIcon(icon, colorLabel, labeled and Palette.text or Palette.gold)
end

function Components:CreateSection(parent, options)
    options = options or {}

    local section = CreateFrame(
        options.button == false and "Frame" or "Button",
        options.name,
        parent
    )

    section:SetHeight(
        options.height or Styles.Metrics.sectionHeight
    )

    local inset = options.inset
        or Styles.Metrics.sectionInset

    local background = section:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", section, "TOPLEFT", inset, 0)
    background:SetPoint(
        "BOTTOMRIGHT",
        section,
        "BOTTOMRIGHT",
        -inset,
        0
    )
    Styles:SetColor(
        background,
        options.backgroundColor or Palette.white,
        options.backgroundAlpha or Styles.State.sectionAlpha
    )
    section.background = background

    local label = section:CreateFontString(nil, "OVERLAY")
    local iconWidth = 0
    if options.collapsible == true then
        local size = Styles.Metrics.sectionExpandIconSize
        local icon = self:CreateExpandIcon(section, size,
            options.textColor or Palette.gold)
        icon:SetPoint("LEFT", section, "LEFT", inset, 0)
        section.KamiExpandIcon = icon
        iconWidth = size + Styles.Metrics.sectionExpandIconGap
    end
    label:SetPoint("LEFT", section, "LEFT", inset + iconWidth, 0)
    label:SetPoint("RIGHT", section, "RIGHT", -inset, 0)
    section.KamiHeaderExtraWidth = inset * 2 + iconWidth
    label:SetJustifyH(options.justifyH or "LEFT")
    Styles:ApplyText(
        label,
        options.textRole or "sectionTitle",
        options.textColor
    )
    section.label = label

    if options.highlight ~= false
        and options.button ~= false
    then
        local highlight = section:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetPoint("TOPLEFT", section, "TOPLEFT", inset, 0)
        highlight:SetPoint(
            "BOTTOMRIGHT",
            section,
            "BOTTOMRIGHT",
            -inset,
            0
        )
        Styles:SetColor(
            highlight,
            Palette.white,
            options.hoverAlpha or Styles.State.hoverAlpha
        )
        section.highlight = highlight
    end

    section.collapsible = options.collapsible == true
    section.sectionText = options.text or ""
    section.expanded = options.expanded ~= false
    section.collapsed = not section.expanded

    function section:SetSectionText(text)
        self.sectionText = text or ""
        self:RefreshSectionText()
    end

    function section:SetExpanded(expanded)
        self.expanded = expanded ~= false
        self.collapsed = not self.expanded
        self:RefreshSectionText()
    end

    function section:RefreshSectionText()
        self.label:SetText(self.sectionText or "")
        if self.KamiExpandIcon then
            Components:SetExpandIcon(self.KamiExpandIcon, self.expanded)
            TintExpandIcon(self.KamiExpandIcon, self.label)
        end
    end

    section:RefreshSectionText()

    return section
end

