local Screen = require("gui.Screen")
local View = require("gui.View")
local Painter = require("gui.Painter")

local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local Resources = require("osu_ui_reborn.Resources")

local lg = love.graphics

-- osu!stable's global mode-change fade: fadeLevel rises by 10 a frame to a
-- black screen, holds while the next mode loads, then falls by 4 a frame.
-- Both are linear; at 60 fps that is ~167 ms out and ~417 ms in.
local FADE_OUT_TIME = 1 / 6
local FADE_IN_TIME = 25 / 60
-- The loading spinner Player shows while a Chart loads: it rotates once per
-- 1.5 s, plays a scale intro (0.5 -> 1.3 OutQuad in 200 ms, 1.3 -> 0.9 InQuad
-- in 200 ms, 0.9 -> 1 OutQuad in 100 ms), only starts fading in about a
-- second after loading begins, and fades out over 500 ms when loading ends.
local SPIN_TIME = 1.5
local SPINNER_DELAY = 1
local SPINNER_FADE_IN = 0.4
local SPINNER_FADE_OUT = 0.5
-- The sprite is 106 units in stable's 480-high space.
local SPINNER_SIZE = 106 * 768 / 480
local COLOURS = {
	{1, 192 / 255, 0, 1},
	{0, 202 / 255, 0, 1},
	{18 / 255, 124 / 255, 1, 1},
	{242 / 255, 24 / 255, 57 / 255, 1},
}

---@param age number Seconds since loading began.
---@return number scale
local function spinnerScale(age)
	if age < 0.2 then
		local t = age / 0.2
		return 0.5 + 0.8 * (1 - (1 - t) ^ 2)
	elseif age < 0.4 then
		local t = (age - 0.2) / 0.2
		return 1.3 - 0.4 * t * t
	elseif age < 0.5 then
		local t = (age - 0.4) / 0.1
		return 0.9 + 0.1 * (1 - (1 - t) ^ 2)
	end
	return 1
end

---osu!stable's fade-to-black mode transition and chart loading spinner,
---drawn above every screen. The caller: fadeToBlack, choose beginLoading or
---fadeFromBlack when black is reached, then fadeFromBlack to reveal.
---@class osu_ui_reborn.screens.TransitionOverlay : gui.Screen
---@operator call: osu_ui_reborn.screens.TransitionOverlay
---@field black osu_ui_reborn.views.Rectangle
---@field blocker osu_ui_reborn.views.MouseBlocker
---@field spinner gui.View
---@field level number 0..1, blackness of the fade
---@field phase "idle"|"out"|"loading"|"in"
---@field on_faded_out fun()?
---@field on_faded_in fun()?
---@field spinner_active boolean
---@field spinner_age number
---@field spinner_out_age number
---@field spinner_start_alpha number
---@field spinner_alpha number
---@field spinner_scale number
---@field spinner_angle number
---@field spinner_colour gui.Color
local TransitionOverlay = Screen + {}

function TransitionOverlay:new()
	Screen.new(self)
	self.level = 0
	self.phase = "idle"
	self.spinner_active = false
	self.spinner_age = 0
	self.spinner_out_age = 0
	self.spinner_start_alpha = 0
	self.spinner_alpha = 0
	self.spinner_scale = 0.5
	self.spinner_angle = 0
	self.spinner_colour = COLOURS[1]

	self.black = self.root:add(Rectangle({0, 0, 0, 1}))
	self.black:anchorFill(0, 0, 0, 0):setOpacity(0)
	self.blocker = self.root:add(MouseBlocker()):anchorFill(0, 0, 0, 0)
	self.blocker:setVisible(false)
	self.spinner = self.root:add(View())
	self.spinner:setSize(SPINNER_SIZE, SPINNER_SIZE):setAlignment(0.5, 0.5):setPivot(0.5, 0.5)
	self.spinner:setVisible(false)
	self.spinner:setDraw(function()
		local sprite = Resources.sprites.loading
		local iw, ih = sprite:getDimensions()
		local k = SPINNER_SIZE / iw
		local colour = self.spinner_colour
		Painter.setColorRgb(colour[1], colour[2], colour[3], self.spinner_alpha)
		lg.push("transform")
		lg.translate(SPINNER_SIZE / 2, SPINNER_SIZE / 2)
		lg.rotate(self.spinner_angle)
		lg.scale(self.spinner_scale, self.spinner_scale)
		sprite:draw(-iw * k / 2, -ih * k / 2, 0, k, k)
		lg.pop()
	end)
end

---Input is blocked while fading out and while loading, but passes through
---while fading back in so the entering screen is usable as soon as it shows.
---@return boolean
function TransitionOverlay:blocksInput()
	return self.phase == "out" or self.phase == "loading"
end

---@param event {name: string, [integer]: any}
---@return boolean
function TransitionOverlay:receive(event)
	return self:blocksInput()
end

---Fades to black, then calls done at full black. done chooses what happens
---next: beginLoading, or fadeFromBlack to reveal the new screen (the default
---when done does neither).
---@param done fun()?
---@return boolean started
function TransitionOverlay:fadeToBlack(done)
	if self.phase ~= "idle" then return false end
	self.phase = "out"
	self.on_faded_out = done
	return true
end

---Starts the loading spinner over whatever is on screen (no black fade).
---@return boolean started false when a transition is already running
function TransitionOverlay:beginLoading()
	if self.phase ~= "idle" then return false end
	self.phase = "loading"
	self.level = 0
	self.spinner_active = true
	self.spinner_age = 0
	self.spinner_out_age = 0
	self.spinner_start_alpha = 0
	self.spinner_alpha = 0
	self.spinner_scale = spinnerScale(0)
	self.spinner_angle = 0
	self.spinner_colour = COLOURS[love.math.random(#COLOURS)]
	return true
end

---Fades back in from black, fading the spinner out with it.
---@param done fun()?
function TransitionOverlay:fadeFromBlack(done)
	if self.phase == "in" then return end
	self.phase = "in"
	self.on_faded_in = done
	if self.spinner_active then
		self.spinner_out_age = 0
		self.spinner_start_alpha = self.spinner_alpha
	end
end

---@param dt number
function TransitionOverlay:update(dt)
	Screen.update(self, dt)

	if self.phase == "out" then
		self.level = math.min(1, self.level + dt / FADE_OUT_TIME)
		if self.level >= 1 then
			local done = self.on_faded_out
			self.on_faded_out = nil
			if done then done() end
			if self.phase == "out" then self.phase = "in" end
		end
	elseif self.phase == "loading" or self.phase == "in" then
		if self.spinner_active then
			self.spinner_age = self.spinner_age + dt
			self.spinner_angle = self.spinner_angle + dt * 2 * math.pi / SPIN_TIME
			self.spinner_scale = spinnerScale(self.spinner_age)
			if self.phase == "loading" then
				self.spinner_alpha = math.max(0, math.min(1,
					(self.spinner_age - SPINNER_DELAY) / SPINNER_FADE_IN))
			else
				self.spinner_out_age = self.spinner_out_age + dt
				self.spinner_alpha = self.spinner_start_alpha
					* math.max(0, 1 - self.spinner_out_age / SPINNER_FADE_OUT)
			end
		end
		if self.phase == "in" then
			self.level = math.max(0, self.level - dt / FADE_IN_TIME)
			-- A spinner that never faded in has nothing to fade out.
			if self.level <= 0 and (not self.spinner_active or self.spinner_start_alpha == 0
				or self.spinner_out_age >= SPINNER_FADE_OUT) then
				self.phase = "idle"
				self.spinner_active = false
				self.spinner_alpha = 0
				local done = self.on_faded_in
				self.on_faded_in = nil
				if done then done() end
			end
		end
	end

	self.black:setOpacity(self.level)
	self.blocker:setVisible(self:blocksInput())
	self.spinner:setVisible(self.spinner_active and self.spinner_alpha > 0)
end

return TransitionOverlay
