-- Runs FootGuide (module + settings script + trainer) inside a minimal fake
-- StepMania environment on a real chart, to catch runtime errors and check
-- behaviour without launching the game.
--   node test/run.js test/module_smoke.lua <songs root> </Songs/.../file.ssc> <StepsType_Dance_Single> <Difficulty_Hard> [mods]

local songsRoot, stepFile, stepsType, difficulty, mods = ARGS[1], ARGS[2], ARGS[3], ARGS[4], ARGS[5] or ""
local now = -2
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end end

-- ---------------------------------------------------------------- actors
local Actor = {}
Actor.__index = function(self, k)
	if Actor[k] then return Actor[k] end
	return function(self, ...) self.calls[k] = { ... } return self end
end
function Actor:GetChild(name)
	local c = self.childrenByName[name]
	if not c then error("GetChild('" .. tostring(name) .. "') not found under " .. tostring(self.name), 2) end
	return c
end
-- (marks the actors above it, so RunUpdates only walks into frames that have updates)
function Actor:SetUpdateFunction(f)
	self.update = f
	local a = self
	while a and not rawget(a, "hasUpdates") do a.hasUpdates = true; a = rawget(a, "parent") end
	return self
end
-- Strict like the real engine: visible() needs a boolean, settext() a string.
function Actor:visible(v)
	if type(v) ~= "boolean" then error("visible() called with " .. type(v) .. " on " .. tostring(self.name), 2) end
	self.isVisible = v return self
end
function Actor:settext(t)
	if type(t) ~= "string" and type(t) ~= "number" then error("settext() called with " .. type(t) .. " on " .. tostring(self.name), 2) end
	self.text = tostring(t) return self
end
-- positions are stored as px/py so they don't hide the x()/y() methods
function Actor:xy(x, y) self.px, self.py = x, y return self end
function Actor:x(x) self.px = x return self end
function Actor:y(y) self.py = y return self end
function Actor:diffusealpha(a) self.alpha = a return self end
function Actor:playcommand(name)
	local cmd = self.def[name .. "Command"]
	if cmd then cmd(self) end
	for _, c in ipairs(self.children) do c:playcommand(name) end
	return self
end
local function Instantiate(def)
	local obj = setmetatable({ calls = {}, childrenByName = {}, children = {}, def = def, name = def.Name }, Actor)
	for _, childDef in ipairs(def) do
		local child = Instantiate(childDef)
		child.parent = obj
		if rawget(child, "hasUpdates") then obj.hasUpdates = true end
		obj.children[#obj.children+1] = child
		if child.name then obj.childrenByName[child.name] = child end
	end
	if def.InitCommand then def.InitCommand(obj) end
	return obj
end
local function Visible(a) return rawget(a, "isVisible") == true end
local function RunUpdates(a)
	if not rawget(a, "hasUpdates") then return end
	if a.update then a.update(a, 1 / 60) end
	for _, c in ipairs(a.children) do RunUpdates(c) end
end

-- ---------------------------------------------------------------- globals
Def = setmetatable({}, { __index = function(_, cls) return function(t) t.Class = cls return t end end })
Color = { White = { 1, 1, 1, 1 }, Black = { 0, 0, 0, 1 } }
function color(s) return { 1, 1, 1, 1, hex = s } end
lua = { ReportScriptError = function(msg) error("ReportScriptError: " .. msg) end }
PLAYER_1, PLAYER_2 = "PlayerNumber_P1", "PlayerNumber_P2"
SCREEN_WIDTH, SCREEN_HEIGHT = 854, 480
_screen = { w = 854, h = 480, cx = 427, cy = 240 }
function ToEnumShortString(e) return (tostring(e):gsub("^[^_]*_", "")) end
local OLD = { expert = "Challenge", oni = "Challenge", smaniac = "Challenge", heavy = "Hard", maniac = "Hard",
	standard = "Medium", another = "Medium", trick = "Medium", light = "Easy", basic = "Easy" }
function OldStyleStringToDifficulty(d)
	local k = d:lower()
	return "Difficulty_" .. (OLD[k] or (k:sub(1, 1):upper() .. k:sub(2)))
end
function GetNotefieldX(pn) return pn == PLAYER_1 and 213 or 641 end
function SelectMusicOrCourse() return "ScreenSelectMusic" end
function GetNotefieldWidth() return stepsType:find("Double") and 512 or 256 end
SL = { P1 = { ActiveModifiers = { Mini = "0%", DataVisualizations = "None" } },
       P2 = { ActiveModifiers = { Mini = "0%", DataVisualizations = "None" } } }
THEME = {
	GetCurrentThemeDirectory = function() return ROOT end,
	GetPathS = function(_, a, b) return a .. " " .. b end,
	GetString = function(_, a, b) return b end,
}
local played = {}
local music = { starts = {}, stops = 0 }
SOUND = {
	PlayOnce = function(_, p) played[#played+1] = p end,
	PlayMusicPart = function(_, path, start, length) music.starts[#music.starts+1] = { path = path, start = start, length = length } end,
	StopMusic = function() music.stops = music.stops + 1 end,
}
local realNow = 0
function GetTimeSinceStart() return realNow end

function loadfile(path)
	local text = READ(path)
	if not text then return nil, "cannot read " .. path end
	return load(text, "@" .. path:gsub("^.*/mod/", ""))
end

local written = {}
RageFileUtil = { CreateRageFile = function()
	local f = {}
	function f:Open(path, mode)
		self.path = path
		if mode == 2 then written[path] = "" return true end
		self.text = written[path] or READ(songsRoot .. path)
		return self.text ~= nil
	end
	function f:Read() return self.text end
	function f:Write(str) written[self.path] = written[self.path] .. str end
	function f:Close() end
	function f:destroy() end
	return f
end }

local simText = READ(songsRoot .. stepFile)
assert(simText, "cannot read simfile " .. songsRoot .. stepFile)
local bpm = tonumber(simText:match("#BPMS:%s*[%d%.]+=([%d%.]+)"))
local timing = {
	GetElapsedTimeFromBeat = function(_, beat) return beat * 60 / bpm end,
	GetBeatFromElapsedTime = function(_, t) return t * bpm / 60 end,
	GetBPMAtBeat = function() return bpm end,
	GetWarps = function() return {} end,
	GetFakes = function() return {} end,
}
local steps = {
	GetFilename = function() return stepFile end,
	GetStepsType = function() return stepsType end,
	GetDifficulty = function() return difficulty end,
	GetDescription = function() return "" end,
	GetTimingData = function() return timing end,
	GetMeter = function() return 9 end,
}
local tilt = 0
local songPosition = { GetMusicSecondsVisible = function() return now end }
local playerOptions = {
	UsingReverse = function() return mods:lower():find("reverse") ~= nil end,
	Tilt = function() return tilt end,
	Skew = function() return 0 end,
}
local playerState = {
	GetPlayerOptionsString = function() return mods end,
	GetPlayerOptions = function() return playerOptions end,
	GetSongPosition = function() return songPosition end,
}
local isDouble = stepsType:find("Double") ~= nil
GAMESTATE = {
	GetCurrentSteps = function() return steps end,
	GetCurrentSong = function() return {
		GetDisplayFullTitle = function() return "Test Song" end,
		GetMusicPath = function() return "/Songs/Test/test.ogg" end,
	} end,
	GetSongOptionsObject = function() return { MusicRate = function() return 1 end } end,
	IsHumanPlayer = function(_, pn) return pn == PLAYER_1 end,
	GetHumanPlayers = function() return { PLAYER_1 } end,
	GetNumPlayersEnabled = function() return 1 end,
	GetPlayerState = function() return playerState end,
	IsCourseMode = function() return false end,
	GetCurrentStyle = function() return {
		GetStepsType = function() return stepsType end,
		GetStyleType = function() return isDouble and "StyleType_OnePlayerTwoSides" or "StyleType_OnePlayerOneSide" end,
	} end,
}

-- A fake notefield: player at (213, 240), NoteField at y=-125, 64px per beat.
local ZERO_BASED = false   -- flip to test the other ArrowEffects column convention
local function NoteColX(col, n) return (col - (n + 1) / 2) * 64 end
ArrowEffects = {
	GetYOffset = function(_, col, beat) return (beat - now * bpm / 60) * 64 end,
	GetXPos = function(_, col, yOff)
		local n = isDouble and 8 or 4
		if ZERO_BASED then col = col + 1 end
		if col < 1 or col > n then return 0 end
		return NoteColX(col, n)
	end,
	GetYPos = function(_, col, yOff) return yOff end,
	GetAlpha = function() return 1 end,
}
local noteField = setmetatable({ calls = {}, childrenByName = {}, children = {}, def = {}, name = "NoteField" }, Actor)
function noteField:GetX() return 0 end
function noteField:GetY() return -125 end
function noteField:GetZoom() return 1 end
local playerAF = setmetatable({ calls = {}, childrenByName = { NoteField = noteField }, children = {}, def = {}, name = "PlayerP1" }, Actor)
function playerAF:GetX() return 213 end
function playerAF:GetY() return 240 end
function playerAF:GetZoom() return 1 end

local inputCallbacks = {}
local systemMessages = {}
local screenName = "ScreenGameplay"
local function NewScreen(name)
	screenName = name
	inputCallbacks = {}
	local screen = {
		GetName = function() return screenName end,
		AddInputCallback = function(_, fn) inputCallbacks[#inputCallbacks+1] = fn end,
		GetChild = function(_, n) return n == "PlayerP1" and playerAF or nil end,
	}
	function screen:SetNextScreenName(name) self.nextName = name return self end
	function screen:StartTransitioningScreen(msg)
		if msg == "SM_GoToNextScreen" then self.leftTo = self.nextName end
		return self
	end
	return screen
end
local topScreen = NewScreen("ScreenGameplay")
SCREENMAN = {
	GetTopScreen = function() return topScreen end,
	SystemMessage = function(_, msg) systemMessages[#systemMessages+1] = msg end,
}
local roots = {}
MESSAGEMAN = { Broadcast = function(_, msg)
	for _, r in ipairs(roots) do r:playcommand(msg .. "Message") end
end }
local function Send(event)
	local handled = false
	for _, fn in ipairs(inputCallbacks) do if fn(event) then handled = true end end
	return handled
end
local function Key(button, kind)
	Send({ type = "InputEventType_" .. kind, DeviceInput = { button = "DeviceButton_" .. button } })
end
local function CtrlF()
	Key("left ctrl", "FirstPress"); Key("f", "FirstPress"); Key("f", "Release"); Key("left ctrl", "Release")
end
-- A pad press: physical button + its menu meaning (pad Up/Down double as MenuUp/MenuDown).
local MENU_OF = { Left = "MenuLeft", Right = "MenuRight", Up = "MenuUp", Down = "MenuDown", Start = "Start", Back = "Back", Select = "Select" }
local function Release(button, controller)
	return Send({ type = "InputEventType_Release", button = button, GameButton = MENU_OF[button],
		PlayerNumber = PLAYER_1, controller = controller or "GameController_1", DeviceInput = { button = "x" } })
end
local function Press(button, controller)
	return Send({ type = "InputEventType_FirstPress", button = button, GameButton = MENU_OF[button],
		PlayerNumber = PLAYER_1, controller = controller or "GameController_1", DeviceInput = { button = "x" } })
end

-- Simply Love's branch functions, which the module wraps for Trainer mode.
Branch = {
	GameplayScreen = function() return "ScreenGameplay" end,
	AfterSelectMusic = function() return "ScreenGameplay" end,
}

-- ---------------------------------------------------------------- load
-- Old save files: the previous version's global "on" is ignored, "P1=on" becomes On Notes.
written["/Save/FootGuide.txt"] = "on"
assert(loadfile(ROOT .. "Scripts/FootGuide-Settings.lua"))()   -- the theme loads Scripts/ first
check(FootGuideSettings.Mode(PLAYER_1) == "off", "bare 'on' from the first version should be ignored")
written["/Save/FootGuide.txt"] = "P1=on\nP2=off\n"
assert(loadfile(ROOT .. "Scripts/FootGuide-Settings.lua"))()
check(FootGuideSettings.Mode(PLAYER_1) == "notes", "P1=on should become On Notes")
written["/Save/FootGuide.txt"] = nil
assert(loadfile(ROOT .. "Scripts/FootGuide-Settings.lua"))()
check(FootGuideSettings.Mode(PLAYER_1) == "off", "default should be off")
print("settings: defaults + old save files ok")

local module = assert(loadfile(ROOT .. "Modules/FootGuide.lua"))()
check(module["ScreenSelectMusic"] and module["ScreenGameplay"] and module["ScreenFootGuideTrainer"], "missing screens")
local root = Instantiate(module["ScreenGameplay"])
roots[#roots+1] = root
local p1 = root:GetChild("FootGuideP1")
local badges = p1:GetChild("Badges")
local panel = p1:GetChild("Panel")

local function Frames(seconds)
	local frames = math.max(1, math.floor(seconds * 60 + 0.5))
	for _ = 1, frames do RunUpdates(root); now = now + 1 / 60 end
end
local function VisibleBadges()
	local list = {}
	for i = 1, 48 do
		local b = badges:GetChild("Badge" .. i)
		if Visible(b) then list[#list+1] = b end
	end
	return list
end

-- ---------------------------------------------------------------- off by default
root:playcommand("Module")
Frames(0.5)
check(not Visible(p1), "guide should start hidden")
print("gameplay: starts OFF ok")

-- ---------------------------------------------------------------- On Notes
local row = FootGuideSettings.OptionRow()
check(#row.Choices == 5 and row.Choices[2] == "On Notes", "row choices")
row:SaveSelections({ false, true, false, false, false }, PLAYER_1)   -- On Notes
now = -2
root:playcommand("Module")
Frames(0.2)
check(Visible(p1) and not Visible(panel), "On Notes should show badges, not the panel")
now = 20
Frames(1 / 60)
local vis = VisibleBadges()
check(#vis > 0, "no badges visible at t=20")
-- Every badge should sit exactly where the fake notefield draws a note.
local n = isDouble and 8 or 4
for _, b in ipairs(vis) do
	local letter = b:GetChild("Letter").text
	check(letter == "L" or letter == "R", "badge letter " .. tostring(letter))
	check(b.py >= 115 - 2, "badge above the receptors: y=" .. b.py)
	local onColumn = false
	for c = 1, n do if math.abs(b.px - (213 + NoteColX(c, n))) < 0.01 then onColumn = true end end
	check(onColumn, "badge x not on a column: " .. b.px)
end
print(("On Notes: %d badges at t=20, all on note columns, none above the receptors (y=115)"):format(#vis))
local notesCount = #vis

-- 0-based ArrowEffects columns are detected too.
ZERO_BASED = true
now = 20
root:playcommand("Module")
Frames(1 / 60)
for _, b in ipairs(VisibleBadges()) do
	local onColumn = false
	for c = 1, n do if math.abs(b.px - (213 + NoteColX(c, n))) < 0.01 then onColumn = true end end
	check(onColumn, "0-based columns: badge x not on a column: " .. b.px)
end
ZERO_BASED = false
print("On Notes: 0-based column convention detected ok")

-- ---------------------------------------------------------------- Tricky Only
row:SaveSelections({ false, false, true, false, false }, PLAYER_1)
now = 0
root:playcommand("Module")
local maxTricky, trickyFrames, frames = 0, 0, 0
for _ = 1, 60 * 60 do
	RunUpdates(root); now = now + 1 / 60
	local c = #VisibleBadges()
	maxTricky = math.max(maxTricky, c)
	frames = frames + 1
	if c > 0 then trickyFrames = trickyFrames + 1 end
end
check(Visible(p1), "Tricky Only hidden")
print(("Tricky Only: badges on screen %d%% of the first minute, at most %d at once (On Notes: %d at t=20)"):format(
	math.floor(100 * trickyFrames / frames), maxTricky, notesCount))

-- ---------------------------------------------------------------- tilted notefield -> panel
row:SaveSelections({ false, true, false, false, false }, PLAYER_1)
tilt = -0.3
now = 5
root:playcommand("Module")
Frames(0.1)
check(Visible(panel), "tilted perspective should fall back to the panel")
check(systemMessages[#systemMessages]:find("side panel"), "no fallback message")
tilt = 0
print("Tilt: falls back to side panel ok")

-- ---------------------------------------------------------------- Side Panel
row:SaveSelections({ false, false, false, true, false }, PLAYER_1)
now = 10
root:playcommand("Module")
Frames(1)
check(Visible(panel), "Side Panel hidden")
check((panel:GetChild("Summary").text or ""):find("Crossovers"), "panel summary missing")
print("Side Panel: " .. panel:GetChild("Summary").text:gsub("\n", " | "))

-- ---------------------------------------------------------------- Ctrl+F
root:playcommand("Module")   -- registers the Ctrl+F listener on this screen
CtrlF()
check(not Visible(p1), "Ctrl+F should turn the guide off")
CtrlF()
check(FootGuideSettings.Mode(PLAYER_1) == "notes", "Ctrl+F should turn it back on as On Notes")
print("Ctrl+F: off/on ok, saved=" .. written["/Save/FootGuide.txt"]:gsub("\n", " "))

-- ---------------------------------------------------------------- Trainer routing
check(Branch.GameplayScreen() == "ScreenGameplay", "should play normally when not in Trainer mode")
row:SaveSelections({ false, false, false, false, true }, PLAYER_1)
check(Branch.GameplayScreen() == "ScreenFootGuideTrainer", "Trainer mode should route to the trainer")
check(Branch.AfterSelectMusic() == "ScreenFootGuideTrainer", "Trainer mode from song select")
check(not written["/Save/FootGuide.txt"]:find("trainer"), "Trainer mode should not be saved to disk")
print("Trainer routing: ok (not persisted)")

-- ---------------------------------------------------------------- Trainer screen
topScreen = NewScreen("ScreenFootGuideTrainer")
local troot = Instantiate(module["ScreenFootGuideTrainer"])
roots[#roots+1] = troot
troot:playcommand("Module")
local tp = troot:GetChild("TrainerP1")
for _ = 1, 600 do
	RunUpdates(troot)
	if Visible(tp:GetChild("Menu")) then break end
end
check(Visible(tp:GetChild("Menu")), "trainer menu never appeared")
local menuItems = {}
for i = 1, 9 do
	local item = tp:GetChild("Menu"):GetChild("Item" .. i)
	if Visible(item) then menuItems[#menuItems+1] = item:GetChild("Label").text .. " - " .. item:GetChild("Detail").text end
end
print("Trainer sections:\n    " .. table.concat(menuItems, "\n    "))
check(#menuItems >= 2 and menuItems[1]:find("Your footing") and menuItems[2]:find("Whole chart"),
	"the list should start with Your footing, then Whole chart")

check(Press("Back") == true and topScreen.leftTo == "ScreenPlayerOptions", "Back in the menu should go to Player Options")
topScreen.leftTo = nil   -- (the fake screen stays, so the rest of the test can continue)
local menu = tp:GetChild("Menu")
local drill = tp:GetChild("Drill")
local padAF = drill:GetChild("Pad")
local lane = drill:GetChild("Lane")
local BUTTONS = { "Left", "Down", "Up", "Right" }
-- The pad glows the panels the current step needs.
local function CurrentColumns()
	local cols = {}
	for c = 1, n do
		local glow = padAF:GetChild("Panel" .. c):GetChild("Glow")
		if (rawget(glow, "alpha") or 0) >= 0.5 then cols[#cols+1] = c end
	end
	return cols
end
local function TFrames(seconds)
	for _ = 1, math.max(1, math.floor(seconds * 60 + 0.5)) do realNow = realNow + 1 / 60; RunUpdates(troot) end
end
local function Waiting() return lane:GetChild("Heading").text == "WAITING FOR YOUR STEP" end
local function Finished() return Visible(drill:GetChild("Result")) end
-- Advance until the next arrow reaches the line and the music waits.
local function WaitForLine()
	for _ = 1, 60 * 30 do
		if Waiting() or Finished() then return end
		TFrames(1 / 60)
	end
	error("FAIL: the music never stopped at the line")
end
local function DoStep()
	for _, c in ipairs(CurrentColumns()) do
		Press(BUTTONS[(c - 1) % 4 + 1], c > 4 and "GameController_2" or "GameController_1")
	end
end
local function FeetPos()
	local l, r = padAF:GetChild("FootL"), padAF:GetChild("FootR")
	return (l.px or 0) .. "," .. (l.py or 0) .. "|" .. (r.px or 0) .. "," .. (r.py or 0)
end

-- ---------------------------------------------------------------- a section, with the music
check(not rawget(menu.childrenByName, "Mode"), "there should be no step-by-step / music choice any more")
Press("Down"); Press("Up")   -- move the cursor and back (the first tricky section)
local startsBefore, stopsBefore = #music.starts, music.stops
check(Press("Start") == true, "Start should begin a section")
check(Visible(drill), "drill not shown")
check(#music.starts == startsBefore + 1, "the music should start with the section")
local first = music.starts[#music.starts]
check(first.path == "/Songs/Test/test.ogg", "wrong music file")
check(Visible(lane) and not Visible(drill:GetChild("List")), "the scrolling lane should be shown")
-- Don't step: the music must stop when the first arrow reaches the line.
WaitForLine()
check(music.stops > stopsBefore, "music should pause while waiting")
local laneNotes = 0
for k = 1, 32 do if Visible(lane:GetChild("Note" .. k)) then laneNotes = laneNotes + 1 end end
check(laneNotes > 0, "lane should show the waiting arrows")
print(("Trainer: music started at %.2fs, paused at the first step (%d arrows in the lane)"):format(first.start, laneNotes))
print("Trainer first instruction: " .. drill:GetChild("Instruction").text)
-- A wrong panel while waiting counts as a mistake.
local wrong
for c = 1, math.min(n, 4) do
	local needed = false
	for _, x in ipairs(CurrentColumns()) do if x == c then needed = true end end
	if not needed then wrong = c break end
end
Press(BUTTONS[wrong])
check(drill:GetChild("Progress").text:find("Mistakes: 1"), "wrong panel should count a mistake")
DoStep()
check(#music.starts == startsBefore + 2, "music should resume after the step")
print(("Trainer: resumed at %.2fs after the step"):format(music.starts[#music.starts].start))
-- Keep up with the music: step just before each arrow arrives -> no more pauses.
local pausesBefore = music.stops
for _ = 1, 3000 do
	if Finished() then break end
	TFrames(1 / 60)
	if Waiting() then DoStep()
	else
		local note1 = lane:GetChild("Note1")
		if Visible(note1) and note1.py and note1.py <= 188 + 0.1 * 150 then DoStep() end
	end
end
check(Finished(), "section never finished")
print(("Trainer: finished (%s | %s); pauses while keeping up: %d"):format(drill:GetChild("Result").text,
	drill:GetChild("Progress").text, music.stops - pausesBefore))
TFrames(1.5)
check(music.stops > pausesBefore, "music should stop after the section ends")
check(Press("Start") == true, "Start should repeat the section")
check(drill:GetChild("Progress").text:find("Mistakes: 0"), "repeat should reset mistakes")
check(Press("Back") == true, "Back in a drill should return to the menu, not leave")
check(Visible(menu), "Back should show the menu")
print("Trainer: restart/back ok; sounds played: " .. #played)

-- ---------------------------------------------------------------- whole chart: demos, body, explanations
Press("Up")   -- menu cursor to "Whole chart"
Press("Start")
local helps, animated, steps = {}, 0, 0
local crossFront, crossBehind, bodyTurns, legChecks = nil, nil, 0, 0
local body = padAF:GetChild("Body")
-- Each leg must run from a hip (near the middle of the body) to a foot.
local function LegEnds(leg)
	local len = leg.calls.zoomto[2]
	local a = math.rad(leg.calls.rotationz[1] + 90)
	local dx, dy = math.cos(a) * len / 2, math.sin(a) * len / 2
	return { leg.px + dx, leg.py + dy }, { leg.px - dx, leg.py - dy }
end
local function LegsAttached()
	-- (both feet can be drawn at the same spot mid-footswitch, so check each leg reaches a foot)
	local feet = { padAF:GetChild("FootL"), padAF:GetChild("FootR") }
	for _, legName in ipairs({ "LegFront", "LegBack" }) do
		local e1, e2 = LegEnds(body:GetChild(legName))
		local reaches = false
		for _, foot in ipairs(feet) do
			for _, e in ipairs({ e1, e2 }) do
				if math.abs(e[1] - foot.px) < 0.01 and math.abs(e[2] - foot.py) < 0.01 then reaches = true end
			end
		end
		if not reaches then return false end
	end
	return true
end
local lastTorso
local arrowColors, badges, beatLines = {}, 0, 0
local holdSteps, holdsDrawn, keepSteps, padHolds, rollSteps, padRolls = 0, 0, 0, 0, 0, 0
for _ = 1, 5000 do
	WaitForLine()
	if Finished() then break end
	local help = drill:GetChild("Help").text or ""
	-- arrows coloured by note type, feet on badges, holds drawn, beat lines
	for k = 1, 32 do
		local note = lane:GetChild("Note" .. k)
		if Visible(note) then
			local d = note:GetChild("Arrow").calls.diffuse
			if d and d[1] and d[1].hex then arrowColors[d[1].hex] = true end
			if Visible(note:GetChild("Badge")) then badges = badges + 1 end
		end
	end
	local holdBars = 0
	for k = 1, 16 do if Visible(lane:GetChild("Hold" .. k)) then holdBars = holdBars + 1 end end
	if help:find("Roll: keep tapping") or help:find("Keep rolling") then
		rollSteps = rollSteps + 1
		for c = 1, n do
			local t = padAF:GetChild("Panel" .. c):GetChild("Hold")
			if Visible(t) and t.text == "ROLL" then padRolls = padRolls + 1 break end
		end
	end
	if help:find("Hold %u+ down") or help:find("Keep holding") or help:find("Roll: keep tapping") or help:find("Keep rolling") then
		holdSteps = holdSteps + 1
		if holdBars > 0 then holdsDrawn = holdsDrawn + 1 end
	end
	if help:find("Keep holding") then
		keepSteps = keepSteps + 1
		for c = 1, n do
			local t = padAF:GetChild("Panel" .. c):GetChild("Hold")
			if Visible(t) and t.text == "HOLD" then padHolds = padHolds + 1 break end
		end
	end
	for k = 1, 24 do if Visible(lane:GetChild("Line" .. k)) then beatLines = beatLines + 1 break end end
	for line in help:gmatch("[^\n]+") do
		local key = line:match("^%(?(%a+)") or line
		helps[key] = helps[key] or line
		if line:find("^Crossover") and line:find("in front of") then crossFront = crossFront or line end
		if line:find("^Crossover") and line:find("behind") then crossBehind = crossBehind or line end
	end
	-- while the music waits, the demo loop must move the feet, and the body must follow them
	TFrames(0.1); local a = FeetPos()
	check(Visible(body), "body hidden in the trainer")
	if LegsAttached() then legChecks = legChecks + 1 end
	TFrames(0.6); local b = FeetPos()
	if LegsAttached() then legChecks = legChecks + 1 end
	if a ~= b then animated = animated + 1 end
	local torso = body:GetChild("Torso").calls.rotationz[1]
	if lastTorso and math.abs(torso - lastTorso) > 20 then bodyTurns = bodyTurns + 1 end
	lastTorso = torso
	DoStep()
	steps = steps + 1
end
check(Finished(), "whole chart never finished")
local colorNames = {}
for hex in pairs(arrowColors) do colorNames[#colorNames+1] = hex end
table.sort(colorNames)
check(#colorNames >= 2, "arrows should be coloured by note type: " .. table.concat(colorNames, " "))
check(not arrowColors["#33aaff"] and not arrowColors["#ff7043"], "arrows should no longer be coloured by foot")
check(badges > 0, "each arrow should show its foot on a badge")
check(holdsDrawn == holdSteps, ("hold bars should be drawn whenever a hold is down (%d of %d steps)"):format(holdsDrawn, holdSteps))
check(padHolds == keepSteps, ("the pad should mark a held panel (%d of %d steps)"):format(padHolds, keepSteps))
check(padRolls == rollSteps, ("the pad should mark a roll (%d of %d steps)"):format(padRolls, rollSteps))
check(beatLines >= steps * 0.95, ("beat lines should be shown (%d of %d steps)"):format(beatLines, steps))
local legend1 = lane:GetChild("Legend"):GetChild("Item1")
check(Visible(legend1) and legend1:GetChild("Label").text:find("^%d+%a%a$"), "the colour key should list the note types")
print(("Lane: note colours %s; hold bars on %d of %d hold/roll steps; pad marked HOLD on %d of %d, ROLL on %d of %d"):format(
	table.concat(colorNames, " "), holdsDrawn, holdSteps, padHolds, keepSteps, padRolls, rollSteps))
check(animated > steps * 0.5,("demo animation only moved on %d of %d steps"):format(animated, steps))
check(legChecks == 2 * steps, ("legs not attached to the feet on %d of %d frames checked"):format(2 * steps - legChecks, 2 * steps))
check(bodyTurns > 0, "the body never turned")
print(("Whole chart: %d steps, demo moved the feet on %d, body turned on %d; legs always attached to the feet"):format(
	steps, animated, bodyTurns))
print("  Explanations seen:")
for _, key in ipairs({ "Footswitch", "Crossover", "Bracket", "Jump", "Spin", "Body", "Still", "Doublestep", "Jack", "Hold", "Keep" }) do
	if helps[key] then print("    " .. helps[key]) end
end
if crossFront then print("    " .. crossFront) end
if crossBehind then print("    " .. crossBehind) end
check(helps["Crossover"], "no crossover explanation on a chart with crossovers")

-- ---------------------------------------------------------------- alternative footings
Press("Back")   -- whole chart finished -> section list
check(Visible(menu), "Back should show the menu")
-- pick the first tricky section that can be footed more than one way
local target, ways
for i = 3, 9 do
	local item = menu:GetChild("Item" .. i)
	local n = Visible(item) and tonumber((item:GetChild("Detail").text or ""):match("(%d+) ways"))
	if n then target, ways = i, n break end
end
if not target then
	print("Footing alternatives: none on this chart")
else
	local cur = math.floor((menu:GetChild("Cursor").py - 126) / 30 + 1.5)
	for _ = cur, target - 1 do Press("Down") end
	for _ = target, cur - 1 do Press("Up") end
	print(("Footing alternatives for %s:"):format(menu:GetChild("Item" .. target):GetChild("Label").text))
	local names = {}
	for k = 1, ways do
		print("    " .. menu:GetChild("Footing").text .. "\n        " .. menu:GetChild("FootingInfo").text)
		names[k] = menu:GetChild("Footing").text
		Press("Right")
	end
	check(names[1]:find("Footing 1 of"), "Left/Right should cycle footings: " .. names[1])
	check(menu:GetChild("Footing").text == names[1], "cycling all the way should come back to the first footing")
	local function PlayCollect()
		local headlines, progress, helpLines = {}, nil, {}
		Press("Start")
		for _ = 1, 400 do
			WaitForLine()
			if Finished() then break end
			headlines[#headlines+1] = drill:GetChild("Instruction").text
			progress = drill:GetChild("Progress").text
			for line in (drill:GetChild("Help").text or ""):gmatch("[^\n]+") do helpLines[#helpLines+1] = line end
			DoStep()
		end
		check(Finished(), "footing section never finished")
		Press("Back")
		return table.concat(headlines, " | "), progress, helpLines
	end
	local recommended = PlayCollect()
	Press("Left")   -- the last alternative
	local altName = menu:GetChild("Footing").text:match(": (.-)  >")
	local alternative, altProgress, altHelp = PlayCollect()
	check(alternative ~= recommended, "the alternative footing should teach different steps")
	check(altProgress:find("(" .. altName .. ")", 1, true), "progress should name the footing: " .. tostring(altProgress))
	print(("  Played '%s': %s"):format(altName, altProgress))
	for _, line in ipairs(altHelp) do
		if line:find("^Doublestep") then print("    " .. line) break end
	end

	-- Where is the footswitch option offered, and what does it change?
	local cur = math.floor((menu:GetChild("Cursor").py - 126) / 30 + 1.5)
	for _ = 1, cur - 1 do Press("Up") end
	for i = 1, 9 do
		local item = menu:GetChild("Item" .. i)
		if not Visible(item) then break end
		local n = tonumber((item:GetChild("Detail").text or ""):match("(%d+) ways")) or 1
		for _ = 1, n do
			if menu:GetChild("Footing").text:find("Footswitches") then
				print(("  %s offers footswitches: %s"):format(item:GetChild("Label").text,
					menu:GetChild("FootingInfo").text:match("%((.*)%)$")))
				local recommended
				for _ = 1, n do
					Press("Right")
					if menu:GetChild("Footing").text:find("Recommended") then
						recommended = menu:GetChild("FootingInfo").text:match("%((.*)%)$")
					end
				end
				print("      instead of: " .. tostring(recommended))
			end
			Press("Right")
		end
		Press("Down")
	end
end

-- ---------------------------------------------------------------- your own footing
local own = tp:GetChild("Own")
-- (the list scrolls, so go to the top first, then down)
local function MenuTo(index)
	for _ = 1, 40 do Press("Up") end
	for _ = 1, index - 1 do Press("Down") end
end
local function Highlighted()
	local row = math.floor((menu:GetChild("Cursor").py - 126) / 30 + 1.5)
	return menu:GetChild("Item" .. row)
end
local function OwnLabels()
	local labels = {}
	for i = 1, 4 do
		local c = own:GetChild("Choice" .. i)
		if Visible(c) then labels[#labels+1] = c:GetChild("Label").text end
	end
	return labels
end
local function OwnTo(text)
	for k, label in ipairs(OwnLabels()) do
		if label:find(text, 1, true) then
			local cur = math.floor((own:GetChild("Cursor").py - 170) / 40 + 1.5)
			for _ = cur, k - 1 do Press("Down") end
			for _ = k, cur - 1 do Press("Up") end
			return true
		end
	end
	error("FAIL: no choice " .. text .. " in " .. table.concat(OwnLabels(), " / "))
end
local function SavedFile()
	for path, text in pairs(written) do
		if path:find("^/Save/FootGuide/custom%-") then return path, text end
	end
end
local function RunLoading()
	for _ = 1, 3000 do
		if Visible(menu) then return end
		RunUpdates(troot)
	end
	error("FAIL: analysis never finished")
end

-- 1. Start from the recommended footing and edit one step.
MenuTo(1)
check(menu:GetChild("Item1"):GetChild("Label").text == "Your footing", "first item should be Your footing")
Press("Start")
check(Visible(own), "Start on Your footing should open its choices")
print("Your footing choices (none yet): " .. table.concat(OwnLabels(), " / "))
OwnTo("Start from the recommended")
Press("Start")
local inst0 = drill:GetChild("Instruction").text
check(drill:GetChild("Progress").text:find("Your footing   Step 1 /"), "editor progress: " .. tostring(drill:GetChild("Progress").text))
Press("Right")
local inst1 = drill:GetChild("Instruction").text
check(inst1 ~= inst0, "Left/Right should change the feet of the step")
print("Editor: step 1 '" .. inst0 .. "' -> '" .. inst1 .. "'")
Press("Down"); Press("Down"); Press("Up")
check(drill:GetChild("Progress").text:find("Step 2 /"), "Up/Down should move between steps")
Press("Back")   -- save
RunLoading()
local path, text = SavedFile()
check(path and text:find("\n1 [%-%d%.]+ [LR]+ !"), "edited step should be saved with a '!'")
check(menu:GetChild("Item1"):GetChild("Detail").text:find("steps set"), "Your footing should show steps set")
MenuTo(4)
check(menu:GetChild("Footing").text:find("Your footing"), "Your footing should be offered (and picked) in sections: "
	.. menu:GetChild("Footing").text)
print("Saved to " .. path .. "; sections now offer: " .. menu:GetChild("Footing").text)

-- 2. Record it by dancing (a dancer who keeps their feet on the panels).
local function ColButton(c) return BUTTONS[(c - 1) % 4 + 1], c > 4 and "GameController_2" or "GameController_1" end
local function PressCol(c) Press(ColButton(c)) end
local function ReleaseCol(c) Release(ColButton(c)) end
MenuTo(1); Press("Start")
OwnTo("Record it by dancing")
-- feet on the start panels (single: Left + Right; doubles: the two middle panels)
local startL, startR = (n > 4) and 4 or 1, (n > 4) and 5 or 4
PressCol(startL); PressCol(startR)
Press("Start")
check(drill:GetChild("Instruction").text == "Dance it your way", "recording should start straight away, without asking anything: "
	.. drill:GetChild("Instruction").text)
local startsAtRecord = #music.starts
check(startsAtRecord > 0, "the music should play while recording")
-- dance: feet alternate, each foot stays on its panel until it moves
local foot = { L = startL, R = startR }       -- column each foot is on
local nextFoot = "R"
local recorded = 0
for _ = 1, 40 do
	WaitForLine()
	local cols = CurrentColumns()
	if #cols == 0 then break end
	if #cols == 1 then
		local f, target = nextFoot, cols[1]
		local other = (f == "L") and "R" or "L"
		if foot[other] == target then ReleaseCol(target); foot[other] = nil end   -- footswitch: make room
		if foot[f] then ReleaseCol(foot[f]) end
		PressCol(target); foot[f] = target
		nextFoot = other
	else
		for f, c in pairs(foot) do ReleaseCol(c); foot[f] = nil end
		PressCol(cols[1]); foot.L = cols[1]
		PressCol(cols[2]); foot.R = cols[2]
	end
	recorded = recorded + 1
end
print("Recording: " .. drill:GetChild("Progress").text)
check(drill:GetChild("Progress").text:find("Tracking: %d+%% sure"), "recording should show the tracking confidence")
Press("Back")   -- stop and keep what's recorded
RunLoading()
path, text = SavedFile()
local lines = 0
for _ in text:gmatch("\n%d+ [%-%d%.]+ [LR]+ [%.%?!]") do lines = lines + 1 end
check(lines >= 40, ("the recorded steps should be saved (%d lines)"):format(lines))
print(("Recording stopped after %d steps; file has %d steps; menu says: %s"):format(recorded, lines,
	menu:GetChild("Item1"):GetChild("Detail").text))

-- 2b. A dancer who hovers (taps and lifts) gives the tracker less to go on,
-- but it still never stops to ask: every step is recorded.
MenuTo(1); Press("Start")
OwnTo("Record it by dancing")
for _, c in ipairs({ startL, startR }) do ReleaseCol(c) end
Press("Start")
local taps, asked = 0, 0
for _ = 1, 120 do
	WaitForLine()
	if drill:GetChild("Instruction").text ~= "Dance it your way" then asked = asked + 1 end
	local cols = CurrentColumns()
	if #cols == 0 then break end
	-- tap and lift: the pad never shows a foot resting anywhere
	for _, c in ipairs(cols) do PressCol(c) end
	TFrames(0.05)
	for _, c in ipairs(cols) do ReleaseCol(c) end
	taps = taps + 1
end
print(("Hovering dancer: %d steps, interrupted %d times; %s"):format(taps, asked, drill:GetChild("Progress").text))
check(asked == 0, "recording should never stop to ask which foot is which")
Press("Back")
RunLoading()

-- 3. Edit: Start jumps to steps marked '?'
MenuTo(1); Press("Start")
OwnTo("Edit it step by step")
Press("Start")
local unsure = tonumber(drill:GetChild("Progress").text:match("(%d+) marked"))
if unsure and unsure > 0 then
	Press("Start")
	check(drill:GetChild("Help").text:find("Marked '%?'"), "Start should jump to a step marked '?'")
	Press("Right")   -- fix it
	check(tonumber(drill:GetChild("Progress").text:match("(%d+) marked")) == unsure - 1, "fixing a '?' step should clear its mark")
	print(("Editor: %d steps marked '?'; jumped to one and fixed it"):format(unsure))
else
	print("Editor: no steps marked '?' in this recording")
end
Press("Back")
RunLoading()

-- 4. Delete it.
MenuTo(1); Press("Start")
OwnTo("Delete it")
Press("Start")
RunLoading()
check(menu:GetChild("Item1"):GetChild("Detail").text:find("record or edit"), "after deleting, Your footing should be empty again")
MenuTo(4)
check(not menu:GetChild("Footing").text:find("Your footing"), "a deleted footing shouldn't be offered any more")
print("Delete: ok")

-- ---------------------------------------------------------------- metronome
local function Ticks()
	local n = 0
	for _, p in ipairs(played) do if p:find("assist tick") or p:find("MenuTimer tick") then n = n + 1 end end
	return n
end
MenuTo(3)
check(menu:GetChild("About").text:find("Metronome: OFF"), "metronome should start off: " .. menu:GetChild("About").text)
Press("Select")
check(menu:GetChild("About").text:find("Metronome: ON"), "Select should turn the metronome on")
check(written["/Save/FootGuide.txt"]:find("metronome=on"), "the metronome setting should be saved")
local before = Ticks()
Press("Start")
TFrames(1.5)   -- pre-roll: the music is playing
local playingTicks = Ticks() - before
check(playingTicks >= math.floor(1.5 * bpm / 60) - 1, ("metronome should tick on the beat while playing (%d ticks in 1.5s at %.1f BPM)"):format(playingTicks, bpm))
WaitForLine()
before = Ticks()
TFrames(1.5)   -- waiting for a step: keeps the tempo
local waitingTicks = Ticks() - before
check(waitingTicks >= math.floor(1.5 * bpm / 60) - 1, ("metronome should keep ticking while waiting (%d ticks in 1.5s)"):format(waitingTicks))
check((lane:GetChild("Bpm").text or ""):find(("%d BPM"):format(math.floor(bpm + 0.5))), "BPM shown: " .. tostring(lane:GetChild("Bpm").text))
print(("Metronome: %d ticks in 1.5s playing, %d in 1.5s waiting; shows '%s'"):format(playingTicks, waitingTicks, lane:GetChild("Bpm").text))
Press("Back")
Press("Select")   -- off again
check(menu:GetChild("About").text:find("Metronome: OFF"), "Select should turn the metronome off again")

-- ---------------------------------------------------------------- marking hard parts while practising
-- practise the first section that has another footing, using that other footing
local markIndex
for i = 3, 12 do
	MenuTo(i)
	local item = Highlighted()
	if Visible(item) and (item:GetChild("Detail").text or ""):find("ways") then markIndex = i break end
end
check(markIndex, "no section with alternative footings to mark")
Press("Right")
local styleName = menu:GetChild("Footing").text:match(": (.-)  >")
Press("Start")
for _ = 1, 4 do WaitForLine(); DoStep() end
WaitForLine()
Press("Select")
local note = drill:GetChild("Note").text
check(Visible(drill:GetChild("Note")) and note:find("^Marked measures"), "Select should mark this part: " .. tostring(note))
local m1, m2 = note:match("Marked measures (%d+)%-(%d+)")
print("Marking: " .. note)
local marksPath, marksText
for p, t in pairs(written) do if p:find("sections%-") then marksPath, marksText = p, t end end
check(marksText and marksText:find(("\n%d %d %%w+"):format(m1 - 1, m2 - 1)), "the mark should be saved: " .. tostring(marksText))
Press("Back")
local label = ("Marked: Measures %s-%s"):format(m1, m2)
MenuTo(3)
check(Highlighted():GetChild("Label").text == label, "the marked part should be listed under Whole chart: "
	.. tostring(Highlighted():GetChild("Label").text))
check(menu:GetChild("Footing").text:find(styleName, 1, true), ("it should open with the footing it was marked with (%s): %s"):format(
	styleName, menu:GetChild("Footing").text))
print(("Menu: '%s' with %s"):format(label, menu:GetChild("Footing").text))
-- practise the marked part, and unmark it from inside
Press("Start")
WaitForLine()
Press("Select")
check(drill:GetChild("Note").text:find("^Unmarked"), "Select inside a marked part should unmark it: " .. drill:GetChild("Note").text)
Press("Back")
MenuTo(3)
check(Highlighted():GetChild("Label").text ~= label, "an unmarked part should leave the list")
print("Unmarking: ok")

print("SMOKE OK")
