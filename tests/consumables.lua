-- Run from the repository root with Lua (or texlua).
local noop = function() end
local function widget()
    local w = {
        SetText = function(self, text) self.text = text end,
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
        return noop
    end })
end
CreateFrame = widget
local db = {}
KamiUI = {
    Palette = { muted = {1,1,1}, text = {1,1,1}, gold = {1,1,1},
        metallicTint = { neutral = {1,1,1} } },
    Styles = { Metrics = { windowContentInset = 6, windowContentGap = 6 },
        SetTextColor = noop },
    Components = {
        StyleButton = noop,
        CreateDropdown = function(self, parent, options) return options end,
        CreateItemDisplayButton = function() return widget() end,
        SetItemSlotData = function(self, button, data) button.data = data end,
        SetItemSlotFrameColor = noop,
        SetTabState = function(self, tab, active) tab.active = active end,
    },
    NewModule = function() return {} end,
    GetDatabase = function(self, key) assert(key == "account"); return db end,
    SafeCall = function(self, f, ...) return f(...) end,
    CanAccessValue = function() return true end,
}
dofile("KamiUI/Consumables.lua")
local data = KamiUI.Consumables
local order = {"Melee DPS", "Ranged DPS", "Caster DPS", "Tank", "Healer"}
for i, profile in ipairs(data.profiles) do
    assert(profile.label == order[i])
    local seen = {}
    for _, id in ipairs(profile.items) do
        assert(data.items[id] and not seen[id])
        seen[id] = true
    end
end
assert(#data.profiles == #order)
local melee = data.profiles[1]
local selected = {}
data:Toggle(melee, selected, 13452)
data:Toggle(melee, selected, 9187)
assert(selected[9187] and not selected[13452])
data:Toggle(melee, selected, 250328)
assert(selected[9187] and selected[250328])
assert(data:GetConflict(9187, 250328) == "unknown")
local totals, n, warnings = data:Summarize(melee, selected)
assert(n == 2 and warnings == 1 and totals.agi == 25 and totals.int == 25)
data:Toggle(melee, selected, 9187)
data:Toggle(melee, selected, 250069)
totals, n, warnings = data:Summarize(melee, selected)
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
local pane = newPane()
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
for _, profile in ipairs(data.profiles) do
    pane.dropdown.onSelect(profile)
    assert(pane.dropdown.getButtonText() == profile.label)
    assert(pane.offset == 0)
end
pane.dropdown.onSelect(melee)
assert(cellsFor(250328)[1].selected.shown)
pane:OnMouseWheel(-100)
assert(pane.offset == math.max(0, #data:GetRows(melee) - #pane.rows))
pane = newPane()
assert(pane.profile == melee and cellsFor(250328)[1].selected.shown)
module:SetPage("gold")
assert(not pane.shown)
print("Consumables planner smoke test passed")
