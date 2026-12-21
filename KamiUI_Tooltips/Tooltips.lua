local UI = KamiUI
local Palette = UI.Palette
local Styles = UI.Styles
local Components = UI.Components

local Module = UI:NewModule("Tooltips", "KamiUI_Tooltips")


local INSPECT_CACHE_SECONDS = 600
local INSPECT_MISS_CACHE_SECONDS = 10
local INSPECT_THROTTLE_SECONDS = 1.5
local INSPECT_TIMEOUT_SECONDS = 5
local INSPECT_READY_RETRY_SECONDS = 0.05
local INSPECT_READY_RETRY_COUNT = 20
local EXTERNAL_INSPECT_GRACE_SECONDS = 5

local GUILD_RANK_COLOR = Palette.gold

local SPEC_LABELS = {
    WARRIOR = {
        arms = "Arms",
        fury = "Fury",
        protection = "Prot",
    },
    PALADIN = {
        holy = "Holy",
        protection = "Prot",
        retribution = "Ret",
    },
    HUNTER = {
        ["beast mastery"] = "BM",
        beastmaster = "BM",
        marksmanship = "MM",
        survival = "SV",
    },
    ROGUE = {
        assassination = "Assa",
        combat = "Combat",
        subtlety = "Sub",
    },
    PRIEST = {
        discipline = "Disc",
        holy = "Holy",
        shadow = "Shadow",
        ["shadow magic"] = "Shadow",
    },
    SHAMAN = {
        elemental = "Ele",
        ["elemental combat"] = "Ele",
        enhancement = "Enh",
        restoration = "Resto",
    },
    MAGE = {
        arcane = "Arcane",
        fire = "Fire",
        frost = "Frost",
    },
    WARLOCK = {
        affliction = "DoT",
        demonology = "Demo",
        destruction = "Destro",
    },
    DRUID = {
        balance = "Balance",
        feral = "Feral",
        ["feral combat"] = "Feral",
        restoration = "Resto",
    },
}

local tooltipNames = {
    "GameTooltip",
    "ItemRefTooltip",
    "ShoppingTooltip1",
    "ShoppingTooltip2",
    "ItemRefShoppingTooltip1",
    "ItemRefShoppingTooltip2",
}

local specCache = {}
local itemLevelCache = {}
local pendingInspect
local queuedInspect
local lastInspectRequest = 0
local externalInspectUntil = 0

-- Blizzard's View Talents and tooltip specialization inspection share
-- the same INSPECT_TRAIT_CONFIG_ID. A manual inspect must take priority
-- over our background tooltip requests.

local function GetClassInfo(unit)
    local className, classFile, classID = UnitClass(unit)

    if className and not UI:CanAccessValue(className) then
        className = nil
    end

    if classFile and not UI:CanAccessValue(classFile) then
        classFile = nil
    end

    if classID and not UI:CanAccessValue(classID) then
        classID = nil
    end

    return className, classFile, classID
end

local function GetClassColor(unit)
    local _, classFile = GetClassInfo(unit)

    return Palette:GetClassColor(classFile) or Palette.text
end

local function GetColorChannels(color)
    return Styles:GetColorChannels(color)
end

local function SetTooltipFrameColor(tooltip, color)
    local frame = tooltip and tooltip.KamiMetallicTooltip
    if not frame then return end
    local r, g, b = GetColorChannels(color or Palette:GetPlayerClassTint())
    frame:SetVertexColor(r, g, b, 1)
end

local function ResetTooltipFrameColor(tooltip)
    -- AddPlayerDetails clears and rebuilds lines for the same unit.
    -- That internal clear is not a change of tooltip content.
    if tooltip.KamiAddingPlayerDetails then return end
    SetTooltipFrameColor(tooltip)
end

local function ColorUnitTooltip(tooltip)
    if not tooltip.KamiMetallicTooltip or not tooltip.GetUnit then return end

    -- Use the displayed unit, never the player's selected target.
    local _, unit = UI:SafeCall(tooltip.GetUnit, tooltip)
    local color = Palette.metallicTint.neutral
    if UI:CanAccessValue(unit) and type(unit) == "string" and unit ~= "" then
        local exists = UI:SafeCall(UnitExists, unit)
        if UI:CanAccessValue(exists) and exists then
            local isPlayer = UI:SafeCall(UnitIsPlayer, unit)
            local classColor
            if UI:CanAccessValue(isPlayer) and isPlayer then
                local _, classFile = UI:SafeCall(UnitClass, unit)
                if UI:CanAccessValue(classFile) then
                    classColor = Palette:GetClassColor(classFile)
                    if classColor then
                        color = Palette:GetClassTint(classFile)
                    end
                end
            end
            if not classColor then
                local reaction = UI:SafeCall(UnitReaction, unit, "player")
                if UI:CanAccessValue(reaction)
                    and type(reaction) == "number" then
                    local colors = Palette.tooltipReaction
                    color = reaction >= 5 and colors.friendly
                        or reaction == 4 and colors.neutral
                        or reaction >= 1 and colors.hostile
                        or color
                end
            end
        end
    end
    SetTooltipFrameColor(tooltip, color)
end

local function ColorItemTooltip(tooltip, data)
    if not tooltip.KamiMetallicTooltip then return end

    local quality, link, id
    if UI:CanAccessValue(data) and type(data) == "table" then
        quality = data.quality
        link = data.hyperlink
        id = data.id
    end
    if not UI:CanAccessValue(link) or type(link) ~= "string" then
        link = nil
    end
    if not UI:CanAccessValue(id) or type(id) ~= "number" then
        id = nil
    end
    if not link and tooltip.GetItem then
        local _, itemLink = UI:SafeCall(tooltip.GetItem, tooltip)
        if UI:CanAccessValue(itemLink) and type(itemLink) == "string" then
            link = itemLink
        end
    end
    if not UI:CanAccessValue(quality) or type(quality) ~= "number" then
        quality = nil
        local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        if getInfo and (link or id) then
            local _, _, itemQuality = UI:SafeCall(getInfo, link or id)
            if UI:CanAccessValue(itemQuality)
                and type(itemQuality) == "number" then
                quality = itemQuality
            end
        end
    end

    local color = quality and ITEM_QUALITY_COLORS
        and ITEM_QUALITY_COLORS[quality]
    SetTooltipFrameColor(tooltip, color or Palette.metallicTint.neutral)
end

local function StyleTooltip(tooltip)
    if not tooltip then
        return
    end

    for _, region in ipairs({
        tooltip.NineSlice,
        tooltip.Background,
        tooltip.Bg,
    }) do
        if region and region.SetAlpha then
            region:SetAlpha(0)
        end
    end

    if not tooltip.KamiTooltipStyled then
        tooltip.KamiTooltipStyled = true

        tooltip.KamiMetallicTooltipFill = Components:CreateNineSlice(tooltip, {
            asset = UI.Media.DarkMetallic.tooltipFill,
            sliceSize = 10,
        })
        tooltip.KamiMetallicTooltip = Components:CreateNineSlice(tooltip, {
            asset = UI.Media.DarkMetallic.tooltipFrame,
            color = Palette:GetPlayerClassTint(),
            sliceSize = 10,
            sublevel = -6,
        })

        if tooltip.SetPadding then
            tooltip:SetPadding(7, 7, 7, 7)
        end

        if tooltip.SetClampedToScreen then
            tooltip:SetClampedToScreen(true)
        end

        if tooltip.SetClampRectInsets then
            tooltip:SetClampRectInsets(0, 0, 0, 0)
        end

        if tooltip.HookScript then
            tooltip:HookScript("OnShow", function(self)
                StyleTooltip(self)
            end)
            tooltip:HookScript("OnHide", ResetTooltipFrameColor)
            if tooltip.HasScript and tooltip:HasScript("OnTooltipCleared") then
                tooltip:HookScript("OnTooltipCleared", ResetTooltipFrameColor)
            end
        end
    end
end

local function StyleKnownTooltips()
    for _, name in ipairs(tooltipNames) do
        StyleTooltip(_G[name])
    end
end

local function IsValidPlayerUnit(unit)
    -- Tooltip:GetUnit() can return a secret unit token in combat,
    -- particularly for grouped players and world-cursor tooltips.
    -- Never pass it to protected unit APIs before checking access.
    if not UI:CanAccessValue(unit)
        or type(unit) ~= "string"
        or unit == ""
    then
        return false
    end

    local exists = UnitExists(unit)
    if not UI:CanAccessValue(exists) or not exists then
        return false
    end

    local isPlayer = UnitIsPlayer(unit)
    return UI:CanAccessValue(isPlayer) and isPlayer == true
end

local function GetLocalizedSpecName(
    classID,
    specIndex,
    sex,
    fallbackName
)
    if GetSpecializationInfoForClassID
        and classID
        and specIndex
    then
        local _id, name = UI:SafeCall(
            GetSpecializationInfoForClassID,
            classID,
            specIndex,
            sex
        )

        if name and UI:CanAccessValue(name) then
            return name
        end
    end

    return fallbackName
end

local function GetSpecFromTraitGroups(unit)
    if not IsValidPlayerUnit(unit) or UnitIsUnit(unit, "player")
        or not C_Traits or not C_Traits.GetConfigInfo
        or not C_Traits.GetGroupDisplayInfoByTreeID
        or not Constants or not Constants.TraitConsts
        or not Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID then
        return nil
    end

    if C_Traits.HasValidInspectData
        and UI:SafeCall(C_Traits.HasValidInspectData) ~= true then
        return nil
    end

    local configID = Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    local config = UI:SafeCall(C_Traits.GetConfigInfo, configID)
    if not config or not UI:CanAccessValue(config)
        or type(config.treeIDs) ~= "table"
        or not UI:CanAccessValue(config.treeIDs) then
        return nil
    end

    local groups = {}
    for _, treeID in ipairs(config.treeIDs) do
        if UI:CanAccessValue(treeID) then
            local display = UI:SafeCall(
                C_Traits.GetGroupDisplayInfoByTreeID, treeID
            )
            if type(display) == "table"
                and UI:CanAccessValue(display) then
                local groupIDs = {}

                for _, info in ipairs(display) do
                    local id = info and info.groupID
                    local name = info and info.displayName
                    if UI:CanAccessValue(id)
                        and UI:CanAccessValue(name)
                        and type(id) == "number"
                        and type(name) == "string" then
                        groupIDs[#groupIDs + 1] = id
                        groups[id] = groups[id] or {
                            name = name,
                            ranks = 0,
                            spent = 0,
                        }
                    end
                end

                -- Inspect currency values can be absent or identical
                -- across talent groups. Count actual learned node
                -- ranks in each group when the 1.60.1 API provides
                -- them, instead of relying solely on currency totals.
                if C_Traits.GetTreeNodes and C_Traits.GetNodeInfo then
                    local nodes = UI:SafeCall(
                        C_Traits.GetTreeNodes, treeID
                    )
                    if type(nodes) == "table"
                        and UI:CanAccessValue(nodes) then
                        for _, nodeID in ipairs(nodes) do
                            local node = UI:SafeCall(
                                C_Traits.GetNodeInfo,
                                configID, nodeID
                            )
                            if node and UI:CanAccessValue(node) then
                                local rank = node.activeRank
                                    or node.currentRank
                                local ids = node.groupIDs
                                if UI:CanAccessValue(rank)
                                    and type(rank) == "number"
                                    and rank > 0
                                    and type(ids) == "table"
                                    and UI:CanAccessValue(ids) then
                                    for _, id in ipairs(ids) do
                                        if groups[id] then
                                            groups[id].ranks =
                                                groups[id].ranks + rank
                                        end
                                    end
                                end
                            end
                        end
                    end
                end

                if C_Traits.GetGroupCurrencyInfo
                    and #groupIDs > 0 then
                    local currencies = UI:SafeCall(
                        C_Traits.GetGroupCurrencyInfo,
                        configID, groupIDs
                    )
                    if type(currencies) == "table"
                        and UI:CanAccessValue(currencies) then
                        for _, entry in ipairs(currencies) do
                            local group = entry
                                and groups[entry.traitNodeGroupID]
                            local currency = entry
                                and entry.currencyInfos
                                and entry.currencyInfos[1]
                            local spent = currency and (
                                currency.spentInTree or currency.spent
                            )
                            if group and UI:CanAccessValue(spent)
                                and type(spent) == "number" then
                                group.spent = math.max(
                                    group.spent, spent
                                )
                            end
                        end
                    end
                end
            end
        end
    end

    local hasRanks = false
    for _, group in pairs(groups) do
        if group.ranks > 0 then hasRanks = true end
    end

    local best, bestPoints, tied = nil, 0, false
    for _, group in pairs(groups) do
        local points = hasRanks and group.ranks or group.spent
        if points > bestPoints then
            best = group.name
            bestPoints = points
            tied = false
        elseif points == bestPoints and points > 0 then
            tied = true
        end
    end

    if best and not tied then
        local className = GetClassInfo(unit)
        return best .. " " .. (className or "")
    end
    return nil
end

local function GetSpecFromTalentPoints(unit)
    if not IsValidPlayerUnit(unit)
        or not C_SpecializationInfo
        or not C_SpecializationInfo.GetSpecialization
        or not C_SpecializationInfo.GetSpecializationInfo
    then
        return nil
    end

    local className, _, classID = GetClassInfo(unit)
    local isInspect = not UnitIsUnit(unit, "player")
    local inspectTarget = isInspect and unit or nil
    local sex = UnitSex and UI:SafeCall(UnitSex, unit) or nil
    local groupIndex

    if C_SpecializationInfo.GetActiveSpecGroup then
        groupIndex = UI:SafeCall(
            C_SpecializationInfo.GetActiveSpecGroup,
            isInspect,
            false
        )

        if groupIndex
            and not UI:CanAccessValue(groupIndex)
        then
            groupIndex = nil
        end
    end

    local specIndex = UI:SafeCall(
        C_SpecializationInfo.GetSpecialization,
        isInspect,
        false,
        groupIndex
    )

    if not specIndex
        or not UI:CanAccessValue(specIndex)
    then
        return nil
    end

    specIndex = tonumber(specIndex)

    if not specIndex or specIndex < 1 then
        return nil
    end

    local ok,
        _specID,
        specName,
        _description,
        _icon,
        _role,
        _primaryStat,
        pointsSpent,
        _background,
        previewPointsSpent,
        _isUnlocked =
        pcall(
            C_SpecializationInfo.GetSpecializationInfo,
            specIndex,
            isInspect,
            false,
            inspectTarget,
            sex,
            groupIndex,
            classID
        )

    if not ok then
        return nil
    end

    if specName
        and not UI:CanAccessValue(specName)
    then
        specName = nil
    end

    if not specName then
        return nil
    end

    if pointsSpent
        and UI:CanAccessValue(pointsSpent)
    then
        pointsSpent = tonumber(pointsSpent) or 0
    else
        pointsSpent = 0
    end

    if previewPointsSpent
        and UI:CanAccessValue(previewPointsSpent)
    then
        previewPointsSpent =
            tonumber(previewPointsSpent) or 0
    else
        previewPointsSpent = 0
    end

    local localizedName = GetLocalizedSpecName(
        classID,
        specIndex,
        nil,
        specName
    )

    if not localizedName then
        return nil
    end

    return localizedName .. " " .. (className or "")
end

local function GetSpecFromInspectSpecialization(unit)
    if not IsValidPlayerUnit(unit)
        or not C_SpecializationInfo
        or not C_SpecializationInfo.GetInspectSpecialization
    then
        return nil
    end

    local specID = UI:SafeCall(
        C_SpecializationInfo.GetInspectSpecialization,
        unit
    )

    if not specID
        or not UI:CanAccessValue(specID)
        or tonumber(specID) == 0
    then
        return nil
    end

    local specName

    if GetSpecializationNameForSpecID then
        specName = UI:SafeCall(
            GetSpecializationNameForSpecID,
            specID
        )
    elseif GetSpecializationInfoForSpecID then
        local _id
        _id, specName = UI:SafeCall(
            GetSpecializationInfoForSpecID,
            specID
        )
    elseif GetSpecializationInfoByID then
        local _id
        _id, specName = UI:SafeCall(
            GetSpecializationInfoByID,
            specID
        )
    end

    if not specName
        or not UI:CanAccessValue(specName)
    then
        return nil
    end

    local className = GetClassInfo(unit)

    if className and not UI:CanAccessValue(className) then
        className = nil
    end

    return specName .. " " .. (className or "")
end

local function GetSpecFromClassicTalentTabs(unit)
    if not IsValidPlayerUnit(unit)
        or not GetNumTalentTabs
        or not GetTalentTabInfo
    then
        return nil
    end

    local tabCount = UI:SafeCall(GetNumTalentTabs) or 0
    local bestName
    local bestPoints = -1
    local tied = false

    local isInspect = not UnitIsUnit(unit, "player")

    for index = 1, tabCount do
        local _id,
            name,
            _description,
            _icon,
            pointsSpent =
            UI:SafeCall(
                GetTalentTabInfo,
                index,
                isInspect,
                false
            )

        if pointsSpent
            and UI:CanAccessValue(pointsSpent)
        then
            pointsSpent = tonumber(pointsSpent)
        else
            pointsSpent = nil
        end

        if name
            and UI:CanAccessValue(name)
            and pointsSpent
        then
            if pointsSpent > bestPoints then
                bestName = name
                bestPoints = pointsSpent
                tied = false
            elseif pointsSpent == bestPoints then
                tied = true
            end
        end
    end

    if bestName and bestPoints > 0 and not tied then
        local className = GetClassInfo(unit)

        return bestName .. " " .. (className or "")
    end

    return nil
end

local function NormalizeSpecText(specText, unit)
    if not specText or not UI:CanAccessValue(specText) then
        return nil
    end

    local className, classFile = GetClassInfo(unit)

    if not className then
        return specText
    end

    local normalized = string.lower(specText)
    local normalizedClass = string.lower(className)

    if normalized == normalizedClass
        or normalized == normalizedClass .. " " .. normalizedClass
    then
        return nil
    end

    local suffix = " " .. normalizedClass
    local specName = normalized

    if string.sub(normalized, -#suffix) == suffix then
        specName = string.sub(
            normalized,
            1,
            #normalized - #suffix
        )
    end

    local classLabels = classFile
        and SPEC_LABELS[classFile]
    local label = classLabels
        and classLabels[specName]

    if label then
        return label .. " " .. className
    end

    if classLabels then
        -- Our cached shortened labels (e.g. "Ele Shaman") must remain
        -- valid when NormalizeSpecText is called a second time.
        for _, abbreviation in pairs(classLabels) do
            if string.lower(abbreviation) == specName then
                return abbreviation .. " " .. className
            end
        end

        -- A stale shared inspect config can otherwise turn a priest's
        -- "Discipline" talent data into "Discipline Shaman". Keep
        -- unfamiliar spec names, but reject known talents of other classes.
        for otherClass, otherLabels in pairs(SPEC_LABELS) do
            if otherClass ~= classFile and otherLabels[specName] then
                return nil
            end
        end
    end

    return specText
end

local function ResolveInspectedSpec(unit)
    -- Prefer Blizzard's explicit inspect specialization when present.
    -- Forever's talent group currencies may not expose spent points in
    -- every inspected config, so don't stop after one failed reader.
    local readers = {
        GetSpecFromInspectSpecialization,
        GetSpecFromTraitGroups,
        GetSpecFromTalentPoints,
        GetSpecFromClassicTalentTabs,
    }

    for _, reader in ipairs(readers) do
        local spec = NormalizeSpecText(reader(unit), unit)
        if spec then return spec end
    end

    return nil
end

local function CacheSpec(guid, specText, ttl)
    if not guid then
        return
    end

    local lifetime = ttl
        or (
            specText
            and INSPECT_CACHE_SECONDS
            or INSPECT_MISS_CACHE_SECONDS
        )

    specCache[guid] = {
        text = specText or false,
        expires = (GetTime and GetTime() or 0)
            + lifetime,
    }
end

local function GetCachedSpec(guid)
    local cached = guid and specCache[guid]

    if not cached then
        return false, nil
    end

    local now = GetTime and GetTime() or 0

    if cached.expires < now then
        specCache[guid] = nil
        return false, nil
    end

    return true, cached.text ~= false
        and cached.text
        or nil
end

local function HasInspectItemLevelAPI()
    return C_PaperDollInfo
        and type(C_PaperDollInfo.GetInspectItemLevel) == "function"
end

local function ValidItemLevel(level)
    return UI:CanAccessValue(level) and type(level) == "number"
        and level > 0 and level < math.huge
end

local function CacheItemLevel(guid, level)
    local valid = ValidItemLevel(level)
    itemLevelCache[guid] = {
        level = valid and level or false,
        expires = (GetTime and GetTime() or 0)
            + (valid and INSPECT_CACHE_SECONDS or INSPECT_MISS_CACHE_SECONDS),
    }
end

local function GetCachedItemLevel(guid)
    local cached = guid and itemLevelCache[guid]
    if not cached then return false, nil end
    if cached.expires < (GetTime and GetTime() or 0) then
        itemLevelCache[guid] = nil
        return false, nil
    end
    return true, cached.level or nil
end

local function HasCachedInspectDetails(guid)
    return GetCachedSpec(guid)
        and (not HasInspectItemLevelAPI() or GetCachedItemLevel(guid))
end

local function CacheMissingInspectDetails(guid)
    if not GetCachedSpec(guid) then
        CacheSpec(guid, nil, INSPECT_MISS_CACHE_SECONDS)
    end
    if HasInspectItemLevelAPI() and not GetCachedItemLevel(guid) then
        CacheItemLevel(guid, nil)
    end
end

-- Read only after a matching INSPECT_READY, never from an arbitrary
-- unit's tooltip before its inspect response arrives.
local function ReadInspectedItemLevel(unit)
    if not HasInspectItemLevelAPI() then return nil end
    local level = UI:SafeCall(C_PaperDollInfo.GetInspectItemLevel, unit)
    return ValidItemLevel(level) and level or nil
end

local function GetPlayerItemLevel(unit, guid)
    local isSelf = UI:SafeCall(UnitIsUnit, unit, "player")
    if UI:CanAccessValue(isSelf) and isSelf == true then
        local _, equipped = UI:SafeCall(GetAverageItemLevel)
        return ValidItemLevel(equipped) and equipped or nil
    end
    local _, cached = GetCachedItemLevel(guid)
    return cached
end

local function GetBlizzardInspectUnit()
    -- Forever's context-menu "View Talents" opens PlayerSpellsFrame
    -- directly. The old InspectFrame may still retain a stale .unit
    -- after closing; only inspect the visible window's current unit.
    local talents = PlayerSpellsFrame
    if talents and talents.IsShown and talents:IsShown()
        and talents.IsInspecting and talents:IsInspecting()
        and talents.GetInspectUnit then
        local unit = talents:GetInspectUnit()
        if IsValidPlayerUnit(unit) then return unit end
    end

    local inspect = InspectFrame
    if inspect and inspect.IsShown and inspect:IsShown()
        and IsValidPlayerUnit(inspect.unit) then
        return inspect.unit
    end
end

local function IsBlizzardInspectActive()
    local talents = PlayerSpellsFrame
    if talents and talents.IsShown and talents:IsShown()
        and talents.IsInspecting and talents:IsInspecting() then
        return true
    end

    local inspect = InspectFrame
    return inspect and inspect.IsShown and inspect:IsShown()
        or false
end

local function CanRequestInspect(unit)
    if not IsValidPlayerUnit(unit)
        or UnitIsUnit(unit, "player")
        or IsBlizzardInspectActive()
        or (GetTime and GetTime() or 0) < externalInspectUntil
        or not NotifyInspect
        or not CanInspect
    then
        return false
    end

    return UI:SafeCall(CanInspect, unit) == true
end

local function StartSpecInspect(unit, guid)
    local now = GetTime and GetTime() or 0
    local cached = HasCachedInspectDetails(guid)

    if cached
        or pendingInspect
        or not CanRequestInspect(unit)
        or not guid
    then
        return false
    end

    if now - lastInspectRequest < INSPECT_THROTTLE_SECONDS then
        return false
    end

    local request = {
        unit = unit,
        guid = guid,
        requestedAt = now,
    }

    pendingInspect = request
    lastInspectRequest = now

    -- Mark our own request so the NotifyInspect observer below does not
    -- mistake it for the player opening the native Inspect/Talents UI.
    Module.sendingSpecInspect = true
    NotifyInspect(unit)
    Module.sendingSpecInspect = nil

    if C_Timer and C_Timer.After then
        C_Timer.After(
            INSPECT_TIMEOUT_SECONDS,
            function()
                if pendingInspect ~= request then
                    return
                end

                pendingInspect = nil

                CacheMissingInspectDetails(guid)

                if ClearInspectPlayer
                    and not IsBlizzardInspectActive()
                    and (GetTime and GetTime() or 0) >= externalInspectUntil
                then
                    ClearInspectPlayer()
                end
            end
        )
    end

    return true
end

local function GetVisibleTooltipUnit(guid)
    local tooltip = GameTooltip

    if not tooltip or not tooltip:IsShown() then
        return nil
    end

    if tooltip.GetUnit then
        local _name, unit = UI:SafeCall(
            tooltip.GetUnit, tooltip
        )

        if IsValidPlayerUnit(unit) then
            local currentGuid = UnitGUID(unit)
            if UI:CanAccessValue(currentGuid)
                and currentGuid == guid then
                return unit
            end

            -- A different player is shown now. Never inspect the
            -- old queued GUID just because the mouseover matches.
            return nil
        end
    end

    -- World-cursor tooltips can lose their GetUnit token after the
    -- initial data callback. "mouseover" remains valid while hovered.
    if IsValidPlayerUnit("mouseover") then
        local mouseGUID = UnitGUID("mouseover")
        if UI:CanAccessValue(mouseGUID)
            and mouseGUID == guid then
            return "mouseover"
        end
    end

    return nil
end

local function ScheduleSpecInspect(unit, guid)
    if not guid or not IsValidPlayerUnit(unit) then
        return
    end

    local cached = HasCachedInspectDetails(guid)

    if cached
        or (pendingInspect and pendingInspect.guid == guid)
        or (queuedInspect and queuedInspect.guid == guid)
    then
        return
    end

    local request = {
        guid = guid,
        attempts = 0,
    }

    queuedInspect = request

    local function TryStart()
        if queuedInspect ~= request then return end

        local currentUnit = GetVisibleTooltipUnit(request.guid)
        if not currentUnit then
            -- The tooltip post-call fires before GameTooltip is shown.
            -- Give Blizzard a few frames to finish displaying it.
            request.attempts = request.attempts + 1
            if request.attempts < 4
                and C_Timer and C_Timer.After then
                C_Timer.After(0.05, TryStart)
                return
            end

            queuedInspect = nil
            return
        end

        local hasCached = HasCachedInspectDetails(request.guid)
        if hasCached or pendingInspect then
            queuedInspect = nil
            return
        end

        local now = GetTime and GetTime() or 0
        local throttleRemaining = INSPECT_THROTTLE_SECONDS
            - (now - lastInspectRequest)

        if throttleRemaining > 0
            and C_Timer and C_Timer.After then
            C_Timer.After(throttleRemaining, TryStart)
            return
        end

        queuedInspect = nil
        StartSpecInspect(currentUnit, request.guid)
    end

    -- Never run NotifyInspect from inside the Unit-tooltip post-call:
    -- that is too early for IsShown() and may re-enter tooltip processing.
    if C_Timer and C_Timer.After then
        C_Timer.After(0, TryStart)
    else
        TryStart()
    end
end

local function GetPlayerSpec(unit, guid)
    local hasCached, cached = GetCachedSpec(guid)

    if hasCached then
        return cached
    end

    if UnitIsUnit(unit, "player") then
        local specName

        if C_SpecializationInfo
            and C_SpecializationInfo.GetSpecialization
            and C_SpecializationInfo.GetSpecializationInfo
        then
            local index = UI:SafeCall(
                C_SpecializationInfo.GetSpecialization
            )

            if index and index > 0 then
                local _id
                _id, specName = UI:SafeCall(
                    C_SpecializationInfo.GetSpecializationInfo,
                    index
                )
            end
        end

        if specName
            and UI:CanAccessValue(specName)
        then
            local className = GetClassInfo(unit)

            specName = NormalizeSpecText(
                specName .. " " .. (className or ""),
                unit
            )
        else
            specName = nil
        end

        specName = specName
            or NormalizeSpecText(
                GetSpecFromClassicTalentTabs(unit),
                unit
            )

        if specName then
            CacheSpec(guid, specName)
        end

        return specName
    end

    ScheduleSpecInspect(unit, guid)

    return nil
end

local function GetTooltipLine(tooltip, side, index)
    local methodName = side == "right"
        and "GetRightLine"
        or "GetLeftLine"
    local getter = tooltip[methodName]

    if getter then
        local line = getter(tooltip, index)

        if line then
            return line
        end
    end

    if tooltip.GetName then
        local tooltipName = tooltip:GetName()

        if tooltipName then
            return _G[
                tooltipName
                .. (side == "right" and "TextRight" or "TextLeft")
                .. index
            ]
        end
    end
end

local function GetTextColor(line)
    if line and line.GetTextColor then
        local r, g, b = line:GetTextColor()

        return r or 1, g or 1, b or 1
    end

    return 1, 1, 1
end

local function StripColorCodes(text)
    if not text then
        return ""
    end

    return text
        :gsub("|c%x%x%x%x%x%x%x%x", "")
        :gsub("|r", "")
end

local function Colorize(text, color)
    local r, g, b = GetColorChannels(color)

    return string.format(
        "|cff%02x%02x%02x%s|r",
        math.floor(math.max(0, math.min(1, r)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, g)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, b)) * 255 + 0.5),
        tostring(text or "")
    )
end

local function GetLevelColor(level)
    -- Unit tooltip level colors must match mob difficulty, not
    -- quest-log difficulty. Share the palette logic with nameplates
    -- and unit frames.
    return Palette:GetLevelDifficultyColor(level)
end

local function CaptureTooltipLines(tooltip)
    local lines = {}
    local count = tooltip.NumLines and tooltip:NumLines() or 0

    for index = 1, count do
        local left = GetTooltipLine(tooltip, "left", index)
        local right = GetTooltipLine(tooltip, "right", index)
        local leftText = left and left.GetText and left:GetText()
        local rightText = right and right.GetText and right:GetText()

        if leftText and not UI:CanAccessValue(leftText) then
            leftText = nil
        end

        if rightText and not UI:CanAccessValue(rightText) then
            rightText = nil
        end

        local lr, lg, lb = GetTextColor(left)
        local rr, rg, rb = GetTextColor(right)

        lines[#lines + 1] = {
            leftText = leftText,
            rightText = rightText,
            leftColor = { lr, lg, lb },
            rightColor = { rr, rg, rb },
        }
    end

    return lines
end

local function AddCapturedLine(tooltip, line)
    if not line.leftText and not line.rightText then
        return
    end

    if line.rightText and line.rightText ~= "" then
        tooltip:AddDoubleLine(
            line.leftText or "",
            line.rightText,
            unpack(line.leftColor),
            unpack(line.rightColor)
        )
    else
        tooltip:AddLine(
            line.leftText or "",
            unpack(line.leftColor)
        )
    end
end

local function BuildGuildText(guildName, guildRankName)
    if not guildName
        or guildName == ""
        or not UI:CanAccessValue(guildName)
    then
        return nil
    end

    local text = Colorize(
        "<" .. guildName .. ">",
        Palette.guild
    )

    if guildRankName
        and UI:CanAccessValue(guildRankName)
        and guildRankName ~= ""
    then
        text = text
            .. "  "
            .. Colorize(guildRankName, GUILD_RANK_COLOR)
    end

    return text
end

local function BuildLevelLine(
    unit,
    className,
    classColor,
    specText
)
    local level = UnitLevel and UnitLevel(unit)
    local raceName = UnitRace and UnitRace(unit)

    if not level
        or not UI:CanAccessValue(level)
        or not raceName
        or not UI:CanAccessValue(raceName)
        or not className
    then
        return nil
    end

    level = tonumber(level)

    if not level then
        return nil
    end

    local classText = specText or className
    local normalizedRace = string.lower(raceName)

    if string.find(
        normalizedRace,
        "skyborn",
        1,
        true
    ) then
        raceName = "Smurf Elf"
    end

    return "Level "
        .. Colorize(level, GetLevelColor(level))
        .. " "
        .. raceName
        .. " "
        .. Colorize(classText, classColor)
end

-- Absolute equipped-average scale, inspired by WoW item quality.
-- These are display anchors, not gear caps or a performance rating.
local function GetItemLevelColor(level)
    local stops = Palette.tooltipItemLevel
    if level <= stops[1].level then return stops[1].color end

    for index = 2, #stops do
        local low, high = stops[index - 1], stops[index]
        if level <= high.level then
            local fraction = (level - low.level)
                / (high.level - low.level)
            local r1, g1, b1 = GetColorChannels(low.color)
            local r2, g2, b2 = GetColorChannels(high.color)
            return {
                r1 + (r2 - r1) * fraction,
                g1 + (g2 - g1) * fraction,
                b1 + (b2 - b1) * fraction,
            }
        end
    end

    return stops[#stops].color
end

local function FormatPlayerName(text, itemLevel)
    -- Both the initial post-call and asynchronous refresh use this
    -- formatter. Strip only our own plain or colored suffix.
    text = text:gsub(" %(iLvl %d+%)$", "")
    text = text:gsub(
        " |cffffffff%(iLvl |c%x%x%x%x%x%x%x%x%d+|r"
            .. "|cffffffff%)|r$", "")
    if ValidItemLevel(itemLevel) then
        local rounded = math.floor(itemLevel + 0.5)
        text = text .. " |cffffffff(iLvl "
            .. Colorize(rounded, GetItemLevelColor(rounded))
            .. "|cffffffff)|r"
    end
    return text
end

local function AddPlayerDetails(tooltip)
    if tooltip ~= GameTooltip
        or tooltip.KamiAddingPlayerDetails
        or not tooltip.GetUnit
    then
        return
    end

    local _name, unit = tooltip:GetUnit()

    if not IsValidPlayerUnit(unit) then
        return
    end

    local guid = UnitGUID(unit)

    if not guid or not UI:CanAccessValue(guid) then
        return
    end

    local className, classFile = GetClassInfo(unit)

    if not className then
        return
    end

    local classColor = Palette:GetClassColor(classFile) or Palette.text
    local guildName, guildRankName

    if GetGuildInfo then
        guildName, guildRankName = GetGuildInfo(unit)
    end

    local guildText = BuildGuildText(
        guildName,
        guildRankName
    )
    local specText = NormalizeSpecText(
        GetPlayerSpec(unit, guid),
        unit
    )
    local levelText = BuildLevelLine(
        unit,
        className,
        classColor,
        specText
    )
    local itemLevel = GetPlayerItemLevel(unit, guid)
    if HasInspectItemLevelAPI() then
        local isSelf = UI:SafeCall(UnitIsUnit, unit, "player")
        if UI:CanAccessValue(isSelf) and isSelf == false then
            ScheduleSpecInspect(unit, guid)
        end
    end

    tooltip.KamiAddingPlayerDetails = true

    local lines = CaptureTooltipLines(tooltip)
    local guildIndex
    local levelIndex

    for index, line in ipairs(lines) do
        local plain = StripColorCodes(line.leftText)

        if guildName
            and line.leftText
            and string.find(
                line.leftText,
                guildName,
                1,
                true
            )
        then
            guildIndex = guildIndex or index
        end

        if string.find(plain, "Level ", 1, true) == 1 then
            levelIndex = levelIndex or index
        end
    end

    tooltip:ClearLines()

    local addedGuild = false
    local addedLevel = false
    local duplicateClass =
        string.lower(className .. " " .. className)

    for index, line in ipairs(lines) do
        local plain = StripColorCodes(line.leftText)
        local normalizedPlain = string.lower(plain)

        if index == 1 then
            if line.leftText then
                local r, g, b =
                    GetColorChannels(classColor)

                tooltip:AddLine(
                    FormatPlayerName(line.leftText, itemLevel),
                    r,
                    g,
                    b
                )
            end

            if guildText and not guildIndex then
                tooltip:AddLine(guildText, 1, 1, 1)
                addedGuild = true
            end
        elseif guildIndex and index == guildIndex then
            if guildText then
                tooltip:AddLine(guildText, 1, 1, 1)
                addedGuild = true
            end
        elseif levelIndex and index == levelIndex then
            if levelText then
                tooltip:AddLine(levelText, 1, 1, 1)
                addedLevel = true
            else
                AddCapturedLine(tooltip, line)
            end
        elseif plain == className
            or normalizedPlain == duplicateClass
            or (specText and plain == specText)
        then
            -- Class/spec is already part of the combined level line.
        elseif normalizedPlain == "horde"
            or normalizedPlain == "alliance"
        then
            -- Faction is already obvious from the player race.
        else
            AddCapturedLine(tooltip, line)
        end
    end

    if guildText and not addedGuild then
        tooltip:AddLine(guildText, 1, 1, 1)
    end

    if levelText and not addedLevel then
        tooltip:AddLine(levelText, 1, 1, 1)
    end

    tooltip.KamiAddingPlayerDetails = false

    -- Use the same class data that produced the visible player text.
    -- Apply the rim after rebuilding, not before ClearLines.
    SetTooltipFrameColor(tooltip, Palette:GetClassTint(classFile))
end

-- Native tooltip layout has already run when INSPECT_READY arrives.
-- Grow the existing frame to fit the updated, unwrapped class/spec line.
-- Do not set a persistent minimum width on the shared GameTooltip.
local function FitUpdatedTooltipLine(tooltip, line)
    local measure = line.GetUnboundedStringWidth or line.GetStringWidth
    local textWidth = UI:SafeCall(measure, line)
    local width = UI:SafeCall(tooltip.GetWidth, tooltip)
    if not UI:CanAccessValue(textWidth) or type(textWidth) ~= "number"
        or not UI:CanAccessValue(width) or type(width) ~= "number" then
        return
    end

    local leftInset = 7
    local lineLeft = UI:SafeCall(line.GetLeft, line)
    local tooltipLeft = UI:SafeCall(tooltip.GetLeft, tooltip)
    if UI:CanAccessValue(lineLeft) and type(lineLeft) == "number"
        and UI:CanAccessValue(tooltipLeft)
        and type(tooltipLeft) == "number" then
        leftInset = math.max(leftInset, lineLeft - tooltipLeft)
    end

    -- Match the seven-pixel tooltip padding and leave a pixel for rounding.
    local requiredWidth = math.ceil(leftInset + textWidth + 7) + 1
    if requiredWidth > width then
        tooltip:SetWidth(requiredWidth)
    end
end

local function RefreshVisiblePlayerTooltip(guid)
    local tooltip = GameTooltip
    if not tooltip or not GetVisibleTooltipUnit(guid) then
        return
    end

    tooltip.KamiPendingRefreshGuid = guid

    local function Refresh()
        if tooltip.KamiPendingRefreshGuid ~= guid then
            return
        end

        -- The tooltip may have disappeared or changed unit between
        -- INSPECT_READY and this deferred callback.
        tooltip.KamiPendingRefreshGuid = nil
        local unit = GetVisibleTooltipUnit(guid)
        if not unit then return end

        local itemLevel = GetPlayerItemLevel(unit, guid)
        if itemLevel then
            local nameLine = GetTooltipLine(tooltip, "left", 1)
            local name = nameLine and UI:SafeCall(nameLine.GetText, nameLine)
            if UI:CanAccessValue(name) and type(name) == "string" then
                nameLine:SetText(FormatPlayerName(name, itemLevel))
                FitUpdatedTooltipLine(tooltip, nameLine)
            end
        end

        local hasCached, cached = GetCachedSpec(guid)
        if not hasCached or not cached then return end

        local className, classFile = GetClassInfo(unit)
        if not className then return end

        local classColor = Palette:GetClassColor(classFile) or Palette.text
        local specText = NormalizeSpecText(cached, unit)
        local levelText = BuildLevelLine(
            unit, className, classColor, specText
        )
        if not levelText then return end

        -- Do not call GameTooltip:SetUnit() here: it recreates the
        -- mouseover tooltip, which may then remain visible after
        -- the cursor leaves the player. Edit only the existing line.
        local count = tooltip.NumLines and tooltip:NumLines() or 0
        for index = 1, count do
            local line = GetTooltipLine(tooltip, "left", index)
            local text = line and line.GetText and line:GetText()
            if type(text) == "string"
                and UI:CanAccessValue(text)
                and string.find(
                    StripColorCodes(text), "Level ", 1, true
                ) == 1 then
                line:SetText(levelText)
                FitUpdatedTooltipLine(tooltip, line)
                SetTooltipFrameColor(tooltip, Palette:GetClassTint(classFile))
                return
            end
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(0, Refresh)
    else
        Refresh()
    end
end

local function GetMatchingInspectUnit(guid, preferredUnit)
    local function Matches(unit)
        if not IsValidPlayerUnit(unit) then
            return false
        end

        local unitGuid = UnitGUID(unit)

        return unitGuid
            and UI:CanAccessValue(unitGuid)
            and unitGuid == guid
    end

    local inspectUnit = GetBlizzardInspectUnit()

    if Matches(inspectUnit) then
        return inspectUnit
    end

    if Matches(preferredUnit) then
        return preferredUnit
    end

    local visibleUnit = GetVisibleTooltipUnit(guid)

    if Matches(visibleUnit) then
        return visibleUnit
    end

    return nil
end

local function FinishInspectRequest(request)
    -- Never clear Blizzard's inspection when INSPECT_READY belongs to its
    -- native talents/inspect window or another add-on.
    if not request or pendingInspect ~= request then
        return
    end

    pendingInspect = nil

    if ClearInspectPlayer
        and not IsBlizzardInspectActive()
        and (GetTime and GetTime() or 0) >= externalInspectUntil
    then
        ClearInspectPlayer()
    end
end

local function ResolveInspectReady(
    guid,
    request,
    preferredUnit
)
    local attempts = 0
    local foundSpec, foundLevel

    local function TryResolve()
        if request and pendingInspect ~= request then
            return
        end

        -- Manual Inspect/View Talents opened while our async inspect was
        -- pending: abandon our request without touching Blizzard's data.
        if IsBlizzardInspectActive() then
            if request and pendingInspect == request then
                pendingInspect = nil
            end
            return
        end

        attempts = attempts + 1

        local unit = GetMatchingInspectUnit(
            guid,
            preferredUnit
        )

        -- Some Forever clients expose an inspect specialization
        -- before (or without) a valid C_Traits inspect config.
        -- ResolveInspectedSpec checks each reader independently.
        local specText = unit
            and ResolveInspectedSpec(unit)
            or nil

        local itemLevel = unit and ReadInspectedItemLevel(unit)
        if specText then
            foundSpec = specText
            CacheSpec(guid, specText)
        end
        if itemLevel then
            foundLevel = itemLevel
            CacheItemLevel(guid, itemLevel)
        end
        if specText or itemLevel then
            RefreshVisiblePlayerTooltip(guid)
        end

        if (foundSpec or GetCachedSpec(guid))
            and (not HasInspectItemLevelAPI() or foundLevel
                or GetCachedItemLevel(guid)) then
            FinishInspectRequest(request)
            return
        end

        if attempts < INSPECT_READY_RETRY_COUNT
            and C_Timer
            and C_Timer.After
        then
            C_Timer.After(
                INSPECT_READY_RETRY_SECONDS,
                TryResolve
            )
            return
        end

        if request then
            CacheMissingInspectDetails(guid)
            FinishInspectRequest(request)
            RefreshVisiblePlayerTooltip(guid)
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(0, TryResolve)
    else
        TryResolve()
    end
end

-- A manual right-click > View Talents can generate INSPECT_READY
-- without one of our tooltip requests. Read the already-loaded talent
-- groups, never issue another NotifyInspect or ClearInspectPlayer.
local function CacheManualInspectSpec(guid)
    local attempts = 0
    local foundSpec, foundLevel

    local function TryCache()
        local unit = GetBlizzardInspectUnit()
        if not unit then return end

        local unitGUID = UnitGUID(unit)
        if not UI:CanAccessValue(unitGUID)
            or unitGUID ~= guid then
            return
        end

        attempts = attempts + 1

        -- Do not globally gate fallback readers on the trait config:
        -- the explicit inspected spec can already be available.
        local spec = ResolveInspectedSpec(unit)
        local itemLevel = ReadInspectedItemLevel(unit)
        if spec then
            foundSpec = spec
            CacheSpec(guid, spec)
        end
        if itemLevel then
            foundLevel = itemLevel
            CacheItemLevel(guid, itemLevel)
        end
        if spec or itemLevel then
            RefreshVisiblePlayerTooltip(guid)
        end
        if foundSpec and (foundLevel or not HasInspectItemLevelAPI()) then
            return
        end

        if attempts < INSPECT_READY_RETRY_COUNT
            and C_Timer and C_Timer.After then
            C_Timer.After(
                INSPECT_READY_RETRY_SECONDS, TryCache
            )
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(0, TryCache)
    else
        TryCache()
    end
end

-- Native "View Talents" can load INSPECT_READY before the
-- PlayerSpellsFrame becomes visible. Watch the frame lifecycle too.
local function InstallPlayerSpellsInspectHook()
    local frame = PlayerSpellsFrame
    if not frame or frame.KamiSpecInspectHooked
        or not frame.HookScript then
        return
    end

    frame.KamiSpecInspectHooked = true

    local function TryManualInspect()
        if not frame:IsShown() or not frame.IsInspecting
            or not frame:IsInspecting()
            or not frame.GetInspectUnit then
            return
        end

        local unit = frame:GetInspectUnit()
        if not IsValidPlayerUnit(unit) then return end

        local guid = UnitGUID(unit)
        if not guid or not UI:CanAccessValue(guid) then return end

        -- Blizzard now owns the shared inspect config. Cancel
        -- tooltip requests but never call ClearInspectPlayer here.
        pendingInspect = nil
        queuedInspect = nil
        externalInspectUntil = (GetTime and GetTime() or 0)
            + EXTERNAL_INSPECT_GRACE_SECONDS

        CacheManualInspectSpec(guid)
    end

    frame:HookScript("OnShow", TryManualInspect)
    if hooksecurefunc and type(frame.SetInspectUnit) == "function" then
        hooksecurefunc(frame, "SetInspectUnit", TryManualInspect)
    end
    if frame:IsShown() then TryManualInspect() end
end

local function HandleInspectReady(guid)
    if not guid or not UI:CanAccessValue(guid) then
        return
    end

    local request = pendingInspect
    if request and request.guid == guid then
        if IsBlizzardInspectActive() then
            -- Manual View Talents superseded our tooltip probe.
            pendingInspect = nil
            CacheManualInspectSpec(guid)
            return
        end

        ResolveInspectReady(guid, request, request.unit)
        return
    end

    -- Ignore unsolicited events unless Blizzard is displaying the
    -- player whose GUID fired INSPECT_READY. Prevents stale talent
    -- groups from being cached for another class or player.
    if IsBlizzardInspectActive() then
        -- A different manual inspect has superseded any older
        -- background request; its timeout must not clear this view.
        pendingInspect = nil
        queuedInspect = nil
        CacheManualInspectSpec(guid)
    end
end

local function InstallManualInspectPriority()
    if Module.manualInspectPriorityInstalled
        or not hooksecurefunc
        or not NotifyInspect
    then
        return
    end

    Module.manualInspectPriorityInstalled = true

    -- Observational secure hook only; never call NotifyInspect again or
    -- rewrite Blizzard's function. External/native requests supersede
    -- outstanding tooltip probes, preventing stale class talent displays.
    hooksecurefunc("NotifyInspect", function()
        if Module.sendingSpecInspect then
            return
        end

        queuedInspect = nil
        pendingInspect = nil
        externalInspectUntil = (GetTime and GetTime() or 0)
            + EXTERNAL_INSPECT_GRACE_SECONDS
    end)
end

-- Append item level without rebuilding Blizzard's tooltip contents.
-- KamiUI_Bags invokes this before its character counts, and this hook
-- keeps the feature available when the Bags module is disabled.
-- Pre-call edits would risk tainting secret tooltip data on Forever.
local function ResolveItemLevel(tooltip, data)
    local link
    local dataLink = data and data.hyperlink
    if UI:CanAccessValue(dataLink) and type(dataLink) == "string" then
        link = dataLink
    end

    if not link and tooltip.GetItem then
        local _, tooltipLink = UI:SafeCall(tooltip.GetItem, tooltip)
        if UI:CanAccessValue(tooltipLink)
            and type(tooltipLink) == "string" then
            link = tooltipLink
        end
    end

    local id = data and data.id
    if not UI:CanAccessValue(id) then id = nil end
    if not link and type(id) ~= "number" then return nil end

    local query = link or id
    local detailed = (C_Item and C_Item.GetDetailedItemLevelInfo)
        or GetDetailedItemLevelInfo
    if detailed then
        local level = UI:SafeCall(detailed, query)
        if UI:CanAccessValue(level)
            and type(level) == "number" and level > 0 then
            return level
        end
    end

    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if getInfo then
        local _, _, _, level = UI:SafeCall(getInfo, query)
        if UI:CanAccessValue(level)
            and type(level) == "number" and level > 0 then
            return level
        end
    end

    local override = data and data.overrideItemLevel
    if UI:CanAccessValue(override)
        and type(override) == "number" and override > 0 then
        return override
    end
end

local function AlreadyShowsItemLevel(tooltip)
    local count = tooltip.NumLines and tooltip:NumLines() or 0
    for index = 1, count do
        local line = GetTooltipLine(tooltip, "left", index)
        local text = line and line.GetText
            and UI:SafeCall(line.GetText, line)
        if UI:CanAccessValue(text) and type(text) == "string" then
            local clean = StripColorCodes(text)
            if clean:match("^Item Level%s*:?%s*%d")
                or clean:match("^Gegenstandsstufe%s*:?%s*%d") then
                return true
            end
        end
    end
    return false
end

function Module:AppendItemLevel(tooltip, data)
    if not tooltip or not tooltip.AddLine
        or AlreadyShowsItemLevel(tooltip) then
        return
    end
    local level = ResolveItemLevel(tooltip, data)
    if not level then return end
    tooltip:AddLine(
        string.format("Item Level %d", math.floor(level)),
        0.78, 0.78, 0.86
    )
end

-- Only a concrete bag/bank slot supplies a stack count. Never use the
-- player's total item count or the quantity of a market result bucket.
local function SameTooltipItem(a, b)
    if not UI:CanAccessValue(a) or type(a) ~= "string"
        or not UI:CanAccessValue(b) or type(b) ~= "string" then return false end
    local id, name = a:match("|Hitem:(%d+)[^|]*|h%[(.-)%]|h")
    local otherID, otherName = b:match("|Hitem:(%d+)[^|]*|h%[(.-)%]|h")
    return id ~= nil and id == otherID and name == otherName
end

local function GetTooltipStackCount(owner, link)
    if not UI:CanAccessValue(owner) or not owner then return 1 end
    local count, slotLink
    local bag, slot = owner.KamiBoundBagID, owner.KamiBoundSlotID
    if UI:CanAccessValue(bag) and type(bag) == "number"
        and UI:CanAccessValue(slot) and type(slot) == "number" then
        local info = UI:SafeCall(UI.GetContainerItemInfo, UI, bag, slot)
        if not UI:CanAccessValue(info) or type(info) ~= "table"
            or (issecrettable and issecrettable(info)) then return 1 end
        count, slotLink = info.stackCount, info.hyperlink
    else
        -- Both cached Bags and cached Bank retain the original slot.
        local cached = owner.KamiCachedSlot
        if not UI:CanAccessValue(cached) or type(cached) ~= "table"
            or (issecrettable and issecrettable(cached)) then return 1 end
        count, slotLink = cached.count, cached.link
    end
    if not UI:CanAccessValue(count) or type(count) ~= "number"
        or count <= 1 or count % 1 ~= 0
        or not SameTooltipItem(slotLink, link) then return 1 end
    return count
end

local auctionPriceLines = setmetatable({}, { __mode = "k" })
local auctionItemLines = setmetatable({}, { __mode = "k" })
local auctionClearHooks = setmetatable({}, { __mode = "k" })

local function AuctionItemKey(link)
    local id, name = link:match("|Hitem:(%d+)[^|]*|h%[(.-)%]|h")
    return id and (id .. ":" .. name) or link
end

local function AuctionLineMatches(tooltip, entry)
    if not entry or not tooltip.NumLines
        or entry.index > tooltip:NumLines() then return false end
    local line = GetTooltipLine(tooltip, "left", entry.index)
    local text = line and line.GetText and UI:SafeCall(line.GetText, line)
    return UI:CanAccessValue(text) and text == entry.text
end

local function AuctionItemLines(tooltip, link)
    if not auctionClearHooks[tooltip] and tooltip.HookScript
        and tooltip.HasScript and tooltip:HasScript("OnTooltipCleared") then
        tooltip:HookScript("OnTooltipCleared", function(self)
            auctionItemLines[self] = nil
            auctionPriceLines[self] = nil
        end)
        auctionClearHooks[tooltip] = true
    end
    local items = auctionItemLines[tooltip]
    if not items then
        items = {}
        auctionItemLines[tooltip] = items
    end
    local key = AuctionItemKey(link)
    local entry = items[key] or {}
    items[key] = entry
    return entry
end

local function ResolveAuctionLink(tooltip, data)
    local link, id
    if UI:CanAccessValue(data) and type(data) == "table" then
        link, id = data.hyperlink, data.id
    end
    local _, ownerLink = UI:SafeCall(tooltip.GetItem, tooltip)
    -- Recipe tooltips can expose the crafted item's link in callbacks.
    -- Price the recipe itself, not the embedded product.
    if UI:CanAccessValue(ownerLink) and type(ownerLink) == "string"
        and ownerLink:match("|Hitem:%d+") then
        local getInstant = C_Item and C_Item.GetItemInfoInstant
            or GetItemInfoInstant
        local _, _, _, _, _, classID = UI:SafeCall(getInstant, ownerLink)
        if UI:CanAccessValue(classID) and classID == 9 then
            return ownerLink
        end
    end
    if UI:CanAccessValue(link) and type(link) == "string"
        and link:match("|Hitem:%d+") then return link end
    if not UI:CanAccessValue(id) or type(id) ~= "number" then id = nil end
    if UI:CanAccessValue(ownerLink) and type(ownerLink) == "string"
        and (not id or tonumber(ownerLink:match("|Hitem:(%d+)")) == id) then
        return ownerLink
    end
    -- Some appended recipe sections only expose an item ID. Recipes
    -- cannot have random suffixes; do not generalize this fallback to gear.
    if id then
        local getInstant = C_Item and C_Item.GetItemInfoInstant
            or GetItemInfoInstant
        local _, _, _, _, _, classID = UI:SafeCall(getInstant, id)
        if UI:CanAccessValue(classID) and classID == 9 then
            local getInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
            local _, recipeLink = UI:SafeCall(getInfo, id)
            if UI:CanAccessValue(recipeLink)
                and type(recipeLink) == "string" then return recipeLink end
        end
    end
end

local function AuctionMoney(auctions, value)
    return (auctions:Money(value):gsub("%s+", ""))
end

local function FormatAuctionPrice(auctions, latest, usual, count)
    local label = count > 1 and ("AH Price (" .. count .. "x):")
        or "AH Price:"
    local text = Colorize(label, Palette.gold) .. " "
        .. AuctionMoney(auctions, latest * count)
    if auctions:IsNumber(usual) and usual > 0 then
        local percent = math.floor(latest / usual * 100 + 0.5)
        local color = auctions:PricePercentColor(percent)
        text = text .. " (" .. Colorize(percent .. "%", color)
            .. " of " .. AuctionMoney(auctions, usual * count) .. ")"
    end
    return text
end

-- Only edit our own currently displayed font string. Do not rebuild
-- the tooltip or trigger other addons' item callbacks on modifier changes.
local function RefreshAuctionStackPrices()
    local auctions = UI:GetModule("Auctions")
    if not auctions then return end
    for tooltip, entry in pairs(auctionPriceLines) do
        if tooltip.IsForbidden and tooltip:IsForbidden() then
            auctionPriceLines[tooltip] = nil
        else
            local owner = tooltip.GetOwner
                and UI:SafeCall(tooltip.GetOwner, tooltip)
            local line = GetTooltipLine(tooltip, "left", entry.index)
            local text = line and line.GetText
                and UI:SafeCall(line.GetText, line)
            local _, link = UI:SafeCall(tooltip.GetItem, tooltip)
            if not tooltip:IsShown() or not UI:CanAccessValue(owner)
                or owner ~= entry.owner or not SameTooltipItem(link, entry.link)
                or not UI:CanAccessValue(text) or text ~= entry.text then
                auctionPriceLines[tooltip] = nil
            else
                local count = IsShiftKeyDown() and
                    GetTooltipStackCount(owner, entry.link) or 1
                local updated = FormatAuctionPrice(auctions,
                    entry.latest, entry.usual, count)
                if updated ~= text then
                    line:SetText(updated)
                    entry.text = updated
                    FitUpdatedTooltipLine(tooltip, line)
                end
            end
        end
    end
end

function Module:AppendAuctionPrice(tooltip, data)
    local auctions = UI:GetModule("Auctions")
    if not auctions or not auctions.GetItemPrices or not tooltip
        or not tooltip.AddLine
        or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    local link = ResolveAuctionLink(tooltip, data)
    -- Require an actual item hyperlink to avoid pricing an unknown suffix.
    if not link or not link:match("|Hitem:%d+") then return end
    -- Recipe hyperlinks may carry the crafted item's display name.
    -- Resolve recipes by ID; preserve suffix names for other items.
    local priceItem = link
    local id = tonumber(link:match("|Hitem:(%d+)"))
    if UI:CanAccessValue(data) and type(data) == "table"
        and UI:CanAccessValue(data.id) and type(data.id) == "number" then
        id = data.id
    end
    local getInstant = C_Item and C_Item.GetItemInfoInstant
        or GetItemInfoInstant
    local _, _, _, _, _, classID = UI:SafeCall(getInstant, id)
    if UI:CanAccessValue(classID) and classID == 9 then
        priceItem = id
    end
    local latest, usual = auctions:GetItemPrices(priceItem)
    local hasPrice = auctions:IsNumber(latest) and latest > 0
    local lines = AuctionItemLines(tooltip, link)
    local hasAH = AuctionLineMatches(tooltip, lines.price)
    local hasDE = AuctionLineMatches(tooltip, lines.disenchant)
    if hasPrice and not hasAH then
        local owner = tooltip.GetOwner
            and UI:SafeCall(tooltip.GetOwner, tooltip)
        local stack = GetTooltipStackCount(owner, link)
        local count = IsShiftKeyDown() and stack or 1
        local text = FormatAuctionPrice(auctions, latest, usual, count)
        tooltip:AddLine(text, 1, 1, 1)
        if tooltip.NumLines then
            local entry = {
                owner = owner, link = link, index = tooltip:NumLines(),
                latest = latest, usual = usual, text = text,
            }
            lines.price = entry
            if stack > 1 and tooltip.GetItem then
                auctionPriceLines[tooltip] = entry
            end
        end
    end
    if hasDE or not auctions.GetDisenchantInfo then return end
    local value, distribution = auctions:GetDisenchantInfo(link)
    if not distribution then return end
    local text = Colorize("Disenchant Value:", Palette.gold) .. " "
        .. (value > 0 and AuctionMoney(auctions, value)
            or Colorize("0c", Palette.muted))
    tooltip:AddLine(text, 1, 1, 1)
    if tooltip.NumLines then
        lines.disenchant = { text = text, index = tooltip:NumLines() }
    end
    for _, event in ipairs(distribution) do
        local quantity = event.minimum == event.maximum
            and tostring(event.minimum)
            or (event.minimum .. "-" .. event.maximum)
        local color = auctions:ItemRarityColor(nil, event.itemID)
        tooltip:AddDoubleLine("  " .. quantity .. "x "
            .. Colorize(event.name, color),
            string.format("%g%%", event.probability * 100),
            1, 1, 1, 1, 1, 1)
    end
end

-- Insert immediately after Blizzard's native money row. Keep the
-- existing item post-call as a fallback for tooltips without SellPrice
-- or without an accessible hyperlink during line processing.
local function InstallAuctionPricePlacement()
    if Module.auctionPricePlacementInstalled then return end
    local processor = TooltipDataProcessor
    local lineTypes = Enum and Enum.TooltipDataLineType
    local types = Enum and Enum.TooltipDataType
    if not processor or not processor.AddLinePostCall or not lineTypes
        or not lineTypes.SellPrice or not types or not types.Item then return end
    processor.AddLinePostCall(lineTypes.SellPrice, function(tooltip)
        if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden())
            or tooltip.isShopping or not tooltip.GetProcessingTooltipInfo then
            return
        end
        local info = UI:SafeCall(tooltip.GetProcessingTooltipInfo, tooltip)
        if not UI:CanAccessValue(info) or type(info) ~= "table" then return end
        local data = info.tooltipData
        if not UI:CanAccessValue(data) or type(data) ~= "table"
            or not UI:CanAccessValue(data.type)
            or data.type ~= types.Item then return end
        -- Appended item sections (recipe output or the recipe itself)
        -- have their own native price row and must use their own identity.
        if not UI:CanAccessValue(info.append) then return end
        if info.append
            and (not UI:CanAccessValue(data.hyperlink)
                or type(data.hyperlink) ~= "string")
            and (not UI:CanAccessValue(data.id)
                or type(data.id) ~= "number") then return end
        Module:AppendAuctionPrice(tooltip, data)
    end)
    Module.auctionPricePlacementInstalled = true
end

_G.KamiCrateDebug = true -- Temporary reload diagnostic.

local function ResolveRequiredItemPrice(auctions, scope, name)
    local entry, ambiguous = auctions:FindKnownItemKey(scope, name)
    local id = entry and not ambiguous and entry.itemID
    local indexID = id
    if not id and not ambiguous and C_Item and C_Item.GetItemInfo then
        local _, link = UI:SafeCall(C_Item.GetItemInfo, name)
        if UI:CanAccessValue(link) and type(link) == "string" then
            id = tonumber(link:match("item:(%d+)"))
        end
    end
    local latest = id and auctions:GetItemPrices(id)
    if _G.KamiCrateDebug then
        print("[Crate]", name, "scope:", tostring(scope),
            "index:", tostring(indexID), "ambiguous:", tostring(ambiguous),
            "resolved:", tostring(id), "price:", tostring(latest))
    end
    if auctions:IsNumber(latest) and latest > 0 then return latest end
end

local favorByTier = {
    Apprentice = 5, Journeyman = 10, Expert = 15, Artisan = 20,
}

local favorCategoryMultiplier = {
    Herbs = 1, Ore = 1, Textiles = 1, Curiosities = 1,
    Fabrics = 2, Ingots = 2, Parts = 2,
}

local function GetCrateFavor(title)
    local tier, category = StripColorCodes(title):match("(%a+)%s+(%a+)$")
    local base = favorByTier[tier]
    local multiplier = favorCategoryMultiplier[category]
    if base and multiplier then return base * multiplier end
end

-- Replace only the native crate description while it is being rendered.
-- Returning true from the line pre-call suppresses the original line.
local function InstallCrateFillCosts()
    if Module.crateFillCostsInstalled then return end
    local processor = TooltipDataProcessor
    local types = Enum and Enum.TooltipDataType
    if not processor or not processor.AddLinePreCall
        or not types or not types.Item then return end

    -- Forever exposes crate use descriptions as line type 44.
    processor.AddLinePreCall(44, function(tooltip, line)
        if not tooltip or not tooltip.AddDoubleLine
            or not tooltip.GetProcessingTooltipInfo
            or (tooltip.IsForbidden and tooltip:IsForbidden())
            or not UI:CanAccessValue(line)
            or type(line) ~= "table" then return end
        local raw = line.leftText
        if not UI:CanAccessValue(raw) or type(raw) ~= "string" then return end
        local clean = StripColorCodes(raw):gsub("|cn[%w_]+:", "")
        local header = "Use: Fill the crate with any bundle from the following list:"
        if clean:sub(1, #header) ~= header then return end
        local info = UI:SafeCall(tooltip.GetProcessingTooltipInfo, tooltip)
        if not UI:CanAccessValue(info) or type(info) ~= "table" then return end
        local data = info.tooltipData
        if not UI:CanAccessValue(data) or type(data) ~= "table"
            or not UI:CanAccessValue(data.type)
            or data.type ~= types.Item
            or not UI:CanAccessValue(data.lines)
            or type(data.lines) ~= "table" then return end
        local first = data.lines[1]
        if not UI:CanAccessValue(first) or type(first) ~= "table" then return end
        local title = first.leftText
        if not UI:CanAccessValue(title) or type(title) ~= "string"
            or not StripColorCodes(title):match("^Waylaid Crate:") then return end
        local auctions = UI:GetModule("Auctions")
        if not auctions or not auctions.FindKnownItemKey
            or not auctions.GetItemPrices then return end

        local options, cheapest = {}, nil
        local scope = auctions:GetMarketKey()
        for row in clean:sub(#header + 1):gmatch("[^\r\n]+") do
            local quantity, name = row:match("^%s*%-%s*(%d+)%s+(.-)%s*$")
            if not quantity or name == "" then return end
            quantity = tonumber(quantity)
            if not quantity or quantity <= 0 then return end
            local latest = ResolveRequiredItemPrice(auctions, scope, name)
            local cost
            if auctions:IsNumber(latest) and latest > 0 then
                cost = latest * quantity
                cheapest = cheapest and math.min(cheapest, cost) or cost
            end
            options[#options + 1] = {
                text = "- " .. quantity .. " " .. name, cost = cost,
            }
        end
        if #options == 0 then return end

        tooltip:AddLine(header, 0, 1, 0, true)
        for _, option in ipairs(options) do
            local color = option.cost and Palette.text or Palette.muted
            if option.cost and option.cost == cheapest then
                color = Palette.tooltipReaction.friendly
            end
            local r, g, b = GetColorChannels(color)
            tooltip:AddDoubleLine(option.text,
                option.cost and AuctionMoney(auctions, option.cost)
                    or "Unknown",
                1, 1, 1, r, g, b)
        end
        local favor = GetCrateFavor(title)
        local r, g, b = GetColorChannels(Palette.gold)
        local ur, ug, ub = GetColorChannels(Palette.muted)
        tooltip:AddDoubleLine("Merchant's Favor:",
            favor and tostring(favor) or "Unknown",
            r, g, b, favor and 1 or ur, favor and 1 or ug,
            favor and 1 or ub)
        local costPerFavor = favor and cheapest and cheapest / favor
        tooltip:AddDoubleLine("Cost per Favor:",
            costPerFavor and AuctionMoney(auctions, costPerFavor)
                or "Unknown",
            r, g, b, costPerFavor and 1 or ur,
            costPerFavor and 1 or ug, costPerFavor and 1 or ub)
        local cratePrice
        if UI:CanAccessValue(data.id) and type(data.id) == "number"
            and data.id > 0 then
            cratePrice = auctions:GetItemPrices(data.id)
        end
        local totalCostPerFavor
        if favor and cheapest and auctions:IsNumber(cratePrice)
            and cratePrice > 0 then
            totalCostPerFavor = (cheapest + cratePrice) / favor
        end
        tooltip:AddDoubleLine("Total Cost per Favor:",
            totalCostPerFavor and AuctionMoney(auctions, totalCostPerFavor)
                or "Unknown",
            r, g, b, totalCostPerFavor and 1 or ur,
            totalCostPerFavor and 1 or ug, totalCostPerFavor and 1 or ub)
        return true
    end)
    Module.crateFillCostsInstalled = true
end

local function IsWritTitle(title)
    return UI:CanAccessValue(title) and type(title) == "string"
        and title:match("^Craftsman's Writ:%s*.+$") ~= nil
end

local function InstallWritCompletionTracking()
    local pendingID, pendingTitle
    UI:RegisterEvent("QUEST_COMPLETE", function()
        pendingID, pendingTitle = nil, nil
        local title = UI:SafeCall(GetTitleText)
        local id = UI:SafeCall(GetQuestID)
        if IsWritTitle(title) and UI:CanAccessValue(id)
            and type(id) == "number" and id > 0 then
            pendingID, pendingTitle = id, title
        end
    end)
    UI:RegisterEvent("QUEST_TURNED_IN", function(_, id)
        if not UI:CanAccessValue(id) or not pendingID
            or id ~= pendingID then return end
        local title = pendingTitle
        pendingID, pendingTitle = nil, nil
        local uid = UI:GetCharacterGUIDKey()
        if not uid then return end
        local account = UI:GetDatabase("account")
        account.completedWrits = account.completedWrits or {}
        local completed = account.completedWrits
        completed[title] = completed[title] or {}
        completed[title][uid] = true
    end)
end

local function AppendWritCompletion(tooltip, title)
    local account = KamiUIDB and KamiUIDB.account
    local completed = account and account.completedWrits
        and account.completedWrits[title]
    if not completed then return end
    local names = {}
    local current = UI:GetCharacterGUIDKey()
    for uid in pairs(completed) do
        local profile = UI:GetCharacterProfile(uid)
        local name = uid == current and UI:GetCurrentCharacterName()
            or profile and profile.name
        if name and name ~= "Unknown" then
            names[#names + 1] = name
        end
    end
    if #names == 0 then return end
    table.sort(names)
    local r, g, b = GetColorChannels(Palette.gold)
    tooltip:AddDoubleLine("Completed by:", table.concat(names, ", "),
        r, g, b, 1, 1, 1)
end

-- Insert after the item title and before the native quest-start line.
local function InstallWritPrice()
    if Module.writPriceInstalled then return end
    local processor = TooltipDataProcessor
    local types = Enum and Enum.TooltipDataType
    if not processor or not processor.AddLinePreCall
        or not types or not types.Item then return end

    local function AddWritPrice(tooltip, line)
        if not tooltip or not tooltip.AddDoubleLine
            or not tooltip.GetProcessingTooltipInfo
            or (tooltip.IsForbidden and tooltip:IsForbidden())
            or not UI:CanAccessValue(line)
            or type(line) ~= "table" then return end
        local raw = line.leftText
        if not UI:CanAccessValue(raw) or type(raw) ~= "string"
            or StripColorCodes(raw) ~= "This Item Begins a Quest" then
            return
        end
        local info = UI:SafeCall(tooltip.GetProcessingTooltipInfo, tooltip)
        if not UI:CanAccessValue(info) or type(info) ~= "table" then return end
        local data = info.tooltipData
        if not UI:CanAccessValue(data) or type(data) ~= "table"
            or not UI:CanAccessValue(data.type) or data.type ~= types.Item
            or not UI:CanAccessValue(data.lines)
            or type(data.lines) ~= "table" then return end
        local first = data.lines[1]
        if not UI:CanAccessValue(first) or type(first) ~= "table" then return end
        local title = first.leftText
        if not UI:CanAccessValue(title) or type(title) ~= "string" then return end
        title = StripColorCodes(title)
        local name = title:match("^Craftsman's Writ:%s*(.+)$")
        if not name then return end
        local auctions = UI:GetModule("Auctions")
        if not auctions or not auctions.FindKnownItemKey
            or not auctions.GetItemPrices then
            AppendWritCompletion(tooltip, title)
            return
        end
        local price = ResolveRequiredItemPrice(auctions,
            auctions:GetMarketKey(), name)
        local r, g, b = GetColorChannels(Palette.gold)
        local pr, pg, pb = GetColorChannels(price and Palette.text
            or Palette.muted)
        tooltip:AddDoubleLine("Required Item Price:",
            price and AuctionMoney(auctions, price) or "Unknown",
            r, g, b, pr, pg, pb)
        AppendWritCompletion(tooltip, title)
        -- Keep the native quest-start line.
    end
    local lineTypes = Enum and Enum.TooltipDataLineType
    if not lineTypes then return end
    local registered = {}
    for _, lineType in pairs(lineTypes) do
        if type(lineType) == "number" and not registered[lineType] then
            processor.AddLinePreCall(lineType, AddWritPrice)
            registered[lineType] = true
        end
    end
    Module.writPriceInstalled = true
end

local function InstallItemLevelHook()
    InstallCrateFillCosts()
    InstallWritPrice()
    InstallAuctionPricePlacement()
    if Module.itemLevelHookInstalled then return end
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
        Module.itemLevelHookInstalled = true
        TooltipDataProcessor.AddTooltipPostCall(
            Enum.TooltipDataType.Item,
            function(tooltip, data)
                ColorItemTooltip(tooltip, data)
                Module:AppendItemLevel(tooltip, data)
                Module:AppendAuctionPrice(tooltip, data)
            end
        )
    elseif GameTooltip and GameTooltip.HookScript
        and GameTooltip.HasScript
        and GameTooltip:HasScript("OnTooltipSetItem") then
        Module.itemLevelHookInstalled = true
        GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
            ColorItemTooltip(tooltip)
            Module:AppendItemLevel(tooltip)
            Module:AppendAuctionPrice(tooltip)
        end)
    end
end

local function InstallUnitTooltipHook()
    if Module.unitTooltipHookInstalled then
        return
    end

    if TooltipDataProcessor
        and TooltipDataProcessor.AddTooltipPostCall
        and Enum
        and Enum.TooltipDataType
        and Enum.TooltipDataType.Unit
    then
        Module.unitTooltipHookInstalled = true

        TooltipDataProcessor.AddTooltipPostCall(
            Enum.TooltipDataType.Unit,
            function(tooltip)
                ColorUnitTooltip(tooltip)
                AddPlayerDetails(tooltip)
            end
        )

        return
    end

    if GameTooltip
        and GameTooltip.HookScript
        and GameTooltip.HasScript
        and GameTooltip:HasScript("OnTooltipSetUnit")
    then
        Module.unitTooltipHookInstalled = true
        GameTooltip:HookScript(
            "OnTooltipSetUnit",
            function(tooltip)
                ColorUnitTooltip(tooltip)
                AddPlayerDetails(tooltip)
            end
        )
    end
end

-- Do not re-enter GameTooltip:SetWorldCursor from a secure post-hook.
-- On modern Forever clients this can run Blizzard tooltip data processing in
-- a tainted context while tooltip lines still contain secret values.
-- Keep only the unrelated inspect cleanup on tooltip hide.
local function InstallTooltipHideCleanup()
    if Module.tooltipHideCleanupInstalled
        or not GameTooltip
        or not GameTooltip.HookScript
    then
        return
    end

    Module.tooltipHideCleanupInstalled = true
    GameTooltip:HookScript("OnHide", function(self)
        queuedInspect = nil
        self.KamiPendingRefreshGuid = nil
    end)
end

-- World units and gathering nodes are positioned through SetWorldCursor
-- rather than GameTooltip_SetDefaultAnchor. Re-anchor them after Blizzard
-- sets up the tooltip, without re-entering SetWorldCursor: invoking that
-- method from this hook runs its tooltip-data pipeline a second time in
-- an addon-tainted context (secret tooltip lines/colors may then error).
local function InstallWorldCursorAnchor()
    if Module.worldCursorAnchorInstalled
        or not GameTooltip
        or not GameTooltip.SetWorldCursor
        or not GameTooltip.SetAnchorType
        or not hooksecurefunc
        or not Enum
        or not Enum.WorldCursorAnchorType
    then
        return
    end

    Module.worldCursorAnchorInstalled = true

    hooksecurefunc(GameTooltip, "SetWorldCursor", function(self, anchorType)
        -- Override only Blizzard's default corner placement for world
        -- tooltips. Respect explicitly requested cursor/nameplate anchors.
        if anchorType ~= Enum.WorldCursorAnchorType.Default then
            return
        end

        -- Changes only the position; never calls SetWorldCursor, SetOwner,
        -- SetUnit, Show, or any tooltip data-processing method.
        self:SetAnchorType(Styles.Tooltip.anchor, 14, 12)
    end)
end

local function InstallInstantUnitTooltipHide()
    if Module.instantUnitTooltipHideInstalled
        or not hooksecurefunc
        or not UnitFrame_OnLeave
    then
        return
    end

    Module.instantUnitTooltipHideInstalled = true

    hooksecurefunc("UnitFrame_OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

local function InstallStatusBarSuppression()
    if Module.statusBarSuppressionInstalled
        or not GameTooltipStatusBar
    then
        return
    end

    Module.statusBarSuppressionInstalled = true
    GameTooltipStatusBar:SetAlpha(0)

    if GameTooltipStatusBar.HookScript then
        GameTooltipStatusBar:HookScript(
            "OnShow",
            function(self)
                self:SetAlpha(0)
            end
        )
    end
end

function Module:Initialize()
    InstallWritCompletionTracking()
    StyleKnownTooltips()
    InstallTooltipHideCleanup()
    InstallWorldCursorAnchor()
    InstallManualInspectPriority()
    InstallPlayerSpellsInspectHook()
    InstallStatusBarSuppression()
    InstallInstantUnitTooltipHide()
    InstallUnitTooltipHook()
    InstallItemLevelHook()

    UI:RegisterEvent("MODIFIER_STATE_CHANGED", function(_, key)
        if key == "LSHIFT" or key == "RSHIFT" then
            RefreshAuctionStackPrices()
        end
    end)

    UI:RegisterEvent("INSPECT_READY", function(_, guid)
        HandleInspectReady(guid)
    end)

    UI:RegisterEvent("ADDON_LOADED", function()
        StyleKnownTooltips()
        InstallTooltipHideCleanup()
        InstallWorldCursorAnchor()
        InstallManualInspectPriority()
        InstallPlayerSpellsInspectHook()
        InstallStatusBarSuppression()
        InstallInstantUnitTooltipHide()
        InstallUnitTooltipHook()
        InstallItemLevelHook()
    end)
end

Module:Initialize()
