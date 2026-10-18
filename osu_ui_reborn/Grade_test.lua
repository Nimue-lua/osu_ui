local Grade = require("osu_ui_reborn.Grade")

local test = {}

function test.osu_mania(t)
	t:eq(Grade.get("osuod", 1), "X")
	t:eq(Grade.get("osuod", 0.96), "S")
	t:eq(Grade.get("osuod", 0.95), "A", "S needs more than 95%")
	t:eq(Grade.get("osuod", 0.75), "C")
	t:eq(Grade.get("osuod", 0.5), "D")
end

function test.other_systems(t)
	t:eq(Grade.get("etternaj", 0.9996), "X")
	t:eq(Grade.get("etternaj", 0.95), "S")
	t:eq(Grade.get("bmsrank", 0.9), "X")
	t:eq(Grade.get("bmsrank", 0.7), "A")
	t:eq(Grade.get("sphere", 0.92), "A", "systems without grades use osu!'s")
	t:eq(Grade.get(nil, 0.99), "S")
end

return test
