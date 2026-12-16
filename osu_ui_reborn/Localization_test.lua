local Resources = require("osu_ui_reborn.Resources")
local Localization = require("osu_ui_reborn.Localization")

-- Headless runs have no real filesystem in the FakeLove stub: read the
-- package's files from the working tree instead.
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

function test.english_is_the_default(t)
	local localization = Localization()
	t:eq(localization:get("General_Cancel"), "Cancel")
	t:eq(localization:get("Menu_GeneralInformation"):format(3, "01:02", "12:30"),
		"You have 3 beatmaps available!\nRizu has been running for 01:02.\nIt is currently 12:30.")
	t:eq(localization:get("No_Such_Key"), "No_Such_Key", "a missing key reads as itself")
end

function test.spanish_overrides_english_and_falls_back(t)
	local localization = Localization("es.txt")
	t:eq(localization:get("General_Cancel"), "Cancelar")
	-- A key only en.txt has keeps its English text.
	t:eq(localization:get("Options_OtherGames_OsuSkins"), "Display skins from osu!")
	-- An unknown file is English too, not an error.
	t:eq(Localization("xx.txt"):get("General_Cancel"), "Cancel")
end

function test.languages_come_from_list(t)
	local languages = Localization.languages()
	t:eq(#languages, 2)
	t:eq(languages[1].name, "English")
	t:eq(languages[1].filepath, "en.txt")
	t:eq(languages[2].name, "Español")
	t:eq(languages[2].filepath, "es.txt")
end

return test
