local FakeGameApi = require("rizu.api.fake.FakeGameApi")
local FakeFilesystem = require("fs.FakeFilesystem")
local Settings = require("rizu.config.Settings")
local PackageConfig = require("osu_ui_reborn.Config")
local Resources = require("osu_ui_reborn.Resources")
local SettingsSections = require("osu_ui_reborn.SettingsSections")

-- The sections' labels come from the localization files, which the FakeLove
-- stub cannot read: serve the package's real files from the working tree.
Resources.mount_path = "userdata/pkg/osu_ui_reborn"
love.filesystem.read = function(path)
	local file = io.open(path, "r")
	if not file then return nil, "file not found" end
	local content = file:read("*a")
	file:close()
	return content
end
love.filesystem.load = function(path)
	return loadfile(path)
end

local test = {}

---@param sections osu_ui_reborn.SettingsSections.Section[]
---@param label string
---@return osu_ui_reborn.SettingsSections.Element?
local function findElement(sections, label)
	for _, section in ipairs(sections) do
		for _, group in ipairs(section.groups) do
			for _, element in ipairs(group.elements) do
				if element.label == label then
					return element
				end
			end
		end
	end
end

function test.online_stats_setting_is_bound(t)
	local api = FakeGameApi()
	local config = PackageConfig(FakeFilesystem(), "config.json")
	local sections = SettingsSections.build(api, config)
	local keys = PackageConfig.keys

	local source = assert(findElement(sections, "Player statistics:"))
	t:eq(findElement(sections, "Show online statistics"), nil, "no separate show toggle")
	t:eq(source.value, "online:1")
	local values = {}
	for _, option in ipairs(source.options) do
		values[option.value] = true
	end
	t:assert(values["hidden"], "hidden is offered")
	t:assert(values["local"], "local is offered")
	t:assert(values["online:1"], "the first leaderboard is offered")
	source.set("local")
	t:eq(config:getString(keys.stats_source), "local")
	t:eq(source.get(), "local")
	-- Options are re-read when the panel shows, so boards that arrive after
	-- the screens were built still appear.
	t:assert(source.refresh_options ~= nil, "options refresh on show")
	local refreshed = {}
	for _, option in ipairs(source.refresh_options()) do
		refreshed[option.value] = true
	end
	t:assert(refreshed["online:1"], "refresh still offers the first leaderboard")
end

function test.ui_skin_dropdown_is_bound(t)
	local api = FakeGameApi()
	local config = PackageConfig(FakeFilesystem(), "config.json")
	local sections = SettingsSections.build(api, config)
	local keys = PackageConfig.keys

	local dropdown = assert(findElement(sections, "UI Skin:"))
	t:eq(dropdown.value, "")
	t:eq(dropdown.options[1].label, "Default")
	t:eq(dropdown.options[1].value, "")
	t:eq(dropdown.options[2].label, "Classic")
	t:eq(dropdown.options[2].value, "skins/classic")

	dropdown.set("skins/classic")
	t:eq(config:getString(keys.ui_skin), "skins/classic")
	t:eq(dropdown.get(), "skins/classic")

	-- A skin that is gone falls back to the builtin choice on read.
	config:setString(keys.ui_skin, "skins/gone")
	t:eq(dropdown.get(), "")
	t:assert(dropdown.refresh_options ~= nil, "options refresh on show")
end

function test.volume_sliders_are_bound(t)
	local api = FakeGameApi()
	local sections = SettingsSections.build(api)
	local keys = Settings.keys.audio

	local master = assert(findElement(sections, "Master:"))
	t:aeq(master.value, api.settings:getNumber(keys.volume_master), 0.000001)
	master.set(0.42)
	t:aeq(api.settings:getNumber(keys.volume_master), 0.42, 0.000001)
	api.settings:setNumber(keys.volume_master, 0.11)
	t:aeq(master.get(), 0.11, 0.000001)

	local effect = assert(findElement(sections, "Effect:"))
	effect.set(0.25)
	t:aeq(api.settings:getNumber(keys.volume_keysounds), 0.25, 0.000001)
end

function test.fps_settings_are_bound(t)
	local api = FakeGameApi()
	local sections = SettingsSections.build(api)
	local keys = Settings.keys.graphics

	local limiter = assert(findElement(sections, "Frame limiter:"))
	t:eq(limiter.min, 30)
	t:eq(limiter.max, 1024)
	t:eq(limiter.step, 2)
	limiter.set(240)
	t:eq(api.settings:getNumber(keys.fps), 240)

	local unlimited = assert(findElement(sections, "Unlimited FPS"))
	unlimited.set(true)
	t:assert(api.settings:getBoolean(keys.unlimited_fps))
	api.settings:setBoolean(keys.unlimited_fps, false)
	t:eq(unlimited.get(), false)

	local vsync = assert(findElement(sections, "Vsync:"))
	vsync.set(-1)
	t:eq(api.settings:getNumber(keys.vsync), -1)
end

function test.scroll_speed_converts_between_types(t)
	local api = FakeGameApi()
	local sections = SettingsSections.build(api)
	local keys = Settings.keys.gameplay

	local speed_type = assert(findElement(sections, "Scroll speed type:"))
	local speed = assert(findElement(sections, "Scroll Speed:"))
	-- The default type is osu!, whose scale is not the stored canonical one.
	t:eq(speed_type.value, "osu")
	t:eq(speed.min, 1)
	t:eq(speed.max, 40)
	t:eq(speed.step, 1)
	t:eq(speed.value, 14)
	speed.set(25)
	t:aeq(api.settings:getNumber(keys.speed), 25 * 7 / 96, 0.000001)

	speed_type.set("default")
	t:eq(speed.min, 0.05)
	t:eq(speed.max, 3)
	t:eq(speed.step, 0.01)
	t:aeq(speed.value, 25 * 7 / 96, 0.000001)
	t:eq(speed.format(1.5), "1.50")
	speed.set(1.5)
	t:aeq(api.settings:getNumber(keys.speed), 1.5, 0.000001)
	api.settings:setNumber(keys.speed, 2)
	t:aeq(speed.get(), 2, 0.000001)
end

function test.cheat_only_scroll_and_offset_controls_follow_cheats(t)
	local api = FakeGameApi()
	local sections = SettingsSections.build(api)
	t:eq(findElement(sections, "Tempo factor"), nil)
	t:eq(findElement(sections, "Input offset:"), nil)
	-- The key bindings button is not a cheat control: it is always there.
	t:assert(findElement(sections, "Layout:"), "key bindings button without cheats")

	api.settings:setBoolean(Settings.keys.misc.enable_cheats, true)
	sections = SettingsSections.build(api)
	local tempo_factor = assert(findElement(sections, "Tempo factor"))
	tempo_factor.set("maximum")
	t:eq(api.settings:getChoice(Settings.keys.gameplay.tempo_factor), "maximum")

	local input_offset = assert(findElement(sections, "Input offset:"))
	input_offset.set(0.01)
	t:aeq(api.settings:getNumber(Settings.keys.gameplay.offset_input), 0.01, 0.000001)
end

function test.offsets_are_bound(t)
	local api = FakeGameApi()
	local sections = SettingsSections.build(api)
	local keys = Settings.keys.gameplay

	local universal = assert(findElement(sections, "Universal offset:"))
	t:aeq(universal.value, api.settings:getNumber(keys.offset_audio_mode.bass_sample), 0.000001)
	universal.set(0.012)
	t:aeq(api.settings:getNumber(keys.offset_audio_mode.bass_sample), 0.012, 0.000001)
	t:aeq(api.settings:getNumber(keys.offset_audio_mode.bass_fx_tempo), 0.012, 0.000001)

	local osu = assert(findElement(sections, "osu"))
	t:aeq(osu.value, 0.02, 0.000001)
	osu.set(-0.02)
	t:aeq(api.settings:getNumber(keys.offset_format.osu), -0.02, 0.000001)

	local stepmania = assert(findElement(sections, "sm"))
	t:aeq(stepmania.value, -0.05, 0.000001)
end

function test.user_interface_dropdown_switches_theme(t)
	local api = FakeGameApi()
	local chosen, reloaded
	api.app.getUserInterfaces = function()
		return {{name = "osu_ui_reborn", display_name = "osu! UI Reborn"}, {name = "rizu", display_name = "Rizu"}}
	end
	api.app.setUserInterface = function(_, name)
		chosen = name
	end
	api.app.requestReload = function()
		reloaded = true
	end
	api.settings:setString(Settings.keys.user_interface, "osu_ui_reborn")

	local sections = SettingsSections.build(api)
	local dropdown = assert(findElement(sections, "User interface:"))
	t:eq(dropdown.value, "osu_ui_reborn")
	t:eq(dropdown.options[1].label, "osu! UI Reborn")
	t:eq(dropdown.options[2].value, "rizu")

	dropdown.set("rizu")
	t:eq(chosen, "rizu")
	t:assert(reloaded)
end

function test.no_unbound_settings_remain(t)
	local api = FakeGameApi()
	local config = PackageConfig(FakeFilesystem(), "config.json")
	-- Cheats on, so the conditional scroll and offset settings are built too.
	api.settings:setBoolean(Settings.keys.misc.enable_cheats, true)
	local sections = SettingsSections.build(api, config)

	local section_names, labels = {}, {}
	for _, section in ipairs(sections) do
		section_names[#section_names + 1] = section.name
		for _, group in ipairs(section.groups) do
			t:assert(#group.elements > 0, section.name .. "/" .. group.name .. " is empty")
			for _, element in ipairs(group.elements) do
				labels[element.label] = true
				if element.type == "button" then
					t:assert(element.action ~= nil, element.label .. " has no action")
				else
					t:assert(element.get ~= nil and element.set ~= nil, element.label .. " is not bound")
					t:assert(element.type == "checkbox" or element.type == "slider" or element.type == "dropdown",
						element.label .. " has an unsupported type")
				end
			end
		end
	end
	t:tdeq(section_names, {"General", "Graphics", "Gameplay", "Audio", "Input"})

	for _, label in ipairs({"Email", "Sign In", "Auto update", "MSAA:", "Show FPS counter",
		"Resolution:", "Taiko SV", "Background dim:", "Current skin:", "Visual offset:", "Leaderboard:",
		"Recalculate cache"}) do
		t:eq(labels[label], nil, label)
	end
end

function test.language_dropdown_is_bound(t)
	local api = FakeGameApi()
	local config = PackageConfig(FakeFilesystem(), "config.json")
	local sections = SettingsSections.build(api, config)
	local keys = PackageConfig.keys

	local dropdown = assert(findElement(sections, "Select language:"))
	t:eq(dropdown.value, "en.txt")
	t:eq(dropdown.options[1].label, "English")
	t:eq(dropdown.options[1].value, "en.txt")
	t:eq(dropdown.options[2].label, "Español")
	t:eq(dropdown.options[2].value, "es.txt")

	dropdown.set("es.txt")
	t:eq(config:getString(keys.language), "es.txt")
	t:eq(dropdown.get(), "es.txt")

	-- A language that is gone falls back to English on read.
	config:setString(keys.language, "xx.txt")
	t:eq(dropdown.get(), "en.txt")
	t:assert(dropdown.refresh_options ~= nil, "options refresh on show")
end

return test
