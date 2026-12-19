local View = require("gui.View")
local Painter = require("gui.Painter")
local Image = require("ui.views.Image")
local ModifierModel = require("sphere.models.ModifierModel")

local BackButton = require("osu_ui_reborn.views.BackButton")
local DiffTable = require("osu_ui_reborn.views.DiffTable")
local Label = require("osu_ui_reborn.views.Label")
local MouseBlocker = require("osu_ui_reborn.views.MouseBlocker")
local PlayerInfo = require("osu_ui_reborn.views.PlayerInfo")
local Resources = require("osu_ui_reborn.Resources")
local SelectLogo = require("osu_ui_reborn.views.SelectLogo")
local Spectrum = require("osu_ui_reborn.views.Spectrum")
local SpriteButton = require("osu_ui_reborn.views.SpriteButton")

local BOTTOM_HEIGHT = 101

---@class osu_ui_reborn.views.BottomBar.Callbacks
---@field on_back fun()
---@field on_mods fun()
---@field on_random fun()
---@field on_options fun()
---@field on_play fun()

---Song select's bottom bar: back, mode, mods, random and options buttons,
---the player card, the difficulty table and the mods line.
---@class osu_ui_reborn.views.BottomBar : gui.View
---@operator call: osu_ui_reborn.views.BottomBar
---@field api rizu.api.GameApi
---@field logo osu_ui_reborn.views.SelectLogo
---@field player_info osu_ui_reborn.views.PlayerInfo
---@field diff_table osu_ui_reborn.views.DiffTable
---@field mods_line osu_ui_reborn.views.Label
local BottomBar = View + {}

---@param ui osu_ui_reborn.UserInterface
---@param callbacks osu_ui_reborn.views.BottomBar.Callbacks
function BottomBar:new(ui, callbacks)
	View.new(self)
	self.api = ui.api
	self:anchorFixed(0, 0, 0, BOTTOM_HEIGHT):fillWidth(0, 0):setAlignmentY(1)

	self:add(Image(Resources.sprites["songselect-bottom"], "fit")):anchorFill(0, 0, 0, 0)
	self:add(MouseBlocker()):anchorFill(0, 0, 0, 0)

	self:add(BackButton(Resources.getFont(20), callbacks.on_back)):setAlignment(0, 1)

	-- The logo under the player card and footer buttons, over the bar's mouse
	-- blocker: osu!stable draws it at depth 0.9/0.91 (card 0.92, buttons
	-- 0.95+), the legacy plugin in the bottom container at z=0.1 under the
	-- buttons. Centered 64 from the right and 49 from the bottom edge.
	local logo_width, logo_height = Resources.sprites.logo:getDimensions()
	self.logo = self:add(SelectLogo(callbacks.on_play, function() return ui:getBeat() end))
	self.logo:setAlignment(1, 1):addPosition(logo_width / 2 - 64, logo_height / 2 - 49)
	-- Child of the logo, so the ring rides its hover scale.
	self.logo:add(Spectrum(self.api.media, ui.config, logo_width * 0.47)):setAlignment(0.5, 0.5)

	-- Under the footer buttons: osu!stable draws the user card at depth 0.92,
	-- the buttons at 0.95+, and the legacy plugin had the card at z=0.29 under
	-- the buttons' z=0.3+. Oversized decorative button sprites (which may bake
	-- their own card artwork) therefore draw over the card's text.
	-- Its bottom is 4 below the screen's, as in the legacy osu_ui.
	self.player_info = self:add(PlayerInfo(self.api.online, self.api.scores, ui.config))
	self.player_info:setAlignment(0, 1):addPosition(624, 4)

	local mode_icon = Resources.sprites["mode-mania-small"]
	local mode_width, mode_height = mode_icon:getDimensions()
	self:add(SpriteButton(Resources.sprites["selection-mode"], Resources.sprites["selection-mode-over"])):setAlignment(0, 1)
		:addPosition(224, 0)
	-- Additive over the mode button, as osu!stable's mode sprite is; the
	-- footer buttons' own sprites stay plain alpha.
	local mode_icon_view = self:add(Image(mode_icon)):setAlignment(0, 1)
		:addPosition(224 + 46 - mode_width / 2, -(56 - mode_height / 2))
	mode_icon_view:setDraw(function()
		Painter.setColorRgb(1, 1, 1)
		love.graphics.setBlendMode("add")
		mode_icon:draw()
		love.graphics.setBlendMode("alpha")
	end)
	self:add(SpriteButton(Resources.sprites["selection-mods"], Resources.sprites["selection-mods-over"], callbacks.on_mods)):setAlignment(0, 1)
		:addPosition(316, 0)
	self:add(SpriteButton(Resources.sprites["selection-random"], Resources.sprites["selection-random-over"], callbacks.on_random)):setAlignment(0, 1)
		:addPosition(393, 0)
	self:add(SpriteButton(Resources.sprites["selection-options"], Resources.sprites["selection-options-over"], callbacks.on_options)):setAlignment(0, 1)
		:addPosition(470, 0)

	-- Children of the bottom bar, as in the legacy screen, so they slide with it on entry and exit.
	-- Alignment is to the bar's bottom edge, which is the screen's: the same offsets as on the root.
	self.diff_table = self:add(DiffTable())
	self.diff_table:setAlignment(0, 1):addPosition(5, -105)

	local mods_x = 104 + 290
	local font = Resources.getFont(41)
	self.mods_line = self:add(Label(font, "", {1, 1, 1, 0.75}))
	-- 633 from the top of the 768-high space; the bar's top edge is at 667, i.e. -34 from it.
	self.mods_line:setSize(500, font:getHeight()):setAlignment(0, 0):addPosition(mods_x, -34)
end

---Shows the active mutators and rate, as the legacy mods line.
function BottomBar:syncModsLine()
	local play = self.api.play
	local mods = ModifierModel:getString(play:getMutators())
	local rate = play:getRate()
	if rate ~= 1 then
		mods = ("%gx %s"):format(rate, mods)
	end
	self.mods_line:setText(mods)
end

return BottomBar
