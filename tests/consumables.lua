-- Run from the repository root with Lua (or texlua).
local noop = function() end
local function widget()
    local w = {
        SetText = function(self, text) self.text = text end,
        SetHeight = function(self, height) self.height = height end,
        SetWidth = function(self, width) self.width = width end,
        SetShown = function(self, shown) self.shown = shown end,
        Hide = function(self) self.shown = false end,
        Show = function(self) self.shown = true end,
        SetScript = function(self, event, f) self[event] = f end,
        GetScript = function(self, event) return rawget(self, event) end,
    }
    return setmetatable(w, { __index = function(t, key)
        if key == "CreateFontString" or key == "CreateTexture" then
            return widget
        end
        if key == "profile" or key == "profileDelete" then return nil end
        return noop
    end })
end
CreateFrame = widget
local db = {}
local guid = "Player-1-00000001"
KamiUI = {
    Palette = { muted = {1,1,1}, text = {1,1,1}, gold = {1,1,1},
        metallicTint = { neutral = {1,1,1} } },
    Styles = { Metrics = { windowContentInset = 6, windowContentGap = 6 },
        SetTextColor = noop },
    Components = {
        StyleButton = noop,
        CreateTab = function() return widget() end,
        RefreshDropdown = noop,
        CreateDropdown = function(self, parent, options) return options end,
        CreateItemDisplayButton = function(_, _, options)
            local w = widget()
            w.size = options.size
            return w
        end,
        SetItemSlotData = function(self, button, data) button.data = data end,
        SetItemSlotFrameColor = noop,
        SetTabState = function(self, tab, active) tab.active = active end,
    },
    NewModule = function() return {} end,
    GetModule = function() return nil end,
    GetCharacterGUIDKey = function() return guid end,
    GetDatabase = function(self, key) assert(key == "account"); return db end,
    SafeCall = function(self, f, ...) return f(...) end,
    CanAccessValue = function() return true end,
}
dofile("KamiUI/Consumables.lua")
local data = KamiUI.Consumables
local rows = data:GetRows()
local strength
for _, row in ipairs(rows) do if row.label == "Strength" then strength = row.items end end
assert(strength[1] == 12451 and strength[2] == 250351 and strength[3] == 9206)
-- Every catalogue item is reachable exactly once in the ordered list.
local seen = {}
for _, id in ipairs(data.itemOrder) do
    assert(data.items[id] and not seen[id])
    seen[id] = true
end
for id in pairs(data.items) do assert(seen[id]) end
local flattened = data:GetRows(5)
local groupIndex, groupsSeen = 1, 0
for i, row in ipairs(flattened) do
    assert(#row.items > 0 and #row.items <= 5)
    if row.start then
        groupsSeen = groupsSeen + 1
        groupIndex = 1
        assert(row.label == rows[groupsSeen].label)
    else
        assert(row.label == "" and row.group == flattened[i-1].group)
        assert(#flattened[i-1].items == 5)
    end
    for _, id in ipairs(row.items) do
        assert(id == rows[groupsSeen].items[groupIndex])
        groupIndex = groupIndex + 1
    end
    if not flattened[i+1] or flattened[i+1].start then
        assert(groupIndex - 1 == #rows[groupsSeen].items)
    end
end
assert(groupsSeen == #rows)
assert(#data:GetRows(5) > #rows)
assert(data:GetDetail(data.items[13934]) == "+40 AP / +5% XP")
assert(data:GetDetail(data.items[250081]) == "+20 STA / +5% XP")
assert(not data.items[10308] and not data:GetConflict(10308, 250328))
assert(data:GetConflict(3826, 250336) == "unknown")
assert(data:GetConflict(250335, 250329) == "unknown")
local loadout = {}
data:Toggle(loadout, 13510)
data:Toggle(loadout, 250335)
local combined = data:Summarize(loadout)
assert(combined.health == 1600)
data:Toggle(loadout, 274274)
assert(not loadout[13510] and loadout[274274])
local natural, _, _, incomplete = data:Summarize(loadout)
assert(not incomplete and natural.sta == 30 and natural.crit == 2
    and natural.health == 400) -- Natural flask bonuses are now totaled
data:Toggle(loadout, 250081)
data:Toggle(loadout, 21151)
data:Toggle(loadout, 12217)
assert(loadout[250081] and loadout[21151] and loadout[12217])
data:Toggle(loadout, 250070)
assert(not loadout[250081] and loadout[250070] and loadout[21151])
data:Toggle(loadout, 250943)
data:Toggle(loadout, 13446)
assert(loadout[250943] and loadout[13446])
assert(data:GetConflict(250943, 13446) == "cooldown")
assert(not data.items[20004]) -- Zandalar phase availability still unverified
assert(data.items[20747].stats.mp5 == 10 and data.items[20747].stats.heal == 20)
assert(data.items[20746].enchantID == 2626)
assert(not data.items[287979] and not data.items[287974])
assert(not data.items[6533] and not data.items[217347])
local function visible(mode, level, selected)
    local result = {}
    for _, row in ipairs(data:GetRows(5, mode, level, selected)) do
        for _, id in ipairs(row.items) do result[id] = true end
    end
    return result
end
local all = visible("all", 20)
local usable = visible("usable", 20)
local best = visible("best", 20)
assert(all[9206] and all[2454] and not all[10308])
assert(usable[2454] and usable[3391] and not usable[9206])
assert(best[3391] and not best[2454] and not best[9206])
assert(best[2871] and best[3241] and not best[2862] and not best[12404])
assert(best[3664] and best[3727] and not best[2680]) -- equivalent food
assert(visible("best", 20, {[2454] = true})[2454])
assert(not visible("best", 20, {[9206] = true})[9206])
local max = visible("best", 60)
assert(max[9206] and max[250351] and not max[2454] and not max[3391])
assert(max[250069] and max[250072] and not max[238638] and not max[3664])
assert(max[20749] and max[20748] and not max[20746])
assert(max[12404] and max[12643] and max[18262])
assert(max[21151] and not max[20709])
assert(not max[16971] and not max[7807] and max[733] and max[267341])
-- Every food has a checked use spell and exactly one stat display row.
-- Retired food stays out of all modes even if selected; the saved ID
-- is not rewritten. Alcohol and the independent chili proc still stack.
local retired = {7806, 7807, 7808, 11584, 16971, 17197, 17198, 21023, 238638}
local countFood, useSpells = 0, {}
for _, id in ipairs(data.itemOrder) do
    local item = data.items[id]
    if item.layer == "food" then
        local stat = next(item.stats)
        assert(item.xpBonus == 5 and item.xpUseSpellID)
        assert(#item.groups == 1 and item.groups[1] == "food:" .. stat)
        assert(data:GetDetail(item):find("+5% XP", 1, true))
        countFood = countFood + 1
        useSpells[item.xpUseSpellID] = true
    elseif item.layer == "alcohol" then
        assert(item.groups[1] == "alcohol" and not item.xpBonus)
    end
end
local spellCount = 0
for _ in pairs(useSpells) do spellCount = spellCount + 1 end
assert(countFood == 101 and spellCount == 52)
assert(data.items[12217].groups[1] == "food:other")
assert(not data.items[12217].xpBonus)
for _, id in ipairs(retired) do
    local prior = {[id] = true}
    assert(not data.items[id] and not visible("all", 60, prior)[id])
    assert(not visible("best", 60, prior)[id])
    assert(select(2, data:Summarize(prior)) == 0 and prior[id])
end
-- Per-stat rows sort descending regardless of catalogue insertion order.
-- Equal-power choices survive Best available, selected lower ranks too.
local level18 = data:GetRows(5, "usable", 18)
local seenFoodGroups, last = {}, {}
for _, row in ipairs(level18) do
    local stat = row.group:match("^food:(.+)$")
    if stat and stat ~= "other" then
        seenFoodGroups[stat] = true
        for _, id in ipairs(row.items) do
            local val = data.items[id].stats[stat]
            assert(val and (not last[stat] or last[stat] >= val))
            last[stat] = val
        end
    end
end
assert(seenFoodGroups.str and seenFoodGroups.agi and seenFoodGroups.sta
    and seenFoodGroups.int and seenFoodGroups.spi and seenFoodGroups.ap
    and seenFoodGroups.heal and seenFoodGroups.spell)
assert(not seenFoodGroups.crit and not seenFoodGroups.armor)
assert(visible("best", 18, {[2680] = true})[2680])
assert(not visible("best", 18)[2680])
assert(visible("best", 18)[3664] and visible("best", 18)[3727])
assert(data:GetConflict(3664, 5480) == "exclusive")
assert(not data:GetConflict(3664, 21151))
assert(not data:GetConflict(3664, 12217))
assert(data:GetConflict(2454, 3391) == "exclusive")
local oldSelection = {[10308] = true, [2454] = true}
assert(select(2, data:Summarize(oldSelection)) == 1 and oldSelection[10308])
data:Toggle(oldSelection, 3391)
assert(not oldSelection[2454] and oldSelection[3391])

local selected = {}
data:Toggle(selected, 13452)
data:Toggle(selected, 9187)
assert(selected[9187] and not selected[13452])
data:Toggle(selected, 250328)
assert(selected[9187] and selected[250328])
assert(data:GetConflict(9187, 250328) == "unknown")
local totals, n, warnings = data:Summarize(selected)
assert(n == 2 and warnings == 1 and totals.agi == 25 and totals.int == 25)
data:Toggle(selected, 9187)
data:Toggle(selected, 250069)
totals, n, warnings = data:Summarize(selected)
assert(n == 2 and warnings == 0 and totals.agi == 45)
assert(data:GetConflict(13452, 250351) == "partial")
assert(data:GetConflict(13444, 13446) == "cooldown")

-- Only the modern item API is supplied: no legacy global GetItemInfo.
local ready, owned = false, 3
C_Item = {
    GetItemInfo = function(id)
        if ready then
            return "Native " .. id, "item:" .. id, 1, nil,nil,nil,nil,nil,nil,123
        end
    end,
    GetItemIconByID = function() return 456 end,
    GetItemCount = function(id, bank, uses, reagent, account)
        assert(not bank and not uses and not reagent and not account)
        return id == 250328 and owned or 0
    end,
}
local f = assert(io.open("KamiUI_Account/Account.lua"))
local source = f:read("*a")
f:close()
source = source:gsub("Module:Initialize%(%)%s*$", [[
    RenderCharacters = function() end
    RenderGoldHistory = function() end
    RenderItems = function() end
    BuildItems = function() return {}, {} end
    return Module, CreateConsumablesPane
]])
local module, create = assert(load(source))()
local function newPane()
    local frame = widget()
    frame.charactersPane, frame.itemsPane, frame.goldPane =
        widget(), widget(), widget()
    frame.tabs = {{page = "characters"}, {page = "items"},
        {page = "gold"}, {page = "consumables"}}
    module.frame = frame
    create(frame)
    module:SetPage("consumables")
    assert(frame.consumablesPane.shown and frame.tabs[4].active)
    return frame.consumablesPane
end
local level = 60
UnitLevel = function() return level end
local pane = newPane()
assert(pane.filters.best.active)
pane.filters.all:OnClick()
assert(pane.filters.all.active and not pane.filters.best.active)
assert(not pane.profile)
assert(#pane.rows == 13)
for index, row in ipairs(pane.rows) do
    assert(row.height == 30 and #row.cells == 5)
    for _, cell in ipairs(row.cells) do
        assert(cell.height == 30 and cell.icon.size == 24)
    end
    assert(row.separator.shown == (index > 1 and flattened[index].start))
end
StaticPopupDialogs = {}
StaticPopup_Show = noop
local function createProfile(name)
    pane.newProfile:OnClick()
    StaticPopupDialogs.KAMIUI_CONSUMABLE_PROFILE_NAME.OnAccept({EditBox={GetText=function() return name end}})
end
createProfile("Cat")
local cat = pane.profile
local function cellsFor(id)
    local matches = {}
    for _, row in ipairs(pane.rows) do
        if row.shown then
            for _, cell in ipairs(row.cells) do
                if cell.shown and cell.itemID == id then
                    matches[#matches + 1] = cell
                end
            end
        end
    end
    return matches
end
local cells = cellsFor(250328)
assert(#cells == 2 and cells[1].icon.data.countText == "3")
assert(cellsFor(13452)[1].icon.data.countText == "0")
cells[1]:OnClick()
assert(cells[1].selected.shown and cells[2].selected.shown)
assert(pane.summary.text:find("+25 AGI", 1, true))
assert(pane.status.text == "1 selected")
ready, owned = true, 6
module:Refresh()
assert(cells[1].icon.data.countText == "6")
assert(cells[1].name.text == "Native 250328")
createProfile("Rogue")
assert(not cellsFor(250328)[1].selected.shown)
pane.dropdown.onSelect(cat)
assert(cellsFor(250328)[1].selected.shown)
pane:OnMouseWheel(-100)
assert(pane.offset == math.max(0, #data:GetRows(5) - #pane.rows))
for index, row in ipairs(pane.rows) do
    local expected = flattened[pane.offset + index]
    assert(row.label.text == expected.label)
    assert(row.separator.shown == (index > 1 and expected.start))
    for column, cell in ipairs(row.cells) do
        assert(cell.shown == (expected.items[column] ~= nil))
    end
end
pane = newPane()
assert(pane.profile == cat and cellsFor(250328)[1].selected.shown)
module:SetPage("gold")
assert(not pane.shown)
-- Each GUID keeps its selection while definitions remain account-wide.
local rogue = db.consumables.profiles[2]
db.consumables.activeProfile = "Rogue" -- pre-upgrade migration default
guid = "Player-1-00000002"
pane = newPane()
assert(pane.filters.best.active and pane.profile == rogue)
pane.filters.usable:OnClick()
assert(pane.filters.usable.active)
level = 20
module:Refresh()
assert(not cellsFor(250328)[1])
level = 60
module:Refresh()
pane.dropdown.onSelect(cat)
assert(db.consumables.activeProfile == "Rogue")
guid = "Player-1-00000001"
pane = newPane()
assert(pane.filters.all.active and pane.profile == cat)
pane.dropdown.onSelect(rogue)
guid = "Player-1-00000002"
pane = newPane()
assert(pane.profile == cat and module:GetActiveConsumableSelection()[250328])
pane.renameProfile:OnClick()
StaticPopupDialogs.KAMIUI_CONSUMABLE_PROFILE_NAME.OnAccept(
    {EditBox={GetText=function() return "Feral" end}})
assert(cat.label == "Feral")
assert(db.consumables.characters[guid].activeProfile == "Feral")
guid = "Player-1-00000001"
pane = newPane()
assert(pane.profile == rogue)
pane.dropdown.onSelect(cat)
guid = "Player-1-00000002"
pane = newPane()
assert(pane.profile == cat)
-- Build the actual dropdown delete callback and confirm the popup.
local row = widget()
row.GetFrameLevel = function() return 1 end
row.text = widget()
KamiUI.Components.CloseDropdown = noop
KamiUI.Components.StyleCloseButton = noop
pane.dropdown.styleRow(row, cat, nil, nil, pane.dropdown)
row.profileDelete:OnClick()
StaticPopupDialogs.KAMIUI_CONSUMABLE_PROFILE_DELETE.OnAccept()
assert(pane.profile == rogue)
guid = "Player-1-00000001"
pane = newPane()
assert(pane.profile == rogue)
pane.dropdown.styleRow(row, rogue, nil, nil, pane.dropdown)
row.profileDelete:OnClick()
StaticPopupDialogs.KAMIUI_CONSUMABLE_PROFILE_DELETE.OnAccept()
assert(not pane.profile and not next(module:GetActiveConsumableSelection()))
assert(db.consumables.activeProfile == nil)
assert(db.consumables.characters[guid].activeProfile == nil)
guid = nil
assert(not next(module:GetActiveConsumableSelection()))
assert(db.consumables.characters[""] == nil)
print("Consumables planner and character profiles smoke test passed")
