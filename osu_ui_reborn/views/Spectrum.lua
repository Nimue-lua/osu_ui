local View = require("gui.View")
local Painter = require("gui.Painter")
local SpriteBatch = require("gui.SpriteBatch")

local Resources = require("osu_ui_reborn.Resources")

-- osu!stable's menu visualisation (MenuVisualisation.cs): one menu-vis sprite
-- per FFT bin, spiralling eight times around the logo and stretched radially
-- by the bin's magnitude. Sizes are for a 2048 FFT: `Media:getSpectrum`
-- returns bins 1..1023.
local FFT_SIZE = 2048
local SAMPLE_COUNT = 1023
local OVERSHOOT = 8
local DECAY = 0.95
local DECAY_CUTOFF = 0.01
local MAX_VELOCITY = 4
local MAX_ALPHA = 0.4
local CUTOFF = 0.1
local FRAME_TIME = 1 / 60

---The spectrum ring around the logo, pulsing with the previewed music.
---@class osu_ui_reborn.views.Spectrum : gui.View
---@operator call: osu_ui_reborn.views.Spectrum
---@field media rizu.api.Media
---@field color number[] MenuGlow colour from the skin.
---@field radius number Distance from the centre where the bars start, in local units.
---@field sprite gui.AtlasImage
---@field sprite_batch gui.SpriteBatch
---@field values number[] Per-bin bar lengths, decaying.
---@field angles number[]
---@field dir_x number[]
---@field dir_y number[]
---@field velocity_adjustment number
---@field origin_y number SpriteBatch origin offset in source pixels.
---@field bar_scale number 1 / sprite pixel ratio: batch scales are in source pixels.
local Spectrum = View + {}

---@param media rizu.api.Media
---@param radius number Where the bars start: the logo art's edge, so pass just under half its width.
function Spectrum:new(media, radius)
	View.new(self)
	self.media = media
	self.color = Resources.menu_glow
	self.radius = radius
	self.values = {}
	self.angles = {}
	self.dir_x = {}
	self.dir_y = {}
	self.velocity_adjustment = 1

	media:setSpectrumSize(FFT_SIZE)
	local sprite = Resources.sprites["menu-vis"]
	self.sprite = sprite
	local _, sprite_height = sprite:getDimensions()
	-- gui.SpriteBatch passes scales and offsets to LÖVE raw, in source pixels.
	self.origin_y = sprite_height / 2 * sprite.pixel_ratio
	self.bar_scale = 1 / sprite.pixel_ratio
	self.sprite_batch = SpriteBatch(sprite, SAMPLE_COUNT)

	local size = radius * 2
	self:setSize(size, size)
	self:setPivot(0.5, 0.5)
	for i = 0, SAMPLE_COUNT - 1 do
		local angle = (math.pi * 2) * (0.4 + (i / SAMPLE_COUNT) * OVERSHOOT)
		self.angles[i + 1] = angle
		self.dir_x[i + 1] = math.cos(angle)
		self.dir_y[i + 1] = math.sin(angle)
		self.values[i + 1] = 0
		self.sprite_batch:add(sprite,
			self.radius + self.dir_x[i + 1] * radius,
			self.radius + self.dir_y[i + 1] * radius,
			angle, 0, self.bar_scale, 0, self.origin_y)
	end
	self.sprite_batch:flush()
end

---@param dt number
function Spectrum:update(dt)
	local data = self.media:getSpectrum()
	local frame_ratio = dt / FRAME_TIME
	self.velocity_adjustment = self.velocity_adjustment * 0.97 + 0.03
		* math.max(0, 1 - math.max(0, frame_ratio ^ 4 - 1))
	local decay_factor = DECAY ^ frame_ratio
	local batch = self.sprite_batch
	local center = self.radius

	for i = 1, SAMPLE_COUNT do
		local value = self.values[i]
		-- Stable fades the alpha from the previous frame's length.
		local alpha = MAX_ALPHA * math.max(0, math.min(1, (value - CUTOFF) / (CUTOFF * 2)))
		local new_value = (data and data[i] or 0) * self.velocity_adjustment * MAX_VELOCITY
		if new_value <= value then
			new_value = value * decay_factor
		end
		if new_value < DECAY_CUTOFF then
			new_value = 0
		end
		self.values[i] = new_value

		batch:setColor(self.color[1], self.color[2], self.color[3], alpha)
		batch:set(self.sprite, i,
			center + self.dir_x[i] * self.radius,
			center + self.dir_y[i] * self.radius,
			self.angles[i], new_value * self.bar_scale, self.bar_scale, 0, self.origin_y)
	end
	self.sprite_batch:flush()
end

function Spectrum:draw()
	Painter.setColorRgb(1, 1, 1)
	love.graphics.setBlendMode("add")
	self.sprite_batch:draw()
	love.graphics.setBlendMode("alpha")
end

return Spectrum
