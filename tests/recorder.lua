-- Tests the foot tracker (Recorder.lua) with simulated dancers.
--   node tests/run.js tests/recorder.lua [simfile] [difficulty]
--
-- A simulated dancer follows a known footing ("truth") and produces the pad
-- presses/releases a real dancer would:
--   rest: each foot stays on its panel (keeping it pressed) until it moves
--   tap:  every panel is let go 80ms after it's hit, feet hover in between
-- When the tracker asks to recalibrate, the dancer stands on the start panels.

local Solver = assert(load(READ(ROOT .. "Modules/FootGuide/Solver.lua"), "@Solver.lua"))()
local Recorder = assert(load(READ(ROOT .. "Modules/FootGuide/Recorder.lua"), "@Recorder.lua"))(Solver)

local pass, fail = 0, 0
local function Check(ok, msg)
	if ok then pass = pass + 1 else fail = fail + 1 end
	print((ok and "PASS " or "FAIL ") .. msg)
end

-- ---------------------------------------------------------------- chart
local file = ARGS[1] or "C:/Games/ITGmania/Songs/Albumix 3.III/Could It Be You/Could It Be You.sm"
local difficulty = ARGS[2] or "Challenge"
local text = assert(READ(file), "can't read " .. file)
local noteData = assert(Solver.ExtractNoteData(text, file:match("[^.]+$"), "dance-single", difficulty, "",
	function(d) return d end), "chart not found")
local bpm = tonumber(text:match("#BPMS:%s*[%d%.]+=([%d%.]+)"))
local notes = Solver.ParseNotes(noteData, 4)
for _, n in ipairs(notes) do
	n.time = n.beat * 60 / bpm
	if n.endBeat then n.endTime = n.endBeat * 60 / bpm end
end
local rows = Solver.BuildRows(notes)
print(("%s %s: %d steps"):format(file:match("([^/]+)$"), difficulty, #rows))

local function FeetOf(row)
	local s = ""
	for _, n in ipairs(row.notes) do s = s .. (n.foot or "?") end
	return s
end

-- ---------------------------------------------------------------- simulated dancer
local function Dance(truth, how)
	local rec = Recorder.New("dance-single")
	local a, b = rec:StartPanels()
	local on = { L = { a }, R = { b } }        -- panels each foot is on
	local pending = {}                          -- scheduled releases { col, time }
	local function Flush(before)
		table.sort(pending, function(x, y) return x.time < y.time end)
		while pending[1] and pending[1].time < before do
			local e = table.remove(pending, 1)
			if rec.held[e.col] then rec:Release(e.col, e.time) end
		end
	end
	local function Stand(t)
		-- (re)calibrate: both feet onto the start panels
		Flush(math.huge)
		for c = 1, 4 do if rec.held[c] then rec:Release(c, t - 0.3) end end
		rec:Press(a, t - 0.2); rec:Press(b, t - 0.2)
		on = { L = { a }, R = { b } }
		rec:Calibrate(t - 0.1)
	end
	Stand(-1)

	-- Pad events happen in real time; recalibrating pauses the song, so every
	-- later step happens a little later in real time than in song time.
	local offset = 0
	local recalibrations = 0
	for i, row in ipairs(rows) do
		local t = row.time + offset
		Flush(t - 0.1)
		local feet = FeetOf(truth.rows[i])
		local new = { L = {}, R = {} }
		for j, n in ipairs(row.notes) do
			local f = feet:sub(j, j)
			if new[f] then table.insert(new[f], n.col) end
		end
		for _, f in ipairs({ "L", "R" }) do
			local g = (f == "L") and "R" or "L"
			if #new[f] > 0 then
				-- lift off: this foot leaves its panels; on a footswitch the other foot makes room
				for _, c in ipairs(on[f]) do if rec.held[c] then rec:Release(c, t - 0.1) end end
				for _, c in ipairs(new[f]) do
					for k = #on[g], 1, -1 do
						if on[g][k] == c then
							if rec.held[c] then rec:Release(c, t - 0.12) end
							table.remove(on[g], k)
						end
					end
				end
			end
		end
		for _, f in ipairs({ "L", "R" }) do
			for _, c in ipairs(new[f]) do rec:Press(c, t) end
		end
		local _, confidence = rec:Step(i, row, t + 0.01)
		for _, f in ipairs({ "L", "R" }) do
			if #new[f] > 0 then
				local placement = (f == "L") and truth.rows[i].L or truth.rows[i].R
				on[f] = {}
				for _, c in ipairs(placement.cols) do on[f][#on[f]+1] = c end
			end
		end
		if how == "tap" then
			for _, n in ipairs(row.notes) do
				pending[#pending+1] = { col = n.col, time = n.endTime and (n.endTime + offset) or (t + 0.08) }
			end
		end
		if rec:NeedsRecalibration() then
			recalibrations = recalibrations + 1
			Stand(t + 0.5)
			offset = offset + 1.0
		end
	end

	local got = rec:Footing()
	local right, unsure, unsureWrong, sureWrong = 0, 0, 0, 0
	for i in ipairs(rows) do
		local truthFeet = FeetOf(truth.rows[i])
		local g = got[i]
		local ok = g and g.feet == truthFeet
		if ok then right = right + 1 end
		if g and g.unsure then
			unsure = unsure + 1
			if not ok then unsureWrong = unsureWrong + 1 end
		elseif not ok then
			sureWrong = sureWrong + 1
		end
	end
	return {
		accuracy = right / #rows, recalibrations = recalibrations, unsure = unsure,
		sureWrong = sureWrong, unsureWrong = unsureWrong,
	}
end

for _, styleKey in ipairs({ "standard", "forward", "footswitch" }) do
	local truth = Solver.Solve(rows, "dance-single", nil, Solver.StyleByKey(styleKey).weights)
	for _, how in ipairs({ "rest", "tap" }) do
		local r = Dance(truth, how)
		print(("  dancer %-4s, real footing %-10s: %5.1f%% right, %2d recalibrations, %3d marked '?' (%d of them wrong), %d wrong but not marked"):format(
			how, styleKey, 100 * r.accuracy, r.recalibrations, r.unsure, r.unsureWrong, r.sureWrong))
		-- What a pad can and can't tell apart:
		--  * resting dancers: a foot standing on its panel keeps it held, so the
		--    footing is nearly always clear (a footswitch vs a jack can still look
		--    the same);
		--  * tapping dancers: feet hover between steps, so the pad says nothing
		--    about which foot came down. Natural footing is still recognised, but
		--    unusual choices (e.g. deliberate doublesteps through a spin) look
		--    exactly like the natural footing on the pad. That's what the "?"
		--    marks and the editor are for; those cases are reported, not checked.
		if how == "rest" then
			Check(r.accuracy >= 0.90, ("resting dancer, %s footing: at least 90%% right"):format(styleKey))
			Check(r.sureWrong <= #rows * 0.06, ("resting dancer, %s footing: at most 6%% wrong without a '?'"):format(styleKey))
		elseif styleKey == "standard" then
			Check(r.accuracy >= 0.90, "tapping dancer, natural footing: at least 90% right")
			Check(r.sureWrong <= #rows * 0.06, "tapping dancer, natural footing: at most 6% wrong without a '?'")
		end
		if how == "rest" then
			Check(r.recalibrations <= #rows / 60, ("resting dancer, %s footing: at most one recalibration per 60 steps"):format(styleKey))
		end
	end
end

-- ---------------------------------------------------------------- saving
local footing = { [1] = { feet = "L", flag = "." }, [2] = { feet = FeetOf(Solver.Solve(rows, "dance-single").rows[2]), flag = "?" } }
local saved = Recorder.Serialize("chart-key", footing, rows)
local back = Recorder.Parse(saved, "chart-key", rows)
Check(back and back[1].feet == "L" and back[2].flag == "?", "footing survives saving and loading")
Check(Recorder.Parse(saved, "another-chart", rows) == nil, "a footing saved for another chart isn't loaded")
Check(Recorder.FileName("chart-key"):find("^/Save/FootGuide/custom%-%x+%.txt$") ~= nil, "file name: " .. Recorder.FileName("chart-key"))

-- Forced footing: the solver follows it.
local forced = {}
local free = Solver.Solve(rows, "dance-single")
for i, row in ipairs(free.rows) do
	local f = FeetOf(row)
	forced[i] = (i % 7 == 3 and #f == 1) and ((f == "L") and "R" or "L") or f   -- flip every 7th single step
end
local followed = Solver.Solve(rows, "dance-single", nil, nil, forced)
local same = 0
for i, row in ipairs(followed.rows) do if FeetOf(row) == forced[i] then same = same + 1 end end
Check(same >= #rows * 0.99, ("the solver follows a forced footing (%d of %d steps)"):format(same, #rows))

print(string.format("%d passed, %d failed", pass, fail))
