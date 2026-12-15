local decibel = require("decibel")
local View = require("gui.View")
local Painter = require("gui.Painter")

local Label = require("osu_ui_reborn.views.Label")
local Resources = require("osu_ui_reborn.Resources")
local Settings = require("rizu.config.Settings")

local lg = love.graphics

-- osu!stable's VolumeControlSet (GameModes/Play/Components/VolumeControl{,Set}.cs): three
-- dials at the bottom-right over a gradient, master large and effect/music small. Only two
-- things show them: Alt+wheel, and a volume changed in the settings. They hide after 1 s,
-- and while hidden the dials take no mouse input at all; while showing, hovering a dial
-- makes it the active one, the wheel over it adjusts it, and it can be dragged.
--
-- Stable converts coordinates two ways at once (WindowManager.cs): positions scale by
-- Height/480, but sprite sizes scale by Height/SpriteRes with SpriteRes = 768, and fonts
-- rasterise at Height/768. In this package's 768-high space that means positions convert
-- by x1.6 while texture sizes, the ring and font sizes carry over unchanged -- so the
-- master disc (120 across, centred 91 from the corner) sits fully inside the screen.
local SPACE = 768 / 480
local HIDE_DELAY = 1
local LINEAR_STEP = 0.05
local DECIBEL_STEP = 1
local MIN_DECIBELS = -60
-- Inactive dials are dimmed to white at alpha 80 and scaled to 0.95, as in stable.
local INACTIVE_TINT = 80 / 255
local INACTIVE_SCALE = 0.95
-- Texture sizes in this space: the circle sprite is 120 across, the max sprite around it 139.
local DIAMETER = 120
local MAX_DIAMETER = 139
-- CircularProgressBar: radius 50, line width 8; the ring is drawn at its mid-radius 46.
local RING_RADIUS = 46
local RING_WIDTH = 8
local GLOW_WIDTH = 10
local GRADIENT_WIDTH = 277
local GRADIENT_HEIGHT = 279

---@class osu_ui_reborn.views.VolumeOverlay.DialDefinition
---@field name string
---@field key string
---@field x number Centre from the bottom-right corner, stable space.
---@field y number
---@field scale number
---@field text_dx number Label right edge from the centre, stable space.
---@field text_dy number

---@type {[string]: string}
local KEYS = {
	master = Settings.keys.audio.volume_master,
	music = Settings.keys.audio.volume_music,
	effect = Settings.keys.audio.volume_keysounds,
}

---@type {[string]: osu_ui_reborn.views.VolumeOverlay.DialDefinition}
local DEFINITIONS = {
	effect = {name = "effect", key = KEYS.effect, x = 115, y = 75, scale = 0.5, text_dx = 18, text_dy = 0},
	master = {name = "master", key = KEYS.master, x = 57, y = 57, scale = 1, text_dx = 31, text_dy = -20},
	music = {name = "music", key = KEYS.music, x = 87.5, y = 110, scale = 0.5, text_dx = 18, text_dy = 0},
}

-- Stable draws master first, then effect and music over it where they overlap.
local DRAW_ORDER = {"master", "effect", "music"}

---@param value number 0..1
---@param direction integer -1 or 1
---@param logarithmic boolean
---@return number
local function steppedValue(value, direction, logarithmic)
	if logarithmic then
		if value == 0 and direction < 0 then return 0 end
		local decibels = math.max(MIN_DECIBELS, decibel.f_to_lf(value))
		local adjusted = math.max(MIN_DECIBELS, math.min(0, decibels + direction * DECIBEL_STEP))
		return decibel.lf_to_f(adjusted)
	end
	return math.max(0, math.min(1, value + direction * LINEAR_STEP))
end

---@class osu_ui_reborn.views.VolumeOverlay.Dial : gui.View
---@operator call: osu_ui_reborn.views.VolumeOverlay.Dial
---@field overlay osu_ui_reborn.views.VolumeOverlay
---@field dial_name string
---@field key string
---@field control_scale number
---@field value number
---@field active boolean
---@field scale_adjust number
---@field tint number 1 active, INACTIVE_TINT inactive; eased over 100 ms.
---@field tint_target number
---@field progress number Ring sweep, chasing value like stable's progress bar.
---@field bg gui.View
---@field bg_max gui.View
---@field ring gui.View
---@field percent osu_ui_reborn.views.Label
---@field label osu_ui_reborn.views.Label Set by the overlay, which parents it outside the scaled dial.
---@field drag_last_y number?
local Dial = View + {}

---@param overlay osu_ui_reborn.views.VolumeOverlay
---@param definition osu_ui_reborn.views.VolumeOverlay.DialDefinition
---@param value number
---@param active boolean
function Dial:new(overlay, definition, value, active)
	View.new(self)
	self.overlay = overlay
	self.dial_name = definition.name
	self.key = definition.key
	self.control_scale = definition.scale
	self.value = value
	self.active = active
	self.scale_adjust = active and 1 or INACTIVE_SCALE
	self.tint = self.scale_adjust == 1 and 1 or INACTIVE_TINT
	self.tint_target = self.tint
	self.progress = 0
	self.handles_mouse_input = true
	-- Inert until shown: a hidden dial must not hover, block clicks or start a drag.
	self:setEnabled(false)
	self.drag_axis = "vertical"
	self:setSize(DIAMETER, DIAMETER):setPivot(0.5, 0.5):setAlignment(1, 1)
	self:addPosition(DIAMETER / 2 - definition.x * SPACE, DIAMETER / 2 - definition.y * SPACE)
	local hidden_scale = 0.6 * self.scale_adjust * self.control_scale
	self:setScale(hidden_scale, hidden_scale)

	self.bg = self:add(View()):setSize(DIAMETER, DIAMETER):setOpacity(0)
	self.bg:setDraw(function()
		Painter.setColorRgb(1, 1, 1, self.tint)
		local sprite = Resources.sprites["volume-circle-bg"]
		sprite:draw(0, 0, 0, DIAMETER / sprite:getWidth(), DIAMETER / sprite:getHeight())
	end)
	self.bg_max = self:add(View()):setSize(MAX_DIAMETER, MAX_DIAMETER)
		:setPosition((DIAMETER - MAX_DIAMETER) / 2, (DIAMETER - MAX_DIAMETER) / 2):setOpacity(0)
	self.bg_max:setDraw(function()
		Painter.setColorRgb(1, 1, 1)
		local sprite = Resources.sprites["volume-circle-bg-max"]
		sprite:draw(0, 0, 0, MAX_DIAMETER / sprite:getWidth(), MAX_DIAMETER / sprite:getHeight())
	end)
	self.ring = self:add(View()):setSize(DIAMETER, DIAMETER)
	self.ring:setDraw(function() self:drawRing() end)
	-- Font size 14 as in stable (fonts rasterise at Height/768, so it carries over), halved
	-- again by the dial's own scale on the small dials, as there.
	self.percent = self:add(Label(Resources.getFont(14), "", {1, 1, 1, 1}, "center"))
		:setAlignment(0.5, 0.5):setOpacity(0)
end

---The ring: dark track, white sweep from the top, and stable's additive glow around the sweep.
---Its alpha is the background's alpha to the 8th power, as in stable's Draw.
function Dial:drawRing()
	local alpha = self.bg.opacity ^ 8
	if alpha <= 0 then return end
	local centre = DIAMETER / 2
	local start = -math.pi / 2
	local previous_width = lg.getLineWidth()
	-- The shader's glow falls off smoothly from the ring; stacked arcs fake that falloff.
	lg.setBlendMode("add")
	for pass = 1, 5 do
		local fraction = (6 - pass) / 5
		Painter.setColorRgb(17 / 255, 136 / 255, 170 / 255, alpha * 0.08 * fraction)
		lg.setLineWidth(RING_WIDTH + GLOW_WIDTH * 2 * fraction)
		lg.arc("line", "open", centre, centre, RING_RADIUS, start, start + 2 * math.pi * self.progress, 64)
	end
	lg.setBlendMode("alpha")
	Painter.setColorRgb(54 / 255, 72 / 255, 78 / 255, alpha)
	lg.setLineWidth(RING_WIDTH)
	lg.arc("line", "open", centre, centre, RING_RADIUS, start, start + 2 * math.pi, 64)
	if self.progress > 0 then
		Painter.setColorRgb(1, 1, 1, alpha)
		lg.arc("line", "open", centre, centre, RING_RADIUS, start, start + 2 * math.pi * self.progress, 64)
	end
	lg.setLineWidth(previous_width)
end

---@param active boolean
function Dial:setActive(active)
	if self.active == active then return end
	self.active = active
	self.scale_adjust = active and 1 or INACTIVE_SCALE
	self.tint_target = active and 1 or INACTIVE_TINT
	if self.overlay.shown then
		local scale = self.scale_adjust * self.control_scale
		self:scaleTo(scale, scale, 0.6, "OutElastic")
	end
end

function Dial:show()
	self.bg:fadeIn(0.08)
	self.bg_max:fadeTo(self.value >= 1 and 1 or 0, 0.08)
	self.percent:fadeIn(0.15)
	self.label:fadeIn(0.25)
	local scale = self.scale_adjust * self.control_scale
	self:scaleTo(scale, scale, 0.6, "OutElastic")
	self.progress = 0
end

function Dial:hide()
	self.bg:fadeOut(0.2)
	self.bg_max:fadeOut(0.2)
	self.percent:fadeOut(0.05)
	self.label:fadeOut(0.25)
	local scale = 0.6 * self.scale_adjust * self.control_scale
	self:scaleTo(scale, scale, 1, "OutCubic")
	self.progress = 0
end

---The max halo shows only at full volume, fading over 150 ms as the value reaches or leaves it.
function Dial:syncMax()
	if self.overlay.shown then
		self.bg_max:fadeTo(self.value >= 1 and 1 or 0, 0.15)
	end
end

---@param dt number
function Dial:update(dt)
	local difference = self.tint_target - self.tint
	local step = dt / 0.1
	if difference > step then
		self.tint = self.tint + step
	elseif difference < -step then
		self.tint = self.tint - step
	else
		self.tint = self.tint_target
	end

	if self.overlay.shown and self.bg.opacity > 0.98 then
		-- Stable lerps the ring to the value by 0.99 per millisecond of frame time.
		local diff = self.progress - self.value
		if math.abs(diff) < 0.0001 then
			self.progress = self.value
		else
			self.progress = math.max(0, math.min(1,
				self.value + diff * 0.99 ^ (dt * 1000)))
		end
		self.percent:setText(("%d%%"):format(math.floor(self.progress * 100 + 0.5)))
	elseif not self.overlay.shown and self.percent.opacity == 0 then
		self.percent:setText("")
	end
end

function Dial:onHover()
	if self.overlay.shown then
		self.overlay:setActiveDial(self)
	end
end

---@param e gui.ScrollEvent
---@return boolean?
function Dial:onScroll(e)
	if not self.overlay.shown then return end
	self.overlay:setActiveDial(self)
	if e.direction_y > 0 then
		self.overlay:adjustActive(1)
	elseif e.direction_y < 0 then
		self.overlay:adjustActive(-1)
	end
	return true
end

---@param e gui.MouseDownEvent
---@return boolean?
function Dial:onMouseDown(e)
	if e.button == 1 and self.overlay.shown then return true end
end

---@param e gui.MouseClickEvent
---@return boolean?
function Dial:onMouseClick(e)
	if e.button == 1 and self.overlay.shown then return true end
end

---@param e gui.DragStartEvent
---@return boolean?
function Dial:onDragStart(e)
	if e.button ~= 1 or not self.overlay.shown then return end
	self.overlay:setActiveDial(self)
	self.drag_last_y = e.y
	return true
end

---@param e gui.DragEvent
---@return boolean?
function Dial:onDrag(e)
	if e.button ~= 1 or not self.drag_last_y or not self.overlay.shown then return end
	self.overlay:showControls()
	local ui_scale = (self.screen and self.screen.ui_scale) or Resources.ui_scale
	-- Screen pixels to stable's: undo the UI scale, then convert 768-space to 480-space.
	local stable_dy = (self.drag_last_y - e.y) / (ui_scale * SPACE)
	if math.abs(stable_dy) < 1 then return true end
	local steps = math.floor(stable_dy + 0.5)
	if steps ~= 0 then
		self.overlay:adjustDial(self, steps / 100)
		self.drag_last_y = e.y
	end
	return true
end

function Dial:onDragEnd()
	self.drag_last_y = nil
end

---@class osu_ui_reborn.views.VolumeOverlay : gui.View
---@operator call: osu_ui_reborn.views.VolumeOverlay
---@field settings rizu.config.Config
---@field dials {[string]: osu_ui_reborn.views.VolumeOverlay.Dial}
---@field active_dial osu_ui_reborn.views.VolumeOverlay.Dial
---@field shown boolean
---@field visible_age number Seconds since the dials were last shown or renewed.
---@field gradient gui.View
---@field private unsubscribes fun()?
---@field private input_enabled boolean
local VolumeOverlay = View + {}

---@param settings rizu.config.Config
function VolumeOverlay:new(settings)
	View.new(self)
	self.settings = settings
	self.shown = false
	self.visible_age = 0
	self.input_enabled = false
	self.unsubscribes = {}

	self:anchorFill(0, 0, 0, 0)
	self.gradient = self:add(View()):setSize(GRADIENT_WIDTH, GRADIENT_HEIGHT):setAlignment(1, 1):setOpacity(0)
	self.gradient:setDraw(function()
		Painter.setColorRgb(1, 1, 1)
		local sprite = Resources.sprites["volume-background-gradient"]
		sprite:draw(0, 0, 0, GRADIENT_WIDTH / sprite:getWidth(), GRADIENT_HEIGHT / sprite:getHeight())
	end)

	-- Font size 12 as in stable. The label is a sibling of its dial, so the dial's scale
	-- does not shrink it, as in stable where the text manager never scales.
	local label_font = Resources.getFont(12)
	self.dials = {}
	for _, name in ipairs(DRAW_ORDER) do
		local definition = DEFINITIONS[name]
		local dial = self:add(Dial(self, definition, settings:getNumber(definition.key), name == "master"))
		dial.label = self:add(Label(label_font, name, {1, 1, 1, 1}, "right"))
		dial.label:setAlignment(1, 1)
			:addPosition(-(definition.x + definition.text_dx) * SPACE,
				-(definition.y + definition.text_dy) * SPACE + label_font:getHeight() / 2)
			:setOpacity(0)
		self.dials[name] = dial
		self.unsubscribes[#self.unsubscribes + 1] = settings:subscribeNumber(definition.key, function(value)
			dial.value = value
			self:showControls()
			dial:syncMax()
		end)
	end
	self.active_dial = self.dials.master
end

function VolumeOverlay:unload()
	for _, unsubscribe in ipairs(self.unsubscribes) do
		unsubscribe()
	end
	self.unsubscribes = {}
end

---Shows all three dials, or renews their hide timer when they are already showing.
function VolumeOverlay:showControls()
	self.visible_age = 0
	if self.shown then return end
	self.shown = true
	for _, dial in pairs(self.dials) do
		dial:show()
	end
end

---@private
function VolumeOverlay:hideControls()
	self.shown = false
	for _, dial in pairs(self.dials) do
		dial:hide()
	end
end

---@param dial osu_ui_reborn.views.VolumeOverlay.Dial
function VolumeOverlay:setActiveDial(dial)
	if self.active_dial ~= dial then
		self.active_dial:setActive(false)
		self.active_dial = dial
		dial:setActive(true)
	end
	self:showControls()
end

---@param direction integer -1 or 1
function VolumeOverlay:adjustActive(direction)
	self:showControls()
	local dial = self.active_dial
	local logarithmic = self.settings:getChoice(Settings.keys.audio.volume_type) == "logarithmic"
	self.settings:setNumber(dial.key, steppedValue(dial.value, direction, logarithmic))
end

---@param dial osu_ui_reborn.views.VolumeOverlay.Dial
---@param delta number Fraction of full volume.
function VolumeOverlay:adjustDial(dial, delta)
	self:setActiveDial(dial)
	self.settings:setNumber(dial.key, math.max(0, math.min(1, dial.value + delta)))
end

---@param dt number
function VolumeOverlay:update(dt)
	if self.shown then
		self.visible_age = self.visible_age + dt
		if self.visible_age >= HIDE_DELAY then
			self:hideControls()
		end
	end
	self.gradient:setOpacity(self.dials.master.bg.opacity)

	-- Dials take mouse input only while showing (see the header): while hidden they are
	-- disabled, so they neither react to hovers nor block the corner beneath them.
	local enabled = self.shown
	if enabled ~= self.input_enabled then
		self.input_enabled = enabled
		for _, dial in pairs(self.dials) do
			dial:setEnabled(enabled)
			if not enabled then dial.mouse_over = false end
		end
	end
end

VolumeOverlay.steppedValue = steppedValue
VolumeOverlay.HIDE_DELAY = HIDE_DELAY

return VolumeOverlay
