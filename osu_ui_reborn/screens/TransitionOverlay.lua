local Screen = require("gui.Screen")
local View = require("gui.View")
local Painter = require("gui.Painter")

local InputsOverlay = require("osu_ui_reborn.views.InputsOverlay")
local Localization = require("osu_ui_reborn.Localization")
local Label = require("osu_ui_reborn.views.Label")
local ModsOverlay = require("osu_ui_reborn.views.ModsOverlay")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local Rectangle = require("osu_ui_reborn.views.Rectangle")
local Resources = require("osu_ui_reborn.Resources")
local SettingsOverlay = require("osu_ui_reborn.views.SettingsOverlay")
local VolumeOverlay = require("osu_ui_reborn.views.VolumeOverlay")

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
---@field panel_root gui.View Hosts the shared panels, below the fade, blocker and spinner.
---@field modal_blocker osu_ui_reborn.views.MouseBlocker Blocks the screen behind the active modal only.
---@field modal_dim osu_ui_reborn.views.Rectangle Fullscreen dim behind the active modal.
---@field modal_description osu_ui_reborn.views.Label The active modal's description, at the top-left of the screen like the legacy modal title.
---@field active_modal gui.View?
---@field settings_panel osu_ui_reborn.views.SettingsOverlay? A non-modal overlay: no blocker or focus scope, so the exposed screen stays interactive.
---@field mods_panel osu_ui_reborn.views.ModsOverlay?
---@field inputs_panel osu_ui_reborn.views.InputsOverlay?
---@field notification_toast osu_ui_reborn.views.Label
---@field notification_age number?
---@field volume_overlay osu_ui_reborn.views.VolumeOverlay?
---@field private modal_scoped boolean
---@field private ui osu_ui_reborn.UserInterface?
---@field private unsubscribe_notification fun()?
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

---@param api rizu.api.GameApi?
---@param config osu_ui_reborn.Config?
---@param ui osu_ui_reborn.UserInterface?
function TransitionOverlay:new(api, config, ui)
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
	self.modal_scoped = false
	self.ui = ui

	-- The one shared panel host. Panels are added to panel_root (below the
	-- fade, blocker and spinner) and only one is open at a time. The mods panel
	-- is a modal (blocker + focus scope below); the settings panel is a
	-- side overlay covering ~40% of the width, so it takes neither: input
	-- outside its rect reaches the screen behind it.
	self.panel_root = self.root:add(View()):anchorFill(0, 0, 0, 0)
	self.modal_blocker = self.panel_root:add(MouseBlocker()):anchorFill(0, 0, 0, 0)
	self.modal_blocker:setVisible(false)
	-- The legacy modal dim: fullscreen, behind the modal's own controls.
	self.modal_dim = self.panel_root:add(Rectangle({0, 0, 0, 0.784})):anchorFill(0, 0, 0, 0)
	self.modal_dim:setVisible(false)
	if api then
		local localization = (ui and ui.localization) or Localization()
		self.settings_panel = self.panel_root:add(SettingsOverlay(api, config, function()
			self:showInputs()
		end, localization)):setVisible(false)
		self.mods_panel = self.panel_root:add(ModsOverlay(api.play, localization)):setVisible(false)
		self.inputs_panel = self.panel_root:add(InputsOverlay(api.input, localization)):setVisible(false)
		self.settings_panel.on_close_requested = function() self:hideSettings() end
		self.mods_panel.on_close_requested = function() self:hideModal() end
		self.inputs_panel.on_close_requested = function() self:hideModal() end
	end
	-- Above the panels, as the legacy modal title sits above its container.
	local description_font = Resources.getFont(33, "light")
	self.modal_description = self.panel_root:add(Label(description_font, "", {1, 1, 1, 1}, "left"))
	self.modal_description:setPosition(9, 2):setVisible(false)

	-- Passive toasts for posted notifications, errors included. Never takes
	-- focus or input.
	self.notification_toast = self.root:add(Label(Resources.getFont(18), "", {1, 1, 1, 1}, "right"):setShadow(true))
	self.notification_toast:setAlignment(1, 0):addPosition(-16, 16):setVisible(false)
	if api and api.notifications then
		self.unsubscribe_notification = api.notifications:on("posted", function(notification)
			self:showNotification(notification)
		end)
	end

	-- The volume dials sit over the modals but under the fade and spinner, as in stable
	-- where GameBase.Volume draws above the options panel and dialogs.
	if api and api.settings then
		self.volume_overlay = self.root:add(VolumeOverlay(api.settings))
	end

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

---Shows a true modal (the mods panel): full-screen blocker and a focus
---scope, so the screen behind it takes no input. The settings overlay is
---not a modal; see showSettings.
---@param view gui.View
---@return boolean shown
function TransitionOverlay:showModal(view)
	if self.active_modal == view then return false end
	self:hideSettings()
	if self.active_modal then self:hideModal() end
	self.active_modal = view
	view:setVisible(true)
	if view.show then view:show() end
	self.modal_blocker:setVisible(true)
	self.modal_dim:clearTransforms():setVisible(true):setOpacity(0):fadeIn(0.5, "OutQuad")
	local description = (view --[[@as any]]).description_text
	if description then
		local font = self.modal_description.font
		local width = self.panel_root.width - 18
		local lines = #font:getWrap(description, width)
		self.modal_description:setText(description)
			:setSize(width, lines * font:getHeight())
			:clearTransforms():setVisible(true):setOpacity(0):fadeIn(0.5, "OutQuad")
	else
		self.modal_description:setVisible(false)
	end
	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)
	local inputs = self.inputs
	if inputs and view.flat_index then
		inputs:pushFocusScope(view)
		self.modal_scoped = true
		if view.handles_keyboard_input then
			inputs:setKeyboardFocus(view, {control = false, shift = false, alt = false, super = false})
		end
	end
	return true
end

---@return boolean hidden
function TransitionOverlay:hideModal()
	local view = self.active_modal
	if not view then return false end
	self.active_modal = nil
	if view.hide then view:hide() end
	self.modal_blocker:setVisible(false)
	self.modal_dim:transformTo("opacity", 0, 0.2, "OutQuad", function()
		if not self.active_modal then
			self.modal_dim:setVisible(false)
		end
	end)
	if self.modal_description.visible then
		self.modal_description:transformTo("opacity", 0, 0.2, "OutQuad", function()
			if not self.active_modal then
				self.modal_description:setVisible(false)
			end
		end)
	end
	local inputs = self.inputs
	if inputs then
		if self.modal_scoped then
			local scopes = inputs.focus_scopes
			if scopes[#scopes] and scopes[#scopes].root == view then
				if inputs.keyboard_focus == view then
					inputs:setKeyboardFocus(nil, {control = false, shift = false, alt = false, super = false})
				end
				inputs:popFocusScope(view)
			end
			self.modal_scoped = false
		end
		-- Menu screens keep text input on (search/settings); gameplay turns
		-- it off again when it enters.
		love.keyboard.setTextInput(true)
	end
	return true
end

---@param view gui.View
---@return boolean toggled
function TransitionOverlay:toggleModal(view)
	if self.active_modal == view then
		return self:hideModal()
	end
	return self:showModal(view)
end

---@return boolean hidden
function TransitionOverlay:hideSettings()
	local panel = self.settings_panel
	if not panel or not panel.open then return false end
	panel:hide()
	local inputs = self.inputs
	if inputs and inputs.keyboard_focus == panel then
		inputs:setKeyboardFocus(nil, {control = false, shift = false, alt = false, super = false})
	end
	return true
end

---Closes whichever panel is open (modal or settings overlay), for navigation and unload.
---@return boolean hidden
function TransitionOverlay:hidePanels()
	local hidden = self:hideModal()
	if self:hideSettings() then hidden = true end
	return hidden
end

---Shows the settings overlay. Unlike a modal it installs no blocker and no
---focus scope, so pointer and keys outside its rect still reach the screen
---behind it; it only takes keyboard focus so Escape, Backspace and typing
---go to its search first, and keys it does not handle fall through.
---@return boolean
function TransitionOverlay:showSettings()
	local panel = self.settings_panel
	if not panel or panel.open then return false end
	-- The options panel does not open over a play.
	local ui = self.ui
	if ui and ui.gameplay and ui.screen_manager.input_screen == ui.gameplay then
		return false
	end
	self:hideModal()
	panel:setVisible(true)
	panel:show()
	love.keyboard.setTextInput(true)
	love.keyboard.setKeyRepeat(true)
	local inputs = self.inputs
	if inputs and panel.flat_index then
		inputs:setKeyboardFocus(panel, {control = false, shift = false, alt = false, super = false})
	end
	return true
end

---@return boolean
function TransitionOverlay:toggleSettings()
	if not self.settings_panel then return false end
	if self.settings_panel.open then
		return self:hideSettings()
	end
	return self:showSettings()
end

---@return boolean
function TransitionOverlay:showMods()
	if not self.mods_panel then return false end
	return self:showModal(self.mods_panel)
end

---@return boolean
function TransitionOverlay:showInputs()
	if not self.inputs_panel then return false end
	return self:showModal(self.inputs_panel)
end

---@param notification rizu.api.Notification
function TransitionOverlay:showNotification(notification)
	local text = notification.text and (notification.title .. ": " .. notification.text) or notification.title
	local color = {1, 1, 1, 1}
	if notification.kind == "error" then
		color = {1, 0.6, 0.55, 1}
	elseif notification.kind == "success" then
		color = {0.6, 1, 0.7, 1}
	end
	self.notification_toast:setText(text):setColor(color):setOpacity(1):setVisible(true)
	self.notification_age = 0
end

function TransitionOverlay:unload()
	self:hidePanels()
	if self.unsubscribe_notification then
		self.unsubscribe_notification()
		self.unsubscribe_notification = nil
	end
	Screen.unload(self)
end

---@param event {name: string, [integer]: any}
---@param modifiers gui.ModifierKeys?
---@return boolean
function TransitionOverlay:receive(event, modifiers)
	-- Alt+wheel adjusts the active volume everywhere, fading screens included, and the
	-- event is swallowed so the screen below does not scroll with it: stable's
	-- AltOverrides wheel bindings, and the default UI's alt+wheel bindings.
	if event.name == "wheelmoved" and modifiers and modifiers.alt and event[2] and event[2] ~= 0
		and self.volume_overlay then
		self.volume_overlay:adjustActive(event[2] > 0 and 1 or -1)
		return true
	end
	if self:blocksInput() then
		return true
	end
	if event.name == "keypressed" and event[1] == "o" and not event[3]
		and modifiers and modifiers.control then
		self:toggleSettings()
		return true
	end
	-- Not handled: the event still dispatches to the panel's views. A true
	-- modal's screen below guards on active_modal; the settings overlay
	-- only takes the keys it handles and lets the rest fall through.
	return false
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

	if self.notification_age then
		self.notification_age = self.notification_age + dt
		local age = self.notification_age
		self.notification_toast:setOpacity(math.max(0, math.min(1, 4 - age)))
		if age >= 4 then
			self.notification_toast:setVisible(false)
			self.notification_age = nil
		end
	end
end

return TransitionOverlay
