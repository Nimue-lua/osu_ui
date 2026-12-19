local Screen = require("gui.Screen")
local View = require("gui.View")
local Image = require("ui.views.Image")

local ButtonContainer = require("osu_ui_reborn.views.ButtonContainer")
local Copyright = require("osu_ui_reborn.views.Copyright")
local CoverImage = require("osu_ui_reborn.views.CoverImage")
local Label = require("osu_ui_reborn.views.Label")
local Logo = require("osu_ui_reborn.views.Logo")
local MenuBars = require("osu_ui_reborn.views.MenuBars")
local Localization = require("osu_ui_reborn.Localization")
local MusicControl = require("osu_ui_reborn.views.MusicControl")
local PlayerInfo = require("osu_ui_reborn.views.PlayerInfo")
local Spectrum = require("osu_ui_reborn.views.Spectrum")
local Resources = require("osu_ui_reborn.Resources")

-- osu!stable idles after 6 s without cursor activity (Menu.cs
-- UpdateIdleState/SetIdle): the tier buttons fade out and slide away, the
-- logo drifts back to the centre, the general-information line fades out,
-- the overlay (bars, player card, music controls, corner icons) decays to
-- nothing and the background undims (BackgroundAlpha 1 idle, 0.4 active).
-- A click while idle only wakes (stable's CheckIdle); here cursor movement
-- and keys wake too, and the preview runs in the default UI main menu's
-- modes ("start"/"random_chart": the next random chart plays when this
-- one's preview ends).
local IDLE_DELAY = 6
local CHROME_DECAY = 0.06 -- Alpha per second (stable 0.001 per 60fps frame).
local CHROME_RECOVER = 4.8 -- Alpha per second (stable 0.08 per frame).
local BUTTON_SLIDE = 160 -- 100 in stable's 480-high space, scaled x1.6.
local START_TIME = love.timer.getTime()

---@class osu_ui_reborn.screens.MainScreen : gui.Screen
---@operator call: osu_ui_reborn.screens.MainScreen
---@field ui osu_ui_reborn.UserInterface
---@field localization osu_ui_reborn.Localization
---@field background osu_ui_reborn.views.CoverImage
---@field buttons_layer gui.View Fades and slides the tier buttons away while idle.
---@field buttons osu_ui_reborn.views.ButtonContainer
---@field logo osu_ui_reborn.views.Logo
---@field chrome gui.View The bars and everything on them; decays while idle.
---@field player_info osu_ui_reborn.views.PlayerInfo
---@field general osu_ui_reborn.views.Label Stable's general-information line.
---@field music_control osu_ui_reborn.views.MusicControl
---@field menu "closed"|"first"|"second"
---@field idle boolean
---@field inactive_time number Seconds since the last activity, accumulated from dt.
---@field last_mouse_x number
---@field last_mouse_y number
---@field chrome_alpha number
---@field general_second integer
---@field unsubscribers (fun())[]
local MainScreen = Screen + {}

---@param ui osu_ui_reborn.UserInterface
function MainScreen:new(ui)
	Screen.new(self)
	self.ui = ui
	self.localization = ui.localization or Localization()
	local api = ui.api

	self.background = self.root:add(CoverImage(Resources.images.background)):anchorFill(0, 0, 0, 0)

	self.buttons_layer = self.root:add(View()):anchorFill(0, 0, 0, 0)
	self.menu = "closed"
	self.buttons = self.buttons_layer:add(ButtonContainer({
		freeplay = function() self:openSongSelect() end,
		multiplayer = function() end,
		edit = function() end,
		options = function() self.ui.transition_overlay:showSettings() end,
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
	self.logo:add(Spectrum(self.ui.api.media, ui.config, logo_width * 0.47)):setAlignment(0.5, 0.5)

	-- The overlay stable draws over the menu: black bars, the player card
	-- (song select's, at the top left), the general-information line next
	-- to it, the music controls at the top right, the permission icons in
	-- the bottom bar's right end and the copyright at the bottom left.
	self.chrome = self.root:add(View()):anchorFill(0, 0, 0, 0)
	self.chrome:add(MenuBars()):anchorFill(0, 0, 0, 0)
	self.player_info = self.chrome:add(PlayerInfo(api.online, api.scores, ui.config))
	self.player_info:setUsername(self:getUsername())
	local general_font = Resources.getFont(19)
	self.general = self.chrome:add(Label(general_font, "", {1, 1, 1, 1}):setShadow(true))
	self.general:setSize(460, general_font:getHeight() * 3):setPosition(336, 4)
	self.music_control = self.chrome:add(MusicControl(api.media, api.charts, {
		on_list = function() self:openSongSelect() end,
	}))
	self.music_control:setAlignment(1, 0):addPosition(-4, 2)
	-- Stable centres the permission icons 50/20 from the right and 30 from the
	-- bottom (480-high space), so offset the bottom-right alignment by half size.
	local bat_width, bat_height = Resources.sprites["menu-bat"]:getDimensions()
	self.chrome:add(Image(Resources.sprites["menu-bat"])):setAlignment(1, 1)
		:addPosition(-80 + bat_width / 2, -48 + bat_height / 2)
	local subscriber_width, subscriber_height = Resources.sprites["menu-subscriber"]:getDimensions()
	self.chrome:add(Image(Resources.sprites["menu-subscriber"])):setAlignment(1, 1)
		:addPosition(-32 + subscriber_width / 2, -48 + subscriber_height / 2)
	-- Stable places this at (2, 2) in its 480-high coordinate space.
	self.chrome:add(Copyright()):setAlignment(0, 1):addPosition(3.2, -3.2)

	self.idle = false
	self.inactive_time = 0
	self.last_mouse_x, self.last_mouse_y = love.mouse.getPosition()
	self.chrome_alpha = 1
	self.general_second = -1
	self.unsubscribers = {}
end

---@return string
function MainScreen:getUsername()
	return self.ui.api.online:getUsername() or self.localization:get("UserProfile_Guest")
end

-- Stable's UpdateGeneral, once a second: beatmap count, uptime and the clock,
-- or the sign-in line while nobody is signed in.
---@private
function MainScreen:updateGeneral()
	local api = self.ui.api
	local count = api.charts:getSetCount()
	if api.online:getUsername() then
		local elapsed = math.max(0, math.floor(love.timer.getTime() - START_TIME))
		local hours = math.floor(elapsed / 3600)
		local minutes = math.floor(elapsed / 60) % 60
		local seconds = elapsed % 60
		local stamp
		if hours > 0 then
			stamp = ("%02d:%02d:%02d"):format(hours, minutes, seconds)
		elseif minutes > 0 then
			stamp = ("%02d:%02d"):format(minutes, seconds)
		else
			stamp = ("%d seconds"):format(seconds)
		end
		local time = os.date("%H:%M") --[[@as string]]
		self.general:setText(self.localization:get("Menu_GeneralInformation"):format(count, stamp, time))
	else
		self.general:setText(("You have %d beatmaps available!\nPlease sign in to enable online facilities.")
			:format(count))
	end
end

---@private
function MainScreen:noteActivity()
	self.inactive_time = 0
	if self.idle then self:setIdle(false) end
end

---@private
---@param idle boolean
function MainScreen:setIdle(idle)
	if self.idle == idle then return end
	self.idle = idle
	self.background.target_brightness = idle and 1 or 0.4
	self.chrome:setEnabled(not idle)
	if idle then
		self.buttons_layer:setEnabled(false):fadeOut(0.5, "OutQuad"):moveToX(-BUTTON_SLIDE, 2, "OutQuad")
		self.logo:setMenuOpen(false)
		self.general:fadeOut(0.5, "OutQuad")
	else
		self.buttons_layer:setEnabled(true):fadeIn(0.35, "OutQuint"):moveToX(0, 0.4, "OutQuad")
		self.logo:setMenuOpen(self.menu ~= "closed")
		self.general:fadeIn(0.5, "OutQuad")
	end
end

function MainScreen:advanceMenu()
	-- Stable's CheckIdle: a click on the logo while idle only wakes the menu.
	if self.idle then
		self:noteActivity()
		return
	end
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
	-- osu!stable just fades to black and back for this trip. (setScreen closes any modal.)
	local ui = self.ui
	ui.transition_overlay:fadeToBlack(function()
		ui:setScreen(ui:ensureScreen("song_select"))
		ui.transition_overlay:fadeFromBlack()
	end)
end

---@param event {name: string, [integer]: any}
function MainScreen:receive(event)
	if event.name == "keypressed" or event.name == "textinput" or event.name == "mousepressed" then
		self:noteActivity()
	end
end

function MainScreen:enter()
	self.unsubscribers = {
		self.ui.api.online:on("account_changed", function()
			self.player_info:setUsername(self:getUsername())
		end),
	}
	self.player_info:setUsername(self:getUsername())
	self:updateGeneral()
	self.general_second = math.floor(love.timer.getTime())
	-- Awake on entry (background easing from bright to stable's 0.4 dim),
	-- whatever the last visit faded away.
	self.idle = false
	self.chrome_alpha = 1
	self.chrome:clearTransforms():setOpacity(1):setEnabled(true)
	self.buttons_layer:clearTransforms():setOffset(0, 0):setOpacity(1):setEnabled(true)
	self.general:clearTransforms():setOpacity(1)
	self.background.brightness = 1
	self.background.target_brightness = 0.4
	self.inactive_time = 0
	self.last_mouse_x, self.last_mouse_y = love.mouse.getPosition()
	self.music_control:bind(self.ui.api.charts:getSelectedChart())
	-- The preview plays here, as in the default UI: it picks a random chart
	-- when this one's preview ends, and the logo pulse and spectrum ring
	-- follow it.
	self.ui.api.media:setPreviewModes("start", "random_chart")
	self.ui.api.media:startPreview()
	self.logo:snapToCenter()
	self.root:clearTransforms():setOpacity(0):fadeIn(0.4, "OutQuint")
end

function MainScreen:exit()
	for _, unsubscribe in ipairs(self.unsubscribers) do
		unsubscribe()
	end
	self.unsubscribers = {}
	self.menu = "closed"
	self.logo:setMenuOpen(false)
	self.buttons:setOpen(false)
	self.ui.api.media:setPreviewModes("chart", "loop")
	Screen.exit(self)
	return true
end

function MainScreen:unload()
	if self.unsubscribers[1] then
		self:exit()
	end
	Screen.unload(self)
end

---@param dt number
function MainScreen:update(dt)
	Screen.update(self, dt)

	local now = love.timer.getTime()
	local mouse_x, mouse_y = love.mouse.getPosition()
	local dx, dy = mouse_x - self.last_mouse_x, mouse_y - self.last_mouse_y
	self.last_mouse_x, self.last_mouse_y = mouse_x, mouse_y
	-- Stable counts the cursor moved when it travelled over 5 scaled pixels
	-- since the last frame.
	local threshold = 5 * love.graphics.getHeight() / 480
	if dx * dx + dy * dy > threshold * threshold then
		self:noteActivity()
	end
	self.inactive_time = self.inactive_time + dt
	if not self.idle and self.inactive_time > IDLE_DELAY then
		self:setIdle(true)
	end

	local rate = self.idle and -CHROME_DECAY or CHROME_RECOVER
	local alpha = math.max(0, math.min(1, self.chrome_alpha + rate * dt))
	if alpha ~= self.chrome_alpha then
		self.chrome_alpha = alpha
		self.chrome:setOpacity(alpha)
	end

	local second = math.floor(now)
	if second ~= self.general_second then
		self.general_second = second
		self:updateGeneral()
	end
end

return MainScreen
