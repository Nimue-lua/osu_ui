local SettingsSearch = require("osu_ui_reborn.SettingsSearch")

local test = {}

local function sections()
	local vsync = {type = "dropdown", label = "Vsync:", options = {{label = "Adaptive", value = -1}}}
	local fps = {type = "checkbox", label = "Show FPS counter", tooltip = "Frames per second"}
	local renderer = {name = "Renderer", elements = {vsync, fps}}
	local master = {type = "slider", label = "Master:"}
	local volume = {name = "Volume", elements = {master}}
	local graphics = {name = "Graphics", groups = {renderer}}
	local audio = {name = "Audio", groups = {volume}}
	return {graphics, audio}, graphics, renderer, vsync, fps, audio, master
end

function test.empty_query_shows_everything(t)
	local all, graphics, renderer, vsync, fps, audio, master = sections()
	local visible, any = SettingsSearch.filter(all, "")
	t:assert(any)
	for _, node in ipairs({graphics, renderer, vsync, fps, audio, master}) do
		t:assert(visible[node])
	end
end

function test.element_match_shows_its_parents_only(t)
	local all, graphics, renderer, vsync, fps, audio = sections()
	local visible = SettingsSearch.filter(all, "FPS")
	t:assert(visible[fps])
	t:assert(visible[renderer])
	t:assert(visible[graphics])
	t:assert(not visible[vsync])
	t:assert(not visible[audio])
end

function test.tooltips_and_options_match(t)
	local all, _, _, vsync, fps = sections()
	t:assert(SettingsSearch.filter(all, "per second")[fps])
	t:assert(SettingsSearch.filter(all, "adaptive")[vsync])
end

function test.section_match_shows_all_of_it(t)
	local all, _, _, vsync, fps, audio = sections()
	local visible = SettingsSearch.filter(all, "graph")
	t:assert(visible[vsync])
	t:assert(visible[fps])
	t:assert(not visible[audio])
end

function test.no_match(t)
	local all = sections()
	local visible, any = SettingsSearch.filter(all, "zzz")
	t:assert(not any)
	t:assert(next(visible) == nil)
end

function test.query_is_plain_text(t)
	local all = sections()
	local _, any = SettingsSearch.filter(all, "(")
	t:assert(not any)
end

return test
