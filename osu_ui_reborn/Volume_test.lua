local decibel = require("decibel")
local VolumeOverlay = require("osu_ui_reborn.views.VolumeOverlay")

local test = {}

---@param t testing.T
function test.linear_step_is_five_percent(t)
	t:aeq(VolumeOverlay.steppedValue(0.5, 1, false), 0.55, 0.000001)
	t:aeq(VolumeOverlay.steppedValue(0.5, -1, false), 0.45, 0.000001)
	t:aeq(VolumeOverlay.steppedValue(0.98, 1, false), 1, 0.000001, "clamped at full")
	t:aeq(VolumeOverlay.steppedValue(0.02, -1, false), 0, 0.000001, "clamped at zero")
end

---@param t testing.T
function test.logarithmic_step_is_one_decibel(t)
	local at_minus_20_db = decibel.lf_to_f(-20)
	t:aeq(VolumeOverlay.steppedValue(at_minus_20_db, 1, true), decibel.lf_to_f(-19), 0.000001)
	t:aeq(VolumeOverlay.steppedValue(at_minus_20_db, -1, true), decibel.lf_to_f(-21), 0.000001)
	t:aeq(VolumeOverlay.steppedValue(1, 1, true), 1, 0.000001, "clamped at full")
	t:aeq(VolumeOverlay.steppedValue(0, -1, true), 0, 0.000001, "zero does not go negative")
	t:aeq(VolumeOverlay.steppedValue(0, 1, true), decibel.lf_to_f(-59), 0.000001,
		"zero rises from the -60 dB floor")
end

return test
