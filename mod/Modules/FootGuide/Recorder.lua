-- FootGuide Recorder: works out which foot a player used for each step,
-- using only what a dance pad reports (which panels are pressed and when),
-- plus a known starting stance. Also reads/writes the player's own footing.
--
-- Pure Lua 5.1 (no game dependencies), so it can be tested with simulated
-- dancers (tests/recorder.lua).
--
-- How it decides: it keeps a handful of guesses ("hypotheses") about where
-- each foot is, each with a probability. When a step is completed, every
-- guess is extended by every way that step could have been taken, scored by
--   * how natural that footing is (the solver's step costs), and
--   * evidence from the pad:
--       - a foot still standing on a held panel didn't make this step;
--       - a foot that let go of its panel just before the press probably did.
-- The most likely chain of guesses is the recorded footing, so a clear clue a
-- few steps later can fix an earlier doubtful step. The probability of the
-- best guess is the "confidence"; when it drops too low the player is asked
-- to recalibrate (stand on the start panels again).

local Solver = ...
local Recorder = {}

Recorder.Params = {
	TEMPERATURE = 120,   -- solver cost per unit of log-likelihood (how much "natural footing" counts)
	-- Jumps: the pad can't tell which foot landed where, and landing a jump
	-- with the feet crossed is rare, so that's considered less likely.
	-- (Kept below PLANTED, so a planted foot always outweighs it.)
	CROSSED_JUMP = 2,
	PLANTED     = 12,    -- log-penalty: a foot standing on a held panel made the step (outweighs any footing preference)
	LIFTED      = 1.5,   -- log-bonus: the foot that let go of its panel just before is the one that moved
	SOON        = 0.35,  -- seconds: how recent a release counts as "just before"
	BEAM        = 24,    -- guesses kept
	THRESHOLD   = 0.6,   -- confidence below this for LOW_STEPS steps in a row: ask to recalibrate
	LOW_STEPS   = 3,
	VERY_LOW    = 0.3,   -- ...or below this at any step
	UNSURE      = 0.8,   -- steps decided with less certainty than this are marked "?"
}

local function Contains(list, x)
	for _, v in ipairs(list) do if v == x then return true end end
	return false
end

function Recorder.New(layoutName)
	local stepper = Solver.NewStepper(layoutName)
	if not stepper then return nil end
	local rec = {
		stepper = stepper, layout = stepper.layout,
		held = {}, pressedAt = {}, releasedAt = {},
		final = {},        -- [row] = { feet =, certainty = } for segments closed by a recalibration
		beams = {},        -- [row] = the guesses after that row (for certainty)
		calibrations = 0,
	}
	setmetatable(rec, { __index = Recorder })
	rec:Calibrate(0)
	rec.calibrations = 0   -- (counts the player's calibrations, not this setup)
	return rec
end

-- The panels the player must stand on to (re)calibrate: left foot, right foot.
function Recorder:StartPanels()
	return self.layout.start[1], self.layout.start[2]
end

function Recorder:IsInStartStance()
	local a, b = self:StartPanels()
	return self.held[a] == true and self.held[b] == true
end

function Recorder:Press(col, t)
	self.held[col], self.pressedAt[col] = true, t
	self.firstPress = self.firstPress or t
end

function Recorder:Release(col, t)
	self.held[col], self.releasedAt[col] = false, t
end

-- Feet are known again: on the start panels.
function Recorder:Calibrate(t)
	self:CloseSegment()
	self.hyps = { { state = self.stepper.StartState(), logp = 0 } }
	self.confidence = 1
	self.lowSteps = 0
	self.lastRowTime = nil
	self.lastDecision = t
	self.firstPress = nil
	self.calibrations = self.calibrations + 1
end

-- Evidence from the pad for "this step was taken this way" (log-likelihood).
function Recorder:Evidence(state, nextState, cols)
	local P = Recorder.Params
	local score = 0
	for _, f in ipairs({ "l", "r" }) do
		local moved
		if f == "l" then moved = nextState.last % 2 == 1 else moved = nextState.last >= 2 end
		local planted, lifted = false, false
		for _, c in ipairs(state[f].cols or {}) do
			if not Contains(cols, c) then
				if self.held[c] then planted = true end
			end
			local rel = self.releasedAt[c]
			if rel and rel >= (self.lastDecision or -math.huge) and not self.held[c]
			and rel >= (self.firstPress or rel) - P.SOON then
				lifted = true
			end
		end
		if moved then
			if planted then score = score - P.PLANTED end
			if lifted then score = score + P.LIFTED end
		elseif lifted then
			score = score - P.LIFTED * 0.5   -- let go but didn't land: maybe just hovering
		end
	end
	return score
end

-- A step was completed: `row` (from Solver.BuildRows) at song time row.time,
-- index `i`. Returns the most likely feet for it ("L", "R", "LR"...) and the
-- current confidence.
function Recorder:Step(i, row, t)
	local P = Recorder.Params
	local cols = {}
	for _, note in ipairs(row.notes) do cols[#cols+1] = note.col end
	local dt = self.lastRowTime and (row.time - self.lastRowTime) or 10

	local byKey, list = {}, {}
	for _, h in ipairs(self.hyps) do
		for _, o in ipairs(self.stepper:Options(h.state, row, dt)) do
			local logp = h.logp - o.cost / P.TEMPERATURE + self:Evidence(h.state, o.state, cols)
			if o.state.last == 3 and o.state.l.x > o.state.r.x + 1e-6 then logp = logp - P.CROSSED_JUMP end
			local key = o.state.l.id .. "," .. o.state.r.id .. "," .. o.state.last
			local cur = byKey[key]
			if not cur or logp > cur.logp then
				local hyp = { state = o.state, logp = logp, prev = h, feet = o.feet, row = i }
				if cur then
					for k, v in pairs(hyp) do cur[k] = v end
				else
					byKey[key] = hyp
					list[#list+1] = hyp
				end
			end
		end
	end
	if #list == 0 then return nil, self.confidence end

	table.sort(list, function(a, b) return a.logp > b.logp end)
	for j = #list, P.BEAM + 1, -1 do list[j] = nil end
	local top, total = list[1].logp, 0
	for _, h in ipairs(list) do
		h.logp = h.logp - top          -- keep numbers small
		h.p = math.exp(h.logp)
		total = total + h.p
	end
	for _, h in ipairs(list) do h.p = h.p / total end

	self.hyps = list
	self.beams[i] = list
	-- Confidence: how likely the feet are where the best guess puts them
	-- (guesses that differ only in history agree on that).
	local best = list[1].state
	local conf = 0
	for _, h in ipairs(list) do
		if h.state.l.id == best.l.id and h.state.r.id == best.r.id then conf = conf + h.p end
	end
	self.confidence = conf
	self.lowSteps = (conf < P.THRESHOLD) and self.lowSteps + 1 or 0
	self.lastRowTime = row.time
	self.lastDecision = t
	self.firstPress = nil
	return list[1].feet, self.confidence
end

-- True when the player should recalibrate: confidence has stayed low for a
-- few steps (one doubtful step, like a jump, usually sorts itself out on the
-- next steps), or dropped very low.
function Recorder:NeedsRecalibration()
	local P = Recorder.Params
	return self.lowSteps >= P.LOW_STEPS or self.confidence < P.VERY_LOW
end

-- Where the feet probably are now (placements), for drawing.
function Recorder:BestState()
	return self.hyps[1].state
end

-- How sure we are about a row's feet, given the guesses kept at that row.
local function Certainty(beam, feet)
	local p = 0
	for _, h in ipairs(beam or {}) do
		if h.feet == feet then p = p + h.p end
	end
	return p
end

-- Fixes the footing of the current segment (since the last calibration)
-- from its most likely chain of guesses.
function Recorder:CloseSegment()
	local h = self.hyps and self.hyps[1]
	while h and h.row do
		self.final[h.row] = { feet = h.feet, certainty = Certainty(self.beams[h.row], h.feet) }
		h = h.prev
	end
end

-- The recorded footing so far: { [row] = { feet =, certainty =, unsure = bool } }.
function Recorder:Footing()
	self:CloseSegment()
	local out = {}
	for row, d in pairs(self.final) do
		out[row] = { feet = d.feet, certainty = d.certainty, unsure = d.certainty < Recorder.Params.UNSURE }
	end
	return out
end

-- ---------------------------------------------------------------------------
-- Saving the player's own footing
--
-- One file per chart, in ITGmania's Save folder:
--   FootGuide custom footing 1
--   chart <key>
--   <row> <beat> <feet> <flag>       flag: "." recorded, "?" unsure, "!" set by hand
-- Rows not listed are left to the solver.

local function Hash(s)
	local h = 5381
	for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
	-- (hex by hand: some Lua builds can't %x a number this big)
	local hex = ""
	for _ = 1, 8 do
		local d = math.floor(h % 16)
		hex = ("0123456789abcdef"):sub(d + 1, d + 1) .. hex
		h = math.floor(h / 16)
	end
	return hex
end

function Recorder.FileName(chartKey)
	return "/Save/FootGuide/custom-" .. Hash(chartKey) .. ".txt"
end

-- footing: { [row] = { feet =, flag = } }
function Recorder.Serialize(chartKey, footing, rows)
	local lines = { "FootGuide custom footing 1", "chart " .. chartKey }
	for i, row in ipairs(rows) do
		local f = footing[i]
		if f and f.feet then
			lines[#lines+1] = ("%d %.4f %s %s"):format(i, row.beat, f.feet, f.flag or ".")
		end
	end
	return table.concat(lines, "\n") .. "\n"
end

-- Returns { [row] = { feet =, flag = } }, skipping lines that don't match
-- the chart any more (e.g. the simfile was edited).
function Recorder.Parse(text, chartKey, rows)
	if not text or not text:find("^FootGuide custom footing 1") then return nil end
	local key = text:match("\nchart ([^\n]*)")
	if key ~= chartKey then return nil end
	local footing, count = {}, 0
	for i, beat, feet, flag in text:gmatch("\n(%d+) ([%-%d%.]+) ([LR?]+) ([%.%?!])") do
		i, beat = tonumber(i), tonumber(beat)
		local row = rows[i]
		if row and math.abs(row.beat - beat) < 1e-3 and #feet == #row.notes then
			footing[i] = { feet = feet, flag = flag }
			count = count + 1
		end
	end
	return count > 0 and footing or nil
end

-- ---------------------------------------------------------------------------
-- Parts of a chart the player marked to practise
--
--   FootGuide sections 1
--   chart <key>
--   <first measure> <last measure> <footing style key>     (measures counted from 0)

function Recorder.SectionsFileName(chartKey)
	return "/Save/FootGuide/sections-" .. Hash(chartKey) .. ".txt"
end

-- marks: { { first =, last =, style = }, ... }
function Recorder.SerializeSections(chartKey, marks)
	local lines = { "FootGuide sections 1", "chart " .. chartKey }
	for _, m in ipairs(marks) do
		lines[#lines+1] = ("%d %d %s"):format(m.first, m.last, m.style or "standard")
	end
	return table.concat(lines, "\n") .. "\n"
end

function Recorder.ParseSections(text, chartKey)
	local marks = {}
	if not text or not text:find("^FootGuide sections 1") then return marks end
	if text:match("\nchart ([^\n]*)") ~= chartKey then return marks end
	for first, last, style in text:gmatch("\n(%d+) (%d+) (%w+)") do
		marks[#marks+1] = { first = tonumber(first), last = tonumber(last), style = style }
	end
	table.sort(marks, function(a, b) return a.first < b.first end)
	return marks
end

-- The forced-feet table Solver.Solve takes, from a footing.
function Recorder.Forced(footing)
	local forced = {}
	for i, f in pairs(footing or {}) do forced[i] = f.feet end
	return forced
end

return Recorder
