local UI = KamiUI
local Components = UI.Components
local window
local MAX_DEPTH, MAX_LINES, MAX_BYTES = 20, 20000, 500000

local function Accessible(value)
    return UI:CanAccessValue(value)
        and not (issecrettable and type(value) == "table" and issecrettable(value))
end

local function Scalar(value)
    if not Accessible(value) then return "<secret>" end
    local kind = type(value)
    if kind == "string" then return string.format("%q", value) end
    if kind == "number" or kind == "boolean" or kind == "nil" then
        return tostring(value)
    end
    return "<" .. kind .. ">"
end

local function Format(...)
    local lines, seen, bytes, truncated = {}, {}, 0, false
    local function Add(line)
        if truncated then return end
        if #lines >= MAX_LINES or bytes + #line > MAX_BYTES then
            truncated = true
            return
        end
        lines[#lines + 1] = line
        bytes = bytes + #line + 1
    end
    local function Walk(value, prefix, depth)
        if truncated then return end
        local indent = string.rep("    ", depth)
        if not Accessible(value) or type(value) ~= "table" then
            Add(indent .. prefix .. Scalar(value))
            return
        end
        if seen[value] then Add(indent .. prefix .. "<cycle>"); return end
        if depth >= MAX_DEPTH then Add(indent .. prefix .. "<depth limit>"); return end
        seen[value] = true
        Add(indent .. prefix .. "{")
        -- Use next rather than invoking arbitrary table metamethods.
        for key, child in next, value do
            Walk(child, "[" .. Scalar(key) .. "] = ", depth + 1)
            if truncated then break end
        end
        Add(indent .. "}")
        seen[value] = nil
    end
    local count = select("#", ...)
    if count == 0 then Add("<no return values>") end
    for i = 1, count do
        Walk(select(i, ...), "[" .. i .. "] = ", 0)
        if truncated then break end
    end
    if truncated then lines[#lines + 1] = "<output truncated>" end
    return table.concat(lines, "\n")
end

local function CreateWindow()
    local frame, header = Components:CreateWindow("KamiUIDebugDump", {
        width = 760, height = 540, metallic = true,
        header = { title = "KamiUI - Debug Output" },
    })
    frame:SetPoint("CENTER")
    Components:CreateHeaderCloseButton(header, {
        metallic = true, onClick = function() frame:Hide() end,
    })
    Components:RegisterEscapeClose(frame)
    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOM", 0, 10)
    hint:SetText("Ctrl+A / Ctrl+C")
    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -40)
    scroll:SetPoint("BOTTOMRIGHT", -32, 32)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(710)
    edit:SetHeight(460)
    edit:SetMaxLetters(0)
    edit:SetScript("OnEscapePressed", function() frame:Hide() end)
    local measure = edit:CreateFontString(nil, "ARTWORK")
    measure:SetFontObject(ChatFontNormal)
    measure:SetWidth(edit:GetWidth())
    measure:SetWordWrap(true)
    measure:Hide()
    edit:SetScript("OnTextChanged", function(self)
        measure:SetText(self:GetText())
        self:SetHeight(math.max(scroll:GetHeight(), measure:GetStringHeight() + 16))
        scroll:UpdateScrollChildRect()
    end)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(),
            self:GetVerticalScroll() - delta * 40)))
    end)
    frame:SetScript("OnHide", function() edit:ClearFocus() end)
    frame.edit, frame.scroll = edit, scroll
    return frame
end

function UI:ShowCopyText(text)
    if not window then window = CreateWindow() end
    window:Show()
    window.edit:SetText(text)
    window.edit:SetFocus()
    window.edit:HighlightText()
    window.scroll:SetVerticalScroll(0)
end

function UI:Dump(...)
    local ok, output = pcall(Format, ...)
    self:ShowCopyText(ok and output or ("Dump error: " .. Scalar(output)))
end

local function Result(ok, ...)
    if ok then UI:Dump(...) else
        UI:ShowCopyText("Lua error: " .. Scalar(...))
    end
end

SLASH_KAMIUIDUMP1 = "/kdump"
SlashCmdList.KAMIUIDUMP = function(expression)
    if not expression or not expression:match("%S") then
        UI:ShowCopyText("Usage: /kdump <Lua expression>")
        return
    end
    if not loadstring then
        UI:ShowCopyText("Lua expression evaluation is unavailable in this client.")
        return
    end
    local fn, err = loadstring("return " .. expression)
    if not fn then
        UI:ShowCopyText("Lua syntax error: " .. Scalar(err))
        return
    end
    Result(pcall(fn))
end
