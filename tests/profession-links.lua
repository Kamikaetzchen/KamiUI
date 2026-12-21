-- Offline tests for the Professions public link API.
local guid = "Player-1-AAAA"
local rankSpell = 13920
local learned = true
local active = false
local nativeLink, spellLink, bookLink, duplicateRank
local opened, inserted
local spells = {
    [11] = { name = "Enchanting", spellID = rankSpell },
    [12] = { name = "Disenchant", spellID = 13262 },
    [21] = { name = "Alchemy", spellID = 11611 },
    [31] = { name = "Fishing", spellID = 7620 },
}

local function makeLink(owner, spellID, lineID, name)
    return ("|cffffd000|Htrade:%s:%d:%d|h[%s]|h|r")
        :format(owner, spellID, lineID, name)
end

KamiUI = {
    NewModule = function() return {} end,
    GetModule = function() return nil end,
    RegisterEvent = function() end,
    GetCharacterGUIDKey = function() return guid end,
    CanAccessValue = function() return true end,
    SafeCall = function(_, fn, ...)
        if type(fn) ~= "function" then return nil end
        local ok, a, b = pcall(fn, ...)
        if ok then return a, b end
    end,
}

function GetProfessions() return learned and 1 or nil, 2, nil, 3 end
function GetProfessionInfo(index)
    if index == 1 then
        return "Enchanting", 0, 300, 300, 2, 10, 333
    elseif index == 2 then
        return "Alchemy", 0, 300, 300, 1, 20, 171
    elseif index == 3 then
        return "Fishing", 0, 300, 300, 1, 30, 356
    end
end

Enum = { SpellBookSpellBank = { Player = 0 } }
C_SpellBook = {
    GetSpellBookItemInfo = function(index, bank)
        assert(bank == 0)
        if index == 12 and duplicateRank then
            return { name = "Enchanting", spellID = 7411 }
        end
        return spells[index]
    end,
    GetSpellBookItemTradeSkillLink = function(index, bank)
        assert(bank == 0)
        return index == 11 and bookLink or nil
    end,
}
C_TradeSkillUI = {
    GetTradeSkillListLink = function() return nativeLink, rankSpell end,
}
C_Spell = {
    GetSpellTradeSkillLink = function(identifier)
        return identifier == rankSpell and spellLink or nil
    end,
}
ChatFrameUtil = {
    GetActiveWindow = function() return active and {} or nil end,
    InsertLink = function(link) inserted = link; return true end,
}
function ChatFrame_OpenChat(link, ...)
    assert(select("#", ...) == 0, "unexpected preferred chat frame")
    opened = link
end

dofile("KamiUI_Professions/Professions.lua")

local function expect(actual, expected)
    assert(actual == expected, tostring(actual) .. " ~= " .. tostring(expected))
end

local function enchanting()
    return makeLink(guid, rankSpell, 333, "Enchanting")
end

-- Cold reload: no loaded trade skill / no native links.
expect(KamiUI:GetProfessionLink("Enchanting"), enchanting())
expect(KamiUI:GetProfessionLink("enchanting"), enchanting())
expect(KamiUI:GetProfessionLink(333), enchanting())
expect(KamiUI:GetProfessionLink("Alchemy"),
    makeLink(guid, 11611, 171, "Alchemy"))
expect(KamiUI:GetProfessionLink("Fishing"), nil)
expect(KamiUI:GetProfessionLink("Unknown"), nil)

-- Reject unrelated native links, but prefer matching native rank links.
nativeLink = makeLink(guid, 11611, 171, "Alchemy")
expect(KamiUI:GetProfessionLink("Enchanting"), enchanting())
nativeLink = makeLink("Player-1-BBBB", rankSpell, 333, "Enchanting")
expect(KamiUI:GetProfessionLink("Enchanting"), enchanting())
bookLink = makeLink(guid, 7411, 333, "Enchanting")
expect(KamiUI:GetProfessionLink("Enchanting"), bookLink)
spellLink = makeLink(guid, 7412, 333, "Enchanting")
bookLink = nil
expect(KamiUI:GetProfessionLink("Enchanting"), spellLink)
nativeLink = makeLink(guid, 7413, 333, "Enchanting")
expect(KamiUI:GetProfessionLink("Enchanting"), nativeLink)
nativeLink, spellLink = nil, nil

-- Unique learned rank only; no stale data for unlearned skills.
duplicateRank = true
expect(KamiUI:GetProfessionLink("Enchanting"), nil)
duplicateRank = false
rankSpell = 7412
spells[11].spellID = rankSpell
expect(KamiUI:GetProfessionLink("Enchanting"), enchanting())
learned = false
expect(KamiUI:GetProfessionLink("Enchanting"), nil)
learned = true
guid = "Player-1-CCCC"
expect(KamiUI:GetProfessionLink("Enchanting"), enchanting())

-- Closed chat opens with exactly one argument, active chat inserts.
expect(KamiUI:LinkProfession("Enchanting"), true)
expect(opened, enchanting())
expect(inserted, nil)
opened, active = nil, true
expect(KamiUI:LinkProfession("Enchanting"), true)
expect(inserted, enchanting())
expect(opened, nil)
ChatFrameUtil.InsertLink = function() return false end
expect(KamiUI:LinkProfession("Enchanting"), false)
expect(opened, nil)
expect(KamiUI:LinkProfession("Unknown"), false)
guid = nil
expect(KamiUI:GetProfessionLink("Alchemy"), nil)

print("profession link tests passed")
