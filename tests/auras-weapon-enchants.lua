-- Run from repository root with Lua (or texlua).
local noop = function() end
local f = assert(io.open("KamiUI_Auras/Auras.lua"))
local source = f:read("*a")
f:close()
local now, ticker, reads = 100, nil, 0
local lists, native = {}, {}
local function enchant(id, kind, seconds, icon)
    return {hasEnchant = true, enchantType = kind, enchantID = id,
        timeLeft = seconds * 1000, enchantIconID = icon, charges = 0}
end
local function green(text)
    return {leftText = text, leftColor = {r=0, g=1, b=0}}
end
local function widget()
    return setmetatable({SetText=function(self, v) self.text=v end,
        SetTexture=function(self,v) self.texture=v end,
        SetValue=function(self,v) self.value=v end,
        Show=function(self) self.shown=true end,
        Hide=function(self) self.shown=false end,
        IsShown=function(self) return self.shown end,
        GetFrameLevel=function() return 1 end,
        SetScript=function(_, event) assert(event ~= "OnUpdate") end,
    }, {__index=function(_, key)
        if key == "CreateTexture" or key == "CreateFontString" then return widget end
        return noop
    end})
end
KamiUI = {
    NewModule=function() return {} end,
    CanAccessValue=function() return true end,
    SafeCall=function(_, fn, ...) if fn then return fn(...) end end,
    Palette={auras={background={0,0,0}, weaponEnchant={1,0,1}}},
    Styles={State={aurasBackgroundAlpha=1, aurasBarAlpha=1}, FontSize={Auras=10}},
    Layout={Auras={WIDTH=100,HEIGHT=20,ICON_SIZE=20,GROUP_GAP=3}},
    Media={KamiFacet="test"},
}
CreateFrame=widget
GameFontNormalSmall={GetFont=function() return "font",10,"" end}
GetTime=function() return now end
Enum={WeaponSlot={MainHand=0,OffHand=1,Ranged=2},
    ItemEnchantType={Permanent=1,Temporary=2,Imbue=3}}
C_Item={GetWeaponEnchantInfo=function(slot) reads=reads+1; return lists[slot] or {} end}
C_PaperDollInfo={GetTemporaryEnchantmentInfo=function(slot) return native[slot] end}
C_TooltipInfo={GetInventoryItem=function(_,slot)
    if slot==16 then return {lines={green("Rockbiter 3 (60 min)"),green("Sharpened +3 (30 min)")}} end
    return {lines={green("Poison (20 min)")}}
end}
C_Timer={NewTicker=function(_,fn)
    assert(not ticker or ticker.cancelled)
    ticker={tick=fn,Cancel=function(self) self.cancelled=true end}
    return ticker
end}
source=source:gsub("Module:Initialize%(%)%s*$", [[
    container = {}
    return ReadWeaponEnchantList, RefreshWeaponEnchants, weaponEnchantBars,
        weaponEnchantTimers, GetEnchantName, HasModernWeaponEnchants
]])
local read, refresh, bars, timers, name, modern=assert(load(source))()
assert(modern())
lists[0]={enchant(7,3,3600,1007),enchant(9,2,1800,1009),
    enchant(9,2,1800,1009),enchant(8,1,3600,1008),
    enchant(99,2,0,1099)}
lists[1]={enchant(10,2,1200,1010)}
native[16]={enchantID=9,remainingTimeMs=1800000}
local entries=read()
assert(#entries==3 and entries[1].id==9 and entries[2].id==7)
assert(name(entries[1],entries)=="Sharpened +3")
assert(name(entries[2],entries)=="Rockbiter 3")
refresh()
assert(bars[1].nameText.text=="Sharpened +3" and bars[1].icon.texture==1009)
assert(bars[2].nameText.text=="Rockbiter 3" and bars[3].nameText.text=="Poison")
local count=reads
now=101
ticker.tick()
assert(reads==count and bars[1].bar.value==1799)
-- Refresh an enchant, retain the original duration when merely counting down.
lists[0][2].timeLeft=1900000
refresh()
assert(timers["16:9"].duration==1900)
-- Remove two effects on equipment change; PaperDoll-only entry is merged.
lists[0]={}
native[16]=nil
native[18]={enchantID=1703,remainingTimeMs=1000}
refresh()
assert(not bars[3].shown and not timers["16:9"] and bars[2].shown)
assert(bars[2].nameText.text=="Dense Weightstone")
now=102
native[18]=nil
ticker.tick()
assert(not bars[2].shown and not timers["18:1703"])
lists[1]={}
refresh()
assert(not bars[1].shown and ticker.cancelled)
-- Same duration, no matching ID metadata: never assign the first line twice.
lists[0]={enchant(21,2,1800),enchant(22,3,1800)}
entries=read()
assert(name(entries[1],entries):find("#21",1,true))
assert(name(entries[2],entries):find("#22",1,true))
print("Multiple temporary weapon enchant regression passed")
