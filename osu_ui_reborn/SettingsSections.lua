local ScrollSpeed = require("rizu.gameplay.ScrollSpeed")
local Settings = require("rizu.config.Settings")

local Localization = require("osu_ui_reborn.Localization")
local PackageConfig = require("osu_ui_reborn.Config")
local SkinFiles = require("osu_ui_reborn.SkinFiles")

---@class osu_ui_reborn.SettingsSections.Element
---@field type "checkbox"|"slider"|"dropdown"|"button"
---@field label string
---@field tooltip string? Lines break only at "\n".
---@field value any Current value, initialised from get() and written through set(). Unused by buttons.
---@field get (fun(): any)? Reads the real value of the setting.
---@field set (fun(value: any))? Writes the real value of the setting.
---@field button string? Button text of a button element.
---@field action fun()? Runs when a button element is clicked.
---@field min number? Slider range.
---@field max number?
---@field step number?
---@field format (fun(value: number): string)? Slider value text.
---@field options osu_ui_reborn.views.Dropdown.Option[]? Dropdown items.
---@field refresh_options (fun(): osu_ui_reborn.views.Dropdown.Option[])? Re-reads dropdown items when the panel shows.

---@class osu_ui_reborn.SettingsSections.Group
---@field name string
---@field elements osu_ui_reborn.SettingsSections.Element[]

---@class osu_ui_reborn.SettingsSections.Section
---@field name string
---@field icon string FontAwesome glyph.
---@field groups osu_ui_reborn.SettingsSections.Group[]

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

---@param api rizu.api.GameApi
---@param config osu_ui_reborn.Config?
---@param on_open_bindings fun()? Opens the gameplay key binding modal from the Input section's button.
---@param localization osu_ui_reborn.Localization?
---@return osu_ui_reborn.SettingsSections.Section[]
local function build(api, config, on_open_bindings, localization)
	localization = localization or Localization()
	---@param key string
	---@return string
	local function t(key)
		return localization:get(key)
	end
	local settings = api.settings
	local audio_keys = Settings.keys.audio
	local gameplay_keys = Settings.keys.gameplay
	local graphics_keys = Settings.keys.graphics
	local misc_keys = Settings.keys.misc
	-- Tempo factor and input offset only take effect while cheats are enabled, as in the default UI.
	local cheats_enabled = settings:getBoolean(misc_keys.enable_cheats)

	---@param label string
	---@param key string
	---@param format (fun(value: number): string)?
	---@return osu_ui_reborn.SettingsSections.Element
	local function boundSlider(label, key, format)
		local definition = settings:getDefinition(key)
		local function read()
			return settings:getNumber(key)
		end
		return {type = "slider", label = label, min = definition.min, max = definition.max, step = definition.step,
			format = format, get = read, set = function(value) settings:setNumber(key, value) end, value = read()}
	end

	---@param label string
	---@param get fun(): any
	---@param set fun(value: any)
	---@return osu_ui_reborn.SettingsSections.Element
	local function boundCheckbox(label, get, set)
		return {type = "checkbox", label = label, get = get, set = set, value = get()}
	end

	---@param label string
	---@param key string
	---@return osu_ui_reborn.SettingsSections.Element
	local function settingCheckbox(label, key)
		return boundCheckbox(label,
			function() return settings:getBoolean(key) end,
			function(value) settings:setBoolean(key, value) end)
	end

	---@param label string
	---@param options osu_ui_reborn.views.Dropdown.Option[]
	---@param get fun(): any
	---@param set fun(value: any)
	---@return osu_ui_reborn.SettingsSections.Element
	local function boundDropdown(label, options, get, set)
		return {type = "dropdown", label = label, options = options, get = get, set = set, value = get()}
	end

	local general_groups = {
		{name = "User interface", elements = {}},
	}
	do
		local interface_options = {}
		for _, user_interface in ipairs(api.app:getUserInterfaces()) do
			interface_options[#interface_options + 1] = {label = user_interface.display_name, value = user_interface.name}
		end
		general_groups[1].elements[1] = boundDropdown("User interface:", interface_options,
			function() return settings:getString(Settings.keys.user_interface) end,
			function(value)
				api.app:setUserInterface(value)
				api.app:requestReload()
			end)
	end
	-- Bound to the package config when there is one (the panel in game).
	if config then
		-- The boards are re-read every time the panel shows: they are not
		-- known yet when the screens are built, before connecting.
		local function statsOptions()
			local options = {{label = "Hidden", value = "hidden"}, {label = "Local", value = "local"}}
			for _, board in ipairs(api.online:getLeaderboards()) do
				options[#options + 1] = {label = ("Online: %s"):format(board.name), value = ("online:%d"):format(board.id)}
			end
			return options
		end
		local stats_element = boundDropdown("Player statistics:", statsOptions(),
			function() return config:getString(PackageConfig.keys.stats_source) end,
			function(value) config:setString(PackageConfig.keys.stats_source, value) end)
		stats_element.refresh_options = statsOptions
		general_groups[#general_groups + 1] = {name = t("Options_SongSelect"), elements = {stats_element}}
	end

	local graphics_groups = {
		{name = t("Options_Graphics_Renderer"), elements = {
			boundDropdown(t("Options_Graphics_Vsync"), {{label = t("Options_Graphics_Enabled"), value = 1},
					{label = t("Options_Graphics_Disabled"), value = 0},
					{label = t("Options_Graphics_Adaptive"), value = -1}},
				function() return settings:getNumber(graphics_keys.vsync) end,
				function(value) settings:setNumber(graphics_keys.vsync, value) end),
			boundSlider(t("Options_Graphics_FrameLimiter"), graphics_keys.fps, function(v) return ("%i FPS"):format(v) end),
			settingCheckbox(t("Options_Graphics_FrameLimiter_Unlim"), graphics_keys.unlimited_fps),
			settingCheckbox(t("Options_Graphics_VsyncInMenus"), graphics_keys.vsync_on_select),
		}},
	}
	-- The skin list is the gameplay skin registry's osu! skins: it scans
	-- userdata/skins and userdata/dlc/skins_osu and reads each skin.ini name.
	-- Changing the value reloads the sprites in UserInterface, not here.
	if config then
		local function skinOptions()
			local options = {{label = "Default", value = ""}}
			for _, skin in ipairs(api.skins:getList("osu", "1osu")) do
				if skin.format == "osu" then
					options[#options + 1] = {label = SkinFiles.shorten(skin.name, 36), value = skin.path}
				end
			end
			return options
		end
		local function readSkin()
			local value = config:getString(PackageConfig.keys.ui_skin)
			for _, option in ipairs(skinOptions()) do
				if option.value == value then return value end
			end
			return ""
		end
		local skin_element = boundDropdown(t("Options_Graphics_UISkin"), skinOptions(), readSkin,
			function(value) config:setString(PackageConfig.keys.ui_skin, value) end)
		skin_element.refresh_options = skinOptions
		graphics_groups[#graphics_groups + 1] = {name = t("Options_TabSkin"), elements = {
			skin_element,
			boundDropdown(t("Options_Graphics_Visualizer"), {
					{label = "osu!stable (2016)", value = "stable"},
					{label = "osu!lazer", value = "lazer"},
				}, function() return config:getString(PackageConfig.keys.spectrum_mode) end,
				function(value) config:setString(PackageConfig.keys.spectrum_mode, value) end),
		}}
	end
	-- The language list comes from resources/localization/list.lua, as in the
	-- legacy panel. Changing it rebuilds the screens in UserInterface.
	if config then
		local function languageOptions()
			local options = {} ---@type osu_ui_reborn.views.Dropdown.Option[]
			for _, language in ipairs(Localization.languages()) do
				options[#options + 1] = {label = language.name, value = language.filepath}
			end
			return options
		end
		local function readLanguage()
			local value = config:getString(PackageConfig.keys.language)
			for _, option in ipairs(languageOptions()) do
				if option.value == value then return value end
			end
			return "en.txt"
		end
		local language_element = boundDropdown(t("Options_Graphics_SelectLanguage"), languageOptions(), readLanguage,
			function(value) config:setString(PackageConfig.keys.language, value) end)
		language_element.refresh_options = languageOptions
		graphics_groups[#graphics_groups + 1] = {name = t("Options_Graphics_Language"), elements = {language_element}}
	end

	-- The scroll speed slider shows the value in the chosen type's scale, as in the default UI.
	---@type osu_ui_reborn.SettingsSections.Element
	local speed_element
	local function syncSpeedElement()
		local speed_type = settings:getChoice(gameplay_keys.speed_type)
		local range = assert(ScrollSpeed.ranges[speed_type])
		speed_element.min = range[1]
		speed_element.max = range[2]
		speed_element.step = range[3]
		speed_element.value = ScrollSpeed.toDisplay(speed_type, settings:getNumber(gameplay_keys.speed))
	end
	speed_element = {
		type = "slider",
		label = t("Options_Gameplay_ScrollSpeedLol"),
		format = function(value)
			local speed_type = settings:getChoice(gameplay_keys.speed_type)
			return assert(ScrollSpeed.formats[speed_type]):format(value)
		end,
		get = function()
			syncSpeedElement()
			return speed_element.value
		end,
		set = function(value)
			local speed_type = settings:getChoice(gameplay_keys.speed_type)
			settings:setNumber(gameplay_keys.speed, ScrollSpeed.toCanonical(speed_type, value))
		end,
	}
	syncSpeedElement()

	local scroll_elements = {
		boundDropdown(t("Options_Gameplay_ScrollSpeedType"), {{label = "osu!", value = "osu"}, {label = "Rizu", value = "default"}},
			function() return settings:getChoice(gameplay_keys.speed_type) end,
			function(value)
				settings:setChoice(gameplay_keys.speed_type, value)
				syncSpeedElement()
			end),
	}
	if cheats_enabled then
		scroll_elements[#scroll_elements + 1] = boundDropdown(t("Options_Gameplay_TempoFactor"),
			{{label = t("Options_Gameplay_Average"), value = "average"}, {label = t("Options_Gameplay_Primary"), value = "primary"},
				{label = t("Options_Gameplay_Minimum"), value = "minimum"}, {label = t("Options_Gameplay_Maximum"), value = "maximum"}},
			function() return settings:getChoice(gameplay_keys.tempo_factor) end,
			function(value) settings:setChoice(gameplay_keys.tempo_factor, value) end)
	end
	scroll_elements[#scroll_elements + 1] = speed_element
	scroll_elements[#scroll_elements + 1] = boundCheckbox(t("Options_Gameplay_ConstantScrollSpeed"),
		function() return api.play:getToggle("constant_scroll") end,
		function(value) api.play:setToggle("constant_scroll", value) end)
	scroll_elements[#scroll_elements + 1] = settingCheckbox(t("Options_Gameplay_ScaleScrollSpeedWithRate"), gameplay_keys.scale_speed)

	-- Both playback modes are kept in sync, as in the default UI's offset section.
	local universal_offset = boundSlider(t("OptionsOffsetWizard_UniversalOffset"), gameplay_keys.offset_audio_mode.bass_sample, ms)
	universal_offset.set = function(value)
		settings:setNumber(gameplay_keys.offset_audio_mode.bass_sample, value)
		settings:setNumber(gameplay_keys.offset_audio_mode.bass_fx_tempo, value)
	end

	local input_offset_elements = {}
	if cheats_enabled then
		input_offset_elements[#input_offset_elements + 1] =
			boundSlider(t("Options_Input_InputOffset"), gameplay_keys.offset_input, ms)
	end
	-- The layout button opens the key binding modal, as in the legacy panel.
	local layout_elements = {{
		type = "button", label = "Layout:", button = "Key bindings",
		action = on_open_bindings or function() end, value = nil,
	}}

	-- Bound values are re-read from the settings on every build and on every show of the panel
	-- (see SettingsOverlay:refreshBound).
	local sections = {
		{name = t("Options_TabGeneral"), icon = "\u{f013}", groups = general_groups},
		{name = t("Options_TabGraphics"), icon = "\u{f108}", groups = graphics_groups},
		{name = t("Options_TabGameplay"), icon = "\u{f10c}", groups = {
			{name = t("Options_Gameplay_ScrollSpeed"), elements = scroll_elements},
		}},
		{name = t("Options_TabAudio"), icon = "\u{f026}", groups = {
			{name = t("Options_Audio_Volume"), elements = {
				boundSlider(t("Options_Audio_Master"), audio_keys.volume_master, percent),
				boundSlider(t("Options_Audio_Music"), audio_keys.volume_music, percent),
				boundSlider(t("Options_Audio_Effect"), audio_keys.volume_keysounds, percent),
				boundSlider(t("Options_Audio_UserInterface"), audio_keys.volume_ui, percent),
			}},
			{name = t("Options_Audio_Offset"), elements = {
				universal_offset,
			}},
			{name = t("Options_Audio_ChartFormatOffsets"), elements = {
				boundSlider("osu", gameplay_keys.offset_format.osu, ms),
				boundSlider("qua", gameplay_keys.offset_format.quaver, ms),
				boundSlider("sm", gameplay_keys.offset_format.stepmania, ms),
				boundSlider("ksh", gameplay_keys.offset_format.ksm, ms),
			}},
		}},
	}
	local input_groups = {{name = "Layout", elements = layout_elements}}
	if #input_offset_elements > 0 then
		input_groups[#input_groups + 1] = {name = t("Options_Audio_Offset"), elements = input_offset_elements}
	end
	sections[#sections + 1] = {name = t("Options_TabInput"), icon = "\u{f11b}", groups = input_groups}
	return sections
end

---@class osu_ui_reborn.SettingsSections
---@field build fun(api: rizu.api.GameApi, config: osu_ui_reborn.Config?, on_open_bindings: fun()?, localization: osu_ui_reborn.Localization?): osu_ui_reborn.SettingsSections.Section[]
local SettingsSections = {build = build}

return SettingsSections
