local UI = KamiUI

-- Shared artwork paths for all KamiUI modules.
UI.Media = UI.Media or {}
UI.Media.KamiFacet = "Interface\\AddOns\\KamiUI\\Media\\KamiFacet"
UI.Media.HealthFade = "Interface\\AddOns\\KamiUI\\Media\\HealthFade"

-- Native StatusBars use a flat translucent fill over this cropped material.
-- A constant source-pixel/UI-pixel ratio keeps pebble size consistent.
UI.Media.KamiPebble = "Interface\\AddOns\\KamiUI\\Media\\KamiPebbleAlpha_512x64_morealpha.tga"
UI.Media.FlatBar = "Interface\\Buttons\\WHITE8X8"

local PEBBLE_WIDTH = 512
local PEBBLE_HEIGHT = 64
local SOURCE_PIXELS_PER_UI_PIXEL = 2
local PEBBLE_BRIGHTNESS = 0.90

function UI.Media:SetPebbleCrop(texture, width, height)
    texture:SetTexCoord(
        0, math.min(1, width * SOURCE_PIXELS_PER_UI_PIXEL / PEBBLE_WIDTH),
        0, math.min(1, height * SOURCE_PIXELS_PER_UI_PIXEL / PEBBLE_HEIGHT)
    )
end

function UI.Media:ApplyPebble(texture, width, height, opacity)
    texture:SetTexture(self.KamiPebble)
    self:SetPebbleCrop(texture, width, height)
    texture:SetVertexColor(
        PEBBLE_BRIGHTNESS, PEBBLE_BRIGHTNESS, PEBBLE_BRIGHTNESS,
        opacity or 1
    )
end

-- Standalone textures avoid atlas filtering at the slice boundaries.
UI.Media.DarkMetallic = {
    path = "Interface\\AddOns\\KamiUI\\Media\\dark-metallic\\textures\\",
    panel = "panel_9slice",
    outline = "action_outer_9slice",
    tooltip = "tooltip_9slice",
    tooltipFrame = "tooltip_frame",
    tooltipFill = "tooltip_fill",
    button = "neutral_button_normal",
    tabFrame = "tab_frame_",
    tabFill = "tab_fill_",
    textButtonFrame = "text_button_frame_",
    textButtonFill = "text_button_fill_",
    inputFill = "input_fill",
    infoPanelFrame = "info_panel_frame",
    infoPanelFill = "info_panel_fill",
    panelFrame = "neutral_panel_frame",
    panelFill = "panel_fill",
    itemMask = "item_mask",
    itemGlow = "item_rarity_glow",
    barBackground = "bar_background",
    barFill = "bar_fill_satin",
    expand = "expand_plus_square",
    collapse = "collapse_minus_square",
    checkboxBorder = "checkbox_chamfer_border",
    checkboxFill = "checkbox_chamfer_fill",
}

function UI.Media:GetDarkMetallicTexture(asset)
    return self.DarkMetallic.path .. asset .. ".tga"
end
