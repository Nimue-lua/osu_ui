---@class osu_ui_reborn.SettingsSections.Element
---@field type "checkbox"|"slider"|"dropdown"|"textbox"|"button"|"text"
---@field label string
---@field tooltip string? Lines break only at "\n".
---@field value any Placeholder state until the options are connected to the config.
---@field min number? Slider range.
---@field max number?
---@field step number?
---@field format (fun(value: number): string)? Slider value text.
---@field options osu_ui_reborn.views.Dropdown.Option[]? Dropdown items.
---@field password boolean? Textbox hides its text.
---@field color gui.Color? Button color.
---@field on_click fun()? Button action.

---@class osu_ui_reborn.SettingsSections.Group
---@field name string
---@field elements osu_ui_reborn.SettingsSections.Element[]

---@class osu_ui_reborn.SettingsSections.Section
---@field name string
---@field icon string FontAwesome glyph.
---@field groups osu_ui_reborn.SettingsSections.Group[]

local RED = {0.91, 0.19, 0, 1}
local PINK = {0.84, 0.38, 0.47, 1}

---@param v number
---@return string
local function percent(v)
	return ("%i%%"):format(v * 100 + 0.5)
end

---@param v number
---@return string
local function ms(v)
	return ("%dms"):format(v * 1000)
end

---@param v number
---@return string
local function seconds(v)
	return ("%0.01f seconds"):format(v)
end

---@param label string
---@param value boolean
---@param tooltip string?
---@return osu_ui_reborn.SettingsSections.Element
local function checkbox(label, value, tooltip)
	return {type = "checkbox", label = label, value = value, tooltip = tooltip}
end

---@param label string
---@param value number
---@param min number
---@param max number
---@param step number
---@param format (fun(value: number): string)?
---@return osu_ui_reborn.SettingsSections.Element
local function slider(label, value, min, max, step, format)
	return {type = "slider", label = label, value = value, min = min, max = max, step = step, format = format}
end

---@param label string
---@param labels string[] Option labels; each option's value is its label.
---@param value string?
---@return osu_ui_reborn.SettingsSections.Element
local function dropdown(label, labels, value)
	local options = {}
	for i, text in ipairs(labels) do
		options[i] = {label = text, value = text}
	end
	return {type = "dropdown", label = label, options = options, value = value or labels[1]}
end

---@param label string
---@param color gui.Color?
---@return osu_ui_reborn.SettingsSections.Element
local function button(label, color)
	return {type = "button", label = label, color = color}
end

---@param label string
---@param value string?
---@param password boolean?
---@return osu_ui_reborn.SettingsSections.Element
local function textbox(label, value, password)
	return {type = "textbox", label = label, value = value or "", password = password}
end

---@param label string
---@return osu_ui_reborn.SettingsSections.Element
local function text(label)
	return {type = "text", label = label}
end

-- Module state, so placeholder values survive the screen rebuilds on window resize.
---@type osu_ui_reborn.SettingsSections.Section[]
local SettingsSections = {
	{name = "General", icon = "\u{f013}", groups = {
		{name = "Sign in", elements = {
			textbox("Email"),
			textbox("Password", "", true),
			button("Sign In"),
			button("Create an account"),
		}},
		{name = "Language", elements = {
			dropdown("Select language:", {"English", "Español", "Русский", "日本語"}),
		}},
		{name = "Updates", elements = {
			checkbox("Auto update", true),
			text("Rizu is up-to-date!"),
			button("Open Rizu folder"),
		}},
		{name = "Main menu", elements = {
			checkbox("Disable intro", false),
			checkbox("Menu tips", true),
		}},
		{name = "Song select", elements = {
			dropdown("Difficulty calculator:", {"ENPS", "OSU", "MSD", "USER"}, "MSD"),
			slider("Background dim:", 0.3, 0, 1, 0.01, percent),
			checkbox("Display difficulty table", true),
			checkbox("Show thumbnails", false),
			checkbox("Beatmap preview", true),
			checkbox("Precise rates (0.025x)", false),
		}},
		{name = "Result screen", elements = {
			slider("Background dim:", 0.5, 0, 1, 0.01, percent),
			checkbox("Always display scores", false),
			checkbox("Display judgment name", true),
			checkbox("Display difficulty and rate", true),
			checkbox("Display hit graph", true),
		}},
	}},
	{name = "Graphics", icon = "\u{f108}", groups = {
		{name = "Renderer", elements = {
			dropdown("MSAA:", {"0", "1", "2", "4"}),
			dropdown("Vsync:", {"Enabled", "Disabled", "Adaptive"}, "Disabled"),
			slider("Frame limiter:", 240, 64, 1024, 4, function(v) return ("%i FPS"):format(v) end),
			checkbox("Unlimited FPS", false),
			checkbox("Show FPS counter", false),
			checkbox("Vsync in menus", true),
		}},
		{name = "Layout", elements = {
			dropdown("Resolution:", {"1280x720", "1366x768", "1600x900", "1920x1080", "2560x1440"}, "1920x1080"),
			dropdown("Fullscreen type", {"Desktop", "Exclusive"}),
			checkbox("Fullscreen mode", false),
		}},
		{name = "Details", elements = {
			checkbox("Copy screenshots to clipboard", false),
			checkbox("Background video", true),
			checkbox("Background image", true),
			checkbox("Enable blur", false),
			slider("Blur quality", 0.3, 0.1, 0.7, 0.01, function(v) return ("%0.02f"):format(v) end),
		}},
	}},
	{name = "Gameplay", icon = "\u{f10c}", groups = {
		{name = "Screen", elements = {
			checkbox("Gameplay letterboxing", false, "Always use the full native resolution but display gameplay in a"
				.. " smaller centered portion of the screen.\nUseful to get the low latency of full screen with a"
				.. " smaller game resolution."),
			slider("Background dim:", 0.8, 0, 1, 0.01, percent),
		}},
		{name = "Scroll speed", elements = {
			dropdown("Scroll speed type:", {"osu!", "Rizu"}),
			dropdown("Tempo factor", {"Average", "Primary", "Minimum", "Maximum"}),
			slider("Scroll speed:", 25, 1, 40, 1, function(v) return ("%0.02f"):format(v) end),
			checkbox("Constant scroll speed", false),
			checkbox("Taiko SV", false),
			checkbox("Scale scroll speed with rate", false),
		}},
		{name = "Scoring", elements = {
			checkbox("Override score system", false),
			checkbox("Nearest input", false),
			dropdown("Score system:", {"osu!mania V1", "osu!mania V2", "Etterna", "Quaver", "LR2"}),
			slider("Judgement:", 8, 0, 10, 0.1, function(v) return ("OD %g"):format(v) end),
		}},
		{name = "Timings", elements = {
			slider("Preparation time", 1, 0.5, 3, 0.1, seconds),
			slider("Time before restart", 0.5, 0, 3, 0.1, seconds),
			slider("Time before pause", 0, 0, 3, 0.1, seconds),
		}},
		{name = "Health", elements = {
			dropdown("Action on fail:", {"None", "Pause", "Quit"}),
			slider("Max health:", 20, 1, 100, 1),
			checkbox("Auto shift", false),
		}},
	}},
	{name = "Audio", icon = "\u{f026}", groups = {
		{name = "Volume", elements = {
			slider("Master:", 1, 0, 1, 0.01, percent),
			slider("Music:", 0.8, 0, 1, 0.01, percent),
			slider("Effect:", 0.8, 0, 1, 0.01, percent),
			slider("User Interface:", 0.5, 0, 1, 0.01, percent),
			checkbox("Rate changes pitch", false, "Changing the speed of the music will also change its pitch."),
			checkbox("Auto key sound", false, "Hitsounds play in perfect sync with the music,\nno matter how early"
				.. " or late you press a note."),
			checkbox("MIDI constant volume", false),
			checkbox("Mute game when game window is not focused", false),
		}},
		{name = "Device", elements = {
			slider("Update period:", 5, 1, 50, 1),
			slider("Buffer length:", 10, 1, 50, 1),
			slider("Adjust rate:", 0.1, 0, 1, 0.01, function(v) return ("%0.02f"):format(v) end),
			button("Apply"),
			button("Reset"),
		}},
		{name = "Offset adjustment", elements = {
			slider("Universal offset:", 0, -0.3, 0.3, 0.001, ms),
		}},
		{name = "Offset adjustment for chart formats", elements = {
			slider("osu", 0, -0.3, 0.3, 0.001, ms),
			slider("qua", 0, -0.3, 0.3, 0.001, ms),
			slider("sm", 0, -0.3, 0.3, 0.001, ms),
			slider("ksh", 0, -0.3, 0.3, 0.001, ms),
		}},
	}},
	{name = "Skin", icon = "\u{f1fc}", groups = {
		{name = "Skin", elements = {
			dropdown("Current skin:", {"[4K] Default", "[4K] osu!", "[7K] Default", "[7K] osu!"}),
			button("Preview gameplay", PINK),
			button("Change skin settings"),
			button("Open current skin folder"),
			slider("LN shortening:", 0, -300, 0, 10, function(v) return ("%ims"):format(v) end),
		}},
		{name = "Cursor", elements = {
			slider("Cursor size:", 1, 0.1, 2, 0.01, function(v) return ("%0.02fx"):format(v) end),
			slider("Trail density:", 10, 1, 30, 1),
			slider("Trail quality:", 100, 10, 400, 10),
			slider("Trail lifetime:", 5, 1, 10, 1),
			dropdown("Trail style:", {"Vanishing", "Shrinking"}),
			checkbox("Show trail", true),
		}},
		{name = "3D camera", elements = {
			text("Controls:\nF9 - enter camera mode.\nF10 - reset\nWASD - forward/left/right/back.\nSHIFT/SPACE - up/down."
				.. "\nLeft mouse button - rotate"),
			checkbox("Enable 3D camera", false),
			checkbox("Allow rotation of X coordinate", false),
			checkbox("Allow rotation of Y coordinate", false),
		}},
	}},
	{name = "Input", icon = "\u{f11b}", groups = {
		{name = "Keyboard", elements = {
			button("Rizu layout"),
			checkbox("Threaded input", false),
		}},
		{name = "Offset adjustment", elements = {
			slider("Input offset:", 0, -0.3, 0.3, 0.001, ms),
			slider("Visual offset:", 0, -0.3, 0.3, 0.001, ms),
			checkbox("Multiply input offset by music speed", false),
			checkbox("Multiply visual offset by music speed", false),
		}},
	}},
	{name = "Online", icon = "\u{f0ac}", groups = {
		{name = "Online", elements = {
			dropdown("Leaderboard:", {"Global", "Friends", "Country"}),
		}},
	}},
	{name = "Maintenance", icon = "\u{f0ad}", groups = {
		{name = "Other", elements = {
			textbox("Offline nickname", "Guest"),
			button("Apply"),
		}},
		{name = "Maintenance", elements = {
			button("Recalculate cache", RED),
			button("Recalculate scores", RED),
		}},
	}},
}

return SettingsSections
