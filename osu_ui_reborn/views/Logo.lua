local Image = require("ui.views.Image")
local Painter = require("gui.Painter")
local Easing = require("gui.anim.Easing")
local SpringValue = require("gui.anim.SpringValue")
local TweenValue = require("gui.anim.TweenValue")

local Resources = require("osu_ui_reborn.Resources")

local PARALLAX = 0.008
local SLIDE_DISTANCE = 200
local HOVER_SCALE = 0.1
local HOVER_DURATION = 0.14
local CLICK_IN_DURATION = 0.04
local CLICK_OUT_DURATION = 0.2
local CLICK_SCALE = -0.08
local PULSE_ALPHA = 0.4
local PULSE_SCALE_START = 1.05
local PULSE_SCALE_END = 1.08
local DEFAULT_PULSE_DURATION = 1
local ease_out_quad = Easing.resolve("OutQuad")

---@class osu_ui_reborn.views.Logo : ui.views.Image
---@operator call: osu_ui_reborn.views.Logo
---@field on_click fun()?
---@field slide gui.anim.SpringValue
---@field hover gui.anim.TweenValue
---@field click_elapsed number?
---@field get_beat_phase fun(): number?
---@field get_bpm fun(): number?
---@field pulse_phase number
---@field pulse_sprite gui.Sprite
---@field pulse_opacity number
---@field pulse_scale number
---@field display_scale number
---@field pulse_display_scale number
local Logo = Image + {}

---@param on_click fun()?
function Logo:new(on_click, get_beat_phase, get_bpm)
	Image.new(self, Resources.sprites.logo)
	self.pulse_sprite = Resources.sprites.logo
	self.on_click = on_click
	self.get_beat_phase = get_beat_phase or function() return nil end
	self.get_bpm = get_bpm or function() return nil end
	self.pulse_phase = 0
	self.pulse_opacity = PULSE_ALPHA
	self.pulse_scale = PULSE_SCALE_START
	self.display_scale = 1
	self.pulse_display_scale = 1
	self.handles_mouse_input = true
	self:setAlignment(0.5, 0.5)
	self:setPivot(0.5, 0.5)
	self.slide = SpringValue({stiffness = 150, damping = 24})
	self.hover = TweenValue({duration = HOVER_DURATION})
end

function Logo:onHover()
	self.hover:set(1)
end

function Logo:onHoverLost()
	self.hover:set(0)
end

---@param open boolean
function Logo:setMenuOpen(open)
	self.slide:set(open and 1 or 0)
end

---Snaps the logo to the centre, cancelling any slide back from the open
---position. The spring only updates while the main screen is visible, so
---without this it resumes sliding from wherever it froze on return.
function Logo:snapToCenter()
	self.slide:snap(0)
end

---@param mouse_x number
---@param mouse_y number
---@return boolean
function Logo:isMouseOver(mouse_x, mouse_y)
	local x, y = self.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local dx = x - self.width / 2
	local dy = y - self.height / 2
	return dx * dx + dy * dy <= (self.width / 2) ^ 2
end

---@param e gui.MouseDownEvent
function Logo:onMouseDown(e)
	if e.button ~= 1 then
		return
	end
	self.click_elapsed = 0
	return true
end

---@param e gui.MouseClickEvent
function Logo:onMouseClick(e)
	if e.button ~= 1 then
		return
	end
	if self.on_click then
		self.on_click()
	end
	return true
end

---@param dt number
---@return number
function Logo:updateClickAnimation(dt)
	local elapsed = self.click_elapsed
	if not elapsed then
		return 0
	end

	elapsed = elapsed + dt
	self.click_elapsed = elapsed
	if elapsed < CLICK_IN_DURATION then
		return CLICK_SCALE * ease_out_quad(elapsed / CLICK_IN_DURATION)
	end

	local out_elapsed = elapsed - CLICK_IN_DURATION
	if out_elapsed < CLICK_OUT_DURATION then
		return CLICK_SCALE * (1 - ease_out_quad(out_elapsed / CLICK_OUT_DURATION))
	end

	self.click_elapsed = nil
	return 0
end

---@param dt number
function Logo:update(dt)
	self.slide:update(dt)
	-- Stable changes hoverBonus by 0.012 per 60 Hz frame and caps it at
	-- 0.1, reaching full scale in roughly 0.14 seconds.
	self.hover:update(dt)
	local beat_phase = self.get_beat_phase()
	if beat_phase ~= nil then
		self.pulse_phase = beat_phase % 1
	else
		local bpm = self.get_bpm()
		local duration = bpm and bpm > 0 and bpm < math.huge and 60 / bpm or DEFAULT_PULSE_DURATION
		self.pulse_phase = (self.pulse_phase + dt / duration) % 1
	end
	local click_scale = self:updateClickAnimation(dt)

	local mouse_x, mouse_y = love.mouse.getPosition()
	local screen = assert(self.screen)
	local logical_x, logical_y = screen.root.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local center_x = screen.root.width / 2
	local center_y = screen.root.height / 2
	self:setOffset(
		(center_x - logical_x) * PARALLAX - self.slide:get() * SLIDE_DISTANCE,
		(center_y - logical_y) * PARALLAX
	)

	-- osu! eases both logo layers with OutQuad over each beat.
	local beat_progress = ease_out_quad(self.pulse_phase)
	self.pulse_opacity = PULSE_ALPHA * (1 - beat_progress)
	self.pulse_scale = PULSE_SCALE_START + (PULSE_SCALE_END - PULSE_SCALE_START) * beat_progress
	local hover_scale = self.hover:get() * HOVER_SCALE
	local beat_scale = (1 - beat_progress) * (PULSE_SCALE_START - 1)
	local scale = 1 + hover_scale + click_scale + beat_scale
	self.display_scale = scale
	self.pulse_display_scale = (self.pulse_scale + hover_scale + click_scale) / scale
	self:setScale(scale, scale)
end

function Logo:draw()
	Image.draw(self)
	-- osu! pulses a second, semi-transparent copy over the base logo.
	if self.pulse_opacity <= 0.001 then
		return
	end

	love.graphics.push("transform")
	love.graphics.translate(self.width / 2, self.height / 2)
	love.graphics.scale(self.pulse_display_scale, self.pulse_display_scale)
	love.graphics.translate(-self.width / 2, -self.height / 2)
	Painter.setColorTable(self.color)
	Painter.setOpacity(self.pulse_opacity)
	self.pulse_sprite:draw()
	Painter.setOpacity(1)
	love.graphics.pop()
end

return Logo
