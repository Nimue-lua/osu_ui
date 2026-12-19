local View = require("gui.View")
local Painter = require("gui.Painter")
local SpriteBatch = require("gui.SpriteBatch")

local PackageConfig = require("osu_ui_reborn.Config")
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

-- osu!lazer's LogoVisualisation samples a moving window of FFT bins.
local BARS = 200
local ROUNDS = 5
local INTERVAL = 0.05
local LENGTH = 600

---The spectrum ring around the logo, pulsing with the previewed music.
---@class osu_ui_reborn.views.Spectrum : gui.View
---@operator call: osu_ui_reborn.views.Spectrum
---@field config osu_ui_reborn.Config
---@field unsubscribe fun()
---@field lazer boolean
---@field elapsed number
---@field bin_offset integer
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
---@field bar_scale number Tangential scale in source pixels.
local Spectrum = View + {}

---@param media rizu.api.Media
---@param config osu_ui_reborn.Config
---@param radius number Where the bars start: the logo art's edge, so pass just under half its width.
function Spectrum:new(media, config, radius)
	View.new(self)
	self.media = media
	self.color = Resources.menu_glow
	self.radius = radius
	self.config = config
	self:setSize(radius * 2, radius * 2)
	self:setPivot(0.5, 0.5)
end

function Spectrum:load()
	self:resetMode()
	self.unsubscribe = self.config:subscribeString(PackageConfig.keys.spectrum_mode, function()
		self:resetMode()
	end)
end

function Spectrum:unload()
	self.unsubscribe()
end

function Spectrum:resetMode()
	local radius = self.radius
	self.lazer = self.config:getString(PackageConfig.keys.spectrum_mode) == "lazer"
	self.elapsed = 0
	self.bin_offset = 0
	self.values = {}
	self.angles = {}
	self.dir_x = {}
	self.dir_y = {}
	self.velocity_adjustment = 1

	self.media:setSpectrumSize(self.lazer and 512 or FFT_SIZE)
	if self.lazer then
		self.sprite = Resources.sprites.pixel
		self.sprite_batch = SpriteBatch(self.sprite, BARS * ROUNDS)
		self.sprite_batch:setColor(self.color[1], self.color[2], self.color[3], 0.1)
		self.bar_scale = 2 * radius * math.sin(math.pi / BARS)
		for i = 1, BARS do
			local angle = (i - 1) * 2 * math.pi / BARS
			self.angles[i] = angle
			self.dir_x[i] = math.cos(angle)
			self.dir_y[i] = math.sin(angle)
			self.values[i] = 0
		end
		return
	end
	local sprite = Resources.sprites["menu-vis"]
	self.sprite = sprite
	local _, sprite_height = sprite:getDimensions()
	-- gui.SpriteBatch passes scales and offsets to LÖVE raw, in source pixels.
	self.origin_y = sprite_height / 2 * sprite.pixel_ratio
	self.bar_scale = 1 / sprite.pixel_ratio
	self.sprite_batch = SpriteBatch(sprite, SAMPLE_COUNT)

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
function Spectrum:updateLazer(dt)
	self.elapsed = self.elapsed + dt
	if self.elapsed >= INTERVAL then
		self.elapsed = self.elapsed % INTERVAL
		local data = self.media:getSpectrum()
		if data then
			-- The preview API has no kiai flag, so use lazer's normal gain.
			for i = 1, BARS do
				local bin = (i - 1 + self.bin_offset) % BARS + 1
				self.values[i] = math.max(self.values[i], data[bin] * 0.5)
			end
		end
		self.bin_offset = (self.bin_offset + 5) % BARS
	end

	local batch = self.sprite_batch
	local radius = self.radius
	batch:clear()
	for i = 1, BARS do
		local value = math.max(0, self.values[i] - dt * 2.4 * (self.values[i] + 0.03))
		self.values[i] = value
		if value >= 1 / LENGTH then
			for j = 0, ROUNDS - 1 do
				local k = (i - 1 + j * BARS / ROUNDS) % BARS + 1
				batch:add(self.sprite, radius + self.dir_x[k] * radius, radius + self.dir_y[k] * radius,
					self.angles[k], value * LENGTH, self.bar_scale, 0, 0.5)
			end
		end
	end
	batch:flush()
end

---@param dt number
function Spectrum:update(dt)
	if self.lazer then
		return self:updateLazer(dt)
	end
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
