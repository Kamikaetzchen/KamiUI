local UI = KamiUI

local BLIZZARD_FRAMES = {
    "PlayerFrame",
    "PetFrame",
    "TargetFrame",
    "TargetFrameToT",
    "FocusFrame",
    "FocusFrameToT",
    "CastingBarFrame",
    "PlayerCastingBarFrame",
    "TargetFrameSpellBar",
    "PartyFrame",
    "CompactPartyFrame",
}

local RAID_ROOTS = {
    "CompactRaidFrameManager",
    "CompactRaidFrameContainer",
}

local function DisableBlizzardFrame(frameName)
    UI:DisableFrame(_G[frameName], {
        unregisterUnitWatch = true,
    })
end

local function DisableBlizzardUnitFrames()
    for _, frameName in ipairs(BLIZZARD_FRAMES) do
        DisableBlizzardFrame(frameName)
    end
end

-- Native raid layout can call Show() again after a roster or state
-- change. Keep the roots under the core's hidden parent instead of
-- fighting Blizzard's protected visibility updates with Hide hooks.
local function SuppressRaidRoots()
    UI:RunOutOfCombat("unitframes.blizzardRaidRoots", function()
        for _, name in ipairs(RAID_ROOTS) do
            local frame = _G[name]
            if frame then
                UI:KeepFrameHidden(frame)
            end
        end
    end)
end

local function RefreshBlizzardUnitFrames()
    UI:RunOutOfCombat(
        "unitframes.blizzardUnitFrames", DisableBlizzardUnitFrames
    )
    SuppressRaidRoots()
end

UI:RegisterEvent("PLAYER_LOGIN", RefreshBlizzardUnitFrames)
UI:RegisterEvent("PLAYER_ENTERING_WORLD", RefreshBlizzardUnitFrames)
UI:RegisterEvent("GROUP_ROSTER_UPDATE", SuppressRaidRoots)
UI:RegisterEvent("PLAYER_DEAD", SuppressRaidRoots)
UI:RegisterEvent("PLAYER_ALIVE", SuppressRaidRoots)
UI:RegisterEvent("PLAYER_UNGHOST", SuppressRaidRoots)

UI:RegisterEvent("ADDON_LOADED", function(_, addon)
    if addon == "Blizzard_CompactRaidFrames"
        or addon == "Blizzard_RaidUI"
        or addon == "Blizzard_CUFProfiles" then
        SuppressRaidRoots()
    end
end)
