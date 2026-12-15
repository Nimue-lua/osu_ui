local View = require("gui.View")
local Painter = require("gui.Painter")

-- osu!stable moves its background opposite the cursor (Menu.cs ViewOffset):
-- (cursor - centre) / Ratio / 60 each frame with a 1.01 overscan, sprites
-- drawn at -ViewOffset. Song select's SelectBackground uses the same values
-- in this package's 768-high space: 768/360 units at the screen edge, the
-- x axis scaled by aspect.
local EDGE_OFFSET = 768 / 360
local OVERSCAN = 1.01
-- Brightness approaches its target 4% of the remaining difference per 60fps
-- frame, as song select's dim does.
local BRIGHTNESS_RATE = 0.04

---@class osu_ui_reborn.views.CoverImage : gui.View
---@operator call: osu_ui_reborn.views.CoverImage
---@field image love.Image
---@field parallax_x number
---@field parallax_y number
---@field brightness number 0..1 Multiplication tint, 1 is undimmed.
---@field target_brightness number
local CoverImage = View + {}

---@param image love.Image
function CoverImage:new(image)
	View.new(self)
	self.image = image
	self.parallax_x = 0
	self.parallax_y = 0
	self.brightness = 1
	self.target_brightness = 1
end

---@param dt number
function CoverImage:update(dt)
	self.brightness = self.brightness
		+ (self.target_brightness - self.brightness) * BRIGHTNESS_RATE * math.min(1, dt * 60)
	if self.width <= 0 or self.height <= 0 then return end
	local mouse_x, mouse_y = love.mouse.getPosition()
	local local_x, local_y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local norm_x = math.max(-1, math.min(1, local_x / self.width * 2 - 1))
	local norm_y = math.max(-1, math.min(1, local_y / self.height * 2 - 1))
	self.parallax_x = -norm_x * (self.width / self.height) * EDGE_OFFSET
	self.parallax_y = -norm_y * EDGE_OFFSET
end

function CoverImage:draw()
	local image_width, image_height = self.image:getDimensions()
	local scale = math.max(self.width / image_width, self.height / image_height) * OVERSCAN
	Painter.setColorRgb(self.brightness, self.brightness, self.brightness)
	love.graphics.draw(
		self.image,
		self.width / 2 + self.parallax_x,
		self.height / 2 + self.parallax_y,
		0,
		scale,
		scale,
		image_width / 2,
		image_height / 2
	)
end

return CoverImage
