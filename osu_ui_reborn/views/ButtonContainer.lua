local View = require("gui.View")
local TweenValue = require("gui.anim.TweenValue")

local LogoButton = require("osu_ui_reborn.views.LogoButton")
local Resources = require("osu_ui_reborn.Resources")

local WIDTH = 800
local HEIGHT = 500
local PARALLAX = 0.008
local SLIDE_DISTANCE = 200
local HIDDEN_BUTTON_X = -300
local VISIBLE_BUTTON_X = 0

---@class osu_ui_reborn.views.ButtonContainer : gui.View
---@operator call: osu_ui_reborn.views.ButtonContainer
---@field progress gui.anim.TweenValue
---@field first_menu gui.View
---@field second_menu gui.View
---@field first_progress gui.anim.TweenValue
---@field second_progress gui.anim.TweenValue
local ButtonContainer = View + {}

---@param parent gui.View
---@param definitions {name: string, y: number, on_click: fun()?}[]
local function addMenu(parent, definitions)
	for _, definition in ipairs(definitions) do
		local name = definition.name
		local button = LogoButton(
			Resources.sprites["menu-button-" .. name],
			Resources.sprites["menu-button-" .. name .. "-over"],
			definition.on_click
		)
		button:setPosition(HIDDEN_BUTTON_X, definition.y)
		parent:add(button)
	end
end

---@param callbacks {freeplay: fun()?, multiplayer: fun()?, edit: fun()?, options: fun()?, exit: fun()?, menu_changed: fun(menu: "first"|"second")?}?
function ButtonContainer:new(callbacks)
	View.new(self)
	callbacks = callbacks or {}
	-- The clipped region starts at the logo center and extends to the right.
	self:setSize(WIDTH, HEIGHT):setAlignment(0.5, 0.5):addPosition(WIDTH / 2, 0)
	self:setClip(true)
	self.progress = TweenValue({duration = 0.35, easing = "outQuad"})
	self.first_progress = TweenValue({value = 1, duration = 0.35, easing = "outQuad"})
	self.second_progress = TweenValue({duration = 0.35, easing = "outQuad"})
	self:setOpacity(0)

	self.first_menu = self:add(View())
	self.first_menu:setSize(WIDTH, HEIGHT)
	addMenu(self.first_menu, {
		{name = "play", y = 48, on_click = function()
			self:showSecondMenu()
			if callbacks.menu_changed then callbacks.menu_changed("second") end
		end},
		{name = "edit", y = 152, on_click = callbacks.edit},
		{name = "options", y = 257, on_click = callbacks.options},
		{name = "exit", y = 360, on_click = callbacks.exit},
	})

	self.second_menu = self:add(View())
	self.second_menu:setSize(WIDTH, HEIGHT):setOpacity(0):setEnabled(false)
	addMenu(self.second_menu, {
		{name = "freeplay", y = 105, on_click = callbacks.freeplay},
		{name = "multiplayer", y = 205, on_click = callbacks.multiplayer},
		{name = "back", y = 305, on_click = function()
			self:showFirstMenu()
			if callbacks.menu_changed then callbacks.menu_changed("first") end
		end},
	})

	self:setEnabled(false)
end

function ButtonContainer:showFirstMenu()
	self.first_menu:setEnabled(true)
	self.second_menu:setEnabled(false)
	self.first_progress:configure({duration = 0.35})
	self.second_progress:configure({duration = 0.25})
	self.first_progress:set(1)
	self.second_progress:set(0)
end

function ButtonContainer:showSecondMenu()
	self.first_menu:setEnabled(false)
	self.second_menu:setEnabled(true)
	self.first_progress:configure({duration = 0.25})
	self.second_progress:configure({duration = 0.35})
	self.first_progress:set(0)
	self.second_progress:set(1)
end

---@param open boolean
function ButtonContainer:setOpen(open)
	self.progress:set(open and 1 or 0)
	self:setEnabled(open)
	if not open then
		self:showFirstMenu()
	end
end

---@param menu gui.View
---@param progress number
local function updateMenu(menu, progress)
	menu:setOpacity(math.max(0, math.min(1, progress)))
	local offset = HIDDEN_BUTTON_X + (VISIBLE_BUTTON_X - HIDDEN_BUTTON_X) * progress
	for _, button in ipairs(menu.children) do
		button:setOffset(offset - HIDDEN_BUTTON_X, 0)
	end
end

---@param dt number
function ButtonContainer:update(dt)
	local progress = self.progress:update(dt)
	self:setOpacity(math.max(0, math.min(1, progress)))
	-- The active tier must follow the outer reveal too. Otherwise the first
	-- tier starts at its final local position while only the container moves.
	updateMenu(self.first_menu, self.first_progress:update(dt) * progress)
	updateMenu(self.second_menu, self.second_progress:update(dt) * progress)

	local mouse_x, mouse_y = love.mouse.getPosition()
	local screen = assert(self.screen)
	local logical_x, logical_y = screen.root.world_transform:inverseTransformPoint(mouse_x, mouse_y)
	local center_x = screen.root.width / 2
	local center_y = screen.root.height / 2
	self:setOffset(
		(center_x - logical_x) * PARALLAX - progress * SLIDE_DISTANCE,
		(center_y - logical_y) * PARALLAX
	)
end

return ButtonContainer
