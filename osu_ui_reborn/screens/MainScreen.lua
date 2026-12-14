local Screen = require("gui.Screen")

local ButtonContainer = require("osu_ui_reborn.views.ButtonContainer")
local Copyright = require("osu_ui_reborn.views.Copyright")
local CoverImage = require("osu_ui_reborn.views.CoverImage")
local Logo = require("osu_ui_reborn.views.Logo")
local MenuBars = require("osu_ui_reborn.views.MenuBars")
local SettingsOverlay = require("osu_ui_reborn.views.SettingsOverlay")
local Spectrum = require("osu_ui_reborn.views.Spectrum")
local Resources = require("osu_ui_reborn.Resources")

---@class osu_ui_reborn.screens.MainScreen : gui.Screen
---@operator call: osu_ui_reborn.screens.MainScreen
---@field ui osu_ui_reborn.UserInterface
---@field logo osu_ui_reborn.views.Logo
---@field buttons osu_ui_reborn.views.ButtonContainer
---@field menu "closed"|"first"|"second"
---@field settings_overlay osu_ui_reborn.views.SettingsOverlay
local MainScreen = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function MainScreen:new(ui)
	Screen.new(self)
	self.ui = ui

	self.root:add(CoverImage(Resources.images.background)):anchorFill(0, 0, 0, 0)
	self.root:add(MenuBars()):anchorFill(0, 0, 0, 0)

	self.menu = "closed"
	self.buttons = self.root:add(ButtonContainer({
		freeplay = function() self:openSongSelect() end,
		multiplayer = function() end,
		edit = function() end,
		options = function() self.settings_overlay:show() end,
		exit = function() love.event.quit() end,
		menu_changed = function(menu) self.menu = menu end,
	}))
	self.logo = self.root:add(Logo(function()
		self:advanceMenu()
	end, function()
		return self.ui:getBeat()
	end, function()
		local chart = self.ui.api.charts:getSelectedChart()
		return chart and chart.tempo
	end))
	-- Child of the logo, so the ring rides its slide, parallax and pulse scale.
	local logo_width = Resources.sprites.logo:getDimensions()
	self.logo:add(Spectrum(self.ui.api.media, logo_width * 0.47)):setAlignment(0.5, 0.5)

	-- Stable places this at (2, 2) in its 480-high coordinate space.
	self.root:add(Copyright()):setAlignment(0, 1):addPosition(3.2, -3.2)
	-- Last so the settings panel draws and receives input above the main menu.
	self.settings_overlay = self.root:add(SettingsOverlay(self.ui.api, self.ui.config))
end

function MainScreen:advanceMenu()
	if self.menu == "closed" then
		self.menu = "first"
		self.logo:setMenuOpen(true)
		self.buttons:setOpen(true)
	elseif self.menu == "first" then
		self.menu = "second"
		self.buttons:showSecondMenu()
	else
		self:openSongSelect()
	end
end

function MainScreen:openSongSelect()
	-- The panel does not follow to song select.
	self.settings_overlay:hide()
	-- osu!stable just fades to black and back for this trip.
	local ui = self.ui
	ui.transition_overlay:fadeToBlack(function()
		ui:setScreen(ui.song_select)
		ui.transition_overlay:fadeFromBlack()
	end)
end

---@param event {name: string, [integer]: any}
---@param modifiers gui.ModifierKeys?
---@return boolean? handled
function MainScreen:receive(event, modifiers)
	-- Ctrl+O toggles the options panel. The screen manager does not pass the modifiers through,
	-- so fall back to the keyboard state.
	if event.name == "keypressed" and event[1] == "o" and not event[3]
		and ((modifiers and modifiers.control) or love.keyboard.isDown("lctrl", "rctrl")) then
		self.settings_overlay:toggle()
		return true
	end
end

function MainScreen:enter()
	-- The preview plays here too, as in the default UI: the logo pulse and the spectrum ring follow it.
	self.ui.api.media:startPreview()
	self.logo:snapToCenter()
	self.root:clearTransforms():setOpacity(0):fadeIn(0.4, "OutQuint")
end

function MainScreen:exit()
	-- The menu closes (logo and buttons slide back) so the next visit starts from the closed
	-- logo again; the trip itself is covered by the fade to black.
	self.menu = "closed"
	self.logo:setMenuOpen(false)
	self.buttons:setOpen(false)
	Screen.exit(self)
	return true
end

return MainScreen
