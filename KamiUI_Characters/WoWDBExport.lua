local _, addon = ...
local UI = KamiUI
local Components = UI.Components
local Palette = UI.Palette

local slots = {
    {"Head", "HeadSlot"}, {"Neck", "NeckSlot"},
    {"Shoulder", "ShoulderSlot"}, {"Back", "BackSlot"},
    {"Chest", "ChestSlot"}, {"Wrist", "WristSlot"},
    {"Hands", "HandsSlot"}, {"Waist", "WaistSlot"},
    {"Legs", "LegsSlot"}, {"Feet", "FeetSlot"},
    {"Ring 1", "Finger0Slot"}, {"Ring 2", "Finger1Slot"},
    {"Trinket 1", "Trinket0Slot"}, {"Trinket 2", "Trinket1Slot"},
    {"Main Hand", "MainHandSlot"}, {"Off Hand", "SecondaryHandSlot"},
    {"Ranged / Relic", "RangedSlot"}, {"Shirt", "ShirtSlot"},
    {"Tabard", "TabardSlot"},
}

local function Read(func, ...)
    if type(func) ~= "function" then return false end
    local ok, a, b, c, d = pcall(func, ...)
    if not ok then return false end
    if not UI:CanAccessValue(a) or not UI:CanAccessValue(b)
        or not UI:CanAccessValue(c) or not UI:CanAccessValue(d) then
        return false
    end
    return true, a, b, c, d
end

local function Quote(value)
    return '"' .. value:gsub('[%z\1-\31\\"]', function(c)
        if c == '"' then return '\\"' end
        if c == '\\' then return '\\\\' end
        return string.format("\\u%04x", string.byte(c))
    end) .. '"'
end

local function Text(value)
    if type(value) == "string" then return value end
    return ""
end

local function Number(value)
    if type(value) == "number" and value == value
        and value ~= math.huge and value ~= -math.huge then
        return tostring(value)
    end
    return "null"
end

-- Reuse the Bags module's coherent per-character snapshots. No bank
-- access is needed; bankItems remains the last saved bank inventory.
local function InventoryCounts(index, wornBags)
    if type(index) ~= "table" then return "null" end
    local counts = {}
    local function Add(id, count)
        if type(id) == "number" and id > 0 and id == math.floor(id)
            and type(count) == "number" and count > 0
            and count == math.floor(count) then
            counts[id] = (counts[id] or 0) + count
        end
    end
    for id, count in pairs(index) do Add(id, count) end
    for _, item in ipairs(wornBags or {}) do
        Add(item.itemID, item.count or 1)
    end
    local ids, entries = {}, {}
    for id in pairs(counts) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        entries[#entries + 1] = '{"itemId":' .. Number(id)
            .. ',"count":' .. Number(counts[id]) .. '}'
    end
    return "[" .. table.concat(entries, ",") .. "]"
end

local function CaptureInventory(guid)
    local bags = UI:GetModule("Bags")
    if bags and bags.SaveCurrentCharacter then
        UI:SafeCall(bags.SaveCurrentCharacter, bags)
    end
    local db = KamiUIDB and KamiUIDB.bags
    local cached = db and db.characters and db.characters[guid]
    if not cached then
        return '{"bags":null,"bank":null}'
    end
    return '{"bags":' .. InventoryCounts(cached.items, cached.equippedBags)
        .. ',"bank":' .. InventoryCounts(cached.bankItems,
            cached.bank and cached.bank.equippedBags) .. '}'
end

local function Capture()
    if InCombatLockdown and InCombatLockdown() then
        return nil, "Export after combat."
    end

    local guid = UI:GetCharacterGUIDKey()
    local nameOK, first, surname = Read(UnitName, "player")
    local classOK, _, classFile = Read(UnitClass, "player")
    local levelOK, level = Read(UnitLevel, "player")
    if not guid or not nameOK or type(first) ~= "string" or first == ""
        or not classOK or type(classFile) ~= "string"
        or not levelOK or type(level) ~= "number"
        or level < 1 or level > 60 then
        return nil, "Character data is not available yet."
    end
    local name = first
    if type(surname) == "string" and surname ~= "" then
        name = name .. " " .. surname
    end
    local _, realm = Read(GetRealmName)
    local _, _, race = Read(UnitRace, "player")
    local _, version, build = Read(GetBuildInfo)

    local equipment = {}
    for _, slot in ipairs(slots) do
        local slotOK, id = Read(GetInventorySlotInfo, slot[2])
        if not slotOK or type(id) ~= "number" then
            return nil, "Cannot read slot: " .. slot[1]
        end
        local itemOK, itemID = Read(GetInventoryItemID, "player", id)
        local linkOK, link = Read(GetInventoryItemLink, "player", id)
        local textureOK, texture = Read(GetInventoryItemTexture, "player", id)
        if not itemOK or not linkOK or not textureOK then
            return nil, "Cannot read equipment: " .. slot[1]
        end
        local value = "null"
        if itemID or link or texture then
            local itemString = type(link) == "string"
                and link:match("|H(item:[^|]+)|h")
            local linkID = itemString
                and tonumber(itemString:match("^item:(%d+)"))
            if type(itemID) ~= "number" or itemID <= 0
                or linkID ~= itemID then
                return nil, "Item data not ready: " .. slot[1]
            end
            value = '{"itemId":' .. Number(itemID)
                .. ',"itemString":' .. Quote(itemString) .. '}'
        end
        equipment[#equipment + 1] = "    " .. Quote(slot[1]) .. ": " .. value
    end

    -- Observed effective primary stats, not gear-only contributions.
    local stats = {}
    for i, key in ipairs({
        "strength", "agility", "stamina", "intellect", "spirit"
    }) do
        local ok, _, effective = Read(UnitStat, "player", i)
        if ok and type(effective) == "number" then
            stats[#stats + 1] = Quote(key) .. ":" .. Number(effective)
        end
    end
    local formOK, form = Read(GetShapeshiftForm)
    return table.concat({
        "{",
        '  "format": "wowdb-character",',
        '  "version": 2,',
        '  "character": {',
        '    "guid": ' .. Quote(guid) .. ',',
        '    "name": ' .. Quote(name) .. ',',
        '    "classFile": ' .. Quote(classFile) .. ',',
        '    "level": ' .. Number(level) .. ',',
        '    "realm": ' .. Quote(Text(realm)) .. ',',
        '    "race": ' .. Quote(Text(race)),
        "  },",
        '  "clientBuild": ' .. Quote(Text(version) .. "." .. Text(build)) .. ',',
        '  "observedStats": {' .. table.concat(stats, ",") .. '},',
        '  "formIndex": ' .. (formOK and Number(form) or "null") .. ',',
        '  "inventory": ' .. CaptureInventory(guid) .. ',',
        '  "equipment": {',
        table.concat(equipment, ",\n"),
        "  }",
        "}",
    }, "\n")
end

function addon.ShowWoWDBExport(parent)
    local payload, reason = Capture()
    if not payload then
        UI:Print(reason)
        return
    end

    local dialog = parent.WoWDBExportDialog
    if not dialog then
        local header
        dialog, header = Components:CreateWindow("KamiUIWoWDBExportFrame", {
            metallic = true, width = 680, height = 440, strata = "DIALOG",
            backgroundColor = Palette.window.neutral,
            borderColor = parent.KamiClassTint,
            header = { title = "WoWDB Character Export", height = 32 },
        })
        dialog:SetPoint("CENTER", UIParent, "CENTER")
        Components:CreateHeaderCloseButton(header, {
            metallic = true, frameColor = parent.KamiClassTint,
            clicks = {"LeftButtonUp"},
            onClick = function() dialog:Hide() end,
        })
        local hint = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", dialog, "TOPLEFT", 12, -38)
        hint:SetText("Ctrl+A, Ctrl+C to copy. Paste in WoWDB / Gear Planner.")
        local scroll = CreateFrame("ScrollFrame", nil, dialog,
            "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", dialog, "TOPLEFT", 12, -61)
        scroll:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -30, 12)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject(ChatFontNormal)
        edit:SetWidth(630)
        edit:SetHeight(1)
        edit:SetTextInsets(3, 3, 3, 3)
        edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
        scroll:SetScrollChild(edit)
        dialog.edit, dialog.scroll = edit, scroll
        dialog:SetScript("OnHide", function() edit:ClearFocus() end)
        Components:RegisterEscapeClose(dialog)
        parent.WoWDBExportDialog = dialog
    end
    dialog:Show()
    dialog:Raise()
    dialog.edit:SetText(payload)
    dialog.edit:SetCursorPosition(0)
    dialog.scroll:SetVerticalScroll(0)
    dialog.edit:SetFocus()
    dialog.edit:HighlightText()
end
