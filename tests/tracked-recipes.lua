-- Tracker navigation uses live recipe IDs, never the displayed name.
local events, timers, messages, opened = {}, {}, {}, {}
local current, combat, live, ids = "current", false, 171, { 10, 11, 12 }
local module, provider = { frameInitialized = true }, nil
local tracker = { RegisterProvider = function(_, _, value)
    provider = value
end }
local characters = {
    current = { professions = {
        [171] = { professionID = 171, recipes = { [12] = {} } },
        [333] = { professionID = 333, recipes = { [20] = {} } },
    } },
    alt = { professions = {
        [999] = { professionID = 999, recipes = { [20] = {} } },
    } },
}
local function noop() end
local function widget()
    return {
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, value) self.shown = not not value end,
        IsShown = function(self) return self.shown end,
        SetText = function(self, value) self.text = value end,
        GetText = function(self) return self.text or "" end,
        SetHeight = function(self, value) self.height = value end,
        GetHeight = function(self) return self.height or 20 end,
        SetWidth = noop, GetWidth = function() return 100 end,
        SetPoint = noop, ClearAllPoints = noop, SetTexture = noop,
        SetMinMaxValues = noop,
        SetValue = function(self, value) self.value = value end,
        SetVerticalScroll = function(self, value) self.scroll = value end,
        GetVerticalScroll = function(self) return self.scroll or 0 end,
        SetCached = noop, SetTitle = noop,
    }
end
local frame = widget()
frame.craftingPage, frame.overviewPage = widget(), widget()
frame.header, frame.backButton, frame.linkButton = widget(), widget(), widget()
frame.recipeContent, frame.recipeScroll = widget(), widget()
frame.recipeScroll.KamiScrollBar = widget()
frame.searchBox, frame.characterMenu = widget(), widget()
frame.recipeRows, frame.collapsedCategories = {}, {}
for i = 1, 10 do
    local row = widget()
    row.text, row.icon, row.craftable = widget(), widget(), widget()
    row.background, row.cooldown = widget(), widget()
    row.selectionBorder = { widget() }
    frame.recipeRows[i] = row
end

KamiUI = {
    Layout = { Professions = { ROW_HEIGHT = 10 } },
    Palette = { difficulty = {}, white = {}, text = {}, gold = {} },
    Styles = { SetColor = noop, ApplyText = noop,
        State = { sectionAlpha = 1 } },
    Components = { SetHeaderExpandIcon = noop, HideHeaderExpandIcon = noop,
        FormatCharacterLabel = function() return "Character" end },
    GetModule = function(_, name)
        if name == "Professions" then return module end
        if name == "ObjectiveTracker" then return tracker end
    end,
    RegisterEvent = function(_, event, callback) events[event] = callback end,
    CanAccessValue = function() return true end,
    SafeCall = function(_, fn, ...)
        if not fn then return nil end
        local ok, a, b = pcall(fn, ...)
        if ok then return a, b end
    end,
    Print = function(_, message) messages[#messages + 1] = message end,
    CancelOutOfCombat = noop, ApplyFramePosition = noop,
}
C_Timer = { After = function(delay, fn)
    timers[#timers + 1] = { delay = delay, fn = fn }
end }
function InCombatLockdown() return combat end
local infos = {
    [10] = { recipeID = 10, name = "A", categoryID = 1, learned = true },
    [11] = { recipeID = 11, name = "B", categoryID = 1, learned = true },
    [12] = { recipeID = 12, name = "Target", categoryID = 2, learned = true },
    [20] = { recipeID = 20, name = "Other", categoryID = 3, learned = true },
    [30] = { recipeID = 30, name = "Third", categoryID = 4, learned = true },
}
C_TradeSkillUI = {
    GetBaseProfessionInfo = function()
        return live and { professionID = live } or nil
    end,
    GetRecipeInfo = function(id) return infos[id] end,
    GetAllRecipeIDs = function() return ids end,
    GetCategoryInfo = function(id) return { name = tostring(id) } end,
    OpenTradeSkill = function(id) opened[#opened + 1] = id; return true end,
    GetRecipesTracked = function(recraft) return recraft and {30} or {12,20} end,
    GetRecipeSchematic = function() return { reagentSlotSchematics = {} } end,
}
module.frame = frame
module.GetDatabase = function() return {} end
module.GetCurrentCharacterData = function() return current, characters[current] end
module.GetViewedCharacter = function(self)
    local key = self.viewCharacterKey or current
    return key, characters[key], key == current
end
module.GetCharactersModule = function()
    return { GetCurrentCharacterKey = function() return current end }
end
module.SnapshotCurrentProfession = noop

dofile("KamiUI_Professions/Frame.lua")
dofile("KamiUI_ObjectiveTracker/Professions.lua")

-- Keep the real frame/list rendering; replace only native/window setup
-- and detailed crafting widgets unrelated to navigation.
module.CreateFrame = function() return frame end
module.SuppressNativeFrame = noop
module.RefreshRecipeListCooldowns = function() return false end
module.RefreshOverview = noop
module.StopLocationRequirementWatch = noop
local detailID
module.RefreshRecipeDetails = function(self) detailID = self.selectedRecipeID end
module.frameInitialized = nil
module:InitializeFrame()

local function expect(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end
local function click(recipeID, recraft)
    for _, item in ipairs(provider:GetSection().items) do
        if item.recipeID == recipeID and item.isRecraft == recraft then
            if item.onClick then item.onClick() end
            return item.onClick ~= nil
        end
    end
    error("missing tracker row")
end

-- Existing live profession, hidden by search and collapsed category;
-- switch from an offline character and scroll the selected row into view.
module.viewCharacterKey = "alt"
module.cachedProfessionID = 999
module.forceOverview = true
frame.searchBox:SetText("invisible")
frame.collapsedCategories[2] = true
expect(click(12, false), true)
expect(module.viewCharacterKey, nil)
expect(module.cachedProfessionID, nil)
expect(module.forceOverview, false)
expect(module.selectedRecipeID, 12)
expect(detailID, 12)
expect(frame.searchBox:GetText(), "")
expect(frame.collapsedCategories[2], nil)
expect(frame.recipeRows[5].selectionBorder[1]:IsShown(), true)
expect(frame.recipeScroll:GetVerticalScroll(), 30)
expect(frame.recipeScroll.KamiScrollBar.value, 30)
expect(#opened, 0)
expect(module.pendingTrackedRecipe, nil)

-- A matching search stays in place. Names are not used as identifiers.
frame.searchBox:SetText("Target")
click(12, false)
expect(frame.searchBox:GetText(), "Target")
expect(detailID, 12)

-- Switching skills preserves the request across backend close/show and
-- early refreshes with incomplete recipe data.
click(20, false)
expect(opened[1], 333)
expect(module.pendingTrackedRecipe.recipeID, 20)
events.TRADE_SKILL_CLOSE()
expect(module.pendingTrackedRecipe.recipeID, 20)
live, ids = 333, {}
events.TRADE_SKILL_SHOW()
expect(module.pendingTrackedRecipe.recipeID, 20)
expect(module.selectedRecipeID, nil)
ids = { 20 }
events.TRADE_SKILL_DATA_SOURCE_CHANGED()
expect(timers[#timers].delay, 0)
timers[#timers].fn()
expect(module.selectedRecipeID, 20)
expect(detailID, 20)
expect(module.pendingTrackedRecipe, nil)

-- Native API returns rank variants, but the normal tracked ID is the
-- same normalized ID as the visible list and checkbox.
infos[112] = { recipeID = 112, name = "Target rank", learned = true }
Professions = { GetFirstRecipe = function(info)
    return info.recipeID == 112 and infos[12] or info
end }
click(12, false)
live, ids = 171, {112}
events.TRADE_SKILL_SHOW()
expect(detailID, 12)
expect(module.pendingTrackedRecipe, nil)
Professions = nil
live, ids = 333, {20}

-- Cold cache: the native mapping is optional and guarded.
C_TradeSkillUI.GetProfessionInfoByRecipeID = function(id)
    if id == 30 then return { professionID = 123, parentProfessionID = 321 } end
end
expect(module:OpenTrackedRecipe(30), true)
expect(opened[3], 321)
local stale = timers[#timers].fn
click(12, false)
expect(opened[4], 171)
stale()
expect(module.pendingTrackedRecipe.recipeID, 12)
live, ids = 171, {12}
events.TRADE_SKILL_SHOW()
expect(detailID, 12)
expect(module.pendingTrackedRecipe, nil)

-- Manual navigation and timeout cancel rather than selecting later.
click(20, false)
module:SetViewedCharacter("alt")
expect(module.pendingTrackedRecipe, nil)
click(20, false)
timers[#timers].fn()
expect(module.pendingTrackedRecipe, nil)
expect(#messages, 1)

-- No actions in combat, recraft tracking does not open normal crafting.
combat = true
local before = #opened
click(12, false)
expect(#opened, before)
expect(module.pendingTrackedRecipe, nil)
expect(#messages, 2)
combat = false
expect(click(30, true), false)
expect(#opened, before)

-- Optional integration: provider remains usable if Professions is disabled.
KamiUI.GetModule = function(_, name)
    if name == "ObjectiveTracker" then return tracker end
end
click(12, false)
expect(#opened, before)

print("tracked recipe navigation tests passed")
