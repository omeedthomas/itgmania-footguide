-- FootGuide Trainer: the actors for ScreenFootGuideTrainer.
--
-- Pick a section of the chart (the trickiest 2-measure stretches are listed
-- first). The song plays and the notes scroll up to a line; the music pauses
-- whenever a step reaches the line and you haven't hit it yet. (Only a song
-- with no music file falls back to simply waiting at every step.)
-- The arrows are coloured by note type like in the game (red 4ths, blue
-- 8ths, yellow 16ths...) with the foot on a badge, beat lines show the
-- rhythm, and holds/rolls are drawn as bars in the colour of the foot
-- holding them (the pad shows a held panel too, so you can see why the
-- other foot takes the steps around it).
-- Each step is demonstrated on a big pad: the moving foot slides along a
-- dotted path to where it lands, and for footswitches the foot already on
-- the panel visibly lifts off as the other one lands.
--
-- Select while practising marks the part you're on (this measure and the one
-- before) as a section of its own, remembered with the footing you were
-- using. Select on the section list turns the metronome on/off: it ticks on
-- the beat (and keeps the tempo while the music waits for your step).
--
-- "Your footing" (top of the list): record your own footing by dancing the
-- chart (the pad presses tell the tracker in Recorder.lua where your feet
-- are), fix it step by step in the editor, and then practise it like any
-- other footing.
--
-- Loaded by Modules/FootGuide.lua, which passes in shared helpers.

local ctx = ...
local Solver, Recorder = ctx.Solver, ctx.Recorder
local StartAnalysis, TECHS = ctx.StartAnalysis, ctx.TECHS
local PadDef, SetupPad, Arrow, Disc, FootColor = ctx.PadDef, ctx.SetupPad, ctx.Arrow, ctx.Disc, ctx.FootColor
local ROTATION, TechColor, WarnColor = ctx.ROTATION, ctx.TechColor, ctx.WarnColor

local SECTION_MEASURES = 2
local MAX_SECTIONS     = 7
local MENU_ITEMS       = MAX_SECTIONS + 2   -- + "Your footing" and "Whole chart"
local UPCOMING         = 6      -- rows in the step-by-step "next steps" list
local MAX_COLS         = 8
local DOTS_PER_FOOT    = 6
local DEMO_PERIOD      = 1.6    -- seconds per loop of the move demonstration
local LANE_NOTES       = 32     -- pooled arrows for the music lane
local LANE_HOLDS       = 16     -- pooled hold/roll bodies
local LANE_LINES       = 24     -- pooled beat lines
local LANE_PX_PER_SEC  = 150
local PRE_ROLL         = 2.0    -- seconds of music before a section's first step
local EARLY_WINDOW     = 0.5    -- presses this early (seconds) count in music mode

local GoodColor = color("#69f0ae")
local DIR_WORD  = { Left = "LEFT", Down = "DOWN", Up = "UP", Right = "RIGHT" }
local FOOT_WORD = { L = "LEFT", R = "RIGHT" }
local BUTTON_COL = { Left = 1, Down = 2, Up = 3, Right = 4 }

local function SoundPath(group, name)
	local ok, path = pcall(function() return THEME:GetPathS(group, name) end)
	return ok and path or nil
end
local SND_GOOD = SoundPath("ScreenEdit", "AddNote")
local SND_BAD  = SoundPath("Common", "invalid")
local SND_DONE = SoundPath("Common", "start")
local SND_TICK   = SoundPath("ScreenEdit", "assist tick")   -- metronome beat
local SND_ACCENT = SoundPath("MenuTimer", "tick")           -- metronome: first beat of a measure
local function Play(path) if path then SOUND:PlayOnce(path) end end

-- Note types, coloured like the arrows in the game: where a note sits in
-- the beat (on the beat = 4th, halfway = 8th, a quarter of the way = 16th...).
local QUANTS = {
	{ div = 1,  name = "4th",  color = color("#ff3b3b") },
	{ div = 2,  name = "8th",  color = color("#3b7bff") },
	{ div = 3,  name = "12th", color = color("#b04bff") },
	{ div = 4,  name = "16th", color = color("#ffe03b") },
	{ div = 6,  name = "24th", color = color("#ff5ad2") },
	{ div = 8,  name = "32nd", color = color("#ff9a2e") },
	{ div = 12, name = "48th", color = color("#3be8ff") },
	{ div = 16, name = "64th", color = color("#5aff5a") },
}
local QUANT_OTHER = { div = 48, name = "192nd", color = color("#a0a0a0") }
local function Quant(beat)
	local frac = (beat or 0) - math.floor(beat or 0)
	for _, q in ipairs(QUANTS) do
		local x = frac * q.div
		if math.abs(x - math.floor(x + 0.5)) < 0.01 then return q end
	end
	return QUANT_OTHER
end

local function Now() return GetTimeSinceStart() end
local function Clamp(x, a, b) return math.max(a, math.min(b, x)) end
local function Smooth(t) return t * t * (3 - 2 * t) end
local function Plural(n, word)
	if n == 1 then return n .. " " .. word end
	return n .. " " .. word .. ((word:find("ch$") or word:find("sh$")) and "es" or "s")   -- footswitches
end
local function Covers(p, c)
	for _, pc in ipairs(p.cols or {}) do if pc == c then return true end end
	return false
end

-- ---------------------------------------------------------------------------
-- Sections

-- A section covering measures firstM..lastM (counted from 0), or nil if
-- there are no steps there.
local function MakeSection(rows, firstM, lastM, label)
	local first, last
	local counts = {}
	for i, row in ipairs(rows) do
		local m = math.floor(row.beat / 4 + 1e-6)
		if m >= firstM and m <= lastM then
			first, last = first or i, i
			for _, def in ipairs(TECHS) do
				if row.tech[def.key] then counts[def.key] = (counts[def.key] or 0) + 1 end
			end
		end
	end
	if not first then return nil end
	local detail = {}
	for _, def in ipairs(TECHS) do
		if counts[def.key] then detail[#detail+1] = Plural(counts[def.key], def.name) end
	end
	return {
		-- start a couple of steps early so your feet are set up
		first = math.max(1, first - 2), last = last,
		label = label or ("Measures %d-%d"):format(firstM + 1, lastM + 1),
		detail = table.concat(detail, ", "),
	}
end

-- The trickiest non-overlapping stretches of the chart, in chart order.
local function BuildSections(rows)
	local score = {}
	for _, row in ipairs(rows) do
		local m = math.floor(row.beat / 4 + 1e-6)
		for _, def in ipairs(TECHS) do
			if row.tech[def.key] then score[m] = (score[m] or 0) + def.weight end
		end
	end
	local candidates, seen = {}, {}
	for m in pairs(score) do
		for start = math.max(0, m - SECTION_MEASURES + 1), m do
			if not seen[start] then
				seen[start] = true
				local total = 0
				for k = start, start + SECTION_MEASURES - 1 do total = total + (score[k] or 0) end
				candidates[#candidates+1] = { start = start, score = total }
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then return a.score > b.score end
		return a.start < b.start
	end)
	local picked = {}
	for _, c in ipairs(candidates) do
		if #picked >= MAX_SECTIONS then break end
		local overlaps = false
		for _, p in ipairs(picked) do
			if c.start < p.start + SECTION_MEASURES and p.start < c.start + SECTION_MEASURES then overlaps = true end
		end
		if not overlaps then picked[#picked+1] = c end
	end
	table.sort(picked, function(a, b) return a.start < b.start end)

	local sections = {}
	for _, p in ipairs(picked) do
		local section = MakeSection(rows, p.start, p.start + SECTION_MEASURES - 1)
		if section then sections[#sections+1] = section end
	end
	table.insert(sections, 1, {
		first = 1, last = #rows, label = "Whole chart", detail = Plural(#rows, "step"),
	})
	return sections
end

-- ---------------------------------------------------------------------------
-- Alternative footings
--
-- The chart is solved once per footing style (Solver.Styles). For each
-- section we offer the alternatives whose footing differs there and that
-- actually keep their promise (e.g. "No spins" never turns your back to the
-- screen), so the player can pick an easier way through, like doublesteps
-- instead of a spin.

local STYLE_MAX_TURN = { nospin = 120, forward = 75 }   -- degrees from the screen

-- "Hard" steps, for judging whether an alternative really is easier.
local HARD = { crossover = true, spin = true, doublestep = true, jack = true }

local function Summarize(result, first, last)
	local counts, maxTurn, feet, hard = {}, 0, {}, 0
	for i = first, last do
		local row = result.rows[i]
		for _, def in ipairs(TECHS) do
			if row.tech[def.key] then counts[def.key] = (counts[def.key] or 0) + 1 end
		end
		for key in pairs(HARD) do
			if row.tech[key] then hard = hard + 1 end
		end
		maxTurn = math.max(maxTurn, math.abs(Solver.WrapDeg(row.facing or 0)))
		local f = {}
		for _, note in ipairs(row.notes) do f[#f+1] = (note.foot or "?") .. note.col end
		feet[#feet+1] = table.concat(f, ",")
	end
	local parts = {}
	for _, def in ipairs(TECHS) do
		if counts[def.key] then parts[#parts+1] = Plural(counts[def.key], def.name) end
	end
	local turn = maxTurn < 30 and "stays facing the screen"
		or ("body turns up to %d degrees"):format(math.floor(maxTurn / 5 + 0.5) * 5)
	return {
		feet = table.concat(feet, " "), maxTurn = maxTurn, counts = counts, hard = hard,
		summary = (#parts > 0 and table.concat(parts, ", ") or "no tricky steps") .. "; " .. turn,
	}
end

local function AddVariants(sections, results)
	local standard = results.standard
	for _, section in ipairs(sections) do
		local base = Summarize(standard, section.first, section.last)
		section.variants = { { style = Solver.StyleByKey("standard"), result = standard, summary = base.summary } }
		local byFeet = { [base.feet] = 1 }
		for _, style in ipairs(Solver.Styles) do
			local result = results[style.key]
			if style.key ~= "standard" and result then
				local sum = Summarize(result, section.first, section.last)
				local limit = STYLE_MAX_TURN[style.key]
				local keepsPromise = not limit or sum.maxTurn <= limit
				if style.key == "footswitch" then
					-- only worth offering if the footswitches replace something harder
					keepsPromise = (sum.counts.footswitch or 0) > 0 and sum.hard < base.hard
						and (sum.counts.doublestep or 0) <= (base.counts.doublestep or 0)
				end
				if keepsPromise then
					local variant = { style = style, result = result, summary = sum.summary }
					local same = byFeet[sum.feet]
					if not same then
						section.variants[#section.variants+1] = variant
						byFeet[sum.feet] = #section.variants
					elseif same > 1 then
						-- same footing as an earlier alternative: keep the more specific name
						section.variants[same] = variant
					end
				end
			end
		end
		section.variantIndex = 1
		-- the player's own footing, offered (and picked) first after the recommended one
		if results.custom then
			local sum = Summarize(results.custom, section.first, section.last)
			table.insert(section.variants, 2, { style = results.custom.style, result = results.custom, summary = sum.summary })
			section.variantIndex = 2
		end
	end
end

-- Every way to split a row's arrows between the feet (at most 2 per foot,
-- and two arrows for one foot only if a bracket can reach them).
local function FeetChoices(layout, cols)
	local choices = {}
	for mask = 0, 2 ^ #cols - 1 do
		local feet, byFoot, m = {}, { L = {}, R = {} }, mask
		for k = 1, #cols do
			local f = (m % 2 == 0) and "L" or "R"
			m = math.floor(m / 2)
			feet[k] = f
			table.insert(byFoot[f], cols[k])
		end
		local ok = true
		for _, list in pairs(byFoot) do
			if #list > 2 then ok = false end
			if #list == 2 then
				local a, b = layout.cols[list[1]], layout.cols[list[2]]
				if math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) > 1.5 then ok = false end
			end
		end
		if ok then choices[#choices+1] = table.concat(feet) end
	end
	table.sort(choices, function(x, y)
		-- one foot each first, then brackets
		local function score(f) local _, l = f:gsub("L", "") return math.abs(l - (#f - l)) end
		if score(x) ~= score(y) then return score(x) < score(y) end
		return x < y
	end)
	return choices
end

-- Every hold/roll in rows, in time order: { col, time, endTime, foot, kind, row }.
local function HoldsOfRows(rows)
	local holds = {}
	for i, row in ipairs(rows) do
		for _, note in ipairs(row.notes) do
			if note.endTime and note.endTime > row.time then
				holds[#holds+1] = { col = note.col, time = row.time, endTime = note.endTime, foot = note.foot,
					kind = note.kind == "roll" and "roll" or "hold", row = i }
			end
		end
	end
	return holds
end
local function HoldsOf(result) return HoldsOfRows(result.rows) end

-- Holds from rows before `time` that are still down at `time`, by column.
local function HoldingAt(holds, time)
	local holding
	for _, h in ipairs(holds) do
		if h.time >= time - 1e-4 then break end
		if h.endTime > time + 1e-4 then
			holding = holding or {}
			holding[h.col] = { foot = h.foot, kind = h.kind }
		end
	end
	return holding
end

-- ---------------------------------------------------------------------------
-- Explaining a step in words

local function PanelName(layout, col)
	local word = DIR_WORD[layout.dirs[col]]
	if #layout.cols > 4 then word = word .. (col > 4 and " (P2)" or " (P1)") end
	return word
end

local function PlacementName(layout, p)
	if not p.cols or #p.cols == 0 then return "the air" end
	local names = {}
	for _, c in ipairs(p.cols) do names[#names+1] = PanelName(layout, c) end
	return table.concat(names, " + ")
end

-- Where each foot is before row i, where it ends up, and what moves.
local function StepInfo(s, i)
	local row = s.rows[i]
	local before = s.rows[i - 1]
	local info = {
		row = row,
		from = { L = before and before.L or s.result.startL, R = before and before.R or s.result.startR },
		to = { L = row.L, R = row.R },
		moved = { L = row.movedL, R = row.movedR },
		fromFacing = before and before.facing or s.result.startFacing or 0,
		toFacing = row.facing or 0,
	}
	-- how the body was already turning on the step before (to say "keep turning")
	local twoBefore = s.rows[i - 2]
	info.prevTurn = before and (info.fromFacing - (twoBefore and twoBefore.facing or s.result.startFacing or 0)) or 0
	-- A footswitch: the foot already standing on the panel has to get off.
	for _, note in ipairs(row.notes) do
		local f = note.foot
		local g = (f == "L") and "R" or "L"
		if f and not info.moved[g] and Covers(info.from[g], note.col) then
			info.switch = { foot = f, other = g, col = note.col }
			-- where the displaced foot goes next (for the animation)
			for j = i + 1, math.min(#s.rows, i + 16) do
				local later = s.rows[j]
				if (g == "L" and later.movedL) or (g == "R" and later.movedR) then
					info.switch.next = (g == "L") and later.L or later.R
					break
				end
			end
		end
	end
	return info
end

local function Explain(s, info)
	local layout, row = s.layout, info.row
	local parts = {}
	for _, f in ipairs({ "L", "R" }) do
		if info.moved[f] then
			local from, to = PlacementName(layout, info.from[f]), PlacementName(layout, info.to[f])
			if from == to then
				parts[#parts+1] = FOOT_WORD[f] .. " foot: " .. to .. " again"
			else
				parts[#parts+1] = FOOT_WORD[f] .. " foot: " .. from .. "  >  " .. to
			end
		end
	end
	local headline = table.concat(parts, "      ")

	local how = {}
	if info.moved.L and info.moved.R then how[#how+1] = "Jump: both feet land at the same time." end
	if info.switch then
		local sw = info.switch
		how[#how+1] = ("Footswitch: lift your %s foot off %s as your %s foot lands on it."):format(
			FOOT_WORD[sw.other], PanelName(layout, sw.col), FOOT_WORD[sw.foot])
	end
	local mover = info.moved.L and "L" or "R"
	local other = (mover == "L") and "R" or "L"
	-- Is the moving foot ahead of or behind the other one, along the way the body faces?
	local fx, fy = Solver.FacingVector(info.toFacing)
	local m, o = info.to[mover], info.to[other]
	local inFront = ((m.x - o.x) * fx + (m.y - o.y) * fy) >= 0
	-- Turns are described as the turn you actually make on this step (facing
	-- angles keep counting through spins, so this is never the "long way").
	local turn = info.toFacing - info.fromFacing
	local function Side(deg) return deg < 0 and "right" or "left" end
	local function About(deg) return math.max(15, math.floor(math.abs(deg) / 15 + 0.5) * 15) end
	local function Ends(deg)   -- where the body ends up, in words
		local w = Solver.WrapDeg(deg)
		if math.abs(w) < 20 then return "facing the screen" end
		if math.abs(w) <= 65 then return "half-turned to your " .. Side(w) end
		if math.abs(w) <= 120 then return "facing the " .. Side(w) .. " wall" end
		return "with your back to the screen"
	end
	local keepGoing = info.prevTurn * turn > 0 and math.abs(info.prevTurn) >= 15
	local function Turning()
		if math.abs(turn) < 15 then return "" end
		return (", %s about %d degrees to your %s (%s)"):format(keepGoing and "still turning" or "turning",
			About(turn), Side(turn), Ends(info.toFacing))
	end
	if row.tech.crossover then
		how[#how+1] = ("Crossover: bring your %s leg %s your %s leg%s."):format(FOOT_WORD[mover],
			inFront and "across in front of" or "around behind", FOOT_WORD[other], Turning())
	end
	if row.tech.spin then
		how[#how+1] = ("Spin: %s %s (to your %s) about %d degrees, ending %s. Turn your whole body, not just your legs."):format(
			keepGoing and "keep turning" or "turn", turn < 0 and "clockwise" or "counter-clockwise", Side(turn),
			About(turn), Ends(info.toFacing))
	end
	if not row.tech.crossover and not row.tech.spin and math.abs(turn) >= 30 then
		how[#how+1] = ("Body: %s about %d degrees to your %s, ending %s."):format(
			keepGoing and "keep turning" or "turn", About(turn), Side(turn), Ends(info.toFacing))
	end
	for _, f in ipairs({ "L", "R" }) do
		local p = info.to[f]
		if info.moved[f] and p.kind == "bracket" then
			local a, b = p.cols[1], p.cols[2]
			if layout.cols[a][2] > layout.cols[b][2] then a, b = b, a end
			if layout.cols[a][2] == layout.cols[b][2] then
				how[#how+1] = ("Bracket: your %s foot covers %s and %s at once (ball of the foot across both)."):format(
					FOOT_WORD[f], PanelName(layout, a), PanelName(layout, b))
			else
				how[#how+1] = ("Bracket: %s heel on %s, toe on %s; hit both at once."):format(
					FOOT_WORD[f], PanelName(layout, a), PanelName(layout, b))
			end
		end
	end
	if row.tech.doublestep then
		if s.result.style and s.result.style.key ~= "standard" then
			how[#how+1] = ("Doublestep: your %s foot steps again. This footing does that instead of turning your body."):format(FOOT_WORD[mover])
		else
			how[#how+1] = ("Doublestep: your %s foot steps again; the other foot can't get there in time."):format(FOOT_WORD[mover])
		end
	end
	if row.tech.jack then how[#how+1] = "Jack: same foot, same arrow, again." end
	for _, note in ipairs(row.notes) do
		if note.endTime and note.foot then
			if note.kind == "roll" then
				how[#how+1] = ("Roll: keep tapping %s with your %s foot until the roll ends."):format(
					PanelName(layout, note.col), FOOT_WORD[note.foot])
			else
				how[#how+1] = ("Hold %s down with your %s foot until the hold ends."):format(
					PanelName(layout, note.col), FOOT_WORD[note.foot])
			end
		end
	end
	-- Holds from earlier rows that are still down: that foot is busy, so the
	-- other foot takes everything else.
	for _, h in ipairs(s.holds) do
		if h.time < row.time and h.endTime > row.time and h.foot then
			how[#how+1] = ("Keep %s %s with your %s foot%s."):format(
				h.kind == "roll" and "rolling" or "holding", PanelName(layout, h.col), FOOT_WORD[h.foot],
				info.moved[h.foot] and "" or " (it's busy, so the other foot takes this step)")
		end
	end
	if info.to.L.x > info.to.R.x + 1e-6 and not row.tech.crossover and not row.tech.spin then
		how[#how+1] = ("(Still crossed: you're %s.)"):format(Ends(info.toFacing))
	end
	return headline, table.concat(how, "\n")
end

-- ---------------------------------------------------------------------------

local panels = {}   -- pnShort -> controller, for input routing

local function TrainerPanel(pn)
	local pnShort = ToEnumShortString(pn)
	local s = { holds = {} }
	local W, H = 640, 440

	local af = Def.ActorFrame{
		Name = "Trainer" .. pnShort,
		InitCommand = function(self) self:visible(false) end,
	}
	local function Text(name, font, zoom, init)
		return Def.BitmapText{
			Font = font, Name = name,
			InitCommand = function(self)
				self:zoom(zoom)
				if init then init(self) end
			end,
		}
	end

	af[#af+1] = Def.Quad{ Name = "Bg", InitCommand = function(self) self:zoomto(W, H):valign(0):diffuse(0, 0, 0, 0.8) end }
	af[#af+1] = Text("Title", "Common Bold", 0.8, function(self) self:y(22):settext("FOOT GUIDE TRAINER") end)
	af[#af+1] = Text("Chart", "Common Normal", 0.65, function(self) self:y(46):diffusealpha(0.8):maxwidth(W / 0.65 - 40) end)
	af[#af+1] = Text("Status", "Common Normal", 0.8, function(self) self:y(200):wrapwidthpixels(W / 0.8 - 80) end)

	-- Section menu
	local menu = Def.ActorFrame{ Name = "Menu" }
	menu[#menu+1] = Text("Prompt", "Common Normal", 0.7, function(self)
		self:y(74):diffuse(TechColor):settext("Choose what to practice (Up/Down), then press Start")
	end)
	menu[#menu+1] = Text("About", "Common Normal", 0.6, function(self)
		self:y(98):diffusealpha(0.8):maxwidth((W - 30) / 0.6)
	end)
	menu[#menu+1] = Def.Quad{ Name = "Cursor", InitCommand = function(self) self:zoomto(W - 60, 28):diffuse(1, 1, 1, 0.12) end }
	menu[#menu+1] = Text("Footing", "Common Normal", 0.66, function(self) self:y(386):diffuse(TechColor):maxwidth((W - 30) / 0.66) end)
	menu[#menu+1] = Text("FootingInfo", "Common Normal", 0.56, function(self) self:y(403):diffusealpha(0.85):maxwidth((W - 30) / 0.56) end)
	for i = 1, MENU_ITEMS do
		menu[#menu+1] = Def.ActorFrame{
			Name = "Item" .. i,
			Text("Label", "Common Bold", 0.42, function(self) self:halign(0):x(-W / 2 + 44):maxwidth((W / 2 - 60) / 0.42) end),
			Text("Detail", "Common Normal", 0.6, function(self) self:halign(1):x(W / 2 - 44):diffusealpha(0.85):maxwidth((W / 2 - 60) / 0.6) end),
		}
	end
	af[#af+1] = menu

	-- "Your footing" choices
	local own = Def.ActorFrame{ Name = "Own" }
	own[#own+1] = Text("Heading", "Common Bold", 0.6, function(self) self:y(84):settext("YOUR FOOTING") end)
	own[#own+1] = Text("Info", "Common Normal", 0.6, function(self) self:y(112):diffusealpha(0.85):wrapwidthpixels((W - 60) / 0.6) end)
	own[#own+1] = Def.Quad{ Name = "Cursor", InitCommand = function(self) self:zoomto(W - 120, 30):diffuse(1, 1, 1, 0.12) end }
	for i = 1, 4 do
		own[#own+1] = Def.ActorFrame{
			Name = "Choice" .. i,
			Text("Label", "Common Normal", 0.75, function(self) self:maxwidth((W - 140) / 0.75) end),
		}
	end
	own[#own+1] = Text("About", "Common Normal", 0.56, function(self) self:y(370):diffuse(TechColor):wrapwidthpixels((W - 60) / 0.56) end)
	af[#af+1] = own

	-- Drill
	local dots = Def.ActorFrame{ Name = "Dots" }
	for f = 1, 2 do
		for d = 1, DOTS_PER_FOOT do
			dots[#dots+1] = Def.Quad{ Name = "Dot" .. f .. "_" .. d, InitCommand = function(self) self:zoomto(6, 6):rotationz(45):visible(false) end }
		end
	end
	local drill = Def.ActorFrame{ Name = "Drill" }
	drill[#drill+1] = Text("Instruction", "Common Bold", 0.72, function(self) self:y(76):maxwidth((W - 30) / 0.72) end)
	drill[#drill+1] = Text("Help", "Common Normal", 0.58, function(self)
		self:y(96):valign(0):diffuse(TechColor):wrapwidthpixels((W - 40) / 0.58):vertspacing(-2)
	end)
	drill[#drill+1] = PadDef("Pad", { dots })

	-- Step-by-step: list of the next few steps
	local list = Def.ActorFrame{ Name = "List" }
	list[#list+1] = Def.Quad{ Name = "Current", InitCommand = function(self) self:diffuse(1, 1, 1, 0.12) end }
	for r = 1, UPCOMING do
		local row = Def.ActorFrame{ Name = "Row" .. r }
		for c = 1, MAX_COLS do
			row[#row+1] = Def.ActorFrame{
				Name = "Note" .. c,
				Arrow(26, "Arrow"),
				Text("Letter", "Common Normal", 0.6, function(self) self:diffuse(Color.Black) end),
			}
		end
		row[#row+1] = Text("Tag", "Common Bold", 0.5, function(self) self:halign(0) end)
		list[#list+1] = row
	end
	list[#list+1] = Text("Heading", "Common Normal", 0.55, function(self) self:diffusealpha(0.7):settext("NEXT STEPS") end)
	drill[#drill+1] = list

	-- With music: notes scroll up to a line and the music waits there
	local lane = Def.ActorFrame{ Name = "Lane" }
	lane[#lane+1] = Def.Quad{ Name = "LaneBg", InitCommand = function(self) self:diffuse(1, 1, 1, 0.05) end }
	-- beat lines (brighter at the start of each measure), so you can see how
	-- many notes fall in each beat
	for k = 1, LANE_LINES do
		lane[#lane+1] = Def.Quad{ Name = "Line" .. k, InitCommand = function(self) self:visible(false) end }
	end
	for c = 1, MAX_COLS do lane[#lane+1] = Arrow(26, "Receptor" .. c) end
	-- hold/roll bodies, in the colour of the foot holding them
	for k = 1, LANE_HOLDS do
		lane[#lane+1] = Def.ActorFrame{
			Name = "Hold" .. k,
			InitCommand = function(self) self:visible(false) end,
			Def.Quad{ Name = "Body" },
			Def.Quad{ Name = "End" },
		}
	end
	-- arrows coloured by note type (like in the game), with the foot on a badge
	for k = 1, LANE_NOTES do
		lane[#lane+1] = Def.ActorFrame{
			Name = "Note" .. k,
			Arrow(26, "Arrow"),
			Def.ActorFrame{
				Name = "Badge",
				Disc(17, "Ring"),
				Disc(14, "Fill"),
				Text("Letter", "Common Bold", 0.42, function(self) self:diffuse(Color.Black) end),
			},
		}
	end
	lane[#lane+1] = Text("Heading", "Common Normal", 0.55, function(self) self:diffusealpha(0.7) end)
	lane[#lane+1] = Text("Bpm", "Common Normal", 0.5, function(self) self:diffusealpha(0.75) end)
	-- which colour is which note type (only the types in this section)
	local legend = Def.ActorFrame{ Name = "Legend" }
	legend[#legend+1] = Text("Title", "Common Normal", 0.45, function(self) self:halign(1):diffusealpha(0.7):settext("NOTES") end)
	for k = 1, #QUANTS + 1 do
		legend[#legend+1] = Def.ActorFrame{
			Name = "Item" .. k,
			Def.Quad{ Name = "Swatch", InitCommand = function(self) self:zoomto(9, 9) end },
			Text("Label", "Common Normal", 0.45, function(self) self:halign(1):x(-9) end),
		}
	end
	legend[#legend+1] = Def.ActorFrame{
		Name = "HoldItem",
		Def.Quad{ Name = "Swatch", InitCommand = function(self) self:zoomto(5, 14):diffuse(0.75, 0.75, 0.75, 0.6) end },
		Text("Label", "Common Normal", 0.45, function(self) self:halign(1):x(-9):settext("hold") end),
	}
	lane[#lane+1] = legend
	drill[#drill+1] = lane

	drill[#drill+1] = Text("Progress", "Common Normal", 0.7, function(self) self:y(H - 50) end)
	drill[#drill+1] = Text("Result", "Common Bold", 0.9, function(self) self:y(H - 92):visible(false) end)
	drill[#drill+1] = Text("Note", "Common Normal", 0.6, function(self) self:y(H - 72):diffuse(TechColor):visible(false) end)
	af[#af+1] = drill

	af[#af+1] = Text("Hint", "Common Normal", 0.55, function(self) self:y(H - 20):diffusealpha(0.7):maxwidth((W - 20) / 0.55) end)

	-- -----------------------------------------------------------------------

	local function Child(name) return s.af:GetChild(name) end
	local function Drill() return Child("Drill") end
	local function SetHint(text) Child("Hint"):settext(text) end

	-- Back to Player Options for the same song, where you can practise again
	-- (Start) or change the Foot Guide mode and play it. This screen type
	-- doesn't act on Back by itself, so the trainer starts the transition.
	local function LeaveScreen()
		local screen = SCREENMAN:GetTopScreen()
		if s.leaving or not screen then return end
		s.leaving = true
		screen:SetNextScreenName("ScreenPlayerOptions"):StartTransitioningScreen("SM_GoToNextScreen")
	end

	local function StopAudio()
		if s.playing then SOUND:StopMusic() end
		s.playing = false
	end

	local function StartAudio()
		if not s.musicPath then return end
		local untilT = s.rows[s.section.last].time + 1.5
		SOUND:PlayMusicPart(s.musicPath, s.clock, math.max(0.2, untilT - s.clock), 0.03, 0.15, false, true)
		s.playing, s.realStart, s.clockStart = true, Now(), s.clock
	end

	local function ShowPhase(phase)
		s.phase = phase
		Child("Menu"):visible(phase == "menu")
		Child("Own"):visible(phase == "own")
		Drill():visible(phase == "drill" or phase == "done" or phase == "record" or phase == "edit")
		Child("Status"):visible(phase == "loading" or phase == "error")
		if phase == "menu" then
			SetHint("Up/Down: section   Left/Right: footing   Select: metronome   Start: practice   Back: options")
		elseif phase == "drill" then
			SetHint(s.music and "Step when the arrows reach the line   Select: mark this part to practise   Start: restart   Back: sections"
				or "Watch the demo, then step on the glowing arrows   Start: restart   Back: sections")
		elseif phase == "done" then
			SetHint("Start: go again   Back: choose another section")
		elseif phase == "error" then
			SetHint("Back: return to options")
		elseif phase == "own" then
			SetHint("Up/Down: choose   Start: go   Back: sections")
		elseif phase == "record" then
			SetHint("Dance it your way; the music waits for each step   Select: metronome   Back: stop and keep what's recorded")
		elseif phase == "edit" then
			SetHint("Up/Down: step   Left/Right: change feet   Start: next '?'   Back: save")
		end
	end

	local function DrawMenu()
		local M = Child("Menu")
		M:GetChild("About"):settext("The song plays and pauses whenever an arrow reaches the line before you've stepped.   Metronome: "
			.. (s.metronome and "ON" or "OFF") .. " (Select)")
		-- the list scrolls when there are more sections than fit
		s.menuTop = s.menuTop or 1
		if s.menuIndex < s.menuTop then s.menuTop = s.menuIndex end
		if s.menuIndex > s.menuTop + MENU_ITEMS - 1 then s.menuTop = s.menuIndex - MENU_ITEMS + 1 end
		for i = 1, MENU_ITEMS do
			local item = M:GetChild("Item" .. i)
			local section = s.sections[s.menuTop + i - 1]
			item:visible(section ~= nil):y(126 + (i - 1) * 30)
			if section then
				item:GetChild("Label"):settext(section.label)
				local ways = #section.variants
				item:GetChild("Detail"):settext(section.detail .. (ways > 1 and ("   (%d ways)"):format(ways) or ""))
			end
		end
		M:GetChild("Cursor"):y(126 + (s.menuIndex - s.menuTop) * 30)

		-- the highlighted section's footing; Left/Right picks another way through it
		local section = s.sections[s.menuIndex]
		if section.own then
			M:GetChild("Footing"):settext("Record your own footing by dancing it, or edit it step by step")
			M:GetChild("FootingInfo"):settext("Then practise it in any section: it's offered as \"Your footing\".  Press Start.")
			return
		end
		local variant = section.variants[section.variantIndex]
		local ways = #section.variants
		if ways > 1 then
			M:GetChild("Footing"):settext(("<  Footing %d of %d: %s  >"):format(section.variantIndex, ways, variant.style.name))
		else
			M:GetChild("Footing"):settext("Footing: " .. variant.style.name)
		end
		M:GetChild("FootingInfo"):settext(variant.style.about .. "  (" .. variant.summary .. ")")
	end

	local function SetupDrillLayout()
		local layout = s.layout
		local n = #layout.cols
		local double = n > 4
		local D = Drill()
		local panelSize = double and 46 or 72
		D:GetChild("Pad"):x(double and -150 or -140)
		s.pad = SetupPad(D:GetChild("Pad"), layout, panelSize, 160)
		s.panelSize = panelSize

		local colW = double and 22 or 34
		local listX = double and 165 or 175
		s.colX = function(c) return (c - (n + 1) / 2) * colW end

		local L = D:GetChild("List")
		L:x(listX)
		L:GetChild("Heading"):y(160)
		L:GetChild("Current"):zoomto(n * colW + 16, 34):y(188)
		for r = 1, UPCOMING do
			local rowAF = L:GetChild("Row" .. r)
			rowAF:y(188 + (r - 1) * 36)
			for c = 1, MAX_COLS do
				local note = rowAF:GetChild("Note" .. c)
				note:visible(false):x(c <= n and s.colX(c) or 0):zoom(colW / 30)
				if c <= n then note:GetChild("Arrow"):rotationz(ROTATION[layout.dirs[c]]) end
			end
			rowAF:GetChild("Tag"):x(s.colX(n) + colW / 2 + 6)
		end

		local Ln = D:GetChild("Lane")
		Ln:x(listX)
		s.laneTop, s.laneBottom, s.receptorY = 170, H - 72, 188
		Ln:GetChild("Heading"):y(160):settext("THE LINE = NOW")
		local laneW = n * colW + 16
		s.laneW, s.colW = laneW, colW
		Ln:GetChild("LaneBg"):zoomto(laneW, s.laneBottom - s.laneTop):valign(0):y(s.laneTop)
		for c = 1, MAX_COLS do
			local r = Ln:GetChild("Receptor" .. c)
			r:visible(c <= n)
			if c <= n then
				r:xy(s.colX(c), s.receptorY):rotationz(ROTATION[layout.dirs[c]]):zoom(colW / 30):diffuse(1, 1, 1, 0.35)
			end
		end
		s.shownLines, s.shownHolds, s.shownNotes, s.noteKeys = 0, 0, 0, {}
		for k = 1, LANE_LINES do Ln:GetChild("Line" .. k):visible(false) end
		for k = 1, LANE_HOLDS do
			local h = Ln:GetChild("Hold" .. k)
			h:visible(false)
			h:GetChild("End"):zoomto(colW * 0.62, 3)
		end
		for k = 1, LANE_NOTES do
			local note = Ln:GetChild("Note" .. k)
			note:visible(false):zoom(colW / 30)
			note:GetChild("Badge"):y(1):GetChild("Ring"):diffuse(Color.Black)
		end
		-- the key to the colours, and the tempo, left of the lane
		local Lg = Ln:GetChild("Legend")
		Lg:x(-laneW / 2 - 8)
		Lg:GetChild("Title"):xy(4, s.receptorY - 14)
		Ln:GetChild("Bpm"):halign(1):xy(-laneW / 2 - 4, s.laneBottom - 6):maxwidth(120 / 0.5)
	end

	-- The colour key: the note types (and holds) in rows first..last.
	local function DrawLegend(first, last)
		local Lg = Drill():GetChild("Lane"):GetChild("Legend")
		local used, holds, rolls = {}, false, false
		for i = first, last do
			local row = s.rows[i]
			used[Quant(row.beat)] = true
			for _, note in ipairs(row.notes) do
				if note.endTime then
					if note.kind == "roll" then rolls = true else holds = true end
				end
			end
		end
		local k, y = 0, s.receptorY
		for _, q in ipairs(QUANTS) do
			if used[q] then
				k = k + 1
				local item = Lg:GetChild("Item" .. k)
				item:visible(true):y(y)
				item:GetChild("Swatch"):diffuse(q.color)
				item:GetChild("Label"):settext(q.name)
				y = y + 14
			end
		end
		if used[QUANT_OTHER] then
			k = k + 1
			local item = Lg:GetChild("Item" .. k)
			item:visible(true):y(y)
			item:GetChild("Swatch"):diffuse(QUANT_OTHER.color)
			item:GetChild("Label"):settext(QUANT_OTHER.name)
			y = y + 14
		end
		for j = k + 1, #QUANTS + 1 do Lg:GetChild("Item" .. j):visible(false) end
		local hi = Lg:GetChild("HoldItem")
		hi:visible(holds or rolls):y(y + 6)
		hi:GetChild("Label"):settext((holds and rolls) and "hold / roll" or (rolls and "roll" or "hold"))
	end

	-- -----------------------------------------------------------------------
	-- Drawing

	local function HideDots()
		local Dots = Drill():GetChild("Pad"):GetChild("Dots")
		for f = 1, 2 do
			for d = 1, DOTS_PER_FOOT do Dots:GetChild("Dot" .. f .. "_" .. d):visible(false) end
		end
	end

	-- Text, pad glow, ghost feet and dotted paths for the current step.
	local function DrawStep()
		local D = Drill()
		if s.phase == "done" then
			local last = s.rows[s.section.last]
			s.info = nil
			s.pad.Show(last.L, last.R, nil, false, nil, last.facing)
			HideDots()
			return
		end
		local info = StepInfo(s, s.i)
		s.info = info
		s.pad.Show(info.from.L, info.from.R, info.row, false, s.pressed, info.fromFacing,
			HoldingAt(s.holds, info.row.time))

		local headline, how = Explain(s, info)
		if s.i == s.section.first and s.mistakes == 0 and next(s.pressed) == nil and not s.music then
			headline = "Get in place, then:  " .. headline
		end
		D:GetChild("Instruction"):settext(headline)
		D:GetChild("Help"):settext(how)

		-- dotted path from where each moving foot is to where it lands
		local Dots = D:GetChild("Pad"):GetChild("Dots")
		for fi, f in ipairs({ "L", "R" }) do
			local a, b = info.from[f], info.to[f]
			local show = info.moved[f] and (a.x ~= b.x or a.y ~= b.y or a.kind ~= b.kind)
			local x1, y1 = s.pad.Where(info.from[f])
			local x2, y2 = s.pad.Where(info.to[f])
			for d = 1, DOTS_PER_FOOT do
				local dot = Dots:GetChild("Dot" .. fi .. "_" .. d)
				if show then
					local t = d / (DOTS_PER_FOOT + 1)
					dot:visible(true):xy(x1 + (x2 - x1) * t, y1 + (y2 - y1) * t)
						:diffuse(FootColor(f)):diffusealpha(0.65)
				else
					dot:visible(false)
				end
			end
		end
	end

	-- Animate the feet: `p` is the move's progress 0..1, `lift` how far the
	-- displaced foot (footswitch) has lifted off.
	local function PoseFeet(p, lift)
		local info = s.info
		if not info then return end
		local PadAF = Drill():GetChild("Pad")
		local at = {}   -- where each foot is drawn this frame, for the body
		for _, f in ipairs({ "L", "R" }) do
			local actor = PadAF:GetChild("Foot" .. f)
			local x1, y1, r1 = s.pad.Where(info.from[f])
			at[f] = { x1, y1 }
			if info.moved[f] then
				local x2, y2, r2 = s.pad.Where(info.to[f])
				local e = Smooth(p)
				at[f] = { x1 + (x2 - x1) * e, y1 + (y2 - y1) * e }
				actor:visible(true):stoptweening()
					:xy(at[f][1], at[f][2]):rotationz(r1 + (r2 - r1) * e)
					:zoom(1 + 0.22 * math.sin(math.pi * e)):diffusealpha(1)
			elseif info.switch and info.switch.other == f then
				-- footswitch: this foot lifts off and drifts toward where it goes next
				local tx, ty = x1 + (f == "L" and -0.35 or 0.35) * s.panelSize, y1
				if info.switch.next then
					local nx, ny = s.pad.Where(info.switch.next)
					tx, ty = x1 + (nx - x1) * 0.45, y1 + (ny - y1) * 0.45
				end
				local e = Smooth(lift)
				at[f] = { x1 + (tx - x1) * e, y1 + (ty - y1) * e }
				actor:visible(true):stoptweening()
					:xy(at[f][1], at[f][2]):rotationz(r1)
					:zoom(1 + 0.18 * e):diffusealpha(1 - 0.5 * e)
			else
				actor:visible(true):stoptweening():xy(x1, y1):rotationz(r1):zoom(1)
					:diffusealpha(info.from[f].kind == "float" and 0.45 or 1)
			end
		end
		-- the body turns along with the step (facing keeps counting through spins,
		-- so this always turns the way the body really goes)
		local facing = info.fromFacing + (info.toFacing - info.fromFacing) * Smooth(p)
		s.pad.DrawBody(at.L[1], at.L[2], at.R[1], at.R[2], facing)
	end

	-- Looping demonstration (step by step, or while the music waits).
	local function DemoPose()
		local t = ((Now() - s.demoStart) % DEMO_PERIOD) / DEMO_PERIOD
		local p = Clamp((t - 0.15) / 0.4, 0, 1)            -- hold, move, hold at target
		local lift = Clamp((t - 0.1) / 0.35, 0, 1)          -- the displaced foot leaves first
		PoseFeet(p, lift)
	end

	local function DrawList()
		local Lst = Drill():GetChild("List")
		for r = 1, UPCOMING do
			local rowAF = Lst:GetChild("Row" .. r)
			local idx = s.i + r - 1
			local upcoming = (s.phase ~= "done") and idx <= s.section.last and s.rows[idx] or nil
			if upcoming then
				rowAF:visible(true)
				local feet = {}
				for _, note in ipairs(upcoming.notes) do feet[note.col] = note.foot or "?" end
				for c = 1, #s.layout.cols do
					local note = rowAF:GetChild("Note" .. c)
					if feet[c] then
						note:visible(true)
						note:GetChild("Arrow"):diffuse(FootColor(feet[c])):diffusealpha(r == 1 and 1 or 0.75)
						note:GetChild("Letter"):settext(feet[c])
					else
						note:visible(false)
					end
				end
				rowAF:GetChild("Tag"):settext(upcoming.tags or "")
					:diffuse(upcoming.tech.doublestep and WarnColor or TechColor)
			else
				rowAF:visible(false)
			end
		end
		Lst:GetChild("Current"):visible(s.phase ~= "done")
	end

	local function DrawLane()
		local Ln = Drill():GetChild("Lane")
		local active = s.phase == "drill" or s.phase == "record"
		local function Y(t) return s.receptorY + (t - s.clock) / s.rate * LANE_PX_PER_SEC end
		-- song time at the bottom of the lane
		local horizon = s.clock + (s.laneBottom - s.receptorY) / LANE_PX_PER_SEC * s.rate

		-- beat lines
		local line = 0
		if active and s.timing then
			local beat = math.ceil(s.timing:GetBeatFromElapsedTime(s.clock) - 1e-3)
			for _ = 1, 4 * LANE_LINES do   -- (bounded, in case of odd timing like warps)
				if line >= LANE_LINES then break end
				local t = s.timing:GetElapsedTimeFromBeat(beat)
				if t > horizon then break end
				if t >= s.clock - 1e-3 then
					line = line + 1
					local measure = beat % 4 == 0
					Ln:GetChild("Line" .. line):visible(true):y(Y(t))
						:zoomto(s.laneW, measure and 2 or 1):diffuse(1, 1, 1, measure and 0.32 or 0.12)
				end
				beat = beat + 1
			end
		end
		-- (only hide what was shown last frame: this runs every frame)
		for j = line + 1, s.shownLines or LANE_LINES do Ln:GetChild("Line" .. j):visible(false) end
		s.shownLines = line

		-- hold and roll bodies: from the head (or the line, once you're holding
		-- it) down to where the hold ends
		local h = 0
		if active then
			local firstTime = s.rows[s.section.first].time
			local lastTime = s.rows[s.section.last].time
			for _, hold in ipairs(s.holds) do
				if hold.time > horizon or hold.time > lastTime + 1e-4 or h >= LANE_HOLDS then break end
				if hold.endTime > s.clock and hold.time >= firstTime - 1e-4 then
					local y1 = math.max(s.receptorY, Y(hold.time))
					local yEnd = Y(hold.endTime)
					local y2 = math.min(s.laneBottom, yEnd)
					if y2 > y1 then
						h = h + 1
						local actor = Ln:GetChild("Hold" .. h)
						local c = FootColor(hold.foot)
						actor:visible(true):x(s.colX(hold.col))
						local body = actor:GetChild("Body")
						body:stopeffect():diffuse(c):diffusealpha(0.55)
							:zoomto(s.colW * 0.42, y2 - y1):valign(0):y(y1)
						if hold.kind == "roll" then
							-- a roll pulses: keep tapping it
							body:diffuseshift():effectperiod(0.3)
								:effectcolor1({ c[1], c[2], c[3], 0.85 }):effectcolor2({ c[1], c[2], c[3], 0.25 })
						end
						actor:GetChild("End"):visible(yEnd <= s.laneBottom):y(yEnd):diffuse(c)
					end
				end
			end
		end
		for j = h + 1, s.shownHolds or LANE_HOLDS do Ln:GetChild("Hold" .. j):visible(false) end
		s.shownHolds = h

		-- arrows
		local k = 0
		if s.noteKeysFor ~= s.rows then s.noteKeys, s.noteKeysFor = {}, s.rows end
		if active then
			for idx = s.i, s.section.last do
				local row = s.rows[idx]
				local y = Y(row.time)
				if y > s.laneBottom then break end
				for _, note in ipairs(row.notes) do
					if k >= LANE_NOTES then break end
					k = k + 1
					local actor = Ln:GetChild("Note" .. k)
					-- the row you still owe sits on the line until you hit it
					if k > s.shownNotes then actor:visible(true) end
					actor:xy(s.colX(note.col), math.max(y, s.receptorY))
					local pressed = (idx == s.i) and s.pressed[note.col]
					-- (colour and badge only change when this actor shows another note)
					local key = (idx * MAX_COLS + note.col) * 2 + (pressed and 1 or 0)
					if s.noteKeys[k] ~= key then
						s.noteKeys[k] = key
						actor:GetChild("Arrow"):rotationz(ROTATION[s.layout.dirs[note.col]])
							:diffuse(pressed and Color.White or Quant(row.beat).color)
						local badge = actor:GetChild("Badge")
						badge:visible(note.foot ~= nil)
						if note.foot then
							badge:GetChild("Fill"):diffuse(FootColor(note.foot))
							badge:GetChild("Letter"):settext(note.foot)
						end
					end
				end
			end
		end
		for j = k + 1, s.shownNotes or LANE_NOTES do Ln:GetChild("Note" .. j):visible(false) end
		s.shownNotes = k
		Ln:GetChild("Heading"):settext(s.frozen and "WAITING FOR YOUR STEP" or "THE LINE = NOW")
			:diffuse(s.frozen and TechColor or Color.White):diffusealpha(s.frozen and 1 or 0.7)
	end

	local function DrawProgress()
		local total = s.section.last - s.section.first + 1
		local done = math.min(total, s.i - s.section.first)
		local footing = (s.variant and s.variant.style.key ~= "standard") and (" (" .. s.variant.style.name .. ")") or ""
		Drill():GetChild("Progress"):settext(("%s%s   Step %d / %d   Mistakes: %d"):format(
			s.section.label, footing, done, total, s.mistakes))
	end

	local function Redraw()
		DrawStep()
		if s.music then DrawLane() else DrawList() end
		DrawProgress()
	end

	-- -----------------------------------------------------------------------
	-- Your own footing: saving, the choices, recording and editing

	local function OwnSummary()
		if not s.custom then return 0, 0 end
		local set, unsure = 0, 0
		for _, f in pairs(s.custom) do
			set = set + 1
			if f.flag == "?" then unsure = unsure + 1 end
		end
		return set, unsure
	end

	local function SaveOwn()
		local path = Recorder.FileName(s.chartKey)
		if s.custom and next(s.custom) then
			ctx.WriteFile(path, Recorder.Serialize(s.chartKey, s.custom, s.chartRows))
		else
			s.custom = nil
			ctx.WriteFile(path, "FootGuide custom footing 1\nchart " .. s.chartKey .. "\n")   -- (empty = deleted)
		end
	end

	-- Re-run the analysis so "Your footing" reflects the latest recording/edits
	-- (the other footings are cached, so this only re-solves yours).
	local function Reanalyze()
		s.StartJobs()
	end

	-- The feet currently set for a row: yours if set, otherwise the recommended.
	local function FeetFor(i)
		local mine = s.custom and s.custom[i]
		if mine then return mine.feet, mine.flag end
		local row = s.results.standard.rows[i]
		local f = ""
		for _, note in ipairs(row.notes) do f = f .. (note.foot or "?") end
		return f, nil
	end

	local function OwnChoices()
		local set, unsure = OwnSummary()
		local list = { { label = "Record it by dancing", action = "record",
			about = "Dance the whole chart your way, starting on Left + Right; the music waits for each step. " ..
				"I'll work out which foot you used (resting your feet on the panels between steps helps)." } }
		if s.custom then
			list[#list+1] = { label = ("Edit it step by step  (%d to check)"):format(unsure), action = "edit",
				about = "Go through the steps and change which foot takes each arrow. Steps marked '?' are ones the recording wasn't sure about." }
			list[#list+1] = { label = "Replace it with the recommended footing", action = "copy",
				about = "Start over from the recommended footing, then edit it." }
			list[#list+1] = { label = "Delete it", action = "delete", about = "Remove your footing for this chart." }
		else
			list[#list+1] = { label = "Start from the recommended footing, then edit", action = "copy",
				about = "Copy the recommended footing and change the steps you do differently." }
		end
		return list
	end

	local function DrawOwn()
		local O = Child("Own")
		local set, unsure = OwnSummary()
		O:GetChild("Info"):settext(s.custom
			and ("You have your own footing for this chart: %d steps set, %d marked '?' to check."):format(set, unsure)
			or "You haven't made your own footing for this chart yet.")
		s.ownChoices = OwnChoices()
		s.ownIndex = math.min(s.ownIndex or 1, #s.ownChoices)
		for i = 1, 4 do
			local c = s.ownChoices[i]
			local item = O:GetChild("Choice" .. i)
			item:visible(c ~= nil):y(170 + (i - 1) * 40)
			if c then item:GetChild("Label"):settext(c.label) end
		end
		O:GetChild("Cursor"):y(170 + (s.ownIndex - 1) * 40)
		O:GetChild("About"):settext(s.ownChoices[s.ownIndex].about)
	end

	-- The pad lights a row's arrows in each foot's colour (no feet drawn).
	local function GlowRow(row, feet)
		local notes = {}
		for k, note in ipairs(row.notes) do
			notes[k] = { col = note.col, foot = feet and feet:sub(k, k) or nil, endTime = note.endTime, kind = note.kind }
		end
		s.pad.Show(nil, nil, { notes = notes }, false)
	end

	-- -- editing ---------------------------------------------------------------

	local function DrawEdit()
		local D = Drill()
		local i = s.editIndex
		local row = s.chartRows[i]
		local feet, flag = FeetFor(i)
		GlowRow(row, feet)
		local words = {}
		for k, note in ipairs(row.notes) do
			words[#words+1] = FOOT_WORD[feet:sub(k, k)] .. " foot: " .. PanelName(s.layout, note.col)
		end
		D:GetChild("Instruction"):settext(table.concat(words, "      "))
		D:GetChild("Help"):settext(flag == "?" and "Marked '?': the recording wasn't sure about this step. Left/Right to fix it."
			or (flag == nil and "Not set yet: following the recommended footing. Left/Right to change it." or ""))
		local Lst = D:GetChild("List")
		for r = 1, UPCOMING do
			local rowAF = Lst:GetChild("Row" .. r)
			local idx = i + r - 1
			local shown = s.chartRows[idx]
			rowAF:visible(shown ~= nil)
			if shown then
				local f, fl = FeetFor(idx)
				local byCol = {}
				for k, note in ipairs(shown.notes) do byCol[note.col] = f:sub(k, k) end
				for c = 1, #s.layout.cols do
					local note = rowAF:GetChild("Note" .. c)
					note:visible(byCol[c] ~= nil)
					if byCol[c] then
						note:GetChild("Arrow"):diffuse(FootColor(byCol[c])):diffusealpha(fl == nil and 0.45 or (r == 1 and 1 or 0.75))
						note:GetChild("Letter"):settext(byCol[c])
					end
				end
				rowAF:GetChild("Tag"):settext(fl == "?" and "?" or ""):diffuse(WarnColor)
			end
		end
		Lst:GetChild("Current"):visible(true)
		local set, unsure = OwnSummary()
		D:GetChild("Progress"):settext(("Your footing   Step %d / %d   %d marked '?'"):format(i, #s.chartRows, unsure))
	end

	local function BeginEdit()
		s.custom = s.custom or {}
		s.editIndex = 1
		for i in ipairs(s.chartRows) do
			if s.custom[i] and s.custom[i].flag == "?" then s.editIndex = i break end
		end
		Drill():GetChild("Result"):visible(false)
		Drill():GetChild("List"):visible(true)
		Drill():GetChild("Lane"):visible(false)
		HideDots()
		ShowPhase("edit")
		DrawEdit()
	end

	local function EditChange(step)
		local i = s.editIndex
		local row = s.chartRows[i]
		local cols = {}
		for _, note in ipairs(row.notes) do cols[#cols+1] = note.col end
		local choices = FeetChoices(s.layout, cols)
		local current = FeetFor(i)
		local at = 1
		for k, c in ipairs(choices) do if c == current then at = k end end
		s.custom[i] = { feet = choices[(at - 1 + step) % #choices + 1], flag = "!" }
		DrawEdit()
	end

	local function NextUnsure()
		local n = #s.chartRows
		for k = 1, n do
			local i = (s.editIndex + k - 1) % n + 1
			if s.custom[i] and s.custom[i].flag == "?" then s.editIndex = i return end
		end
	end

	local function FinishEdit()
		if s.custom and not next(s.custom) then s.custom = nil end
		SaveOwn()
		Reanalyze()
	end

	-- -- recording -------------------------------------------------------------

	local DrawRecording

	-- Recording never stops to ask which foot is which: the tracker works it
	-- out from the pad and the chart, and marks steps it isn't sure about '?'.
	local function BeginRecording()
		s.rec = Recorder.New(s.layoutName)
		s.rows = s.chartRows
		s.holds = HoldsOfRows(s.rows)   -- (no feet yet: drawn grey)
		s.section = { first = 1, last = #s.chartRows, label = "Recording" }
		DrawLegend(1, #s.rows)
		s.i, s.pressed = 1, {}
		s.recFacing = 0
		s.recStepped = {}
		Drill():GetChild("Result"):visible(false)
		Drill():GetChild("List"):visible(false)
		Drill():GetChild("Lane"):visible(true)
		HideDots()
		s.rec:Calibrate(Now())   -- feet start on the start panels, as the chart assumes
		s.clock = math.max(0, s.rows[1].time - PRE_ROLL * s.rate)
		s.frozen = false
		ShowPhase("record")
		StartAudio()
		DrawRecording()
	end

	local function KeepRecording()
		local got = s.rec:Footing()
		if next(got) then
			s.custom = s.custom or {}
			for i, f in pairs(got) do
				if f.feet then s.custom[i] = { feet = f.feet, flag = f.unsure and "?" or "." } end
			end
		end
	end

	local function StopRecording()
		StopAudio()
		s.stopAt = nil
		KeepRecording()
		SaveOwn()
		Reanalyze()
	end

	function DrawRecording()
		local state = s.rec:BestState()
		-- light the arrows to press in neutral grey (no foot yet: that's what we're recording)
		local glow
		if s.rows[s.i] then
			glow = { notes = {} }
			for k, note in ipairs(s.rows[s.i].notes) do
				glow.notes[k] = { col = note.col, foot = "?", endTime = note.endTime, kind = note.kind }
			end
		end
		s.pad.Show(state.l, state.r, glow, false, s.pressed, s.recFacing,
			s.rows[s.i] and HoldingAt(s.holds, s.rows[s.i].time) or nil)
		local D = Drill()
		D:GetChild("Instruction"):settext("Dance it your way")
		D:GetChild("Help"):settext("The pad shows which foot I think you used. Resting your feet on the panels between steps helps me tell them apart.")
		D:GetChild("Progress"):settext(("Recording   Step %d / %d   Tracking: %d%% sure"):format(
			math.min(s.i, #s.rows), #s.rows, math.floor(s.rec.confidence * 100 + 0.5)))
	end

	local function RecordRowDone()
		local row = s.rows[s.i]
		local before = s.rec:BestState()
		s.rec:Step(s.i, row, Now())
		local after = s.rec:BestState()
		s.recFacing = Solver.Facing(after.l.x, after.l.y, after.r.x, after.r.y, s.recFacing,
			before.l.x, before.l.y, before.r.x, before.r.y)
		Play(SND_GOOD)
		s.i, s.pressed = s.i + 1, {}
		if s.i > #s.rows then
			StopRecording()
			return
		end
		if s.frozen then
			s.frozen = false
			StartAudio()
		end
		DrawRecording()
		DrawLane()
	end

	-- While recording, the next step counts whenever you take it: stepping
	-- early is fine (your foot really moved, and the tracker already saw it).
	local function RecordPress(col)
		local row = s.rows[s.i]
		if not row then return end
		local needed = false
		for _, note in ipairs(row.notes) do if note.col == col then needed = true end end
		if not needed then return end   -- (still evidence for the tracker, but not this step)
		s.pressed[col] = true
		for _, note in ipairs(row.notes) do
			if not s.pressed[note.col] then DrawRecording() return end
		end
		RecordRowDone()
	end

	local function DoOwnChoice(action)
		if action == "record" then
			BeginRecording()
		elseif action == "edit" then
			BeginEdit()
		elseif action == "copy" then
			s.custom = {}
			for i in ipairs(s.chartRows) do
				local row = s.results.standard.rows[i]
				local f = ""
				for _, note in ipairs(row.notes) do f = f .. (note.foot or "L") end
				s.custom[i] = { feet = f, flag = "." }
			end
			SaveOwn()
			BeginEdit()
		elseif action == "delete" then
			s.custom = nil
			SaveOwn()
			Reanalyze()
		end
	end

	-- -----------------------------------------------------------------------
	-- Marked parts and the metronome

	local function ShowNote(text)
		Drill():GetChild("Note"):visible(true):settext(text)
		s.noteUntil = Now() + 3
	end

	local function SaveMarks()
		if not s.chartKey then return end
		ctx.WriteFile(Recorder.SectionsFileName(s.chartKey), Recorder.SerializeSections(s.chartKey, s.marks))
	end

	-- Select while practising: mark this measure and the one before (where you
	-- probably just struggled) to practise on its own, with the current
	-- footing. Select again on a marked part unmarks it.
	local function ToggleMark()
		local row = s.rows[math.min(s.i, s.section.last)]
		local m = math.floor(row.beat / 4 + 1e-6)
		local first, last = math.max(0, m - 1), m
		local removed
		for k = #s.marks, 1, -1 do
			local mark = s.marks[k]
			-- practising a marked part: Select unmarks that part (wherever you are in it)
			local isThis = s.section.mark and s.section.mark.first == mark.first and s.section.mark.last == mark.last
			if isThis or (not s.section.mark and mark.first <= last and first <= mark.last) then
				removed = table.remove(s.marks, k)
			end
		end
		if removed then
			ShowNote(("Unmarked measures %d-%d"):format(removed.first + 1, removed.last + 1))
		else
			local style = s.variant and s.variant.style or Solver.StyleByKey("standard")
			table.insert(s.marks, { first = first, last = last, style = style.key })
			table.sort(s.marks, function(a, b) return a.first < b.first end)
			ShowNote(("Marked measures %d-%d to practise (%s). Select again to unmark."):format(first + 1, last + 1, style.name))
		end
		SaveMarks()
		s.marksChanged = true
	end

	local function ToggleMetronome()
		s.metronome = not s.metronome
		s.lastTick = nil
		if FootGuideSettings and FootGuideSettings.SetOption then
			FootGuideSettings.SetOption("metronome", s.metronome and "on" or "off")
		end
		if s.phase == "drill" or s.phase == "record" then ShowNote("Metronome " .. (s.metronome and "on" or "off")) end
	end

	-- Ticks on each beat while the music plays; while it waits for your step,
	-- keeps ticking at the same tempo so you don't lose the rhythm.
	local function Metronome()
		if not s.timing then return end
		local beat
		if s.playing then
			if s.freezeReal then
				s.freezeReal = nil
				s.lastTick = nil   -- just resumed: pick the beat up from the music again
			end
			beat = s.timing:GetBeatFromElapsedTime(s.clock)
		else
			if not s.freezeReal then
				s.freezeReal, s.freezeBeat = Now(), s.timing:GetBeatFromElapsedTime(s.clock)
			end
			local bpm = s.timing:GetBPMAtBeat(s.freezeBeat)
			beat = s.freezeBeat + (Now() - s.freezeReal) * bpm / 60 * s.rate
		end
		local bpm = s.timing:GetBPMAtBeat(beat) * s.rate
		Drill():GetChild("Lane"):GetChild("Bpm"):settext(("%d BPM%s"):format(math.floor(bpm + 0.5),
			s.metronome and "   metronome on" or ""))
		local b = math.floor(beat + 1e-3)
		if s.metronome and s.lastTick and b > s.lastTick then
			Play(b % 4 == 0 and SND_ACCENT or SND_TICK)
		end
		s.lastTick = b
	end

	-- -----------------------------------------------------------------------
	-- Flow

	local function BeginSection(index)
		StopAudio()
		s.section = s.sections[index]
		-- practise the footing chosen for this section
		local variant = s.section.variants[s.section.variantIndex]
		s.result, s.rows, s.holds = variant.result, variant.result.rows, HoldsOf(variant.result)
		s.variant = variant
		DrawLegend(s.section.first, s.section.last)
		-- the clean-run streak counts repeats of the same section and footing
		local key = index .. "/" .. s.section.variantIndex
		if s.streakKey ~= key then s.streak, s.streakKey = 0, key end
		s.i = s.section.first
		s.pressed, s.mistakes = {}, 0
		s.demoStart, s.frozen, s.stopAt = Now(), false, nil
		Drill():GetChild("Result"):visible(false)
		-- (visible() needs a real true/false; nil is an error in the game)
		Drill():GetChild("List"):visible(not s.music)
		Drill():GetChild("Lane"):visible(s.music == true)
		ShowPhase("drill")
		if s.music then
			s.clock = math.max(0, s.rows[s.i].time - PRE_ROLL * s.rate)
			StartAudio()
		end
		Redraw()
	end

	local function FinishSection()
		ShowPhase("done")
		local clean = (s.mistakes == 0)
		s.streak = clean and (s.streak or 0) + 1 or 0
		local text = clean and "Clean run!" or ("Done, " .. Plural(s.mistakes, "mistake"))
		if s.streak > 1 then text = text .. ("   (%d clean in a row)"):format(s.streak) end
		Drill():GetChild("Result"):visible(true):settext(text):diffuse(clean and GoodColor or TechColor)
		Drill():GetChild("Instruction"):settext(s.streak >= 3
			and "You've got this one. Try it in the song, or pick another section."
			or "Again until it's clean, then try it in the song.")
		Drill():GetChild("Help"):settext("")
		Play(SND_DONE)
		s.stopAt = Now() + 1.0   -- let the music ring out briefly
		Redraw()
	end

	local function CompleteRow()
		Play(SND_GOOD)
		s.i, s.pressed = s.i + 1, {}
		s.demoStart = Now()
		if s.i > s.section.last then FinishSection() return end
		if s.music and s.frozen then
			s.frozen = false
			StartAudio()
		end
		Redraw()
	end

	local function PressColumn(col)
		local row = s.rows[s.i]
		if s.music and not s.frozen and row.time - s.clock > EARLY_WINDOW * s.rate then
			return   -- far too early: ignore rather than punish
		end
		local needed = false
		for _, note in ipairs(row.notes) do
			if note.col == col then needed = true end
		end
		if not needed then
			s.mistakes = s.mistakes + 1
			s.pad.Flash(col, WarnColor)
			Play(SND_BAD)
			DrawProgress()
			return
		end
		s.pressed[col] = true
		for _, note in ipairs(row.notes) do
			if not s.pressed[note.col] then
				Redraw()   -- part of a jump/bracket; wait for the rest
				return
			end
		end
		CompleteRow()
	end

	local function Update()
		if s.phase == "loading" then
			s.StepJobs()
			return
		end
		if s.stopAt and Now() >= s.stopAt then StopAudio(); s.stopAt = nil end
		if s.noteUntil and Now() >= s.noteUntil then
			Drill():GetChild("Note"):visible(false)
			s.noteUntil = nil
		end
		if (s.phase == "drill" or s.phase == "record") and s.music then Metronome() end
		if s.phase == "record" then
			if s.playing then s.clock = s.clockStart + (Now() - s.realStart) * s.rate end
			local row = s.rows[s.i]
			if row and not s.frozen and s.clock >= row.time then
				s.clock = row.time
				StopAudio()
				s.frozen = true
			end
			DrawLane()
			return
		end
		if s.phase ~= "drill" then return end

		if s.music then
			if s.playing then s.clock = s.clockStart + (Now() - s.realStart) * s.rate end
			local row = s.rows[s.i]
			if not s.frozen and s.clock >= row.time then
				-- the step reached the line and hasn't been hit: wait for it
				s.clock = row.time
				StopAudio()
				s.frozen, s.demoStart = true, Now()
			end
			if s.frozen then
				DemoPose()
			else
				-- feet move in time with the music, landing as the arrow hits the line
				local before = s.rows[s.i - 1]
				local t0 = before and before.time or (row.time - 0.5)
				local span = math.max(0.05, math.min(row.time - t0, 0.6))
				local p = Clamp(1 - (row.time - s.clock) / span, 0, 1)
				PoseFeet(p, Clamp(p + 0.2, 0, 1))
			end
			DrawLane()
		else
			DemoPose()
		end
	end

	-- Returns true if the input was used.
	-- event.button is the physical button (a pad panel is "Left", "Down"...),
	-- event.GameButton is what it means in menus ("MenuUp", "Start", "Back"...).
	function s.Input(event)
		local panel, menuButton = event.button, event.GameButton
		local first = event.type == "InputEventType_FirstPress"
		local repeating = event.type == "InputEventType_Repeat"
		local released = event.type == "InputEventType_Release"

		-- Recording: every panel press and release is evidence for the foot tracker.
		if s.phase == "record" then
			if BUTTON_COL[panel] and (first or released) then
				local col = BUTTON_COL[panel]
				if #s.layout.cols > 4 and event.controller == "GameController_2" then col = col + 4 end
				if first then s.rec:Press(col, Now()) else s.rec:Release(col, Now()) end
				if first then RecordPress(col) end
				return true
			end
			if first and menuButton == "Back" then StopRecording() return true end
			if first and menuButton == "Select" then ToggleMetronome() return true end
			return first and menuButton == "Start"
		end

		if not (first or repeating) then return false end

		if first and menuButton == "Back" and s.phase ~= "drill" and s.phase ~= "done"
		and s.phase ~= "own" and s.phase ~= "edit" then
			LeaveScreen()   -- from the section list, or while loading / after an error
			return true
		end

		if s.phase == "own" then
			if menuButton == "MenuUp" or panel == "Up" then
				s.ownIndex = math.max(1, s.ownIndex - 1); DrawOwn(); return true
			elseif menuButton == "MenuDown" or panel == "Down" then
				s.ownIndex = math.min(#s.ownChoices, s.ownIndex + 1); DrawOwn(); return true
			elseif first and menuButton == "Start" then
				DoOwnChoice(s.ownChoices[s.ownIndex].action); return true
			elseif first and menuButton == "Back" then
				ShowPhase("menu"); DrawMenu(); return true
			end
			return true
		end

		if s.phase == "edit" then
			if menuButton == "MenuUp" or panel == "Up" then
				s.editIndex = math.max(1, s.editIndex - 1); DrawEdit(); return true
			elseif menuButton == "MenuDown" or panel == "Down" then
				s.editIndex = math.min(#s.chartRows, s.editIndex + 1); DrawEdit(); return true
			elseif first and (menuButton == "MenuLeft" or panel == "Left") then
				EditChange(-1); return true
			elseif first and (menuButton == "MenuRight" or panel == "Right") then
				EditChange(1); return true
			elseif first and menuButton == "Start" then
				NextUnsure(); DrawEdit(); return true
			elseif first and menuButton == "Back" then
				FinishEdit(); return true
			end
			return true
		end

		if s.phase == "menu" then
			if menuButton == "MenuUp" or panel == "Up" then
				s.menuIndex = math.max(1, s.menuIndex - 1); DrawMenu(); return true
			elseif menuButton == "MenuDown" or panel == "Down" then
				s.menuIndex = math.min(#s.sections, s.menuIndex + 1); DrawMenu(); return true
			elseif first and (menuButton == "MenuLeft" or menuButton == "MenuRight" or panel == "Left" or panel == "Right") then
				local section = s.sections[s.menuIndex]
				if not section.own then
					local step = (menuButton == "MenuLeft" or panel == "Left") and -1 or 1
					section.variantIndex = (section.variantIndex - 1 + step) % #section.variants + 1
				end
				DrawMenu(); return true
			elseif menuButton == "Select" and first then
				ToggleMetronome(); DrawMenu(); return true
			elseif menuButton == "Start" and first then
				if s.sections[s.menuIndex].own then
					s.ownIndex = 1
					ShowPhase("own"); DrawOwn()
				else
					BeginSection(s.menuIndex)
				end
				return true
			end
			return false
		end

		if s.phase == "drill" or s.phase == "done" then
			if not first then return false end
			if menuButton == "Back" then
				StopAudio(); s.stopAt = nil
				if s.marksChanged then
					s.marksChanged = false
					s.BuildMenu()   -- show (or drop) the parts marked while practising
				else
					ShowPhase("menu"); DrawMenu()
				end
				return true
			elseif menuButton == "Select" then
				ToggleMark(); return true
			elseif menuButton == "Start" then
				BeginSection(s.menuIndex); return true
			elseif s.phase == "drill" and BUTTON_COL[panel] then
				local col = BUTTON_COL[panel]
				if #s.layout.cols > 4 and event.controller == "GameController_2" then col = col + 4 end
				PressColumn(col)
				return true
			end
		end
		return false
	end

	function s.Ready()
		s.results = {}
		for _, j in ipairs(s.jobs) do s.results[j.key] = j.job.result end
		s.result = s.results.standard
		s.rows = s.result.rows
		s.layout = s.result.layout
		s.holds = HoldsOf(s.result)
		SetupDrillLayout()
		s.BuildMenu()
	end

	-- The section list: your footing, the whole chart, the parts you marked,
	-- then the trickiest stretches.
	function s.BuildMenu()
		s.result = s.results.standard
		s.rows = s.result.rows
		s.sections = BuildSections(s.rows)
		for k = #s.marks, 1, -1 do
			local mark = s.marks[k]
			local section = MakeSection(s.rows, mark.first, mark.last,
				("Marked: Measures %d-%d"):format(mark.first + 1, mark.last + 1))
			if section then
				if section.detail == "" then section.detail = "marked by you" end
				section.mark = mark
				table.insert(s.sections, 2, section)
			end
		end
		AddVariants(s.sections, s.results)
		for _, section in ipairs(s.sections) do
			-- a marked part opens with the footing it was marked with (offered even
			-- if, in just these measures, it's the same as another footing)
			if section.mark then
				local found
				for k, v in ipairs(section.variants) do
					if v.style.key == section.mark.style then found = k end
				end
				local result = s.results[section.mark.style]
				if not found and result then
					local sum = Summarize(result, section.first, section.last)
					table.insert(section.variants, { style = result.style, result = result, summary = sum.summary })
					found = #section.variants
				end
				section.variantIndex = found or section.variantIndex
			end
		end
		local set, unsure = OwnSummary()
		table.insert(s.sections, 1, {
			own = true, label = "Your footing", variants = {},
			detail = s.custom and ("%d steps set, %d to check"):format(set, unsure) or "record or edit your own",
		})
		s.menuIndex = s.menuIndex or math.min(3 + #s.marks, #s.sections)   -- the first tricky section, if any
		s.menuIndex = math.min(s.menuIndex, #s.sections)
		ShowPhase("menu")
		DrawMenu()
	end

	-- (Re)start analysing: one job per footing style, plus your own footing.
	function s.StartJobs()
		s.jobs = {}
		for _, style in ipairs(Solver.Styles) do
			s.jobs[#s.jobs+1] = { key = style.key, job = StartAnalysis(pn, style.key) }
		end
		if s.custom then
			s.jobs[#s.jobs+1] = { key = "custom", job = StartAnalysis(pn, "custom", Recorder.Forced(s.custom)) }
		end
		Child("Status"):settext("Analyzing chart...")
		ShowPhase("loading")
		if s.jobs[1].job.err then
			Child("Status"):settext(s.jobs[1].job.err)
			ShowPhase("error")
		else
			s.StepJobs()   -- goes straight to the menu if everything was cached
		end
	end

	-- Analyse the chart once per footing style, one at a time, a little each frame.
	function s.StepJobs()
		for k, j in ipairs(s.jobs) do
			if not j.job.result and not j.job.err then
				j.job:Step()
				Child("Status"):settext(("Analyzing chart... (%d of %d ways to foot it)"):format(k, #s.jobs))
				return
			end
		end
		-- all finished: only the recommended footing is required
		if not s.jobs[1].job.result then
			Child("Status"):settext(s.jobs[1].job.err or "Analysis failed")
			ShowPhase("error")
		else
			s.Ready()
		end
	end

	af.ModuleCommand = function(self)
		s.af = self
		s.phase, s.result, s.streak, s.playing, s.stopAt, s.leaving = nil, nil, 0, false, nil, false
		panels[pnShort] = nil
		if not GAMESTATE:IsHumanPlayer(pn) then self:visible(false) return end
		panels[pnShort] = s

		-- One trainer fills the screen; two share it side by side.
		local humans = #GAMESTATE:GetHumanPlayers()
		local areaW = humans > 1 and SCREEN_WIDTH / 2 or SCREEN_WIDTH
		local zoom = math.min(1, (areaW - 10) / W, (SCREEN_HEIGHT - 20) / H)
		local x = humans > 1 and (pn == PLAYER_1 and SCREEN_WIDTH * 0.25 or SCREEN_WIDTH * 0.75) or _screen.cx
		self:visible(true):xy(x, (SCREEN_HEIGHT - H * zoom) / 2):zoom(zoom)

		local song, steps = GAMESTATE:GetCurrentSong(), GAMESTATE:GetCurrentSteps(pn)
		local chart = ""
		if song and steps then
			local diff = ToEnumShortString(steps:GetDifficulty())
			local ok, name = pcall(function() return THEME:GetString("Difficulty", diff) end)
			chart = song:GetDisplayFullTitle() .. "  -  " .. (ok and name or diff) .. " " .. steps:GetMeter()
		end
		Child("Chart"):settext(chart)

		-- Practice always plays the song (at the player's chosen Music Rate). Only
		-- a song with no music file falls back to waiting at every step.
		s.musicPath = song and song.GetMusicPath and song:GetMusicPath() or nil
		local okRate, rate = pcall(function() return GAMESTATE:GetSongOptionsObject("ModsLevel_Preferred"):MusicRate() end)
		s.rate = (okRate and type(rate) == "number" and rate > 0) and rate or 1
		s.music = s.musicPath ~= nil and s.musicPath ~= ""

		-- the chart's steps, your own saved footing and the parts you marked
		s.menuIndex, s.menuTop, s.custom, s.marks = nil, nil, nil, {}
		s.chartRows, s.layoutName, s.chartKey = ctx.ChartRows(pn)
		if s.chartRows then
			s.custom = Recorder.Parse(ctx.ReadFile(Recorder.FileName(s.chartKey)), s.chartKey, s.chartRows)
			s.marks = Recorder.ParseSections(ctx.ReadFile(Recorder.SectionsFileName(s.chartKey)), s.chartKey)
		end
		-- metronome: the song's timing, and whether it's on (remembered)
		local okTiming, timing = pcall(function() return steps:GetTimingData() end)
		s.timing = okTiming and timing or nil
		s.metronome = FootGuideSettings and FootGuideSettings.Option and FootGuideSettings.Option("metronome") == "on"
		s.lastTick, s.freezeReal = nil, nil
		s.StartJobs()
		self:SetUpdateFunction(Update)
	end

	af.ScreenChangedMessageCommand = function(self)
		local screen = SCREENMAN:GetTopScreen()
		if not (screen and screen:GetName() == "ScreenFootGuideTrainer") then
			StopAudio()
			s.phase, s.stopAt = nil, nil
		end
	end

	return af
end

-- ---------------------------------------------------------------------------

local function RouteInput(event)
	if not event or not (event.GameButton or event.button) then return false end
	local target
	local style = GAMESTATE:GetCurrentStyle()
	if style and style:GetStyleType() == "StyleType_OnePlayerTwoSides" then
		-- doubles: both pads belong to the one player
		local humans = GAMESTATE:GetHumanPlayers()
		target = humans[1] and panels[ToEnumShortString(humans[1])]
	elseif event.PlayerNumber then
		target = panels[ToEnumShortString(event.PlayerNumber)]
	end
	if target and target.Input then return target.Input(event) end
	return false
end

local listeningOn = nil
return Def.ActorFrame{
	ModuleCommand = function(self)
		local screen = SCREENMAN:GetTopScreen()
		if screen and screen ~= listeningOn then
			listeningOn = screen
			screen:AddInputCallback(RouteInput)
		end
	end,
	TrainerPanel(PLAYER_1),
	TrainerPanel(PLAYER_2),
}
