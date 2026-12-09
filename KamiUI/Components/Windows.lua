local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components

local function ConfigureDragHandle(handle, dragTarget, onDragStop)
    if not handle or not dragTarget then
        return
    end

    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart", function()
        dragTarget:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        dragTarget:StopMovingOrSizing()

        if onDragStop then
            onDragStop(dragTarget)
        end
    end)
end

-- Variable-height windows keep their top edge fixed when content changes.
-- Positions without an anchor field are legacy center offsets.
function Components:ApplyTopWindowPosition(frame, database, key, x, y)
    local position = database[key]
    frame.KamiTopAnchored = position and position.anchor == "TOP"
    if frame.KamiTopAnchored then
        frame:ClearAllPoints()
        frame:SetPoint("TOP", UIParent, "CENTER", position.x, position.y)
    else
        UI:ApplyFramePosition(frame, database, key, x, y)
    end
end

function Components:SaveTopWindowPosition(frame, database, key)
    local position = UI:GetFrameCenterOffset(frame)
    local height = frame:GetHeight()
    if not position or height <= 0 then return end

    position.y = position.y + height / 2
    position.anchor = "TOP"
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "CENTER", position.x, position.y)
    frame.KamiTopAnchored = true
    database[key] = position
end

function Components:ResizeTopWindow(frame, width, height, database, key)
    frame:SetSize(width, height)
    -- Preserve the legacy center placement for the first real layout,
    -- then anchor at its resulting top edge for all subsequent layouts.
    if not frame.KamiTopAnchored then
        self:SaveTopWindowPosition(frame, database, key)
    end
end

function Components:CreateWindowHeader(parent, options)
    options = options or {}

    local header = CreateFrame("Frame", nil, parent)
    local inset = options.inset or 1

    header:SetPoint(
        "TOPLEFT",
        parent,
        "TOPLEFT",
        inset,
        -inset
    )
    header:SetPoint(
        "TOPRIGHT",
        parent,
        "TOPRIGHT",
        -inset,
        -inset
    )
    header:SetHeight(options.height or 32)
    header:SetFrameLevel(parent:GetFrameLevel() + 1)

    -- The header is layout-only. The window backdrop is intentionally
    -- continuous so title/actions feel like part of the same surface.

    local title = header:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(
        title,
        options.titleRole or "windowTitle",
        options.titleColor
    )
    title:SetText(options.title or "")
    header.Title = title

    local subtitle = header:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(
        subtitle,
        options.subtitleRole or "windowSubtitle",
        options.subtitleColor
    )
    subtitle:SetText(options.subtitle or "")
    header.Subtitle = subtitle

    local hasSubtitle = options.hasSubtitle == true
        or (options.subtitle and options.subtitle ~= "")

    if hasSubtitle then
        title:SetPoint("TOP", header, "TOP", 0, -5)
        subtitle:SetPoint("TOP", title, "BOTTOM", 0, -1)
        subtitle:Show()
    else
        title:SetPoint("CENTER", header, "CENTER", 0, 0)
        subtitle:Hide()
    end

    local leftActions = CreateFrame("Frame", nil, header)
    leftActions:SetPoint("TOPLEFT")
    leftActions:SetPoint("BOTTOMLEFT")
    leftActions:SetWidth(options.actionWidth or 96)
    header.LeftActions = leftActions

    local rightActions = CreateFrame("Frame", nil, header)
    rightActions:SetPoint("TOPRIGHT")
    rightActions:SetPoint("BOTTOMRIGHT")
    rightActions:SetWidth(options.actionWidth or 96)
    header.RightActions = rightActions
    header.ActionSize = Styles.Metrics.headerActionSize

    -- Fixed control size, independent of the title/subtitle block height.
    function header:PlaceAction(control, side, previous, width)
        local size = self.ActionSize
        local gap = Styles.Metrics.headerActionGap
        local padding = Styles.Metrics.headerActionInset
        local right = side == "right"
        local edge = right and "TOPRIGHT" or "TOPLEFT"
        control:SetSize(width or size, size)
        control:ClearAllPoints()
        if previous then
            control:SetPoint(
                right and "RIGHT" or "LEFT", previous,
                right and "LEFT" or "RIGHT", right and -gap or gap, 0
            )
        else
            control:SetPoint(
                edge, self, edge, right and -padding or padding, -padding
            )
        end
    end

    function header:SetCached(shown)
        if self.CachedIndicator then
            self.CachedIndicator:SetShown(shown == true)
        end
    end

    function header:SetTitle(text)
        self.Title:SetText(text or "")
    end

    function header:SetSubtitle(text)
        local value = text or ""
        self.Subtitle:SetText(value)

        if value ~= "" then
            self.Title:ClearAllPoints()
            self.Title:SetPoint("TOP", self, "TOP", 0, -5)
            self.Subtitle:ClearAllPoints()
            self.Subtitle:SetPoint("TOP", self.Title, "BOTTOM", 0, -1)
            self.Subtitle:Show()
        else
            self.Subtitle:Hide()
            self.Title:ClearAllPoints()
            self.Title:SetPoint("CENTER", self, "CENTER", 0, 0)
        end
    end

    if options.draggable then
        header:EnableMouse(true)
        ConfigureDragHandle(
            header,
            options.dragTarget or parent,
            options.onDragStop
        )
    end

    parent.KamiHeader = header

    return header
end


function Components:CreateWindow(name, options)
    options = options or {}

    local parent = options.parent or UIParent
    local frame = CreateFrame(
        options.frameType or "Frame",
        name,
        parent,
        options.template or "BackdropTemplate"
    )

    if options.size then
        frame:SetSize(options.size[1], options.size[2])
    elseif options.width and options.height then
        frame:SetSize(options.width, options.height)
    end

    frame:SetFrameStrata(options.strata or "HIGH")

    if options.toplevel ~= nil then
        frame:SetToplevel(options.toplevel)
    end

    frame:SetMovable(options.movable ~= false)
    frame:SetClampedToScreen(options.clamped ~= false)
    frame:EnableMouse(options.mouse ~= false)

    if options.metallic then
        frame.KamiMetallicPanel = self:ApplyMetallicPanel(frame, {
            asset = UI.Media.DarkMetallic.panel,
            backgroundColor = options.backgroundColor or Palette.window.neutral,
            frameColor = Palette:GetMetallicTint(options.borderColor),
        })
        frame.KamiWindowPanel = frame.KamiMetallicPanel
    else
        Styles:ApplyBackdrop(
            frame,
            options.backgroundColor or Palette.window.neutral,
            options.borderColor or Palette.border
        )
    end

    local onDragStop = options.onDragStop
    frame.KamiWindowOnDragStop = onDragStop

    -- Any free, non-interactive area of the window is a drag surface.
    -- Mouse-enabled child controls naturally keep handling their own input.
    if options.movable ~= false then
        ConfigureDragHandle(frame, frame, onDragStop)
    end

    local header
    if options.header ~= false then
        local source = options.header or {}
        local headerOptions = {}

        for key, value in pairs(source) do
            headerOptions[key] = value
        end

        if headerOptions.draggable == nil then
            headerOptions.draggable = options.movable ~= false
        end

        if headerOptions.dragTarget == nil then
            headerOptions.dragTarget = frame
        end

        if headerOptions.onDragStop == nil then
            headerOptions.onDragStop = onDragStop
        end

        header = self:CreateWindowHeader(frame, headerOptions)
        frame.header = header
    end

    if options.hidden ~= false then
        frame:Hide()
    end

    return frame, header
end

function Components:RegisterEscapeClose(frame)
    if not frame or not frame.GetName then
        return false
    end

    local name = frame:GetName()

    if not name or name == "" or type(UISpecialFrames) ~= "table" then
        return false
    end

    for _, registeredName in ipairs(UISpecialFrames) do
        if registeredName == name then
            return true
        end
    end

    table.insert(UISpecialFrames, name)
    return true
end

function Components:CreateWindowCloseButton(parent, options)
    if not parent then
        return nil
    end

    options = options or {}

    local button = CreateFrame("Button", options.name, parent)

    button:SetSize(
        options.width or 22,
        options.height or 22
    )

    local point = options.point or "TOPRIGHT"
    button:SetPoint(
        point,
        options.relativeTo or parent,
        options.relativePoint or point,
        options.x == nil and -3 or options.x,
        options.y == nil and -2 or options.y
    )

    if options.frameLevelOffset then
        button:SetFrameLevel(
            parent:GetFrameLevel() + options.frameLevelOffset
        )
    elseif options.frameLevel then
        button:SetFrameLevel(options.frameLevel)
    end

    if options.clicks then
        button:RegisterForClicks(unpack(options.clicks))
    end

    if options.text and options.text ~= "X" then
        self:StyleButton(button, {
            text = options.text,
        })
    else
        self:StyleCloseButton(button, {
            metallic = options.metallic,
            frameColor = options.frameColor,
            artSize = options.artSize,
            crossSize = options.crossSize,
            crossThickness = options.crossThickness,
            crossColor = options.crossColor,
            borderColor = options.borderColor,
            hoverAlpha = options.hoverAlpha,
        })
    end

    if options.onClick then
        button:SetScript("OnClick", options.onClick)
    end

    return button
end

function Components:CreateHeaderCloseButton(header, options)
    options = options or {}
    local size = header.ActionSize
    options.width = size
    options.height = size
    options.artSize = size
    options.crossSize = Styles.Metrics.headerCloseCrossSize
    local close = self:CreateWindowCloseButton(header, options)
    header:PlaceAction(close, "right")
    return close
end

function Components:CreateHeaderCachedIndicator(header, close)
    local indicator = CreateFrame("Frame", nil, header)
    header:PlaceAction(indicator, "right", close)
    indicator:SetFrameLevel(close:GetFrameLevel())
    indicator:EnableMouse(true)

    -- Small neutral clock glyph: stored snapshot, not a clickable action.
    local function Line(x1, y1, x2, y2)
        local line = indicator:CreateLine(nil, "OVERLAY")
        line:SetThickness(1.2)
        line:SetColorTexture(Styles:GetColorChannels(Palette.gold))
        line:SetStartPoint("CENTER", indicator, x1, y1)
        line:SetEndPoint("CENTER", indicator, x2, y2)
    end

    local radius = 6.5
    for i = 0, 11 do
        local a = i * math.pi / 6
        local b = (i + 1) * math.pi / 6
        Line(radius * math.cos(a), radius * math.sin(a),
            radius * math.cos(b), radius * math.sin(b))
    end
    Line(0, 0, 0, 4)
    Line(0, 0, 3, -2)

    indicator:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR_RIGHT")
        GameTooltip:SetText("Cached character data")
        GameTooltip:AddLine("Last saved snapshot, not live data.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    indicator:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    indicator:Hide()
    header.CachedIndicator = indicator
    return indicator
end

function Components:AttachHeaderSearch(frame, header, options)
    if not frame or not header then
        return nil
    end

    options = options or {}

    local title = options.title or header.Title
    local inset = options.inset or 90
    local top = options.metallic and -Styles.Metrics.headerActionInset
        or options.y or -1
    local titleButton = CreateFrame("Button", nil, header)

    titleButton:SetPoint(
        "TOPLEFT",
        header,
        "TOPLEFT",
        inset,
        top
    )
    titleButton:SetPoint(
        "TOPRIGHT",
        header,
        "TOPRIGHT",
        -inset,
        top
    )
    titleButton:SetHeight(
        options.metallic and header.ActionSize or options.buttonHeight or 24
    )

    local onDragStop = options.onDragStop
        or frame.KamiWindowOnDragStop

    if options.draggable ~= false then
        ConfigureDragHandle(titleButton, frame, onDragStop)
    end

    local search = CreateFrame(
        "EditBox",
        nil,
        header,
        options.template or "InputBoxTemplate"
    )

    local searchY = options.metallic and 0 or -1
    search:SetPoint("TOPLEFT", titleButton, "TOPLEFT", 0, searchY)
    search:SetPoint("TOPRIGHT", titleButton, "TOPRIGHT", 0, searchY)
    search:SetHeight(
        options.metallic and header.ActionSize or options.height or 22
    )
    search:SetAutoFocus(false)
    search:SetTextInsets(6, 6, 0, 0)
    if options.metallic then
        self:StyleInput(search, {
            metallic = true,
            frameColor = options.frameColor,
        })
    end

    if search.SetPropagateKeyboardInput then
        search:SetPropagateKeyboardInput(false)
    end

    search:Hide()

    local control = {
        button = titleButton,
        editBox = search,
    }

    function control:Open()
        if title then
            title:Hide()
        end

        search:Show()
        search:SetFocus()
        search:HighlightText()
    end

    function control:Close(clear)
        if clear then
            search:SetText("")
        end

        search:ClearFocus()
        search:Hide()

        if title then
            title:Show()
        end
    end

    titleButton:SetScript("OnDoubleClick", function()
        control:Open()
    end)

    search:SetScript("OnTextChanged", function(self, userInput)
        if options.onTextChanged then
            options.onTextChanged(self:GetText() or "", userInput, self)
        end
    end)

    search:SetScript("OnEscapePressed", function()
        control:Close(true)

        if options.onEscape then
            options.onEscape(search)
        end
    end)

    search:SetScript("OnEnterPressed", function()
        search:ClearFocus()
        control:Close(false)

        if options.onEnter then
            options.onEnter(search)
        end
    end)

    if options.closeOnFocusLost then
        search:SetScript("OnEditFocusLost", function()
            if search:IsShown() then
                control:Close(false)
            end
        end)
    end

    frame.titleButton = titleButton
    frame.search = search
    frame.KamiHeaderSearch = control

    return control
end
