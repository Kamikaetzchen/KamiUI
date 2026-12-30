-- Exercise the real bag bars, their mouse handlers, and bank snapshots.
local function noop() end
local function widget()
    return {
        SetScript = function(self, event, callback) self[event] = callback end,
        RegisterEvent = noop, RegisterForClicks = noop, RegisterForDrag = noop,
        SetTexture = noop, SetTexCoord = noop, SetAlpha = noop, SetText = noop,
        SetPoint = noop, ClearAllPoints = noop, Show = noop, Hide = noop,
    }
end

local db = { characters = {}, hiddenBags = {}, bankHiddenTabs = {} }
local modules = {}
local viewed = "alt"
local alt = {
    bags = {
        { bagID = 0, name = "Backpack", slotCount = 16 },
        { bagID = 1, name = "Red Mageweave Bag", slotCount = 12 },
        { bagID = 2, name = "Another Bag", slotCount = 14 },
        { bagID = -2, name = "Keyring", isKeyring = true, slotCount = 32 },
    },
    equippedBags = {
        { bagID = 2, itemID = 14046 },
        { bagID = 1, link = "item:10051", itemID = 10051 },
    },
    bank = {
        tabs = {
            { bagID = 6, index = 1, name = "Bank", slotCount = 48 },
            { bagID = 7, index = 2, name = "Tab 2", slotCount = 12, icon = 101 },
            { bagID = 8, index = 3, name = "Empty Bank Bag Slot", slotCount = 0 },
            { bagID = 9, index = 4, name = "Tab 4", slotCount = 14, icon = 102 },
        },
        equippedBags = {
            { itemID = 10051, link = "item:10051", icon = 101 },
            { itemID = 14046, link = "item:14046", icon = 102 },
        },
    },
}
db.characters.alt = alt
db.characters.other = {
    bags = { { bagID = 0, name = "Backpack", slotCount = 16 },
        { bagID = 1, name = "No item metadata", slotCount = 10 } },
    bank = { tabs = alt.bank.tabs, equippedBags = {} },
}

KamiUI = {
    Palette = { metallicTint = {} },
    Layout = { Bags = { SLOT_SPACING = 2 }, Bank = { SLOT_SPACING = 2 } },
    Styles = {},
    Components = {
        CreateItemSlot = function()
            local button = widget()
            button.icon, button.count, button.background = widget(), widget(), widget()
            return button
        end,
        SetContainerSlotHighlight = noop,
    },
    NewModule = function(_, name)
        local m = {}
        modules[name] = m
        return m
    end,
    RegisterCommand = noop,
    GetDatabase = function() return db end,
    GetCurrentCharacterKey = function() return "current" end,
    GetCharactersModule = function() return nil end,
    GetModule = function(_, name) return modules[name] end,
    GetViewedCharacterData = function()
        return viewed, db.characters[viewed], viewed == "current"
    end,
    GetContainerNumSlots = function(_, bagID)
        return ({ [6]=48, [7]=12, [8]=0, [9]=14 })[bagID] or 0
    end,
    GetContainerNumFreeSlots = function() return 0, 0 end,
    CountContainerFreeSlots = function() return 0 end,
    GetContainerItemBound = function() return true end,
    GetContainerItemInfo = function(_, bagID, slot)
        if bagID == 99 and slot == 2 then
            return { itemID = 10051, hyperlink = "item:10051", iconFileID = 101 }
        elseif bagID == 99 and slot == 4 then
            return { itemID = 14046, hyperlink = "item:14046", iconFileID = 102 }
        end
    end,
}
CreateFrame = function() return widget() end
Enum = { BankType = { Character = 1 }, BagIndex = {
    Characterbanktab = 99, CharacterBankTab_1 = 6, CharacterBankTab_2 = 7,
    CharacterBankTab_3 = 8, CharacterBankTab_4 = 9,
} }
C_Bank = { FetchPurchasedBankTabData = function()
    return { {}, { name = "Tab 2" }, {}, { name = "Tab 4" } }
end }
local shown, hint
GameTooltip = {
    SetOwner = function() shown, hint = nil, nil end,
    SetText = function(_, value) shown = value end,
    SetHyperlink = function(_, link) shown = link end,
    SetItemByID = function(_, id) shown = "id:" .. id end,
    SetInventoryItem = function() error("cached hover queried live inventory") end,
    SetBagItem = function(_, bag, slot) shown = "live:" .. bag .. ":" .. slot end,
    AddLine = function(_, value) hint = value end, Show = noop, Hide = noop,
}

dofile("KamiUI_Bags/BagTooltips.lua")
local function loadModule(path, tail)
    local file = assert(io.open(path))
    local code = file:read("*a")
    file:close()
    local replaced, count = code:gsub("Module:Initialize%(%)%s*$", tail)
    assert(count == 1)
    return assert(load(replaced, "@" .. path))()
end
local bags = loadModule("KamiUI_Bags/Bags.lua", "return Module")
local bank, saveBank, setBankOpen = loadModule("KamiUI_Bags/Bank.lua", [[
return Module, SaveCurrentBank, function(value) bankOpen = value end
]])
bags.frame = { bagBar = {}, bagBarButtons = {} }
bank.frame = { bagBar = {}, bagBarButtons = {} }
local function hover(module, index, expected)
    local button = module.frame.bagBarButtons[index]
    button:OnEnter()
    assert(shown == expected, tostring(shown) .. " ~= " .. expected)
end

bags:UpdateBagBar()
hover(bags, 1, "Backpack")
hover(bags, 2, "item:10051")
assert(hint == "Click: show/hide bag")
hover(bags, 3, "id:14046")
hover(bags, 4, "Keyring")

-- Legacy bank records can be reconstructed across an empty tab.
bank:UpdateBagBar()
hover(bank, 1, "Bank")
hover(bank, 2, "item:10051")
hover(bank, 3, "Empty Bank Bag Slot")
hover(bank, 4, "item:14046")
assert(hint == nil, "bank retains native tooltip presentation")

-- Mismatched or partial legacy data must never attach another bag.
alt.bank.equippedBags[2].icon = 999
bank:UpdateBagBar()
hover(bank, 2, "Tab 2")
hover(bank, 4, "Tab 4")
alt.bank.equippedBags[2].icon = 102
alt.bank.equippedBags[2].bagID = 9
alt.bank.equippedBags[1].bagID = 7
-- Explicit IDs no longer depend on order or matching icons.
alt.bank.equippedBags[1], alt.bank.equippedBags[2] =
    alt.bank.equippedBags[2], alt.bank.equippedBags[1]
bank:UpdateBagBar()
hover(bank, 2, "item:10051")
hover(bank, 4, "item:14046")

-- Reused buttons must not retain another character's item.
viewed = "other"
bags:UpdateBagBar()
bank:UpdateBagBar()
hover(bags, 2, "No item metadata")
hover(bank, 2, "Tab 2")

-- New snapshots persist the explicit tab -> equipped bag association,
-- including the purchased-but-empty tab, without counting bags twice.
viewed = "current"
setBankOpen(true)
assert(saveBank())
local snapshot = db.characters.current.bank
assert(snapshot.equippedBags[1].bagID == 7)
assert(snapshot.equippedBags[2].bagID == 9)
assert(snapshot.tabs[3].emptyBagSlot == true)
assert(next(db.characters.current.bankItems) == nil)

-- Live inventory must not reuse cached hyperlinks either.
NUM_BAG_SLOTS = 1
KamiUI.GetBagInventoryID = function(_, id) return id == 1 and 20 or nil end
GetInventoryItemTexture = function() return 103 end
GameTooltip.SetInventoryItem = function(_, unit, id)
    assert(unit == "player" and id == 20)
    shown = "live inventory"
    return true
end
bags:UpdateBagBar()
hover(bags, 2, "live inventory")
assert(bags.frame.bagBarButtons[2].cachedBagItem == nil)

-- Live bank still uses the real bag location; a cached view of the
-- current character with the bank closed uses only its saved item.
bank:UpdateBagBar()
hover(bank, 2, "live:99:2")
setBankOpen(false)
bank:UpdateBagBar()
hover(bank, 2, "item:10051")
hover(bank, 4, "item:14046")

-- Item ID fallback supports a tooltip API without SetItemByID.
GameTooltip.SetItemByID = nil
assert(KamiUI.Components:ShowCachedBagTooltip(GameTooltip, { itemID = 123 }))
assert(shown == "item:123")
print("Cached bag and bank tooltip regressions passed")
