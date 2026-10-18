local View = require("gui.View")
local Painter = require("gui.Painter")

---@class osu_ui_reborn.views.CoverImage : gui.View
---@operator call: osu_ui_reborn.views.CoverImage
---@field image love.Image
local CoverImage = View + {}

---@param image love.Image
function CoverImage:new(image)
	View.new(self)
	self.image = image
end

function CoverImage:draw()
	local image_width, image_height = self.image:getDimensions()
	local scale = math.max(self.width / image_width, self.height / image_height)
	Painter.setColorRgb(1, 1, 1)
	love.graphics.draw(
		self.image,
		self.width / 2,
		self.height / 2,
		0,
		scale,
		scale,
		image_width / 2,
		image_height / 2
	)
end

return CoverImage
