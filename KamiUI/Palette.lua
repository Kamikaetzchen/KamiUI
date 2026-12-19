local UI = KamiUI

local Palette = {}
UI.Palette = Palette

-- 0xRRGGBB plus optional opacity (0..1); returns WoW's normalized RGBA.
local function HexColor(rgb, alpha)
    return {
        math.floor(rgb / 65536) % 256 / 255,
        math.floor(rgb / 256) % 256 / 255,
        rgb % 256 / 255,
        alpha or 1,
    }
end

-- Shared window opacity; inventory and bank retain their own dark RGB.
Palette.windowAlpha = 0.80
Palette.window = {
    neutral = HexColor(0x000000, Palette.windowAlpha),
    inventory = HexColor(0x2C0039, Palette.windowAlpha),
    bank = HexColor(0x002800, Palette.windowAlpha),
    chat = HexColor(0x000000, 0.85),
}

-- Module-specific colors are kept here alongside the shared palette.
Palette.minimapBorder = HexColor(0x333333)

Palette.objectiveTracker = {
    text = HexColor(0xC8C8D0),
}

Palette.nameplates = {
    missingHealth = HexColor(0x202126, 0.90),
}

Palette.auras = {
    helpful = HexColor(0x338CE6),
    harmful = HexColor(0xCC3333),
    -- Blizzard's purple Curse/enchant-style tint (RGB 0.6, 0, 1).
    weaponEnchant = HexColor(0x9900FF),
    background = HexColor(0x080808),
}

Palette.tooltipReaction = {
    friendly = HexColor(0x33CC55),
    neutral = HexColor(0xFFD100),
    hostile = HexColor(0xFF3333),
}

-- GearScore-inspired display gradient, independent of actual item rarity.
Palette.tooltipItemLevel = {
    { level = 20, color = HexColor(0x9D9D9D) },
    { level = 30, color = HexColor(0xFFFFFF) },
    { level = 40, color = HexColor(0x1EFF00) },
    { level = 50, color = HexColor(0x3999FF) },
    { level = 60, color = HexColor(0xA335EE) },
    { level = 70, color = HexColor(0xFF8000) },
    { level = 80, color = HexColor(0xFF3333) },
}

Palette.infoPanel = {
    background = HexColor(0x010204, 0.80),
    frame = HexColor(0xD4AF61),
    text = HexColor(0xD1D1D1),
}

Palette.xpBar = {
    background = HexColor(0x1A1A1F, 0.50),
    rested = HexColor(0x1452B8, 0.50),
    experience = HexColor(0x73299E),
    border = HexColor(0x000000),
    divider = HexColor(0x000000, 0.90),
}

Palette.guild = HexColor(0x80FF80)

Palette.windowBorder = {
    neutral = HexColor(0x29292E, 1.00),
    inventory = HexColor(0x33293D, 1.00),
    bank = HexColor(0x1F471F, 1.00),
    chat = HexColor(0x333333, 1.00),
}

-- Multiplicative RGB tints for grayscale metallic frame artwork.
-- Keep alpha at one so tint never changes frame opacity.
Palette.metallicTint = {
    neutral = HexColor(0xFFFFFF),
    inventory = HexColor(0xB56DCE),
    bank = HexColor(0x65B76D),
    auctions = HexColor(0xFFD700),
    chat = HexColor(0xFFFFFF),
}

-- Blend toward white rather than changing alpha if tint strength is tuned.
Palette.classTintStrength = 1

-- Tint raised button faces more gently than their metal rims.
Palette.buttonFillTintStrength = 0.70

function Palette:GetMetallicTint(borderColor)
    for role, color in pairs(self.windowBorder) do
        if color == borderColor then
            return self.metallicTint[role] or color
        end
    end
    return borderColor or self.metallicTint.neutral
end

Palette.background = Palette.window.neutral
Palette.panel = HexColor(0x000000, 0.24)
Palette.panelStrong = HexColor(0x000000, 0.40)
Palette.header = HexColor(0x000000, 0.48)
Palette.slot = HexColor(0x050505, 0.55)
Palette.slotBorder = HexColor(0x4D3D52, 0.90)
Palette.emptyBorder = HexColor(0x38383D, 1.00)

Palette.border = Palette.windowBorder.neutral
Palette.black = HexColor(0x000000, 1.00)
Palette.white = HexColor(0xFFFFFF, 1.00)

Palette.text = HexColor(0xEBEBF0, 1.00)
Palette.muted = HexColor(0x9E9EA8, 1.00)
Palette.tabInactive = HexColor(0xB8B8B8, 1.00)
Palette.gold = HexColor(0xE0B829, 1.00)
Palette.highlight = HexColor(0xFFD100, 1.00)
Palette.success = HexColor(0x52DB61, 1.00)
Palette.damage = HexColor(0xFFFF00, 1.00)

Palette.bagFamily = {
    arrows = HexColor(0x900000, 1.00),
    bullets = HexColor(0x900000, 1.00),
    soul = HexColor(0x8C33BF, 1.00),
    enchanting = HexColor(0xC46ADD, 1.00),
    leather = HexColor(0x703010, 1.00),
    skinning = HexColor(0x703010, 1.00),
    herbs = HexColor(0x1F6B38, 1.00),
    mining = HexColor(0x618CAD, 1.00),
    keyring = HexColor(0xE6B326, 1.00),
}

-- Bag-family colors were authored for flat borders. Normalize their
-- brightness for multiplication with dark grayscale metal artwork.
local bagFamilyTints = {}
for _, color in pairs(Palette.bagFamily) do
    local peak = math.max(color[1], color[2], color[3])
    if peak > 0 then
        bagFamilyTints[color] = {
            0.12 + 0.88 * color[1] / peak,
            0.12 + 0.88 * color[2] / peak,
            0.12 + 0.88 * color[3] / peak,
            1,
        }
    end
end

function Palette:GetBagFrameTint(familyColor, defaultTint)
    return bagFamilyTints[familyColor] or defaultTint
        or self.metallicTint.neutral
end

Palette.scrollbar = {
    width = 4,
    hitPadding = 2,
    track = HexColor(0xFFFFFF, 0.05),
    -- Neutral gray base multiplied by the window's RGB tint.
    thumb = HexColor(0x73737A, 0.65),
}

Palette.difficulty = {
    trivial = HexColor(0xB8B8B8, 1.00),
    easy = HexColor(0x33C73D, 1.00),
    normal = HexColor(0xFFD100, 1.00),
    hard = HexColor(0xFF801A, 1.00),
    veryHard = HexColor(0xFF2626, 1.00),
}

-- Ordered { position, RGBA } stops, clamped outside the gradient.
function Palette:GradientColor(value, stops)
    if value <= stops[1][1] then return stops[1][2] end
    for i = 2, #stops do
        local left, right = stops[i - 1], stops[i]
        if value <= right[1] then
            local t = (value - left[1]) / (right[1] - left[1])
            local color = {}
            for channel = 1, 4 do
                local a = left[2][channel] or 1
                local b = right[2][channel] or 1
                color[channel] = a + (b - a) * t
            end
            return color
        end
    end
    return stops[#stops][2]
end

local cooldownStops = {
    { 0, Palette.difficulty.easy },
    { 0.5, Palette.difficulty.normal },
    { 0.75, Palette.difficulty.hard },
    { 1, Palette.difficulty.veryHard },
}

function Palette:GetCooldownColor(remaining, duration)
    if remaining == nil then return self.muted end
    if remaining <= 0 then return self.difficulty.easy end
    if not duration or duration <= 0 then return self.difficulty.normal end
    return self:GradientColor(remaining / duration, cooldownStops)
end

Palette.class = RAID_CLASS_COLORS or {}
Palette.power = PowerBarColor or {}

Palette.classFallback = {
    DEATHKNIGHT = HexColor(0xC41F3B, 1.00),
    DRUID = HexColor(0xFF7D0A, 1.00),
    HUNTER = HexColor(0xABD473, 1.00),
    MAGE = HexColor(0x40C7EB, 1.00),
    PALADIN = HexColor(0xF58CBA, 1.00),
    PRIEST = HexColor(0xFFFFFF, 1.00),
    ROGUE = HexColor(0xFFF569, 1.00),
    SHAMAN = HexColor(0x0070DE, 1.00),
    WARLOCK = HexColor(0x8787ED, 1.00),
    WARRIOR = HexColor(0xC79C6E, 1.00),
}

Palette.powerFallback = {
    MANA = HexColor(0x0073FF, 1.00),
    RAGE = HexColor(0xFF0000, 1.00),
    FOCUS = HexColor(0xFF8040, 1.00),
    ENERGY = HexColor(0xFFFF00, 1.00),
}

function Palette:GetClassColor(classFile)
    if not classFile then
        return nil
    end

    return self.class[classFile] or self.classFallback[classFile]
end

function Palette:GetClassTint(classFile)
    local color = self:GetClassColor(classFile)
    if not color then
        return self.metallicTint.neutral
    end

    local strength = self.classTintStrength
    return {
        1 - strength * (1 - (color.r or color[1])),
        1 - strength * (1 - (color.g or color[2])),
        1 - strength * (1 - (color.b or color[3])),
        1,
    }
end

-- Experimental tint for the newly converted HUD and native windows.
-- Resolve at creation time; keep inventory/bank and viewed-alt colors
-- independent of the logged-in player's class.
function Palette:GetPlayerClassTint()
    local _, classFile = UnitClass("player")
    return self:GetClassTint(classFile)
end

function Palette:GetPowerColor(powerToken)
    if not powerToken then
        return self.powerFallback.MANA
    end

    return self.power[powerToken]
        or self.powerFallback[powerToken]
        or self.powerFallback.MANA
end

function Palette:GetReadablePowerColor(powerToken, multiplier)
    local color = self:GetPowerColor(powerToken)
    local r = color.r or color[1] or 1
    local g = color.g or color[2] or 1
    local b = color.b or color[3] or 1

    if powerToken == "MANA" then
        local whiteMix = 0.20

        r = r * (1 - whiteMix) + whiteMix
        g = g * (1 - whiteMix) + whiteMix
        b = b * (1 - whiteMix) + whiteMix
    end

    multiplier = multiplier or 1

    return r * multiplier,
        g * multiplier,
        b * multiplier
end

function Palette:GetDifficultyColor(role)
    return self.difficulty[role] or self.difficulty.normal
end

-- All enemy level displays share the same MOB difficulty thresholds.
-- Never fall back to GetQuestDifficultyColor: quest gray thresholds differ
-- from XP-gray creature thresholds (e.g. a level 42 mob vs player 49).
local function ClassicCreatureDifficultyColor(playerLevel, mobLevel)
    local grayLevel
    if playerLevel <= 5 then
        grayLevel = 0
    elseif playerLevel <= 39 then
        grayLevel = playerLevel - math.floor(playerLevel / 10) - 5
    elseif playerLevel <= 59 then
        grayLevel = playerLevel - math.floor(playerLevel / 5) - 1
    else
        grayLevel = playerLevel - 9
    end

    if mobLevel <= grayLevel then
        return Palette.difficulty.trivial
    end

    local difference = mobLevel - playerLevel
    if difference >= 5 then
        return Palette.difficulty.veryHard
    elseif difference >= 3 then
        return Palette.difficulty.hard
    elseif difference >= -2 then
        return Palette.difficulty.normal
    end
    return Palette.difficulty.easy
end

function Palette:GetLevelDifficultyColor(level)
    if not level or not UI:CanAccessValue(level)
        or type(level) ~= "number" then
        return self.difficulty.veryHard
    end

    -- Forever's GetCreatureDifficultyColor(42) returned gray for a
    -- level-49 player despite that mob granting XP. Prefer the classic
    -- XP-gray thresholds over the client's inconsistent API.
    local playerLevel = UnitLevel and UI:SafeCall(UnitLevel, "player")
    if playerLevel and UI:CanAccessValue(playerLevel)
        and type(playerLevel) == "number" and playerLevel > 0 then
        return ClassicCreatureDifficultyColor(playerLevel, level)
    end

    -- If the player level is temporarily unavailable, return the
    -- client's color rather than the unrelated quest difficulty.
    if GetCreatureDifficultyColor then
        local color = UI:SafeCall(GetCreatureDifficultyColor, level)
        if color and UI:CanAccessValue(color) then
            return color
        end
    end
    return self.difficulty.veryHard
end


function Palette:GetBagFamilyColor(family, isKeyring)
    if isKeyring then
        return self.bagFamily.keyring
    end

    family = family or 0

    local masks = {
        { BAG_FAMILY_MASK_ARROWS or 0x00000001, "arrows" },
        { BAG_FAMILY_MASK_BULLETS or 0x00000002, "bullets" },
        { BAG_FAMILY_MASK_SOUL_SHARDS or 0x00000004, "soul" },
        { BAG_FAMILY_MASK_HERBS or 0x00000020, "herbs" },
        { BAG_FAMILY_MASK_ENCHANTING_SUPP or 0x00000040, "enchanting" },
        { BAG_FAMILY_MASK_LEATHERWORKING_SUPP or 0x00000008, "leather" },
        { BAG_FAMILY_MASK_SKINNING or 0x02000000, "skinning" },
        { BAG_FAMILY_MASK_MINING_SUPP or 0x00000400, "mining" },
    }

    for _, entry in ipairs(masks) do
        if UI:HasFlag(family, entry[1]) then
            return self.bagFamily[entry[2]]
        end
    end

    return self.slotBorder
end
