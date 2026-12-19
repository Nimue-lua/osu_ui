local test = {}

-- Needs a real LÖVE window and the package resources. Run from the repository
-- root, where the package is not mounted: put it on the require path and load
-- the resources from the working tree. Inside the game both are already set up.
local function setup()
	if not love.graphics.isActive() then assert(love.window.setMode(1600, 900)) end
	if not pcall(require, "osu_ui_reborn.Resources") then
		package.path = package.path .. ";userdata/pkg/osu_ui_reborn/?.lua"
	end
	local Resources = require("osu_ui_reborn.Resources")
	if not Resources.loaded then Resources.load("userdata/pkg/osu_ui_reborn") end
	local FakeGameApi = require("rizu.api.fake.FakeGameApi")
	local ScreenManager = require("ui.ScreenManager")
	local MainScreen = require("osu_ui_reborn.screens.MainScreen")
	local SongSelect = require("osu_ui_reborn.screens.SongSelect")
	local PackageConfig = require("osu_ui_reborn.Config")
	local FakeFilesystem = require("fs.FakeFilesystem")
	local manager = ScreenManager()
	local ui = {api = FakeGameApi(), screen_manager = manager}
	ui.api.media.getSpectrum = function() return ui.spectrum end
	ui.config = PackageConfig(FakeFilesystem(), "config.json")
	function ui:getBeat() return self.api.media:getBeat() end
	function ui:ensureScreen(name)
		local screen = self[name]
		assert(screen, name)
		return screen
	end
	function ui:setScreen(screen, keep) return manager:setScreen(screen, keep) end
	function ui:loadSelectedChart() end
	function ui:openScore() end
	local main = MainScreen(ui)
	local select = SongSelect(ui)
	ui.main_screen, ui.song_select = main, select
	manager:registerAll({main, select})
	local TransitionOverlay = require("osu_ui_reborn.screens.TransitionOverlay")
	ui.transition_overlay = TransitionOverlay(ui.api, ui.config)
	manager:setOverlay(ui.transition_overlay)
	manager:resize(1600, 900, 900 / 768)
	return manager, ui, main, select
end

---@param manager any
---@param seconds number
local function step(manager, seconds)
	for _ = 1, math.ceil(seconds * 60) do
		manager:update(1 / 60)
		love.graphics.clear()
		manager:draw()
		love.graphics.present()
	end
end

---@param logo gui.View
---@return osu_ui_reborn.views.Spectrum?
local function findSpectrum(logo)
	local Spectrum = require("osu_ui_reborn.views.Spectrum")
	for _, child in ipairs(logo.children) do
		if Spectrum * child then return child --[[@as osu_ui_reborn.views.Spectrum]] end
	end
end

---@param t testing.T
function test.spectrum_rings_bars_grow_and_decay(t)
	local manager, ui, main, select = setup()
	local Spectrum = require("osu_ui_reborn.views.Spectrum")
	local main_spectrum = assert(findSpectrum(main.logo), "spectrum ring on the main logo")
	local select_spectrum = assert(findSpectrum(select.logo), "spectrum ring on the select logo")
	t:eq(main_spectrum.radius, select_spectrum.radius, "same ring size in logo-local units")

	-- Flat spectrum at 0.5 everywhere: bars jump to 0.5 * velocity * 4.
	---@type number[]
	local data = {}
	for i = 1, 1023 do data[i] = 0.5 end
	ui.spectrum = data

	manager:setScreen(main)
	step(manager, 0.1)
	-- 0.5 * velocity * 4, with the velocity adjustment settling at 1.
	t:assert(main_spectrum.values[1] > 1.5 and main_spectrum.values[1] <= 2.01,
		"first bin bar grew: " .. main_spectrum.values[1])
	t:assert(main_spectrum.values[512] > 1.5, "middle bin bar grew")
	t:assert(main_spectrum.values[1023] > 1.5, "last bin bar grew")


	-- Silence: bars decay instead of snapping off.
	local loud = main_spectrum.values[1]
	for i = 1, 1023 do data[i] = 0 end
	step(manager, 0.25)
	t:assert(main_spectrum.values[1] < loud and main_spectrum.values[1] > 0, "bar decays under silence")
	-- How often the manager updates views is its own business; the bars must
	-- still reach the decay cutoff and snap to exactly zero.
	for _ = 1, 600 do
		if main_spectrum.values[1] == 0 then break end
		step(manager, 1 / 60)
	end
	t:eq(main_spectrum.values[1], 0, "bars fully decayed")

	-- No spectrum at all (nothing playing): stays at zero without error.
	ui.spectrum = nil
	step(manager, 0.1)
	t:eq(main_spectrum.values[1], 0, "no spectrum, no bars")

	-- The select logo's ring follows the preview there too.
	for i = 1, 1023 do data[i] = 0.25 end
	ui.spectrum = data
	manager:setScreen(select)
	step(manager, 0.1)
	t:aeq(select_spectrum.values[1], 1, 0.1, "select ring bar length")
	t:eq(Spectrum * select_spectrum, true)
end

function test.lazer_rotates_peaks_and_switches_back(t)
	local manager, ui, main, select = setup()
	local key = require("osu_ui_reborn.Config").keys.spectrum_mode
	local ring = assert(findSpectrum(main.logo))
	---@type number[]
	local data = {}
	for i = 1, 200 do data[i] = 0 end
	data[1] = 1
	ui.spectrum = data
	manager:setScreen(main)
	ui.config:setString(key, "lazer")
	ring:update(0.025)
	t:eq(ring.values[1], 0)
	ring:update(0.025)
	t:aeq(ring.values[1], 0.4682, 0.0001)
	t:eq(ring.sprite_batch.batch:getCount(), 5)
	ring:update(0.05)
	t:assert(ring.values[196] > ring.values[1] and ring.values[1] > 0)
	t:eq(ring.sprite_batch.batch:getCount(), 10)
	step(manager, 0.1)
	ui.spectrum = nil
	for _ = 1, 120 do ring:update(1 / 60) end
	t:eq(ring.sprite_batch.batch:getCount(), 0)
	manager:setScreen(select)
	step(manager, 0.1)
	local other = assert(findSpectrum(select.logo))
	t:assert(other.lazer)
	ui.config:setString(key, "stable")
	step(manager, 0.1)
	t:eq(other.values[1023], 0)
end

return test
