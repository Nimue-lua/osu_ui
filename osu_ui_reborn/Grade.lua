---osu! grade letters for an accuracy of any judging system, from the legacy osu_ui's Scoring.
local Grade = {}

-- Lowest accuracy of X, S, A, B and C; anything below is D. osu!mania's own rule.
local osu = {1, 0.95, 0.9, 0.8, 0.7}

-- The other systems' grades mapped to the osu! letter they stand for:
-- Etterna AAAA, Quaver SS and LR2 AAA are X; Etterna AA and LR2 AA are S.
local thresholds = {
	osuod = osu,
	etternaj = {0.99955, 0.93, 0.85, 0.8, 0.7},
	quaver = {0.99, 0.95, 0.9, 0.8, 0.7},
	bmsrank = {0.8888, 0.7777, 0.6666, 0.5555, 0.4444},
}

local letters = {"X", "S", "A", "B", "C"}

---@param system string? A timing system name, see `rizu.api.Play.TimingSystem`. Others use osu!'s rule.
---@param accuracy number 0..1
---@return "X"|"S"|"A"|"B"|"C"|"D"
function Grade.get(system, accuracy)
	local t = thresholds[system] or osu
	if accuracy >= t[1] then return "X" end
	for i = 2, #t do
		if accuracy > t[i] then return letters[i] end
	end
	return "D"
end

return Grade
