local UI = KamiUI
local Cooldowns = {}
UI.ProfessionCooldowns = Cooldowns

local SALT_ITEM = 15846
local SALT_SPELL = 19566
local STUDY_SPELL = 1225469

local function DB()
    return UI:GetDatabase("professionCooldowns", { characters = {} })
end

local function Now()
    return GetServerTime and GetServerTime() or time()
end

local function Number(value)
    return type(value) == "number" and UI:CanAccessValue(value)
end

local function Safe(fn, ...)
    return UI:SafeCall(fn, ...)
end

local function Current()
    local key = UI:GetCurrentCharacterKey()
    -- Do not create a second record while the canonical GUID is unavailable.
    if type(key) ~= "string" or not key:match("^Player%-%d+%-%x+$") then
        return nil
    end
    local chars = DB().characters
    local record = chars[key] or { professions = {}, special = {} }
    local name = UI:GetCurrentCharacterName()
    local _, classFile = Safe(UnitClass, "player")
    if type(name) == "string" and UI:CanAccessValue(name) then
        record.name = name
    end
    if type(classFile) == "string" and UI:CanAccessValue(classFile) then
        record.classFile = classFile
    end
    chars[key] = record
    return record
end

local function RecipeGroup(name)
    if type(name) ~= "string" or not UI:CanAccessValue(name) then
        return nil
    end
    local lower = name:lower()
    if lower == "mooncloth" then return "mooncloth" end
    if lower:match("^transmute%s*:") then
        if lower:find("elemental fire", 1, true) then return "fire" end
        if lower:find("iron to gold", 1, true) then return "iron" end
        if lower:find("mithril to truesilver", 1, true) then
            return "mithril"
        end
        return "transmute"
    end
end

local function SpellRemaining(id)
    local info = C_Spell and Safe(C_Spell.GetSpellCooldown, id)
    if type(info) ~= "table" or not UI:CanAccessValue(info) then
        return nil
    end
    local start, duration = info.startTime, info.duration
    if not Number(start) or not Number(duration)
        or not UI:CanAccessValue(info.isEnabled)
        or info.isEnabled == false then return nil end
    if duration == 0 then return 0 end
    -- Ignore the global cooldown and transient short spell lockouts.
    if duration <= 3 then return nil end
    return math.max(0, start + duration - GetTime()), duration
end

local function RecipeRemaining(id)
    local api = C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown
    if type(api) ~= "function" then return SpellRemaining(id) end
    local ok, remaining = pcall(api, id)
    if not ok or not UI:CanAccessValue(remaining) then return nil end
    -- Only called for a confirmed learned recipe in its live trade skill.
    -- The trade skill API returns nil when a recipe is not on cooldown.
    if remaining == nil then
        local spell, duration = SpellRemaining(id)
        return spell or 0, duration
    end
    if Number(remaining) and remaining >= 0 then
        local spell, duration = SpellRemaining(id)
        if spell and math.abs(spell - remaining) <= 2 then
            return remaining, duration
        end
        return remaining
    end
end

local function Update(entry, remaining, allowReady, duration)
    if not Number(remaining) or remaining < 0 then return end
    if remaining == 0 then
        -- A closed profession can return an empty spell cooldown even when
        -- its trade skill cooldown is still running. Keep that snapshot.
        if allowReady or not entry.expiresAt or entry.expiresAt <= Now() then
            entry.expiresAt = 0
            entry.duration = nil
        end
    else
        local expiresAt = Now() + math.ceil(remaining)
        if Number(duration) and duration > 3
            and duration + 2 >= remaining then
            entry.duration = duration
        elseif not entry.expiresAt
            or math.abs(entry.expiresAt - expiresAt) > 2 then
            -- Do not carry duration across a new or unrelated cooldown.
            entry.duration = nil
        end
        entry.expiresAt = expiresAt
    end
end

function Cooldowns:CaptureRecipes(professionID, recipes)
    local api = C_TradeSkillUI
    if not api then return end
    if Safe(api.IsTradeSkillLinked) or Safe(api.IsTradeSkillGuild)
        or Safe(api.IsTradeSkillReady) == false then
        return
    end
    local record = Current()
    if not record then return end
    local old = record.professions[professionID] or {}
    local found = {}
    for id, recipe in pairs(recipes) do
        local group = RecipeGroup(recipe.name)
        if group then
            local entry = old[id] or {}
            entry.name, entry.group = recipe.name, group
            local remaining, duration = RecipeRemaining(id)
            Update(entry, remaining,
                type(api.GetRecipeCooldown) == "function", duration)
            found[id] = entry
        end
    end
    -- Empty/incomplete native lists must not erase a valid snapshot.
    if next(recipes) then record.professions[professionID] = found end
end

local function KnownSpell(id)
    local fn = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    local known = Safe(fn, id)
    if UI:CanAccessValue(known) and type(known) == "boolean" then
        return known
    end
end

local function LearnedSkills()
    if not GetProfessions or not GetProfessionInfo then return nil end
    local slots = { GetProfessions() }
    local skills = {}
    for i = 1, 6 do
        if slots[i] then
            local _, _, rank, _, _, _, id = Safe(GetProfessionInfo, slots[i])
            if not Number(rank) or not Number(id) then return nil end
            skills[id] = rank
        end
    end
    return skills
end

local function RefreshSpecial(record)
    local skills = LearnedSkills()
    local count = Safe(C_Item and C_Item.GetItemCount or GetItemCount,
        SALT_ITEM)
    if skills and Number(count) then
        if (skills[165] or 0) >= 250 and count > 0 then
            local entry = record.special.salt or
                { name = "Salt Shaker", group = "salt" }
            local fn = C_Container and C_Container.GetItemCooldown
                or C_Item and C_Item.GetItemCooldown or GetItemCooldown
            local start, duration, enabled = Safe(fn, SALT_ITEM)
            if Number(start) and Number(duration)
                and Number(enabled) and enabled == 1 then
                if duration == 0 then
                    Update(entry, 0, true)
                elseif duration > 3 then
                    Update(entry,
                        math.max(0, start + duration - GetTime()), true,
                        duration)
                end
            end
            record.special.salt = entry
        else
            record.special.salt = nil
        end
    end
    local known = KnownSpell(STUDY_SPELL)
    if known == true then
        local entry = record.special.study or
            { name = "Dedicated Study", group = "study" }
        local remaining, duration = SpellRemaining(STUDY_SPELL)
        Update(entry, remaining, true, duration)
        record.special.study = entry
    elseif known == false then
        record.special.study = nil
    end
end

function Cooldowns:RefreshKnown(prune)
    if InCombatLockdown and InCombatLockdown() then return end
    local record = Current()
    if not record then return end
    local api = C_TradeSkillUI
    local liveID
    if api and not Safe(api.IsTradeSkillLinked)
        and not Safe(api.IsTradeSkillGuild)
        and Safe(api.IsTradeSkillReady) ~= false then
        local info = Safe(api.GetChildProfessionInfo)
        if type(info) ~= "table" or not UI:CanAccessValue(info)
            or not Number(info.professionID) or info.professionID == 0 then
            info = Safe(api.GetBaseProfessionInfo)
        end
        if type(info) == "table" and UI:CanAccessValue(info)
            and Number(info.professionID) then
            liveID = info.professionID
        end
    end
    -- Only iterate previously identified cooldown recipes, not all recipes.
    for professionID, recipes in pairs(record.professions) do
        for id, entry in pairs(recipes) do
            local known = KnownSpell(id)
            if professionID == liveID then
                local remaining, duration = RecipeRemaining(id)
                Update(entry, remaining,
                    type(api.GetRecipeCooldown) == "function", duration)
            else
                local remaining, duration = SpellRemaining(id)
                if Number(remaining) and remaining > 0 then
                    Update(entry, remaining, false, duration)
                elseif known == true then
                    Update(entry, remaining, false, duration)
                end
            end
        end
    end
    if prune then
        local skills = LearnedSkills()
        if skills then
            for id, recipes in pairs(record.professions) do
                for recipeID, entry in pairs(recipes) do
                    local required = entry.group == "mooncloth"
                        and 197 or 171
                    if not skills[required] then recipes[recipeID] = nil end
                end
                if not next(recipes) then record.professions[id] = nil end
            end
        end
    end
    RefreshSpecial(record)
end

local pending, prunePending
local function QueueRefresh(prune)
    prunePending = prunePending or prune
    if pending then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        local doPrune = prunePending
        prunePending = nil
        Cooldowns:RefreshKnown(doPrune)
    end)
end

function Cooldowns:Initialize()
    for _, event in ipairs({
        "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED",
        "SPELLS_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED",
    }) do
        UI:RegisterEvent(event, function(name)
            QueueRefresh(name == "SKILL_LINES_CHANGED"
                or name == "PLAYER_REGEN_ENABLED")
        end)
    end
    UI:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED",
        function(_, unit, _, spellID)
            if unit ~= "player" or not Number(spellID) then return end
            local record = DB().characters[UI:GetCurrentCharacterKey()]
            if not record then return end
            if spellID == SALT_SPELL or spellID == STUDY_SPELL then
                QueueRefresh()
                C_Timer.After(1, function()
                    Cooldowns:RefreshKnown()
                end)
                return
            end
            for _, recipes in pairs(record.professions) do
                if recipes[spellID] then
                    QueueRefresh()
                    -- Server cooldown packets can follow the cast event.
                    C_Timer.After(1, function()
                        Cooldowns:RefreshKnown()
                    end)
                    return
                end
            end
        end)
    UI:RegisterEvent("PLAYER_LOGOUT", function()
        Cooldowns:RefreshKnown()
    end)
end

-- Read a selected recipe's shared timer without scanning native recipes.
function Cooldowns:GetRecipeStatus(key, recipeID, name, live)
    local group = RecipeGroup(name)
    if not group then return nil, false end
    local record = DB().characters[key]
    local remaining, duration
    local now = Now()
    local function Consider(value, total)
        if not Number(value) or value < 0 then return end
        if remaining == nil or value > remaining + 2 then
            remaining, duration = value, total
        elseif math.abs(value - remaining) <= 2 then
            remaining = math.max(remaining, value)
            duration = duration or total
        end
    end
    if record then
        for _, recipes in pairs(record.professions) do
            for _, entry in pairs(recipes) do
                if entry.group == group and entry.expiresAt ~= nil then
                    Consider(math.max(entry.expiresAt - now, 0),
                        entry.duration)
                end
            end
        end
    end
    if live then
        local native, total = RecipeRemaining(recipeID)
        Consider(native, total)
    end
    return remaining, true, duration
end

function Cooldowns:GetEntries()
    local entries, ready = {}, 0
    local db, now = DB(), Now()
    for key, record in pairs(db.characters) do
        local groups = {}
        local function Add(entry)
            local row = groups[entry.group]
            if not row then
                row = { name = entry.name, group = entry.group,
                    key = key, expiresAt = entry.expiresAt,
                    duration = entry.duration, recipes = {} }
                groups[entry.group] = row
            else
                -- An active shared cooldown wins over ready/unknown readings.
                if entry.expiresAt and entry.expiresAt > now then
                    if not row.expiresAt
                        or entry.expiresAt > row.expiresAt + 2 then
                        row.expiresAt = entry.expiresAt
                        row.duration = entry.duration
                    elseif math.abs(row.expiresAt - entry.expiresAt) <= 2 then
                        row.expiresAt = math.max(row.expiresAt, entry.expiresAt)
                        row.duration = row.duration or entry.duration
                    end
                elseif row.expiresAt == nil then
                    row.expiresAt = entry.expiresAt
                    row.duration = entry.duration
                end
            end
            row.recipes[entry.name] = true
        end
        for _, recipes in pairs(record.professions) do
            for _, entry in pairs(recipes) do Add(entry) end
        end
        for _, entry in pairs(record.special) do Add(entry) end
        for _, row in pairs(groups) do
            local names = {}
            for name in pairs(row.recipes) do
                names[#names + 1] = name
            end
            table.sort(names)
            row.recipes = names
            if #names > 1 then
                row.name = "Transmute (shared)"
            end
            row.character = record.name or "Unknown"
            row.classFile = record.classFile
            if row.expiresAt ~= nil then
                row.remaining = math.max(0, row.expiresAt - now)
                if row.remaining == 0 then ready = ready + 1 end
            end
            entries[#entries + 1] = row
        end
    end
    table.sort(entries, function(a, b)
        local at, bt = a.remaining or math.huge, b.remaining or math.huge
        if at ~= bt then return at < bt end
        if a.character ~= b.character then return a.character < b.character end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    return entries, ready
end
