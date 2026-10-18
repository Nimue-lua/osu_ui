local RizuUserInterface = require("rizu.app.UserInterface")
local ScreenManager = require("ui.ScreenManager")

local MainScreen = require("osu_ui_reborn.screens.MainScreen")
local SongSelect = require("osu_ui_reborn.screens.SongSelect")
local Resources = require("osu_ui_reborn.Resources")

-- The package uses osu!'s 768-high sprite space. Values copied from
-- osu!stable's 640x480 layout space must be multiplied by 768 / 480 (1.6).
local TARGET_HEIGHT = 768

---@class osu_ui_reborn.UserInterface : rizu.app.UserInterface
---@operator call: osu_ui_reborn.UserInterface
---@field main_screen osu_ui_reborn.screens.MainScreen
---@field song_select osu_ui_reborn.screens.SongSelect
---@field private prev_w number
---@field private prev_h number
local UserInterface = RizuUserInterface + {}

UserInterface.name = "osu_ui_reborn"
UserInterface.display_name = "osu! UI Reborn"

---@param game sphere.GameController
---@param mount_path string
function UserInterface:new(game, mount_path)
	RizuUserInterface.new(self, game, mount_path, ScreenManager())
end

---Beat of the previewed Chart's music, used to pulse the logo.
---@return number? beat
function UserInterface:getBeat()
	return self.api.media:getBeat()
end

---Starts the selected Chart. The package has no gameplay screens yet, so
---there is nothing to switch to.
---@param autoplay boolean
---@return boolean started
function UserInterface:loadSelectedChart(autoplay)
	print("[osu_ui_reborn] Starting a Chart is not implemented: the package has no gameplay screen")
	return false
end

---Opens the result of a score on the selected Chart. The package has no
---result screen yet.
---@param index integer Index into the score list.
function UserInterface:openScore(index)
	print("[osu_ui_reborn] Opening a score is not implemented: the package has no result screen")
end

function UserInterface:load()
	Resources.load(self.mount_path)

	local width, height = love.graphics.getDimensions()
	self.prev_w = width
	self.prev_h = height
	self:rebuild(width, height)
end

---@param dt number
function UserInterface:update(dt)
	local width, height = love.graphics.getDimensions()
	if width ~= self.prev_w or height ~= self.prev_h then
		self.prev_w = width
		self.prev_h = height
		self:rebuild(width, height)
	end
	RizuUserInterface.update(self, dt)
end

function UserInterface:draw()
	love.graphics.clear(0.035, 0.01, 0.08, 1)
	RizuUserInterface.draw(self)
end

function UserInterface:unload()
	RizuUserInterface.unload(self)
	Resources.unload()
end

---@private
---@param width number
---@param height number
function UserInterface:rebuild(width, height)
	local show_song_select = self.screen_manager.input_screen == self.song_select
	if #self.screen_manager.screen_registry > 0 then
		self.screen_manager:unload()
	end

	local ui_scale = height / TARGET_HEIGHT
	Resources.setUIScale(ui_scale)
	self.screen_manager = ScreenManager()
	self.main_screen = MainScreen(self)
	self.song_select = SongSelect(self)
	self.screen_manager:registerAll({self.main_screen, self.song_select})
	self.screen_manager:resize(width, height, ui_scale)
	self:setScreen(show_song_select and self.song_select or self.main_screen)
end

return UserInterface
