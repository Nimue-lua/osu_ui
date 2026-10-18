local View = require("gui.View")

---An invisible view that keeps pointer input from reaching the views below it.
---@class osu_ui_reborn.views.MouseBlocker : gui.View
---@operator call: osu_ui_reborn.views.MouseBlocker
local MouseBlocker = View + {}

function MouseBlocker:new()
	View.new(self)
	self.handles_mouse_input = true
end

function MouseBlocker:onMouseDown()
	return true
end

function MouseBlocker:onMouseUp()
	return true
end

function MouseBlocker:onScroll()
	return true
end

---@param e gui.MouseClickEvent
function MouseBlocker:onMouseClick(e)
	return true
end

return MouseBlocker
