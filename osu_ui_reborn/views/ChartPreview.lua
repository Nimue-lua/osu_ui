local View = require("gui.View")
local Painter = require("gui.Painter")

local Resources = require("osu_ui_reborn.Resources")

local lg = love.graphics

local BACKGROUND_ALPHA = 0.784
local BORDER_WIDTH = 2
-- Local units from an edge whose drags resize instead of moving the window.
local EDGE = 10
local MIN_WIDTH = 120
local MIN_HEIGHT = 90

---@class osu_ui_reborn.views.ChartPreview : gui.View
---@operator call: osu_ui_reborn.views.ChartPreview
---@field media rizu.api.Media
---@field preview_canvas love.Canvas?
---@field private drag_active boolean
---@field private drag_press_x number?
---@field private drag_press_y number?
---@field private drag_start_x number
---@field private drag_start_y number
---@field private drag_start_width number
---@field private drag_start_height number
---@field private drag_resize_left boolean
---@field private drag_resize_right boolean
---@field private drag_resize_top boolean
---@field private drag_resize_bottom boolean
local ChartPreview = View + {}

-- A small movable window showing only the selected Chart's scrolling notes
-- on the current skin; the Chart's video stays in the fullscreen background
-- (see SongSelect's BgaPreview layer). Dragging the interior moves it;
-- dragging an edge or corner resizes it. Drawn into its own canvas, as the
-- default UI's chart preview does, so the skin drawing does not disturb the
-- gui renderer's state.
---@param media rizu.api.Media
function ChartPreview:new(media)
	View.new(self)
	self.media = media
	self.handles_mouse_input = true
	self.drag_active = false
	self.drag_press_x = nil
	self.drag_press_y = nil
	self.drag_start_x = 0
	self.drag_start_y = 0
	self.drag_start_width = 0
	self.drag_start_height = 0
	self.drag_resize_left = false
	self.drag_resize_right = false
	self.drag_resize_top = false
	self.drag_resize_bottom = false
end

---@private
---@param screen_x number
---@param screen_y number
---@return number local_x
---@return number local_y
function ChartPreview:getLocalPoint(screen_x, screen_y)
	return self.world_transform:inverseTransformPoint(screen_x, screen_y)
end

---@private
---@param screen_x number
---@param screen_y number
---@return number parent_x
---@return number parent_y
function ChartPreview:getParentLocalPoint(screen_x, screen_y)
	local transform = self.parent and self.parent.world_transform or self.world_transform
	return transform:inverseTransformPoint(screen_x, screen_y)
end

---@private
---@param screen_x number
---@param screen_y number
function ChartPreview:beginDrag(screen_x, screen_y)
	local local_x, local_y = self:getLocalPoint(screen_x, screen_y)
	self.drag_resize_left = local_x < EDGE
	self.drag_resize_right = local_x > self.width - EDGE
	self.drag_resize_top = local_y < EDGE
	self.drag_resize_bottom = local_y > self.height - EDGE
	self.drag_press_x, self.drag_press_y = self:getParentLocalPoint(screen_x, screen_y)
	self.drag_start_x, self.drag_start_y = self.offset_min[1], self.offset_min[2]
	self.drag_start_width, self.drag_start_height = self:getAuthoredSize()
end

---@private
function ChartPreview:endDrag()
	self.drag_active = false
	self.drag_press_x = nil
	self.drag_press_y = nil
	self.drag_resize_left = false
	self.drag_resize_right = false
	self.drag_resize_top = false
	self.drag_resize_bottom = false
end

---@private
---@param screen_x number
---@param screen_y number
function ChartPreview:applyDrag(screen_x, screen_y)
	local press_x, press_y = self.drag_press_x, self.drag_press_y
	if not press_x or not press_y then return end
	local parent_x, parent_y = self:getParentLocalPoint(screen_x, screen_y)
	local dx = parent_x - press_x
	local dy = parent_y - press_y
	local parent_width = self.parent and self.parent.width or 0
	local parent_height = self.parent and self.parent.height or 0
	local x, y = self.drag_start_x, self.drag_start_y
	local width, height = self.drag_start_width, self.drag_start_height

	if self.drag_resize_left then
		width = math.max(MIN_WIDTH, self.drag_start_width - dx)
		x = self.drag_start_x + self.drag_start_width - width
		if parent_width > 0 and x < 0 then
			x = 0
			width = self.drag_start_x + self.drag_start_width
		end
	elseif self.drag_resize_right then
		width = math.max(MIN_WIDTH, self.drag_start_width + dx)
		if parent_width > 0 then
			width = math.min(width, math.max(MIN_WIDTH, parent_width - self.drag_start_x))
		end
	-- Only an interior drag moves an axis; a side resize leaves the other axis idle.
	elseif not self.drag_resize_top and not self.drag_resize_bottom then
		x = self.drag_start_x + dx
		if parent_width > 0 then
			x = math.min(math.max(x, 0), math.max(0, parent_width - self.drag_start_width))
		end
	end

	if self.drag_resize_top then
		height = math.max(MIN_HEIGHT, self.drag_start_height - dy)
		y = self.drag_start_y + self.drag_start_height - height
		if parent_height > 0 and y < 0 then
			y = 0
			height = self.drag_start_y + self.drag_start_height
		end
	elseif self.drag_resize_bottom then
		height = math.max(MIN_HEIGHT, self.drag_start_height + dy)
		if parent_height > 0 then
			height = math.min(height, math.max(MIN_HEIGHT, parent_height - self.drag_start_y))
		end
	elseif not self.drag_resize_left and not self.drag_resize_right then
		y = self.drag_start_y + dy
		if parent_height > 0 then
			y = math.min(math.max(y, 0), math.max(0, parent_height - self.drag_start_height))
		end
	end

	self:setPosition(x, y)
	self:setSize(width, height)
end

---@param e gui.MouseDownEvent
---@return boolean?
function ChartPreview:onMouseDown(e)
	if e.button ~= 1 then return end
	self:beginDrag(e.x, e.y)
	return true
end

---@param e gui.DragStartEvent
---@return boolean?
function ChartPreview:onDragStart(e)
	if e.button ~= 1 then return end
	if not self.drag_press_x then
		self:beginDrag(e.press_x or e.x, e.press_y or e.y)
	end
	self.drag_active = true
	self:applyDrag(e.x, e.y)
	return true
end

---@param e gui.DragEvent
---@return boolean?
function ChartPreview:onDrag(e)
	if e.button ~= 1 or not self.drag_active then return end
	self:applyDrag(e.x, e.y)
	return true
end

---@param e gui.DragEndEvent
---@return boolean?
function ChartPreview:onDragEnd(e)
	if e.button ~= 1 then return end
	local was_dragging = self.drag_active or self.drag_press_x ~= nil
	self:endDrag()
	return was_dragging or nil
end

---@param e gui.MouseUpEvent
---@return boolean?
function ChartPreview:onMouseUp(e)
	if e.button ~= 1 then return end
	local was_pressing = self.drag_press_x ~= nil
	self:endDrag()
	return was_pressing or nil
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
	Painter.setColorRgb(0, 0, 0, BACKGROUND_ALPHA)
	Resources.sprites.pixel:draw(0, 0, 0, self.width, self.height)

	local canvas = self.preview_canvas
	if canvas then
		local media = self.media
		local w, h = canvas:getDimensions()

		lg.push("all")
		lg.setCanvas(canvas)
		lg.clear(0, 0, 0, 0)
		lg.origin()
		-- The view's screen-space clip does not apply while drawing to this canvas.
		lg.setScissor()
		lg.setColor(1, 1, 1, 1)

		media:drawNotesPreview(w, h)
		lg.pop()

		Painter.setColorRgb(1, 1, 1, 1)
		lg.draw(canvas)
	end

	Painter.setColorRgb(1, 1, 1, 1)
	Painter.rectangleLineFixed(0, 0, self.width, self.height, BORDER_WIDTH)
end

return ChartPreview
