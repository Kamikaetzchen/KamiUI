local module, events = {}, {}
local sellPost, itemPost
local recipe = "|cffffffff|Hitem:20755:0|h[Formula: Wizard Oil]|h|r"
local oil = "|cffffffff|Hitem:20750:0|h[Wizard Oil]|h|r"
local prices = { [recipe] = 37998, [oil] = 3349 }
local auctions = {
    GetItemPrices = function(_, link) return prices[link], nil end,
    IsNumber = function(_, n) return type(n) == "number" end,
    Money = function(_, n) return tostring(n) .. "c" end,
    GetDisenchantInfo = function() return nil end,
}
KamiUI = {
    NewModule = function() return module end,
    GetModule = function() return auctions end,
    CanAccessValue = function() return true end,
    SafeCall = function(_, fn, ...)
        if not fn then return end
        local ok, a, b, c, d, e, f, g, h = pcall(fn, ...)
        if ok then return a, b, c, d, e, f, g, h end
    end,
    RegisterEvent = function(_, name, fn) events[name] = fn end,
    Styles = { GetColorChannels = function(_, c)
        return c[1], c[2], c[3], c[4]
    end },
}
dofile("KamiUI/Palette.lua")
Enum = { TooltipDataType = { Item = 1 },
    TooltipDataLineType = { SellPrice = 2 } }
TooltipDataProcessor = {
    AddLinePostCall = function(_, fn) sellPost = fn end,
    AddTooltipPostCall = function(_, fn) itemPost = fn end,
}
local owner = {}
local shift = false
function IsShiftKeyDown() return shift end
C_Item = {
    GetItemInfoInstant = function(id)
        return id, nil, nil, nil, nil, id == 20755 and 9 or 0
    end,
    GetItemInfo = function(id)
        if id == 20755 then return "Formula: Wizard Oil", recipe end
    end,
}
dofile("KamiUI_Tooltips/Tooltips.lua")
local tip = { lines = {}, hooks = {} }
function tip:GetItem() return "Formula: Wizard Oil", recipe end
function tip:GetOwner() return owner end
function tip:NumLines() return #self.lines end
function tip:AddLine(text)
    local line = { text = text }
    function line:GetText() return self.text end
    self.lines[#self.lines + 1] = line
end
function tip:GetLeftLine(index) return self.lines[index] end
function tip:HasScript(name) return name == "OnTooltipCleared" end
function tip:HookScript(name, fn) self.hooks[name] = fn end
function tip:GetProcessingTooltipInfo() return self.info end
function tip:Clear()
    self.lines = {}
    if self.hooks.OnTooltipCleared then self.hooks.OnTooltipCleared(self) end
end
local output = { type = 1, hyperlink = oil, id = 20750 }
local formula = { type = 1, hyperlink = recipe, id = 20755 }
tip.info = { append = true, tooltipData = output }
tip:AddLine("Output sell price")
sellPost(tip)
itemPost(tip, output)
tip.info = { append = false, tooltipData = formula }
tip:AddLine("Recipe sell price")
sellPost(tip)
itemPost(tip, formula)
assert(#tip.lines == 4)
assert(tip.lines[2].text:find("3349c", 1, true))
assert(tip.lines[4].text:find("37998c", 1, true))
tip:Clear()
-- ID-only recipe section must not resolve the primary crafted item.
function tip:GetItem() return "Wizard Oil", oil end
tip.info = { append = true, tooltipData = { type = 1, id = 20755 } }
sellPost(tip)
itemPost(tip, tip.info.tooltipData)
assert(#tip.lines == 1 and tip.lines[1].text:find("37998c", 1, true))
tip:Clear()
prices[recipe] = nil
module:AppendAuctionPrice(tip, formula)
module:AppendAuctionPrice(tip, output)
module:AppendAuctionPrice(tip, output)
assert(#tip.lines == 1 and tip.lines[1].text:find("3349c", 1, true))
print("Tooltip recipe/output price tests passed")
-- Shift only updates the matched concrete stack, even with another
-- item section rendered afterwards.
tip:Clear()
prices[recipe] = 3349
owner.KamiCachedSlot = { count = 10, link = oil }
function tip:IsShown() return true end
module:AppendAuctionPrice(tip, output)
module:AppendAuctionPrice(tip, formula)
assert(#tip.lines == 2)
for _, line in ipairs(tip.lines) do
    function line:SetText(text) self.text = text end
end
shift = true
events.MODIFIER_STATE_CHANGED(nil, "LSHIFT")
assert(tip.lines[1].text:find("33490c", 1, true))
assert(tip.lines[2].text:find("3349c", 1, true))
shift = false
events.MODIFIER_STATE_CHANGED(nil, "LSHIFT")
assert(tip.lines[1].text:find("3349c", 1, true))
module:AppendAuctionPrice(tip, output)
assert(#tip.lines == 2)
print("Tooltip shared-price and stack isolation tests passed")
