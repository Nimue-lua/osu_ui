local class = require("class")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local Format = require("sphere.views.Format")

local Resources = require("osu_ui_reborn.Resources")

-- Panel centre below the row's top, as in the legacy osu_ui entry. The list
-- uses the same value to place and hit-test panels.
local PANEL_CENTER = 45
local FLASH_AMOUNT = 0.3
local MAX_STARS = 10
local STAR_SCALE = 0.45
local STAR_SPACING = 27
local TEXT_INACTIVE = {1, 1, 1}
local TEXT_ACTIVE = {0, 0, 0}
local STAR_LAMP = {0.99, 0.98, 0.44}
local ease_out_back = Easing.resolve("OutBack")

---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param alpha number
local function setTextColor(panel, alpha)
	local t = panel.active
	Painter.setColorRgb(
		TEXT_INACTIVE[1] + (TEXT_ACTIVE[1] - TEXT_INACTIVE[1]) * t,
		TEXT_INACTIVE[2] + (TEXT_ACTIVE[2] - TEXT_INACTIVE[2]) * t,
		TEXT_INACTIVE[3] + (TEXT_ACTIVE[3] - TEXT_INACTIVE[3]) * t,
		alpha
	)
end

---Draws one Chart tree panel: background, title/artist lines and, for a Chart
---row, its name and difficulty stars. Panel state (position, colour, age) is
---owned by ChartTreeList; this only paints it. One instance serves the whole
---list, so drawing a row allocates nothing beyond its text.
---@class osu_ui_reborn.views.ChartTreePanel
---@operator call: osu_ui_reborn.views.ChartTreePanel
---@field panel_sprite gui.AtlasImage
---@field mode_sprite gui.AtlasImage
---@field star_sprite gui.AtlasImage
---@field title_font osu_ui_reborn.Font
---@field info_font osu_ui_reborn.Font
local ChartTreePanel = class()

ChartTreePanel.PANEL_CENTER = PANEL_CENTER

function ChartTreePanel:new()
	self.panel_sprite = Resources.sprites["menu-button-background"]
	self.mode_sprite = Resources.sprites["mode-mania-small-for-charts"]
	self.star_sprite = Resources.sprites.star
	self.title_font = Resources.getFont(22)
	self.info_font = Resources.getFont(16)
end

---@return number width
---@return number height
function ChartTreePanel:getPanelSize()
	return self.panel_sprite:getDimensions()
end

---@private
---@param item rizu.api.Chart
---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param x number
---@param y number
---@param alpha number
function ChartTreePanel:drawStars(item, panel, x, y, alpha)
	local stars = math.min(MAX_STARS, item.osu_diff or 0)
	if item.lamp then
		Painter.setColorRgb(STAR_LAMP[1], STAR_LAMP[2], STAR_LAMP[3], alpha)
	else
		setTextColor(panel, alpha)
	end
	local sprite = self.star_sprite
	local width, height = sprite:getDimensions()
	for i = 1, math.ceil(stars) do
		-- Stable grows each star with OutBack, one after the other, when the panel appears.
		local appear = ease_out_back(math.min(1, math.max(0, (panel.age - 0.05 - (i - 1) * 0.08) / 0.5)))
		local scale = STAR_SCALE * (math.min(math.max(stars - i + 1, 0.2), 1) + i * 0.03) * appear
		if scale > 0 then
			sprite:draw(x + (i - 1) * STAR_SPACING, y, 0, scale, scale, width / 2, height / 2)
		end
	end
end

---@param kind "set"|"chart"
---@param item rizu.api.Chart?
---@param panel osu_ui_reborn.views.ChartTreeList.Panel
---@param scroll number
---@param list_alpha number
function ChartTreePanel:draw(kind, item, panel, scroll, list_alpha)
	local panel_height = self.panel_sprite:getHeight()
	local x, y = panel.x, panel.y - scroll
	local alpha = panel.alpha * list_alpha
	local color = panel.color
	local flash = 1 + panel.flash * FLASH_AMOUNT
	Painter.setColorRgb(math.min(1, color[1] * flash), math.min(1, color[2] * flash), math.min(1, color[3] * flash),
		color[4] * alpha)
	self.panel_sprite:draw(x, y + PANEL_CENTER - panel_height / 2)

	if item and item.loaded ~= false then
		setTextColor(panel, alpha)
		self.title_font:print(item.title or "", x + 55, y + 5)
		self.info_font:print(("%s // %s"):format(item.artist or "", item.creator or ""), x + 55, y + 27)
		if kind == "chart" then
			local scale = 0.8
			self.mode_sprite:draw(x + 20, y + 7, 0, scale, scale)
			self.info_font:print(("%s (%s)"):format(item.name or "", Format.inputMode(item.inputmode)), x + 55, y + 45)
			self:drawStars(item, panel, x + 57 + STAR_SPACING / 2, y + 74, alpha)
		end
	end
end

return ChartTreePanel
