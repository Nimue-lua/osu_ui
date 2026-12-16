local RizuUserInterface = require("rizu.app.UserInterface")
local ScreenManager = require("ui.ScreenManager")
local LoveFilesystem = require("fs.LoveFilesystem")
local Path = require("Path")

local PackageConfig = require("osu_ui_reborn.Config")
local Localization = require("osu_ui_reborn.Localization")

local MainScreen = require("osu_ui_reborn.screens.MainScreen")
local SongSelect = require("osu_ui_reborn.screens.SongSelect")
local Gameplay = require("osu_ui_reborn.screens.Gameplay")
local Result = require("osu_ui_reborn.screens.Result")
local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
local Resources = require("osu_ui_reborn.Resources")

-- The package uses osu!'s 768-high sprite space. Values copied from
-- osu!stable's 640x480 layout space must be multiplied by 768 / 480 (1.6).
local TARGET_HEIGHT = 768

---@alias osu_ui_reborn.ScreenName "main_screen"|"song_select"|"gameplay"|"result"

---@class osu_ui_reborn.UserInterface : rizu.app.UserInterface
---@operator call: osu_ui_reborn.UserInterface
---@field main_screen osu_ui_reborn.screens.MainScreen?
---@field song_select osu_ui_reborn.screens.SongSelect?
---@field gameplay osu_ui_reborn.screens.Gameplay?
---@field result osu_ui_reborn.screens.Result?
---@field result_from_play boolean
---@field autoplay boolean The play in progress was started with autoplay.
---@field config osu_ui_reborn.Config
---@field localization osu_ui_reborn.Localization
---@field transition_overlay osu_ui_reborn.screens.TransitionOverlay
---@field loading boolean A Chart or a score is being loaded.
---@field pending_load {autoplay: boolean, generation: number, done: boolean}? The Chart load in flight; owned here so it survives rebuilds.
---@field rebuild_generation number Bumped on every rebuild, so a load callback knows whether the screens it left are still current.
---@field rebuilding boolean The screens are being replaced: leaving them is not leaving the play.
---@field private skin_dirty boolean The UI skin changed; reload its sprites on the next update.
---@field private unsubscribe_skin fun()?
---@field private language_dirty boolean The language changed; rebuild the screens on the next update.
---@field private unsubscribe_language fun()?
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
	self.result_from_play = false
	self.loading = false
	self.rebuild_generation = 0
	self.rebuilding = false
	self.skin_dirty = false
	self.language_dirty = false
end

---Beat of the previewed Chart's music, used to pulse the logo.
---@return number? beat
function UserInterface:getBeat()
	return self.api.media:getBeat()
end

local SCREEN_CLASSES = {
	main_screen = MainScreen,
	song_select = SongSelect,
	gameplay = Gameplay,
	result = Result,
}

-- Sprites each screen can draw, including ones its views only touch at draw
-- time (grades, judge icons, score glyphs): preloaded on entry so the first
-- frame never stalls decoding them, as the legacy plugin decoded every
-- view's images at construction. The lazy path in Resources remains the
-- fallback for anything missed here.
local COMMON_SPRITES = {
	"pixel", "loading", "back-button-layer", "menu-back-arrow", "dropdown-arrow",
	"menu-checkbox-on", "menu-checkbox-off", "inputs-arrow",
	"button-left", "button-middle", "button-right",
	"volume-circle-bg", "volume-circle-bg-max", "volume-background-gradient",
}

---@return string[]
local function menuButtonSprites()
	local names = {"play", "edit", "options", "exit", "freeplay", "multiplayer", "back"}
	local sprites = {} ---@type string[]
	for _, name in ipairs(names) do
		sprites[#sprites + 1] = "menu-button-" .. name
		sprites[#sprites + 1] = "menu-button-" .. name .. "-over"
	end
	return sprites
end

---@param grade string
---@return string[]
local function gradeSprites(grade)
	return {"ranking-" .. grade, "ranking-" .. grade .. "-small"}
end

local SCREEN_SPRITES = {
	main_screen = {
		"logo", "copyright", "menu-vis",
	},
	song_select = {
		"logo", "songselect-top", "songselect-bottom", "rank-forum",
		"menu-button-background", "mode-mania-small-for-charts", "mode-mania-small", "star",
		"selection-ranked", "selection-unranked", "selection-norecords", "selection-tab",
		"selection-mode", "selection-mode-over", "selection-mods", "selection-mods-over",
		"selection-random", "selection-random-over", "selection-options", "selection-options-over",
		"user-bg", "user-border", "levelbar-bg", "levelbar",
	},
	gameplay = {
		"pause-continue", "pause-retry", "pause-back",
	},
	result = {
		"ranking-panel", "ranking-title", "ranking-dialog-left", "ranking-dialog-middle",
		"ranking-dialog-right", "ranking-background-overlay", "ranking-graph",
		"ranking-maxcombo", "ranking-accuracy",
		"mania-hit300g", "mania-hit300", "mania-hit200", "mania-hit100", "mania-hit50", "mania-hit0",
		"pause-retry", "pause-replay",
		"score-comma", "score-dot", "score-percent", "score-x",
	},
}
SCREEN_SPRITES.main_screen = menuButtonSprites()
table.move({
	"logo", "copyright", "menu-vis", "menu-np", "menu-bat", "menu-subscriber",
	"user-bg", "user-border", "levelbar-bg", "levelbar", "mode-mania-small-for-charts",
}, 1, 11, #SCREEN_SPRITES.main_screen + 1, SCREEN_SPRITES.main_screen)
for _, grade in ipairs({"X", "S", "A", "B", "C", "D"}) do
	table.move(gradeSprites(grade), 1, 2, #SCREEN_SPRITES.song_select + 1, SCREEN_SPRITES.song_select)
	table.move(gradeSprites(grade), 1, 2, #SCREEN_SPRITES.result + 1, SCREEN_SPRITES.result)
end
for digit = 0, 9 do
	SCREEN_SPRITES.result[#SCREEN_SPRITES.result + 1] = "score-" .. digit
end

-- Screens are built on first entry, not all at rebuild: building one touches
-- the sprites it draws, and a skin's result/select textures can be seconds
-- of decoding that a player who never opens that screen should not pay. The
-- screen's sprite set preloads first (under the entry fade), so sprites its
-- views only touch at draw time cannot stall the first frame either.
---@param name osu_ui_reborn.ScreenName
---@return gui.Screen
function UserInterface:ensureScreen(name)
	local screen = self[name]
	if screen then return screen end
	Resources.loadSprites(SCREEN_SPRITES[name])
	screen = SCREEN_CLASSES[name](self)
	self[name] = screen
	if name == "result" then
		---@cast screen osu_ui_reborn.screens.Result
		screen.from_play = self.result_from_play
	end
	self.screen_manager:register(screen)
	screen:setUIScale(self.prev_h / TARGET_HEIGHT)
	screen:resize(self.prev_w, self.prev_h)
	return screen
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
	if self.song_select then self.song_select:exit() end
	self.api.play:start({autoplay = autoplay}, function(ok, err)
		if pending.done then return end
		pending.done = true
		if self.pending_load == pending then self.pending_load = nil end
		self.loading = false
		-- Finish against the current overlay: a rebuild may have replaced it.
		self.transition_overlay:fadeFromBlack()
		if ok then
			self.autoplay = autoplay
			self:setScreen(self:ensureScreen("gameplay"))
		elseif err then
			self.api.notifications:post("error", "chart_load_failed", "Could not load chart", err)
			-- A rebuild already restored the screen it was on; only a screen
			-- that stayed put needs its entrance replayed here.
			if pending.generation == self.rebuild_generation and self.song_select then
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
		if ok then
			-- Fade to black and back, like the main menu <-> song select trip.
			if self.transition_overlay:fadeToBlack(function()
				self.loading = false
				self:showResult(false, false)
				self.transition_overlay:fadeFromBlack()
			end) then
				return
			end
			self.loading = false
			self:showResult(false)
		elseif err then
			self.loading = false
			self.api.notifications:post("error", "score_load_failed", "Could not load score", err)
		else
			self.loading = false
		end
	end)
end

-- Panels do not follow navigation: whichever screen comes next starts clean.
---@param screen gui.Screen
---@param keep_previous_visible boolean?
---@return boolean changed
function UserInterface:setScreen(screen, keep_previous_visible)
	if self.transition_overlay then
		self.transition_overlay:hidePanels()
	end
	return RizuUserInterface.setScreen(self, screen, keep_previous_visible)
end

---@param from_play boolean The play that just ended, rather than a score from the list.
---@param keep_previous_visible boolean? Keep the previous screen drawing under the ranking
---screen, for the play's exit fade; the fade-to-black trip from song select passes false.
function UserInterface:showResult(from_play, keep_previous_visible)
	self.result_from_play = from_play
	if keep_previous_visible == nil then keep_previous_visible = true end
	self:setScreen(self:ensureScreen("result"), keep_previous_visible)
end

function UserInterface:load()
	self.config:load()
	Resources.load(self.mount_path, self.config:getString(PackageConfig.keys.ui_skin))
	self.localization = Localization(self.config:getString(PackageConfig.keys.language))
	-- Applying a skin touches every sprite the views captured, so it cannot
	-- happen inside the settings click that set it: flag it for the next update.
	self.unsubscribe_skin = self.config:subscribeString(PackageConfig.keys.ui_skin, function()
		self.skin_dirty = true
	end)
	-- The views captured their strings at construction, so a language change
	-- rebuilds the screens like a skin change does.
	self.unsubscribe_language = self.config:subscribeString(PackageConfig.keys.language, function()
		self.language_dirty = true
	end)

	local width, height = love.graphics.getDimensions()
	self.prev_w = width
	self.prev_h = height
	self:rebuild(width, height)
end

---@param dt number
function UserInterface:update(dt)
	local width, height = love.graphics.getDimensions()
	if self.skin_dirty or self.language_dirty then
		local skin_changed, language_changed = self.skin_dirty, self.language_dirty
		self.skin_dirty = false
		self.language_dirty = false
		if language_changed then
			self.localization = Localization(self.config:getString(PackageConfig.keys.language))
		end
		if skin_changed then
			Resources.unload()
			Resources.load(self.mount_path, self.config:getString(PackageConfig.keys.ui_skin))
		end
		self.prev_w = width
		self.prev_h = height
		self:rebuild(width, height)
	elseif width ~= self.prev_w or height ~= self.prev_h then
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
	if self.unsubscribe_skin then
		self.unsubscribe_skin()
		self.unsubscribe_skin = nil
	end
	if self.unsubscribe_language then
		self.unsubscribe_language()
		self.unsubscribe_language = nil
	end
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
	if #self.screen_manager.screen_registry > 0 then
		self.rebuilding = true
		self.screen_manager:unload()
		self.rebuilding = false
	end
	for _, name in ipairs(names) do self[name] = nil end

	local ui_scale = height / TARGET_HEIGHT
	Resources.setUIScale(ui_scale)
	self.prev_w = width
	self.prev_h = height
	self.screen_manager = ScreenManager()
	-- Pending loads are owned by the UI and survive the rebuild; their
	-- callbacks finish against the new screens and overlay. Only the current
	-- screen is built now; the rest build on first entry (ensureScreen).
	self.rebuild_generation = self.rebuild_generation + 1
	self.transition_overlay = TransitionOverlay(self.api, self.config, self)
	self.screen_manager:setOverlay(self.transition_overlay)
	Resources.loadSprites(COMMON_SPRITES)
	local screen = self:ensureScreen(current)
	self.screen_manager:resize(width, height, ui_scale)
	self:setScreen(screen)
end

return UserInterface
