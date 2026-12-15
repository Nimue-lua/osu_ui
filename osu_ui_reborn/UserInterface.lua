local RizuUserInterface = require("rizu.app.UserInterface")
local ScreenManager = require("ui.ScreenManager")
local LoveFilesystem = require("fs.LoveFilesystem")
local Path = require("Path")

local PackageConfig = require("osu_ui_reborn.Config")

local MainScreen = require("osu_ui_reborn.screens.MainScreen")
local SongSelect = require("osu_ui_reborn.screens.SongSelect")
local Gameplay = require("osu_ui_reborn.screens.Gameplay")
local Result = require("osu_ui_reborn.screens.Result")
local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
local Resources = require("osu_ui_reborn.Resources")

-- The package uses osu!'s 768-high sprite space. Values copied from
-- osu!stable's 640x480 layout space must be multiplied by 768 / 480 (1.6).
local TARGET_HEIGHT = 768

---@class osu_ui_reborn.UserInterface : rizu.app.UserInterface
---@operator call: osu_ui_reborn.UserInterface
---@field main_screen osu_ui_reborn.screens.MainScreen
---@field song_select osu_ui_reborn.screens.SongSelect
---@field gameplay osu_ui_reborn.screens.Gameplay
---@field result osu_ui_reborn.screens.Result
---@field autoplay boolean The play in progress was started with autoplay.
---@field config osu_ui_reborn.Config
---@field transition_overlay osu_ui_reborn.screens.TransitionOverlay
---@field loading boolean A Chart or a score is being loaded.
---@field pending_load {autoplay: boolean, generation: number, done: boolean}? The Chart load in flight; owned here so it survives rebuilds.
---@field rebuild_generation number Bumped on every rebuild, so a load callback knows whether the screens it left are still current.
---@field rebuilding boolean The screens are being replaced: leaving them is not leaving the play.
---@field private prev_w number
---@field private prev_h number
local UserInterface = RizuUserInterface + {}

UserInterface.name = "osu_ui_reborn"
UserInterface.display_name = "osu! UI Reborn"

---@param game sphere.GameController
---@param mount_path string
function UserInterface:new(game, mount_path)
	RizuUserInterface.new(self, game, mount_path, ScreenManager())
	self.config = PackageConfig(LoveFilesystem(), tostring(Path(mount_path) .. "config.json"))
	self.autoplay = false
	self.loading = false
	self.rebuild_generation = 0
	self.rebuilding = false
end

---Beat of the previewed Chart's music, used to pulse the logo.
---@return number? beat
function UserInterface:getBeat()
	return self.api.media:getBeat()
end

---Loads the selected Chart and switches to the gameplay screen: song select
---plays its exit animation (panels slide out as it fades transparent) while
---the loading spinner runs over it, and the gameplay screen takes over when
---the Chart is ready.
---@param autoplay boolean
function UserInterface:loadSelectedChart(autoplay)
	if self.loading then return end
	if not self.transition_overlay:beginLoading() then
		return
	end
	self.loading = true
	local pending = {autoplay = autoplay, generation = self.rebuild_generation, done = false}
	self.pending_load = pending
	self.song_select:exit()
	self.api.play:start({autoplay = autoplay}, function(ok, err)
		if pending.done then return end
		pending.done = true
		if self.pending_load == pending then self.pending_load = nil end
		self.loading = false
		-- Finish against the current overlay: a rebuild may have replaced it.
		self.transition_overlay:fadeFromBlack()
		if ok then
			self.autoplay = autoplay
			self:setScreen(self.gameplay)
		elseif err then
			self.api.notifications:post("error", "chart_load_failed", "Could not load chart", err)
			-- A rebuild already restored the screen it was on; only a screen
			-- that stayed put needs its entrance replayed here.
			if pending.generation == self.rebuild_generation then
				self.song_select:enter()
			end
		end
	end)
end

---Opens the result of a score on the selected Chart.
---@param index integer Index into the score list.
function UserInterface:openScore(index)
	local scores = self.api.scores
	scores:select(index)
	if self.loading or not scores:getSelected() then return end
	self.loading = true
	scores:loadSelectedResult(function(ok, err)
		self.loading = false
		if ok then
			self:showResult(false)
		elseif err then
			self.api.notifications:post("error", "score_load_failed", "Could not load score", err)
		end
	end)
end

-- Modals do not follow navigation: whichever screen comes next starts clean.
---@param screen gui.Screen
---@param keep_previous_visible boolean?
---@return boolean changed
function UserInterface:setScreen(screen, keep_previous_visible)
	if self.transition_overlay then
		self.transition_overlay:hideModal()
	end
	return RizuUserInterface.setScreen(self, screen, keep_previous_visible)
end

---@param from_play boolean The play that just ended, rather than a score from the list.
function UserInterface:showResult(from_play)
	self.result.from_play = from_play
	self:setScreen(self.result, true)
end

function UserInterface:load()
	self.config:load()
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
	self.config:save()
	RizuUserInterface.unload(self)
	Resources.unload()
end

---@private
---@param width number
---@param height number
function UserInterface:rebuild(width, height)
	local names = {"main_screen", "song_select", "gameplay", "result"}
	local current = "main_screen"
	for _, name in ipairs(names) do
		if self[name] and self.screen_manager.input_screen == self[name] then current = name end
	end
	local from_play = self.result and self.result.from_play
	if #self.screen_manager.screen_registry > 0 then
		self.rebuilding = true
		self.screen_manager:unload()
		self.rebuilding = false
	end

	local ui_scale = height / TARGET_HEIGHT
	Resources.setUIScale(ui_scale)
	self.screen_manager = ScreenManager()
	self.main_screen = MainScreen(self)
	self.song_select = SongSelect(self)
	self.gameplay = Gameplay(self)
	self.result = Result(self)
	self.result.from_play = from_play or false
	-- Pending loads are owned by the UI and survive the rebuild; their
	-- callbacks finish against the new screens and overlay.
	self.rebuild_generation = self.rebuild_generation + 1
	self.transition_overlay = TransitionOverlay(self.api, self.config, self)
	self.screen_manager:registerAll({self.main_screen, self.song_select, self.gameplay, self.result})
	self.screen_manager:setOverlay(self.transition_overlay)
	self.screen_manager:resize(width, height, ui_scale)
	self:setScreen(self[current])
end

return UserInterface
