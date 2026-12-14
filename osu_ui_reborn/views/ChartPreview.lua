local View = require("gui.View")
local BgaRenderer = require("ui.views.BgaRenderer")

local lg = love.graphics

---@class osu_ui_reborn.views.ChartPreview : gui.View
---@operator call: osu_ui_reborn.views.ChartPreview
---@field media rizu.api.Media
---@field preview_canvas love.Canvas?
---@field bga_renderer ui.views.BgaRenderer
local ChartPreview = View + {}

-- The selected Chart's video and scrolling notes on the current skin,
-- stretched over the whole screen above the background image. Drawn into
-- its own canvas, as the default UI's chart preview does, so the skin and
-- video drawing does not disturb the gui renderer's state.
---@param media rizu.api.Media
function ChartPreview:new(media)
	View.new(self)
	self.media = media
	self.bga_renderer = BgaRenderer()
end

---@param old_x number
---@param old_y number
---@param old_width number
---@param old_height number
function ChartPreview:onLayoutChanged(old_x, old_y, old_width, old_height)
	local canvas_width = math.max(1, math.floor(self.width))
	local canvas_height = math.max(1, math.floor(self.height))
	if self.preview_canvas then
		local old_canvas_width, old_canvas_height = self.preview_canvas:getDimensions()
		if old_canvas_width == canvas_width and old_canvas_height == canvas_height then
			return
		end
		self.preview_canvas:release()
	end
	self.preview_canvas = lg.newCanvas(canvas_width, canvas_height)
end

function ChartPreview:unload()
	if self.preview_canvas then self.preview_canvas:release(); self.preview_canvas = nil end
end

function ChartPreview:draw()
	local canvas = self.preview_canvas
	if not canvas then return end
	local media = self.media
	local w, h = canvas:getDimensions()

	lg.push("all")
	lg.setCanvas(canvas)
	lg.clear(0, 0, 0, 0)
	lg.origin()
	-- The view's screen-space clip does not apply while drawing to this canvas.
	lg.setScissor()
	lg.setColor(1, 1, 1, 1)

	local animation, time = media:getBackgroundAnimation()
	if animation then
		self.bga_renderer:draw(animation, time, w, h)
	end
	media:drawNotesPreview(w, h)
	lg.pop()

	lg.draw(canvas)
end

return ChartPreview
