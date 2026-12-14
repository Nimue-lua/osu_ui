local Background = require("ui.views.Background")

-- osu!stable moves its background opposite the cursor: TransitionManager sets
-- ViewOffset to (cursor - centre) / Ratio / 180 each frame (no smoothing) with
-- a 1.01 overscan, and sprites draw at -ViewOffset. In this package's 768-high
-- space that is 768/360 units at the screen edge, the x axis scaled by aspect.
local EDGE_OFFSET = 768 / 360

---@class osu_ui_reborn.views.SelectBackground : ui.views.Background
---@operator call: osu_ui_reborn.views.SelectBackground
local SelectBackground = Background + {}

---@param media rizu.api.Media
function SelectBackground:new(media)
	Background.new(self, media, true)
	self.parallax_scale = 1.01
end

---@param dt number
function SelectBackground:update(dt)
	self.brighness_spring:update(dt)
	if self.width <= 0 or self.height <= 0 then return end
	local mouse_x, mouse_y = love.mouse.getPosition()
	local local_x, local_y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local norm_x = math.max(-1, math.min(1, local_x / self.width * 2 - 1))
	local norm_y = math.max(-1, math.min(1, local_y / self.height * 2 - 1))
	self.parallax_x = -norm_x * (self.width / self.height) * EDGE_OFFSET
	self.parallax_y = -norm_y * EDGE_OFFSET
end

return SelectBackground
