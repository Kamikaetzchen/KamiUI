KamiUI = KamiUI or {}

local UI = KamiUI

UI.name = "KamiUI"
function UI:Print(...)
    print("|cff66ccffKamiUI:|r", ...)
end

function UI:CanAccessValue(value)
    if canaccessvalue then
        return canaccessvalue(value)
    end

    if issecretvalue then
        return not issecretvalue(value)
    end

    return true
end

function UI:GetFrameCenterOffset(frame, relativeTo)
    relativeTo = relativeTo or UIParent

    if not frame
        or not relativeTo
        or not frame.GetCenter
        or not relativeTo.GetCenter
    then
        return nil
    end

    local frameX, frameY = frame:GetCenter()
    local relativeX, relativeY = relativeTo:GetCenter()

    if not frameX
        or not frameY
        or not relativeX
        or not relativeY
    then
        return nil
    end

    return {
        x = frameX - relativeX,
        y = frameY - relativeY,
    }
end

function UI:SetFrameCenterOffset(
    frame,
    position,
    fallbackX,
    fallbackY,
    relativeTo
)
    if not frame then
        return
    end

    relativeTo = relativeTo or UIParent

    local x = fallbackX or 0
    local y = fallbackY or 0

    if position then
        x = position.x or x
        y = position.y or y
    end

    frame:ClearAllPoints()
    frame:SetPoint("CENTER", relativeTo, "CENTER", x, y)
end

local function ApplyDefaults(target, defaults)
    if type(defaults) ~= "table" then
        return target
    end

    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end

            ApplyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end

    return target
end

function UI:GetDatabase(key, defaults)
    KamiUIDB = KamiUIDB or {}

    if key == nil then
        return ApplyDefaults(KamiUIDB, defaults)
    end

    if type(KamiUIDB[key]) ~= "table" then
        KamiUIDB[key] = {}
    end

    return ApplyDefaults(KamiUIDB[key], defaults)
end

local function SafeCallResult(ok, ...)
    if not ok then
        return nil
    end

    -- Preserve the complete return list, including nil holes.
    return ...
end

function UI:SafeCall(func, ...)
    if type(func) ~= "function" then
        return nil
    end

    return SafeCallResult(pcall(func, ...))
end

function UI:GetCurrentCharacterNames()
    local first, surname = UnitName("player")

    first = first or "Player"

    if surname and surname ~= "" then
        return first, surname, first .. " " .. surname
    end

    return first, nil, first
end

function UI:GetCurrentCharacterKey()
    -- The full Player GUID is stable even when Forever hides realm names.
    local guid = self.GetCharacterGUIDKey
        and self:GetCharacterGUIDKey()
    if guid then return guid end

    -- Only used while the client has not exposed the player GUID yet.
    local _, _, fullName = self:GetCurrentCharacterNames()
    local realm = GetRealmName and GetRealmName() or ""
    return realm .. "::" .. fullName
end

function UI:GetCurrentCharacterName()
    local _, _, fullName = self:GetCurrentCharacterNames()

    return fullName
end

function UI:ParseCharacterKey(key)
    local realm, name = string.match(key or "", "^(.-)::(.*)$")

    return realm or "", name or "Unknown"
end

-- Bank characters share a surname, regardless of their first name.
-- Fall back to the full name/key for older snapshots without a surname.
function UI:IsBankCharacter(character, key)
    local surname = character and character.surname

    if type(surname) == "string" and self:CanAccessValue(surname)
        and surname ~= "" then
        return string.lower(surname) == "kami"
    end

    local name = character and character.name
    if type(name) ~= "string" or not self:CanAccessValue(name)
        or name == "" then
        name = select(2, self:ParseCharacterKey(key))
    end

    return type(name) == "string" and self:CanAccessValue(name)
        and string.match(string.lower(name), "%s+kami$") ~= nil
end

function UI:GetCharactersModule()
    if not self.GetModule then
        return nil
    end

    local characters = self:GetModule("Characters")

    if characters and characters.GetCharacters then
        return characters
    end

    return nil
end

function UI:GetCharacterProfile(key, legacy)
    local characters = self:GetCharactersModule()

    if characters and characters.GetCharacter then
        local character = characters:GetCharacter(key)

        if character then
            return character
        end
    end

    local realm, name = self:ParseCharacterKey(key)
    local profile = {
        name = legacy and legacy.name or name,
        firstName = legacy and legacy.firstName,
        surname = legacy and legacy.surname,
        classFile = legacy and legacy.classFile,
        realm = legacy and legacy.realm or realm,
        money = legacy and legacy.money or 0,
    }

    if key == self:GetCurrentCharacterKey() then
        local firstName, surname, fullName =
            self:GetCurrentCharacterNames()

        profile.name = fullName
        profile.firstName = firstName
        profile.surname = surname
        profile.realm = GetRealmName and GetRealmName() or ""
        profile.classFile = select(2, UnitClass("player"))
        profile.money = GetMoney and GetMoney() or 0
    end

    return profile
end

function UI:SortCharacterEntries(entries, getCharacter)
    local currentKey = self:GetCurrentCharacterKey()

    getCharacter = getCharacter or function(entry)
        return entry.character or entry.profile or {}
    end

    table.sort(entries, function(left, right)
        local leftCharacter = getCharacter(left) or {}
        local rightCharacter = getCharacter(right) or {}
        local leftBank = self:IsBankCharacter(leftCharacter, left.key)
        local rightBank = self:IsBankCharacter(rightCharacter, right.key)

        -- Bank alts always follow regular characters, including the current one.
        if leftBank ~= rightBank then
            return not leftBank
        end

        local leftCurrent = left.key == currentKey
        local rightCurrent = right.key == currentKey

        if leftCurrent ~= rightCurrent then
            return leftCurrent
        end
        local leftName = string.lower(leftCharacter.name or "")
        local rightName = string.lower(rightCharacter.name or "")

        if leftName ~= rightName then
            return leftName < rightName
        end

        -- Stable ordering for identical display names.
        return left.key < right.key
    end)

    return entries
end

function UI:GetSortedCharacterProfiles(fallbackCharacters)
    local characters = self:GetCharactersModule()

    if characters and characters.GetSortedCharacters then
        return characters:GetSortedCharacters()
    end

    local entries = {}

    for key, legacy in pairs(fallbackCharacters or {}) do
        entries[#entries + 1] = {
            key = key,
            character = self:GetCharacterProfile(key, legacy),
        }
    end

    return self:SortCharacterEntries(entries)
end

function UI:GetViewedCharacterData(viewCharacterKey, dataByKey)
    local currentKey = self:GetCurrentCharacterKey()
    local key = viewCharacterKey or currentKey

    return key, dataByKey and dataByKey[key] or nil, key == currentKey
end

function UI:GetSortedCharacterData(dataByKey)
    local entries = {}

    for _, entry in ipairs(self:GetSortedCharacterProfiles(dataByKey)) do
        local data = dataByKey and dataByKey[entry.key]

        if data then
            entries[#entries + 1] = {
                key = entry.key,
                character = data,
                profile = entry.character,
            }
        end
    end

    return entries
end

function UI:GetContainerNumSlots(bagID)
    if C_Container and C_Container.GetContainerNumSlots then
        return C_Container.GetContainerNumSlots(bagID) or 0
    end

    if _G.GetContainerNumSlots then
        return _G.GetContainerNumSlots(bagID) or 0
    end

    return 0
end

function UI:GetContainerItemInfo(bagID, slotID)
    if C_Container and C_Container.GetContainerItemInfo then
        return C_Container.GetContainerItemInfo(bagID, slotID)
    end

    return nil
end

-- Snapshot the actual instance binding, never the static bind type.
-- Unknown or restricted states stay nil; false must be saved explicitly.
function UI:GetContainerItemBound(info)
    if not self:CanAccessValue(info) or not info then return nil end
    local bound = info.isBound
    if self:CanAccessValue(bound) and type(bound) == "boolean" then
        return bound
    end
end

function UI:GetEquipmentItemBound(slotID)
    if not self:CanAccessValue(slotID) or type(slotID) ~= "number"
        or not ItemLocation or not ItemLocation.CreateFromEquipmentSlot
        or not C_Item or not C_Item.IsBound or not C_Item.DoesItemExist
    then
        return nil
    end

    local location = self:SafeCall(
        ItemLocation.CreateFromEquipmentSlot, ItemLocation, slotID
    )
    if not self:CanAccessValue(location) or not location then return nil end
    local exists = self:SafeCall(C_Item.DoesItemExist, location)
    if not self:CanAccessValue(exists) or exists ~= true then return nil end

    local bound = self:SafeCall(C_Item.IsBound, location)
    if self:CanAccessValue(bound) and type(bound) == "boolean" then
        return bound
    end
end

function UI:GetContainerNumFreeSlots(bagID)
    if C_Container and C_Container.GetContainerNumFreeSlots then
        return C_Container.GetContainerNumFreeSlots(bagID)
    end

    if _G.GetContainerNumFreeSlots then
        return _G.GetContainerNumFreeSlots(bagID)
    end

    return 0, 0
end

function UI:CountContainerFreeSlots(bagID)
    local free = 0

    for slotID = 1, self:GetContainerNumSlots(bagID) do
        if not self:GetContainerItemInfo(bagID, slotID) then
            free = free + 1
        end
    end

    return free
end

function UI:GetBagInventoryID(bagID)
    if C_Container and C_Container.ContainerIDToInventoryID then
        return C_Container.ContainerIDToInventoryID(bagID)
    end

    if ContainerIDToInventoryID then
        return ContainerIDToInventoryID(bagID)
    end

    return nil
end

function UI:HasFlag(value, flag)
    if not value or not flag or flag <= 0 then
        return false
    end

    return value % (flag * 2) >= flag
end

function UI:FormatNumber(value)
    if BreakUpLargeNumbers then
        return BreakUpLargeNumbers(value or 0)
    end

    return tostring(value or 0)
end

function UI:FormatMoney(copper, options)
    options = options or {}
    copper = math.max(0, copper or 0)

    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local bronze = copper % 100
    local iconSize = options.iconSize or 14
    local iconYOffset = options.iconYOffset or 0
    local showAll = options.showAll == true
    local spacing = options.compact and "" or " "
    local parts = {}

    local function AddPart(value, icon)
        parts[#parts + 1] = string.format(
            "%d%s|TInterface\\MoneyFrame\\%s:%d:%d:0:%d|t",
            value,
            spacing,
            icon,
            iconSize,
            iconSize,
            iconYOffset
        )
    end

    if showAll or gold > 0 then
        AddPart(gold, "UI-GoldIcon")
    end

    if showAll or silver > 0 or gold > 0 then
        AddPart(silver, "UI-SilverIcon")
    end

    AddPart(bronze, "UI-CopperIcon")

    return table.concat(parts, spacing)
end

function UI:SaveFramePosition(
    frame,
    database,
    key,
    relativeTo,
    reanchor
)
    if type(database) ~= "table" then
        return nil
    end

    local position = self:GetFrameCenterOffset(frame, relativeTo)

    if not position then
        return nil
    end

    key = key or "position"
    database[key] = position

    if reanchor then
        self:SetFrameCenterOffset(frame, position, nil, nil, relativeTo)
    end

    return position
end

function UI:ApplyFramePosition(
    frame,
    database,
    key,
    fallbackX,
    fallbackY,
    relativeTo,
    onlyIfSaved
)
    key = key or "position"
    local position = type(database) == "table" and database[key] or nil

    if onlyIfSaved and not position then
        return false
    end

    self:SetFrameCenterOffset(
        frame,
        position,
        fallbackX,
        fallbackY,
        relativeTo
    )

    return position ~= nil
end

UI.currentBottomInset = 0

function UI:GetBottomInset()
    return self.currentBottomInset
end

-- Keep the preferred client settings consistent across fresh characters,
-- UI reloads and separate Forever/Beta installations.
-- Avoid changing unknown CVars: client variants expose different ones.
local PREFERRED_CVARS = {
    { "cameraDistanceMaxZoomFactor", "4" }, -- Maximum Classic zoom
    { "cameraSmoothStyle", "0" },           -- Never adjust camera
    { "deselectOnClick", "1" },             -- Sticky Targeting off
    { "interactOnLeftClick", "0" },         -- Left click never interacts
    { "autoLootDefault", "1" },             -- QuickLoot reads this setting
    { "enableFloatingCombatText", "1" },   -- Incoming player combat text
    { "floatingCombatTextCombatDamage", "1" },    -- Older clients
    { "floatingCombatTextCombatDamage_v2", "1" }, -- Newer clients
}

local function ApplyPreferredCVars()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if not get or not set then return end

    for _, entry in ipairs(PREFERRED_CVARS) do
        local name, desired = entry[1], entry[2]
        local ok, current = pcall(get, name)
        if ok and current ~= nil and current ~= ""
            and tostring(current) ~= desired then
            pcall(set, name, desired)
        end
    end

    -- Setting the CVar alone does not always load Blizzard's incoming
    -- scrolling combat text UI; use its standard on-demand loader.
    if CombatText_LoadUI then
        pcall(CombatText_LoadUI)
    end
end

local settingsFrame = CreateFrame("Frame")
settingsFrame:RegisterEvent("PLAYER_LOGIN")
settingsFrame:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    ApplyPreferredCVars()
end)

-- Shortcut for Blizzard's native Quick Keybind Mode. KamiUI_ActionBars
-- already handles hover bindings on our custom action buttons.
SLASH_KAMIQUICKKEYBIND1 = "/kb"
SlashCmdList["KAMIQUICKKEYBIND"] = function()
    if InCombatLockdown and InCombatLockdown() then
        UI:Print("Quick Keybind Mode is unavailable during combat.")
        return
    end

    if not QuickKeybindFrame then
        if C_AddOns and C_AddOns.LoadAddOn then
            pcall(C_AddOns.LoadAddOn, "Blizzard_QuickKeybind")
        elseif LoadAddOn then
            pcall(LoadAddOn, "Blizzard_QuickKeybind")
        end
    end

    if QuickKeybindFrame then
        if not QuickKeybindFrame:IsShown() then
            QuickKeybindFrame:Show()
        end
    else
        UI:Print("Blizzard Quick Keybind Mode is unavailable.")
    end
end

UI:Print("Core loaded")