local View = require("gui.View")

local BackButton = require("osu_ui_reborn.views.BackButton")
local Label = require("osu_ui_reborn.views.Label")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local OptionCheckbox = require("osu_ui_reborn.views.settings.OptionCheckbox")
local OptionSlider = require("osu_ui_reborn.views.settings.OptionSlider")
local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 460
local HEIGHT = 300
local CONTENT_X = 36
local CONTENT_Y = 72
local ROW_HEIGHT = 37

---The mods panel: play toggles and the rate, backed by `api.play`. Opened from
---song select's Mods button and hosted by the overlay screen like the settings panel.
---@class osu_ui_reborn.views.ModsOverlay : gui.View
---@operator call: osu_ui_reborn.views.ModsOverlay
---@field play rizu.api.Play
---@field open boolean
---@field on_close_requested fun()? Set by the host overlay; closing goes through it so focus and capture are restored.
---@field checkboxes {[string]: osu_ui_reborn.views.settings.OptionCheckbox}
---@field rate_slider osu_ui_reborn.views.settings.OptionSlider
local ModsOverlay = View + {}

---@param play rizu.api.Play
function ModsOverlay:new(play)
	View.new(self)
	self.play = play
	self.open = false
	self.handles_mouse_input = true
	self.handles_keyboard_input = true
	self.keyboard_input_fallback = true
	self:setSize(WIDTH, HEIGHT):setAlignment(0.5, 0.5):setEnabled(false):setVisible(false)

	self:add(Rectangle({0, 0, 0, 0.85})):anchorFill(0, 0, 0, 0)
	local title = self:add(Label(Resources.getFont(28, "light"), "Mods", {1, 1, 1, 1}, "center"))
	title:setWidth(WIDTH):setPosition(0, 18)

	local content = self:add(View()):setPosition(CONTENT_X, CONTENT_Y)
	self.checkboxes = {}
	local function toggle(name, label, y)
		local element = {
			type = "checkbox", label = label, value = play:getToggle(name),
			get = function() return play:getToggle(name) end,
			set = function(value) play:setToggle(name, value) end,
		}
		local view = content:add(OptionCheckbox(element, WIDTH - CONTENT_X * 2)):setPosition(0, y)
		self.checkboxes[name] = view
		return view
	end
	toggle("constant_scroll", "Constant scroll", 0)
	toggle("taps_only", "Taps only", ROW_HEIGHT)

	local rate_value, rate_min, rate_max, rate_step = play:getRateValue()
	local rate_element = {
		type = "slider", label = "Rate:", min = rate_min, max = rate_max, step = rate_step,
		format = function() return ("%gx"):format(play:getRate()) end,
		get = function() return (play:getRateValue()) end,
		set = function(value) play:setRateValue(value) end,
		value = rate_value,
	}
	self.rate_slider = content:add(OptionSlider(rate_element, WIDTH - CONTENT_X * 2)):setPosition(0, ROW_HEIGHT * 2)

	self:add(BackButton(Resources.getFont(20), function() self:requestClose() end)):setAlignment(0, 1)
end

---Re-reads the bound values, which may have changed while the panel was closed.
---@private
function ModsOverlay:refreshBound()
	for name, view in pairs(self.checkboxes) do
		view.element.value = self.play:getToggle(name)
	end
	self.rate_slider.element.value = (self.play:getRateValue())
end

function ModsOverlay:show()
	self:refreshBound()
	self.open = true
	self:setEnabled(true)
	self:setVisible(true)
end

function ModsOverlay:hide()
	self.open = false
	self:setEnabled(false)
	self:setVisible(false)
end

---Asks the host overlay to close this panel (which restores focus and text input).
function ModsOverlay:requestClose()
	if self.on_close_requested then
		self.on_close_requested()
	else
		self:hide()
	end
end

function ModsOverlay:onMouseDown()
	return true
end

---@param e gui.KeyDownEvent
function ModsOverlay:onKeyDown(e)
	if not self.open then return end
	if e.key == "escape" then
		self:requestClose()
		return true
	elseif (e.key == "left" or e.key == "right") and self.rate_slider.mouse_over then
		self.rate_slider:nudge(e.key == "left" and -1 or 1)
		return true
	end
end

return ModsOverlay
