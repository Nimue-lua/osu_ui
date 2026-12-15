local View = require("gui.View")
local Painter = require("gui.Painter")
local TweenValue = require("gui.anim.TweenValue")
local Easing = require("gui.anim.Easing")
local utf8 = require("utf8")

local Resources = require("osu_ui_reborn.Resources")

-- osu!stable's music controls (MusicControl.cs): the now-playing line
-- (menu-np sprite plus "artist - title") at the very top, FontAwesome
-- glyphs 32 apart under it, and the 214x5 seek bar under them. Font sizes
-- are the legacy osu_ui's, tuned in this same 768-high space.
-- Previous/next follow the default UI's music strip: undo/select a random
-- set; the preview follows the selection.
local BUTTON_SPACING = 32
local BUTTON_HEIGHT = 20
local BUTTON_Y = 46
local ICON_SIZE = 18
local NP_FONT_SIZE = 19
local PROGRESS_X = 2
local PROGRESS_Y = 66
local PROGRESS_WIDTH = 214
local PROGRESS_HEIGHT = 5
local NP_Y = 0
local NP_MAX_WIDTH = 520
-- The text starts this far into the menu-np sprite (past its note icon).
local NP_TEXT_X = 103
local NP_SLIDE = 140

local GLYPHS = {
	prev = "\u{f048}",
	play = "\u{f04b}",
	pause = "\u{f04c}",
	stop = "\u{f04d}",
	next = "\u{f051}",
	info = "\u{f129}",
	list = "\u{f0c9}",
}

local ease_out_cubic = Easing.resolve("OutCubic")

---One FontAwesome transport glyph, scaling up on hover as in stable.
---@class osu_ui_reborn.views.MusicControl.Button : gui.View
---@operator call: osu_ui_reborn.views.MusicControl.Button
---@field glyph string
---@field font osu_ui_reborn.Font
---@field on_click fun()
---@field hover gui.anim.TweenValue
---@field scale number Last scale applied; setScale recomposes the subtree.
local MusicButton = View + {}

---@param glyph string
---@param font osu_ui_reborn.Font
---@param on_click fun()
function MusicButton:new(glyph, font, on_click)
	View.new(self)
	self.glyph = glyph
	self.font = font
	self.on_click = on_click
	self.handles_mouse_input = true
	self.hover = TweenValue({duration = 0.15, easing = "outQuad"})
	self.scale = 1
	self:setSize(BUTTON_SPACING, BUTTON_HEIGHT):setPivot(0.5, 0.5)
end

function MusicButton:onHover()
	self.hover:set(1)
end

function MusicButton:onHoverLost()
	self.hover:set(0)
end

---@param e gui.MouseClickEvent
function MusicButton:onMouseClick(e)
	if e.button ~= 1 then return end
	self.on_click()
	return true
end

---@param dt number
function MusicButton:update(dt)
	local target = self.mouse_over and 1 or 0
	if self.hover.target ~= target then self.hover:set(target) end
	local scale = 1 + 0.2 * self.hover:update(dt)
	if math.abs(scale - self.scale) > 0.001 then
		self.scale = scale
		self:setScale(scale, scale)
	end
end

function MusicButton:draw()
	Painter.setColorRgb(1, 1, 1)
	self.font:printf(self.glyph, 0, (self.height - self.font:getHeight()) / 2, self.width, "center")
end

---@class osu_ui_reborn.views.MusicControl.Callbacks
---@field on_list fun() The list button: jump to song select, our song list.

---The main menu's music buttons, seek bar and now-playing line.
---@class osu_ui_reborn.views.MusicControl : gui.View
---@operator call: osu_ui_reborn.views.MusicControl
---@field media rizu.api.Media
---@field charts rizu.api.Charts
---@field callbacks osu_ui_reborn.views.MusicControl.Callbacks
---@field show_np boolean
---@field np_text string
---@field np_width number
---@field np_age number Seconds since the now-playing line last changed.
---@field np_font osu_ui_reborn.Font
---@field unsubscribe fun()?
local MusicControl = View + {}

---@param media rizu.api.Media
---@param charts rizu.api.Charts
---@param callbacks osu_ui_reborn.views.MusicControl.Callbacks
function MusicControl:new(media, charts, callbacks)
	View.new(self)
	self.media = media
	self.charts = charts
	self.callbacks = callbacks
	self.show_np = true
	self.np_text = ""
	self.np_width = 0
	self.np_age = math.huge
	self.np_font = Resources.getFont(NP_FONT_SIZE)
	self.handles_mouse_input = true
	self:setSize(BUTTON_SPACING * 7, PROGRESS_Y + PROGRESS_HEIGHT)

	local icon_font = Resources.getIconFont(ICON_SIZE)
	---@type {name: string, glyph: string, on_click: fun()}[] Left to right, as in stable.
	local definitions = {
		{name = "prev", glyph = GLYPHS.prev, on_click = function() self:prev() end},
		{name = "play", glyph = GLYPHS.play, on_click = function() self:play() end},
		{name = "pause", glyph = GLYPHS.pause, on_click = function() self:pause() end},
		{name = "stop", glyph = GLYPHS.stop, on_click = function() self:stop() end},
		{name = "next", glyph = GLYPHS.next, on_click = function() self:next() end},
		{name = "info", glyph = GLYPHS.info, on_click = function()
			self.show_np = not self.show_np
			if self.show_np then self.np_age = 0 end
		end},
		{name = "list", glyph = GLYPHS.list, on_click = callbacks.on_list},
	}
	for i, definition in ipairs(definitions) do
		local button = self:add(MusicButton(definition.glyph, icon_font, definition.on_click))
		button:setPosition((i - 1) * BUTTON_SPACING, BUTTON_Y)
	end
end

function MusicControl:load()
	self.unsubscribe = self.charts:on("selection_changed", function(chart)
		self:bind(chart)
	end)
	self:bind(self.charts:getSelectedChart())
end

function MusicControl:unload()
	if self.unsubscribe then
		self.unsubscribe()
		self.unsubscribe = nil
	end
end

---Starts the preview when it was stopped, and resumes it when paused:
---changing track always plays, as in stable (next clears its manual pause).
---@private
function MusicControl:playPreview()
	if not self.media:isPreviewActive() then
		self.media:startPreview()
	elseif self.media:isPaused() then
		self.media:togglePreview()
	end
end

---@private
function MusicControl:prev()
	self.charts:undoRandomSet()
	self:playPreview()
end

---@private
function MusicControl:next()
	self.charts:selectRandomSet()
	self:playPreview()
end

---@private
function MusicControl:play()
	self:playPreview()
end

---@private
function MusicControl:pause()
	if not self.media:isPreviewActive() or self.media:isPaused() then return end
	self.media:togglePreview()
end

---@private
function MusicControl:stop()
	if not self.media:isPreviewActive() then return end
	self.media:stopPreview()
end

---@param chart rizu.api.Chart?
function MusicControl:bind(chart)
	local text = ""
	if chart and (chart.artist or chart.title) then
		local artist, title = chart.artist or "", chart.title or ""
		if artist ~= "" and title ~= "" then
			text = artist .. " - " .. title
		else
			text = artist .. title
		end
	end
	local truncated = false
	while text ~= "" and self.np_font:getWidth(text) > NP_MAX_WIDTH do
		local offset = assert(utf8.offset(text, -1))
		text = text:sub(1, offset - 1)
		truncated = true
	end
	if truncated then text = text .. "\u{2026}" end
	local width = self.np_font:getWidth(text)
	if text ~= self.np_text then
		self.np_text = text
		self.np_width = width
		self.np_age = 0
	end
end

---@param e gui.MouseDownEvent
function MusicControl:onMouseDown(e)
	if e.button ~= 1 or not self:isOverProgress(e.x, e.y) then return end
	self:seekAt(e.x, e.y)
	return true
end

---@param e gui.DragStartEvent
function MusicControl:onDragStart(e)
	self:seekAt(e.x, e.y)
	return true
end

---@param e gui.DragEvent
function MusicControl:onDrag(e)
	self:seekAt(e.x, e.y)
	return true
end

---@param screen_x number
---@param screen_y number
---@return boolean
function MusicControl:isOverProgress(screen_x, screen_y)
	local x, y = self.world_transform:inverseTransformPoint(screen_x, screen_y)
	return x >= PROGRESS_X - 3
		and x <= PROGRESS_X + PROGRESS_WIDTH + 3
		and y >= PROGRESS_Y - 3
		and y <= PROGRESS_Y + PROGRESS_HEIGHT + 3
end

---@param screen_x number Window-space x of the pointer.
---@param screen_y number
function MusicControl:seekAt(screen_x, screen_y)
	local x = self.world_transform:inverseTransformPoint(screen_x, screen_y)
	self.media:seekPreview(math.max(0, math.min((x - PROGRESS_X) / PROGRESS_WIDTH, 1)))
end

---@param dt number
function MusicControl:update(dt)
	self.np_age = self.np_age + dt
end

function MusicControl:draw()
	local time, start, finish = self.media:getPreviewTime()
	local duration = finish - start
	local progress = duration > 0 and math.min(math.max((time - start) / duration, 0), 1) or 0
	local pixel = Resources.sprites.pixel
	Painter.setColorRgb(0.08, 0.08, 0.08, 0.5)
	pixel:draw(PROGRESS_X, PROGRESS_Y, 0, PROGRESS_WIDTH, PROGRESS_HEIGHT)
	Painter.setColorRgb(1, 1, 1, 0.6)
	pixel:draw(PROGRESS_X, PROGRESS_Y, 0, PROGRESS_WIDTH * progress, PROGRESS_HEIGHT)

	if not self.show_np or self.np_text == "" then return end
	local age = math.min(self.np_age, 1)
	local ease = ease_out_cubic(age)
	local offset = (1 - ease) * NP_SLIDE
	-- The text ends 20 units from the right edge of the screen (this view's
	-- right edge sits 4 from it, see MainScreen); the sprite starts
	-- NP_TEXT_X before the text and runs off the right edge.
	local text_x = self.width - 16 - self.np_width + offset
	Painter.setColorRgb(1, 1, 1, ease)
	Resources.sprites["menu-np"]:draw(text_x - NP_TEXT_X, NP_Y)
	self.np_font:print(self.np_text, text_x, NP_Y + (30 - self.np_font:getHeight()) / 2)
end

return MusicControl
