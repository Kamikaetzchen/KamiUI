local _, addon = ...
local UI = KamiUI
local Components = UI.Components
local Styles = UI.Styles
local Palette = UI.Palette
local Layout = UI.Layout.Characters
local PetPane = {}
addon.PetPane = PetPane

local function Readable(value, kind)
    return UI:CanAccessValue(value) and type(value) == kind
end

local function Number(value)
    return Readable(value, "number") and value or nil
end

local function Text(value)
    return Readable(value, "string") and value or "--"
end

local function FormatNumber(value)
    value = Number(value)
    return value and tostring(math.floor(value + 0.5)) or "--"
end

function PetPane.Available()
    local exists = UI:SafeCall(UnitExists, "pet")
    local hasUI = UI:SafeCall(HasPetUI)
    return Readable(exists, "boolean") and exists
        and Readable(hasUI, "boolean") and hasUI
end

local function Label(parent, role)
    local text = parent:CreateFontString(nil, "OVERLAY")
    Styles:ApplyText(text, role or "normal")
    return text
end

local function Row(parent, y, label, height)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 6, y)
    row:SetPoint("TOPRIGHT", -6, y)
    row:SetHeight(height or 17)

    local name = Label(row)
    name:SetPoint("LEFT")
    name:SetText(label)

    local value = Label(row)
    value:SetPoint("LEFT", name, "RIGHT", 6, 0)
    value:SetPoint("RIGHT")
    value:SetJustifyH("RIGHT")
    value:SetText("--")
    return value
end

local function Section(parent, y, title)
    local section = Components:CreateSection(parent, {
        text = title,
        button = false,
        height = 18,
    })
    section:SetPoint("TOPLEFT", 0, y)
    section:SetPoint("TOPRIGHT", 0, y)
end

function PetPane.Create(frame)
    local inset = Styles.Metrics.windowContentInset
    local gap = Styles.Metrics.windowContentGap
    local pane = CreateFrame("Frame", nil, frame)
    pane:SetPoint("TOPLEFT", inset, -Layout.HEADER_HEIGHT - gap)
    pane:SetPoint("BOTTOMRIGHT", -inset, inset)
    frame.petPane = pane

    local left = CreateFrame("Frame", nil, pane)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(Layout.LEFT_PANE_WIDTH - inset)

    local right = CreateFrame("Frame", nil, pane)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 1, 0)
    right:SetPoint("BOTTOMRIGHT")

    local divider = right:CreateTexture(nil, "OVERLAY")
    divider:SetPoint("TOPLEFT", 0, 0)
    divider:SetPoint("BOTTOMLEFT", 0, 0)
    divider:SetWidth(1)
    divider:SetColorTexture(unpack(Palette.border))

    local modelPanel = CreateFrame("Frame", nil, left, "BackdropTemplate")
    modelPanel:SetPoint("TOP", 0, 0)
    modelPanel:SetSize(230, 222)
    modelPanel.KamiMetallicPanel = Components:ApplyMetallicPanel(
        modelPanel, { sliceSize = Styles.DarkMetallic.modelSlice })
    pane.modelPanel = modelPanel

    local model = CreateFrame("PlayerModel", nil, modelPanel)
    local modelInset = math.ceil(Styles.DarkMetallic.modelSlice / 2)
    model:SetPoint("TOPLEFT", modelInset, -modelInset)
    model:SetPoint("BOTTOMRIGHT", -modelInset, modelInset)
    if model.SetPortraitZoom then model:SetPortraitZoom(0) end
    if model.SetPosition then model:SetPosition(0, 0, 0) end
    pane.model = model

    local xp = CreateFrame("StatusBar", nil, left)
    xp:SetPoint("TOPLEFT", 6, -228)
    xp:SetPoint("TOPRIGHT", -6, -228)
    xp:SetHeight(16)
    xp:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    xp:SetStatusBarColor(unpack(Palette.xpBar.experience))
    xp:SetMinMaxValues(0, 1)
    xp:SetValue(0)
    local track = xp:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(unpack(Palette.xpBar.background))
    Styles:CreateBorder(xp, { color = Palette.xpBar.border })
    local xpText = Label(xp)
    xpText:SetPoint("CENTER")
    pane.xp = xp
    pane.xpText = xpText

    local info = CreateFrame("Frame", nil, left)
    info:SetPoint("TOPLEFT", 0, -250)
    info:SetPoint("BOTTOMRIGHT")
    pane.info = info
    Section(info, 0, "Companion")
    pane.happiness = Row(info, -18, "Happiness")
    pane.loyalty = Row(info, -35, "Loyalty")
    pane.training = Row(info, -52, "Training Points")
    local diet = Label(info)
    diet:SetPoint("TOPLEFT", 6, -72)
    diet:SetPoint("TOPRIGHT", -6, -72)
    diet:SetJustifyH("LEFT")
    diet:SetWordWrap(true)
    pane.diet = diet

    pane.stats = {}
    local y = 0
    local function AddSection(title, entries)
        Section(right, y, title)
        y = y - 18
        for _, entry in ipairs(entries) do
            pane.stats[entry[1]] = Row(right, y, entry[2])
            y = y - 17
        end
        y = y - 3
    end

    AddSection("Combat", {
        { "health", "Health" },
        { "power", "Power" },
        { "armor", "Armor" },
        { "damage", "Damage" },
        { "speed", "Attack Speed" },
        { "ap", "Attack Power" },
        { "dps", "Damage per Second" },
    })
    AddSection("Attributes", {
        { "stat1", "Strength" },
        { "stat2", "Agility" },
        { "stat3", "Stamina" },
        { "stat4", "Intellect" },
        { "stat5", "Spirit" },
    })
    AddSection("Resistances", {
        { "res2", "Fire" },
        { "res3", "Nature" },
        { "res4", "Frost" },
        { "res5", "Shadow" },
        { "res6", "Arcane" },
    })

    pane:Hide()
end

local function RefreshExperience(pane)
    local current, maximum = UI:SafeCall(GetPetExperience)
    current, maximum = Number(current), Number(maximum)
    if current and maximum and maximum > 0 then
        pane.xp:SetMinMaxValues(0, maximum)
        pane.xp:SetValue(math.max(0, math.min(current, maximum)))
        pane.xpText:SetText(string.format("XP: %d / %d (%.1f%%)",
            current, maximum, 100 * current / maximum))
    else
        pane.xp:SetMinMaxValues(0, 1)
        pane.xp:SetValue(0)
        pane.xpText:SetText(maximum == 0 and "No pet XP" or "XP: --")
    end
end

local function RefreshCompanion(pane)
    local info = C_PetInfo
    local mood, damage = UI:SafeCall(info and info.GetPetHappiness)
    mood, damage = Number(mood), Number(damage)
    local names = {
        [1] = PET_HAPPINESS1 or "Unhappy",
        [2] = PET_HAPPINESS2 or "Content",
        [3] = PET_HAPPINESS3 or "Happy",
    }
    local colors = {
        [1] = { 0.95, 0.25, 0.25 },
        [2] = Palette.gold,
        [3] = Palette.success,
    }
    local happiness = names[mood] or "--"
    if damage then
        happiness = happiness .. string.format(" (%g%% damage)", damage)
    end
    pane.happiness:SetText(happiness)
    Styles:SetTextColor(pane.happiness, colors[mood] or Palette.text)

    pane.loyalty:SetText(Text(UI:SafeCall(info and info.GetPetLoyalty)))
    local total, used = UI:SafeCall(info and info.GetPetTrainingPoints)
    total, used = Number(total), Number(used)
    pane.training:SetText(total and used
        and string.format("%d available / %d", total - used, total) or "--")

    local foods = UI:SafeCall(info and info.GetPetFoodTypes)
    local readableFoods = {}
    if Readable(foods, "table")
        and not (issecrettable and issecrettable(foods)) then
        for _, food in ipairs(foods) do
            if Readable(food, "string") then
                readableFoods[#readableFoods + 1] = food
            end
        end
    end
    pane.diet:SetText("Diet: " .. (#readableFoods > 0
        and table.concat(readableFoods, ", ") or "--"))
end

local function RefreshStats(pane)
    local stats = pane.stats
    stats.health:SetText(FormatNumber(UI:SafeCall(UnitHealthMax, "pet")))
    stats.power:SetText(FormatNumber(UI:SafeCall(UnitPowerMax, "pet")))
    local _, armor = UI:SafeCall(UnitArmor, "pet")
    stats.armor:SetText(FormatNumber(armor))

    local low, high = UI:SafeCall(UnitDamage, "pet")
    low, high = Number(low), Number(high)
    local speed = Number(UI:SafeCall(UnitAttackSpeed, "pet"))
    stats.damage:SetText(low and high
        and FormatNumber(low) .. " - " .. FormatNumber(high) or "--")
    stats.speed:SetText(speed and speed > 0
        and string.format("%.2f", speed) or "--")
    stats.dps:SetText(low and high and speed and speed > 0
        and string.format("%.1f", (low + high) / (2 * speed)) or "--")

    local base, positive, negative = UI:SafeCall(UnitAttackPower, "pet")
    base, positive, negative = Number(base), Number(positive), Number(negative)
    stats.ap:SetText(base and positive and negative
        and FormatNumber(base + positive + negative) or "--")

    for index = 1, 5 do
        local _, effective = UI:SafeCall(UnitStat, "pet", index)
        stats["stat" .. index]:SetText(FormatNumber(effective))
    end
    for school = 2, 6 do
        local _, effective = UI:SafeCall(UnitResistance, "pet", school)
        stats["res" .. school]:SetText(FormatNumber(effective))
    end
end

function PetPane.Refresh(frame, updateModel)
    local pane = frame.petPane
    if not pane or not PetPane.Available() then return end

    local name = Text(UI:SafeCall(UnitName, "pet"))
    local family = Text(UI:SafeCall(UnitCreatureFamily, "pet"))
    local level = FormatNumber(UI:SafeCall(UnitLevel, "pet"))
    frame.name:SetText(name)
    local _, classFile = UnitClass("player")
    if Readable(classFile, "string") then
        Styles:SetTextColor(frame.name, Palette:GetClassColor(classFile))
        local tint = Palette:GetClassTint(classFile)
        pane.modelPanel.KamiMetallicPanel:SetFrameColor(tint)
    end
    frame.details:SetText("Level " .. level .. " " .. family)
    if updateModel or not pane.modelLoaded then
        UI:SafeCall(pane.model.SetUnit, pane.model, "pet")
        pane.modelLoaded = true
    end
    RefreshExperience(pane)
    RefreshCompanion(pane)
    RefreshStats(pane)
end
