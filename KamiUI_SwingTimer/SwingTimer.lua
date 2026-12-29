local UI = KamiUI

local Module = UI:NewModule("SwingTimer", "KamiUI_SwingTimer")
local Layout = UI.Layout.SwingTimer
local Styles = UI.Styles
local Palette = UI.Palette

local _, playerClass = UnitClass("player")

-- Forever provides one authoritative, readable event per player swing.
-- Fresh weapon speeds from UnitAttackSpeed/UnitRangedDamage may be secret in
-- combat, so only use PLAYER_SWING's duration for timing calculations.
local HANDS = {
    [0] = "mainhand",
    [1] = "offhand",
    [2] = "ranged",
}
local ORDER = { "ranged", "offhand", "mainhand" }
local HAWK_DURATION = 18
local HAWK_SPELLS = {
    [1293241] = true, [1293525] = true,
    [1293526] = true, [1293527] = true,
}
local HAWK_SUMMON = 1312637
local DISMISS_PET = 2641
-- Default unhasted Auto Shot window; spell-cast probe adjusts it for haste.
local RANGED_WINDUP = 0.5
local AIMED_PROBES = { 20904, 20903, 20902, 20901, 20900, 19434 }
local SNIPER_PROBES = { 1310786, 1310785, 1310687 }
local HASTE_PROBE_DELAYS = { 0.10, 0.25, 0.50 }
local RAPID_FIRE = 3045
Module.bars = {}
Module.autoShooting = false

-- This CVar only controls the built-in bars, not the PLAYER_SWING event.
-- Do not reparent or hook Blizzard's SwingTimer frames: Edit Mode and level-up
-- updates can recreate them. Prefer the game's own visibility switch.
local function DisableNativeSwingTimers()
    if InCombatLockdown and InCombatLockdown() then
        return
    end

    if GetCVar and SetCVar and GetCVar("showSwingTimer") ~= "0" then
        SetCVar("showSwingTimer", "0")
    end
end

local function CreateBar(hand)
    local frame = CreateFrame("Frame", "KamiUISwingTimer" .. hand, UIParent)
    frame:SetSize(Layout.WIDTH, Layout.HEIGHT)
    frame:EnableMouse(false)

    -- Match KamiUI_Timers: the opaque KamiFacet artwork gets independent
    -- alpha on a dedicated fill parent, while its background stays separate.
    local fillContainer = CreateFrame("Frame", nil, frame)
    fillContainer:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    fillContainer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    fillContainer:SetAlpha(Styles.State.aurasBarAlpha)

    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(fillContainer)
    background:SetTexture(UI.Media.KamiFacet)
    background:SetVertexColor(
        Palette.auras.background[1],
        Palette.auras.background[2],
        Palette.auras.background[3],
        Styles.State.aurasBackgroundAlpha
    )

    local fill = fillContainer:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(UI.Media.KamiFacet)
    fill:SetHeight(Layout.HEIGHT - 2)
    fill:SetWidth(0.01)
    if hand == "hawk" then
        fill:SetPoint("LEFT", fillContainer, "LEFT")
        fill:SetVertexColor(0.25, 0.95, 0.35, 0.65)
        local second = fillContainer:CreateTexture(nil, "ARTWORK", nil, 1)
        second:SetTexture(UI.Media.KamiFacet)
        second:SetPoint("LEFT", fillContainer, "LEFT")
        second:SetHeight(Layout.HEIGHT - 2)
        second:SetWidth(0.01)
        second:SetVertexColor(0.25, 0.95, 0.35, 0.65)
        second:Hide()
        frame.secondFill = second
    elseif hand == "ranged" then
        -- YaHT's centered fill: white shrinks inward after a shot, then
        -- red grows outward while the stationary wind-up completes.
        fill:SetPoint("CENTER", fillContainer, "CENTER", 0, 0)
        fill:SetVertexColor(0.93, 0.93, 0.89, 1)
    else
        fill:SetPoint("LEFT", fillContainer, "LEFT", 0, 0)
        if hand == "mainhand" then
            fill:SetVertexColor(0.90, 0.68, 0.24, 1)
        else
            fill:SetVertexColor(0.40, 0.75, 0.97, 1)
        end
    end

    Styles:CreateBorder(frame, {
        color = { 0, 0, 0, 1 },
    })

    -- A separate overlay ensures the animated fill never covers the text.
    local overlay = CreateFrame("Frame", nil, frame)
    overlay:SetAllPoints(frame)
    overlay:SetFrameLevel(fillContainer:GetFrameLevel() + 2)
    overlay:EnableMouse(false)

    local timeText = overlay:CreateFontString(nil, "OVERLAY")
    timeText:SetPoint("CENTER", overlay, "CENTER", 0, 0)
    timeText:SetFont("Fonts\\FRIZQT__.TTF", 8, "OUTLINE")
    timeText:SetTextColor(1, 1, 1)
    timeText:SetShadowColor(0, 0, 0, 1)
    timeText:SetShadowOffset(1, -1)
    timeText:SetText("")

    frame.timeText = timeText
    frame.shownTenth = nil
    frame.fill = fill
    frame.hand = hand
    frame.lastSwing = nil
    frame.speed = nil
    frame.windupStart = nil
    frame.phase = nil
    frame:Hide()
    return frame
end

local function LayoutBars()
    if not KamiUIPlayerFrame then return end

    local previous
    local function Place(bar)
        if bar and bar:IsShown() then
            bar:ClearAllPoints()
            if previous then
                bar:SetPoint("BOTTOMLEFT", previous, "TOPLEFT",
                    0, Layout.SPACING)
            else
                bar:SetPoint("BOTTOMLEFT", KamiUIPlayerFrame, "TOPLEFT",
                    0, Layout.OFFSET_Y)
            end
            previous = bar
        end
    end
    for _, hand in ipairs(ORDER) do
        Place(Module.bars[hand])
    end
    Place(Module.hawkBar)
end

local function SetPhase(bar, phase)
    if bar.phase == phase then return end
    bar.phase = phase
    if phase == "windup" then
        bar.fill:SetVertexColor(1, 0.18, 0.18, 1)
    else
        bar.fill:SetVertexColor(0.93, 0.93, 0.89, 1)
    end
end

local function SetFill(bar, fraction)
    local width = math.max(0.01,
        (Layout.WIDTH - 2) * math.max(0, math.min(fraction, 1)))
    bar.fill:SetWidth(width)
end

-- Hawks share the swing stack and its existing visual update driver.
local function UpdateHawks(now)
    local bar = Module.hawkBar
    if not bar then return end
    local ends = Module.hawkEnds
    while ends[1] and ends[1] <= now do
        table.remove(ends, 1)
    end

    local active = Module.hawkDB.hawkTracker and Module.hawkKnown
        and ends[1] ~= nil
    if active then
        SetFill(bar, (ends[1] - now) / HAWK_DURATION)
        local first = math.ceil((ends[1] - now) * 10)
        local second = ends[2] and math.ceil((ends[2] - now) * 10)
        if second then
            bar.secondFill:SetWidth(math.max(0.01,
                (Layout.WIDTH - 2) *
                math.min(1, (ends[2] - now) / HAWK_DURATION)))
            bar.secondFill:Show()
        else
            bar.secondFill:Hide()
        end
        if bar.shownTenth ~= first or bar.secondTenth ~= second then
            bar.timeText:SetText(second
                and string.format("%.1f / %.1f", first / 10, second / 10)
                or string.format("%.1f", first / 10))
            bar.shownTenth = first
            bar.secondTenth = second
        end
        if not bar:IsShown() then
            bar:Show()
            LayoutBars()
        end
    elseif bar:IsShown() then
        bar:Hide()
        LayoutBars()
    end
end

local function ClearHawks()
    Module.hawkEnds = {}
    Module.hawkLastCast = nil
    Module.hawkNativeSeen = false
    UpdateHawks(GetTime())
end

local function RefreshHawkKnown()
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    if not known then return end
    local readable = true
    for spellID in pairs(HAWK_SPELLS) do
        local value = UI:SafeCall(known, spellID)
        if not UI:CanAccessValue(value) or type(value) ~= "boolean" then
            readable = false
        elseif value then
            Module.hawkKnown = true
            return
        end
    end
    if readable then
        Module.hawkKnown = false
        ClearHawks()
    end
end

-- Some temporary summons use the native totem slots. Only trust a fully
-- readable snapshot, and never infer absence until actual hawks were seen
-- through this API. In restricted combat the cast estimates remain valid.
local function RefreshNativeHawks()
    if not Module.hawkKnown or not GetTotemInfo then return end
    local dead = UI:SafeCall(UnitIsDeadOrGhost, "player")
    if UI:CanAccessValue(dead) and dead == true then return end
    local now = GetTime()
    local ends = {}
    for slot = 1, (MAX_TOTEMS or 4) do
        local _, name, start, duration, _, _, spellID =
            UI:SafeCall(GetTotemInfo, slot)
        if not UI:CanAccessValue(name) or type(name) ~= "string" then
            return
        end
        if name ~= "" then
            if not UI:CanAccessValue(spellID) then return end
            if HAWK_SPELLS[spellID] or spellID == HAWK_SUMMON
                or name == "Hawk" or name == "Summon Hawk"
            then
                if not UI:CanAccessValue(start)
                    or not UI:CanAccessValue(duration)
                    or type(start) ~= "number"
                    or type(duration) ~= "number"
                then
                    return
                end
                if duration > 0 and start + duration > now then
                    ends[#ends + 1] = start + duration
                end
            end
        end
    end
    if #ends > 0 then
        Module.hawkNativeSeen = true
    end
    if not Module.hawkNativeSeen then return end
    -- Do not overwrite a fresh cast estimate with a pre-summon snapshot.
    -- The totem event or a deferred refresh will reconcile the new summon.
    if Module.hawkLastCast and now - Module.hawkLastCast < 0.5 then
        return
    end
    table.sort(ends)
    while #ends > 2 do table.remove(ends, 1) end
    Module.hawkEnds = ends
    UpdateHawks(now)
end

local function QueueNativeHawkRefresh()
    if Module.hawkRefreshPending then return end
    Module.hawkRefreshPending = true
    local function Refresh()
        local lastCast = Module.hawkLastCast
        local delay = lastCast and 0.55 - (GetTime() - lastCast)
        if delay and delay > 0.001 then
            C_Timer.After(delay, Refresh)
            return
        end
        Module.hawkRefreshPending = false
        RefreshNativeHawks()
    end
    C_Timer.After(0.55, Refresh)
end

local function OnHawkCast(_, unit, _, spellID)
    if not UI:CanAccessValue(unit) or unit ~= "player"
        or not UI:CanAccessValue(spellID) or type(spellID) ~= "number"
    then
        return
    end
    if spellID == DISMISS_PET then
        ClearHawks()
    elseif HAWK_SPELLS[spellID] then
        -- A successful own cast also proves the spell is learned.
        Module.hawkKnown = true
        local now = GetTime()
        UpdateHawks(now)
        local ends = Module.hawkEnds
        -- A third cast replaces the earliest-expiring hawk.
        if #ends == 2 then table.remove(ends, 1) end
        ends[#ends + 1] = now + HAWK_DURATION
        table.sort(ends)
        Module.hawkLastCast = now
        UpdateHawks(now)
        QueueNativeHawkRefresh()
    end
end

local function RegisterHawkSettings()
    -- This module previously had no settings UI; use Blizzard's addon
    -- settings and the existing shared KamiUI slash-command dispatcher.
    if Settings and Settings.RegisterVerticalLayoutCategory
        and Settings.RegisterAddOnSetting and Settings.CreateCheckbox
        and Settings.RegisterAddOnCategory
    then
        local category = Settings.RegisterVerticalLayoutCategory(
            "KamiUI - Swing Timer")
        local setting = Settings.RegisterAddOnSetting(category,
            "KamiUI_SwingTimer_HawkTracker", "hawkTracker", Module.hawkDB,
            "boolean", "Summon Hawk Tracker", true)
        setting:SetValueChangedCallback(function()
            UpdateHawks(GetTime())
        end)
        Settings.CreateCheckbox(category, setting,
            "Show the remaining duration of your summoned Hawks.")
        Settings.RegisterAddOnCategory(category)
        Module.hawkSetting = setting
    end

    UI:RegisterCommand("swingtimer", "hawk", function(mode)
        local value = not Module.hawkDB.hawkTracker
        if mode == "on" then value = true
        elseif mode == "off" then value = false end
        if Module.hawkSetting then
            Module.hawkSetting:SetValue(value)
        else
            Module.hawkDB.hawkTracker = value
        end
        UpdateHawks(GetTime())
        UI:Print("Summon Hawk Tracker: " .. (value and "on" or "off"))
    end, "Toggle Summon Hawk tracker (on/off)")
end

-- Independent, narrowly scoped interpretation of Forever measurements in
-- LibClassicSwingTimerAPI v2.3.3 (GPL-3.0). No library code is embedded.
-- Only cast-time ratios are used. Buff names and restricted aura payloads
-- are never inspected. PLAYER_SWING remains the source of swing speed.
local function CastTime(spellID)
    if not spellID or not C_Spell or not C_Spell.GetSpellInfo then
        return nil
    end
    local info = UI:SafeCall(C_Spell.GetSpellInfo, spellID)
    if not UI:CanAccessValue(info) or type(info) ~= "table" then
        return nil
    end
    -- Protected/secret tables may throw even when retrieving a field.
    local value = UI:SafeCall(function() return info.castTime end)
    if not UI:CanAccessValue(value) or type(value) ~= "number"
        or value <= 0 or value ~= value or value == math.huge then
        return nil
    end
    return value
end

local function RefreshCastProbe()
    if playerClass ~= "HUNTER" then return end
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    if not known then return end
    local chosen
    for _, list in ipairs({ AIMED_PROBES, SNIPER_PROBES }) do
        for _, spellID in ipairs(list) do
            local value = UI:SafeCall(known, spellID)
            if UI:CanAccessValue(value) and value == true then
                chosen = spellID
                break
            end
        end
        if chosen then break end
    end
    if chosen ~= Module.castProbeSpell then
        Module.castProbeSpell = chosen
        Module.castProbeTime = CastTime(chosen)
        -- Starting with a buff already running is an unknown baseline.
        -- The longest later observed cast establishes a safer reference.
        Module.castProbeBase = Module.castProbeTime
        Module.rangedWindup = RANGED_WINDUP
        Module.castProbeGeneration = (Module.castProbeGeneration or 0) + 1
    end
end

local function ReadCastProbe(rebase)
    local castTime = CastTime(Module.castProbeSpell)
    if not castTime then return end
    local old = Module.castProbeTime
    Module.castProbeTime = castTime
    local now = GetTime()
    local recentlySignaled = Module.rangedHasteSign
        and now - Module.rangedHasteSign <= 1
    -- A cast-speed-only debuff does not imply weapon haste. The native
    -- swing anchor can always rebase the visual wind-up safely.
    if rebase or not old or recentlySignaled then
        Module.castProbeBase = math.max(Module.castProbeBase or castTime, castTime)
        local windup = RANGED_WINDUP * castTime / Module.castProbeBase
        Module.rangedWindup = math.max(0.1, math.min(RANGED_WINDUP, windup))
    end

    if rebase or not old or castTime >= old
        or now < (Module.castProbeRebaseUntil or 0) then
        return -- Fade does not retime an already-running Auto Shot.
    end
    local factor = old / castTime
    if factor <= 1.01 or not recentlySignaled then
        return -- Ignore cast-speed-only effects without a haste signal.
    end

    local bar = Module.bars.ranged
    if not bar or not bar.lastSwing or not bar.rangedEnd
        or now - bar.lastSwing <= 0.05 then
        return
    end
    -- If the most recent PLAYER_SWING already included this new haste,
    -- adjusting the same shot again would count the effect twice.
    if Module.anchorFactor and now - bar.lastSwing < 1
        and math.abs(factor / Module.anchorFactor - 1) < 0.02 then
        return
    end

    local oldWindow = bar.windupDuration or RANGED_WINDUP
    if bar.rangedEnd - now > oldWindow then
        -- Only shorten the Auto Shot's final cast window. Its weapon
        -- cooldown is already in flight and is not rescaled.
        local newWindow = oldWindow / factor
        bar.rangedEnd = bar.rangedEnd - (oldWindow - newWindow)
        bar.windupDuration = newWindow
    end
end

local function ScheduleCastProbe()
    if not Module.castProbeSpell then return end
    Module.castProbeGeneration = (Module.castProbeGeneration or 0) + 1
    local generation = Module.castProbeGeneration
    for _, delay in ipairs(HASTE_PROBE_DELAYS) do
        C_Timer.After(delay, function()
            if generation == Module.castProbeGeneration then
                ReadCastProbe(false)
            end
        end)
    end
end

local function SignalRangedHaste(mightStart)
    if not Module.castProbeSpell then return end
    if mightStart then Module.rangedHasteSign = GetTime() end
    ScheduleCastProbe()
end

local function IsMoving()
    if not IsPlayerMoving then return false end
    local moving = IsPlayerMoving()
    -- Never use restricted/secret values for branching.
    if not UI:CanAccessValue(moving) then return false end
    return moving == true
end

local function SetRemaining(bar, seconds)
    if not seconds then
        if bar.shownTenth ~= nil then
            bar.timeText:SetText("")
            bar.shownTenth = nil
        end
        return
    end

    -- Round upward to avoid showing 0.0 while the swing is still pending.
    local tenth = math.max(0, math.ceil(math.max(0, seconds) * 10))
    if bar.shownTenth ~= tenth then
        bar.timeText:SetText(string.format("%.1f", tenth / 10))
        bar.shownTenth = tenth
    end
end

local function UpdateRanged(bar, now)
    local speed = bar.speed
    local windupDuration = bar.windupDuration
        or Module.rangedWindup or RANGED_WINDUP
    if not speed or not bar.lastSwing then
        if Module.autoShooting then
            -- First shot has no preceding PLAYER_SWING anchor yet.
            SetPhase(bar, "windup")
            if IsMoving() then
                bar.windupStart = nil
                SetFill(bar, 0)
                return windupDuration
            else
                bar.windupStart = bar.windupStart or now
                local elapsed = now - bar.windupStart
                SetFill(bar, elapsed / windupDuration)
                return math.max(0, windupDuration - elapsed)
            end
        end
        return nil
    end

    local windup = math.min(windupDuration, speed)
    local recovery = math.max(0, speed - windup)
    local endTime = bar.rangedEnd or bar.lastSwing + speed
    local readyAt = endTime - windup

    if now < readyAt then
        bar.windupStart = nil
        SetPhase(bar, "cooldown")
        if recovery > 0 then
            SetFill(bar, math.min(1, (readyAt - now) / recovery))
        else
            SetFill(bar, 0)
        end
        return math.max(0, endTime - now)
    end

    SetPhase(bar, "windup")
    if IsMoving() then
        -- Running during the red window interrupts the preparation.
        -- A new shot event re-anchors the entire timeline precisely.
        bar.windupStart = nil
        SetFill(bar, 0)
        return windup
    else
        if not bar.windupStart then
            bar.windupStart = math.max(readyAt, now - 0.02)
        end
        local elapsedWindup = now - bar.windupStart
        SetFill(bar, elapsedWindup / math.max(0.01, windup))
        return math.max(0, windup - elapsedWindup)
    end
end

local function UpdateMelee(bar, now)
    if not bar.speed or not bar.lastSwing then return nil end
    local elapsed = math.max(0, now - bar.lastSwing)
    SetFill(bar, elapsed / bar.speed)
    return math.max(0, bar.speed - elapsed)
end

local function UpdateBars()
    local now = GetTime()
    for hand, bar in pairs(Module.bars) do
        if bar:IsShown() then
            local remaining
            if hand == "ranged" then
                remaining = UpdateRanged(bar, now)
            else
                remaining = UpdateMelee(bar, now)
            end
            SetRemaining(bar, remaining)
            -- Do not leave a stale timer on screen after the attack stops.
            if bar.lastSwing and bar.speed
                and now - bar.lastSwing > math.max(6, bar.speed * 3)
                and not (hand == "ranged" and Module.autoShooting)
            then
                bar:Hide()
                LayoutBars()
            end
        end
    end
    if Module.hawkBar and Module.hawkEnds[1] then
        UpdateHawks(now)
    end
end

local function StartSwing(duration, swingType)
    -- Both values are plain on the Forever PLAYER_SWING event, including
    -- while weapon-stat APIs are restricted. Keep guards for future builds.
    if not UI:CanAccessValue(duration)
        or not UI:CanAccessValue(swingType)
        or type(duration) ~= "number"
        or type(swingType) ~= "number"
        or duration <= 0
    then
        return
    end

    local hand = HANDS[swingType]
    local bar = hand and Module.bars[hand]
    if not bar then return end

    local now = GetTime()
    if hand == "ranged" then
        local previousSpeed = bar.speed
        -- The native duration is authoritative even when a proc and the
        -- cast-time probe update in different frames.
        Module.anchorFactor = previousSpeed and previousSpeed > 0
            and previousSpeed / duration or nil
        ReadCastProbe(true)
        bar.rangedEnd = now + duration
        bar.windupDuration = Module.rangedWindup or RANGED_WINDUP
        ScheduleCastProbe()
    end
    bar.lastSwing = now
    bar.speed = duration
    bar.windupStart = nil
    bar.phase = nil
    SetRemaining(bar, duration)

    if not bar:IsShown() then
        bar:Show()
        LayoutBars()
    end

    if hand == "ranged" then
        SetPhase(bar, "cooldown")
        SetFill(bar, 1)
    else
        SetFill(bar, 0)
    end
end

local function ResetBars()
    for _, bar in pairs(Module.bars) do
        bar.lastSwing = nil
        bar.speed = nil
        bar.rangedEnd = nil
        bar.windupDuration = nil
        bar.windupStart = nil
        bar.phase = nil
        SetRemaining(bar, nil)
        bar:Hide()
    end
end

function Module:Apply()
    if not next(self.bars) then
        for _, hand in ipairs(ORDER) do
            if hand ~= "ranged" or playerClass == "HUNTER" then
                self.bars[hand] = CreateBar(hand)
            end
        end
        if playerClass == "HUNTER" then
            self.hawkBar = CreateBar("hawk")
        end
        -- A lightweight visual update; swing timing comes from PLAYER_SWING.
        self.driver = CreateFrame("Frame")
        self.driver:SetScript("OnUpdate", UpdateBars)
    end

    DisableNativeSwingTimers()
    LayoutBars()
end

function Module:Initialize()
    if playerClass == "HUNTER" then
        self.hawkDB = UI:GetDatabase("swingTimer", { hawkTracker = true })
        self.hawkEnds = {}
    end
    self:Apply()

    UI:RegisterEvent("PLAYER_SWING", function(_, duration, swingType)
        StartSwing(duration, swingType)
    end)

    if playerClass == "HUNTER" then
        RegisterHawkSettings()
        RefreshHawkKnown()
        RefreshCastProbe()
        UI:RegisterEvent("UNIT_ATTACK_SPEED", function(_, unit)
            if not UI:CanAccessValue(unit) then return end
            if unit == "player" or unit == nil then
                SignalRangedHaste(true)
            elseif type(unit) == "string" and UnitGUID then
                local guid = UI:SafeCall(UnitGUID, "player")
                if UI:CanAccessValue(guid) and unit == guid then
                    SignalRangedHaste(true)
                end
            end
        end)
        UI:RegisterEvent("COMBAT_TEXT_UPDATE", function(_, kind)
            if not UI:CanAccessValue(kind) then return end
            if kind == "SPELL_AURA_START" then
                SignalRangedHaste(true)
            elseif kind == "SPELL_AURA_END"
                or kind == "SPELL_AURA_START_HARMFUL"
                or kind == "SPELL_AURA_END_HARMFUL" then
                SignalRangedHaste(false)
            end
        end)
        UI:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
            if UI:CanAccessValue(slot) and slot == 18 then
                Module.castProbeRebaseUntil = GetTime() + 1
                SignalRangedHaste(false)
            end
        end)
        UI:RegisterEvent("SPELLS_CHANGED", function()
            RefreshHawkKnown()
            RefreshCastProbe()
            QueueNativeHawkRefresh()
        end)
        UI:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED", function(...)
            OnHawkCast(...)
            local _, unit, _, spellID = ...
            if UI:CanAccessValue(unit) and unit == "player"
                and UI:CanAccessValue(spellID) and spellID == RAPID_FIRE then
                SignalRangedHaste(true)
            end
        end)
        UI:RegisterEvent("PLAYER_TOTEM_UPDATE", function()
            if Module.hawkKnown then
                RefreshNativeHawks()
                QueueNativeHawkRefresh()
            end
        end)
        UI:RegisterEvent("START_AUTOREPEAT_SPELL", function()
            Module.autoShooting = true
            local ranged = Module.bars.ranged
            if ranged and not ranged:IsShown() then
                ranged:Show()
                LayoutBars()
            end
        end)
        UI:RegisterEvent("STOP_AUTOREPEAT_SPELL", function()
            Module.autoShooting = false
        end)
    end

    UI:RegisterEvent("PLAYER_ENTERING_WORLD", function()
        Module.autoShooting = false
        ResetBars()
        if Module.hawkBar then
            ClearHawks()
            RefreshHawkKnown()
            RefreshCastProbe()
            ScheduleCastProbe()
            QueueNativeHawkRefresh()
        end
        C_Timer.After(0, function() Module:Apply() end)
    end)

    UI:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        Module.autoShooting = false
        ResetBars()
        LayoutBars()
        if Module.hawkBar then QueueNativeHawkRefresh() end
        DisableNativeSwingTimers()
    end)

    UI:RegisterEvent("PLAYER_DEAD", function()
        Module.autoShooting = false
        ResetBars()
        if Module.hawkBar then ClearHawks() end
    end)

    UI:RegisterEvent("PLAYER_LEVEL_UP", function()
        C_Timer.After(0, function() Module:Apply() end)
    end)

end

Module:Initialize()
