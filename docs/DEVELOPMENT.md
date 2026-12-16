# Developing FootGuide

## Repository layout

```
mod/                          everything that gets installed, laid out like the Simply Love folder
  Modules/FootGuide.lua         the module: chart loading, gameplay badges / side panel, Ctrl+F, trainer routing
  Modules/FootGuide/Solver.lua  the footing solver (pure Lua 5.1, no game dependencies)
  Modules/FootGuide/Trainer.lua the trainer screen's actors and logic
  Modules/FootGuide/Recorder.lua the foot tracker for "Your footing" + its save format (pure Lua)
  Scripts/FootGuide-Settings.lua per-player mode + the Player Options row
install.ps1, uninstall.ps1    Windows installer / uninstaller
Install/Uninstall FootGuide.bat   double-click wrappers for the two scripts
tools/theme-patch.ps1         the file list and the metrics.ini / en.ini edits, shared by both scripts
tests/                        tests that run outside the game (see below)
docs/                         this file
```

## How it hooks into Simply Love

- **Modules.** Simply Love loads every `*.lua` in its `Modules/` folder at startup. Each one returns a table of `ScreenName -> ActorFrame`, and those actors are drawn on top of that screen and receive a `ModuleCommand` whenever it appears. `FootGuide.lua` adds actors for `ScreenSelectMusic` (Ctrl+F), `ScreenGameplay` (badges / side panel) and `ScreenFootGuideTrainer`. Files inside `Modules/FootGuide/` aren't loaded automatically; `FootGuide.lua` loads them with `loadfile`.
- **Scripts.** `Scripts/FootGuide-Settings.lua` is loaded by the theme at startup. It defines the global `FootGuideSettings`, which both the module and `metrics.ini` use.
- **Player Options row.** `metrics.ini` lists the row in `[ScreenPlayerOptions] LineNames` and defines it as `LineFootGuide="lua,FootGuideSettings.OptionRow()"`.
- **Trainer screen.** `[ScreenFootGuideTrainer]` in `metrics.ini` is a bare `ScreenWithMenuElements`; all its content comes from the module. To get there, `FootGuide.lua` wraps Simply Love's `Branch.GameplayScreen` and `Branch.AfterSelectMusic`. When any player's mode is Trainer, those return `ScreenFootGuideTrainer` instead of `ScreenGameplay`.

## The solver

`Solver.lua` exposes:

- `ExtractNoteData(text, filetype, stepsType, difficulty, description, normalize)`: finds one chart in `.sm` / `.ssc` text.
- `ParseNotes(noteData, numCols)`: returns `{col, beat, kind, endBeat}`.
- `BuildRows(notes)`: groups notes (which need `.time` / `.endTime`) into rows, and works out which columns are held during each row.
- `Solve(rows, layoutName, yield)`: returns per-row `{notes = {col, foot}, L, R, movedL, movedR, tech}` plus totals.

It's a dynamic-programming search (beam width 48) over states of the form *(left foot placement, right foot placement, which foot moved last)*. A placement is a single panel, a bracket (two panels within 1.5 panel-widths), or "float" (pushed off a panel by a footswitch). Costs live in `Solver.Weights`:

| Cost | Default | Charged for |
|---|---|---|
| `DOUBLESTEP` | 1000 | the same foot twice in a row on different panels; free while the other foot holds, and scaled down after long gaps |
| `SPIN` | 600 | the left foot two or more panels right of the right foot |
| `SLOW_FOOTSWITCH` / `FOOTSWITCH` | 400 / 100 | stepping onto the other foot's panel, slow (>= 0.2s) / fast |
| `HOLD_TAP` | 400 | tapping with a foot that's holding |
| `SPREAD` | 150 | legs spread more than 2.6 panels (doubles) |
| `FAST_JACK` / `JACK` | 70 / 20 | the same foot on the same panel consecutively, fast / slow |
| `CROSSOVER` | 40 | per panel-width of crossing, per row spent crossed |
| `BRACKET` | 30 | a bracket |
| `STACKED` | 15 | feet vertically aligned (Up + Down) |
| `DISTANCE` | 10 | per panel-width of foot travel |

### Body direction

`Solver.Facing(lx, ly, rx, ry, previous)` returns which way the hips face, in degrees: 0 means facing the screen, and negative means turned to the player's right. Every solved row gets a `facing`, computed in order, so turns are continuous.

For each candidate angle (in 5-degree steps), the cost is:

```
CROSS * (crossing / 180)^2 + TURN * (|angle| / 180)^2 + TURN_RATE * |change from previous| / 180
```

Here `crossing` is the angle between the body's right-hand direction and the left-foot-to-right-foot direction. Angles where `crossing` exceeds `MAX_CROSS` (120 degrees, beyond what hips can twist) are never chosen. The leg whose foot is further along the facing direction is the front leg. That's how the trainer decides between "across in front of" and "around behind", and which leg it draws on top.

Some reference results:

| Stance | Facing | Front leg |
|---|---|---|
| L-D-R crossover (left foot on Right, right foot on Down) | -80 (turned right) | left (in front) |
| L-U-R crossover (left foot on Right, right foot on Up) | +80 (turned left) | right, so the left leg goes behind |
| Halfway through a spin | keeps the direction it was already turning | |

These are checked by `npm test`.

### The foot tracker (Recorder.lua)

A pad reports only which panels are pressed and released. The tracker keeps a beam of hypotheses (states from `Solver.NewStepper`). When a row is completed, it extends each hypothesis by each possible option and scores it as:

```
log p += -stepCost / TEMPERATURE  +  evidence
```

The evidence comes from the pad:
- `-PLANTED` (12) if a foot "moved" while its previous panel is still held and isn't part of the step;
- `+LIFTED` (1.5) if the moving foot let go of its panel just before the press (not counting a quick tap: a panel let go within `TAP` (0.15s) of being hit says nothing, since a tapping dancer lets go of every panel straight away);
- `-LIFTED/2` if a foot let go but supposedly didn't step;
- `-CROSSED_JUMP` (2) for a jump that lands crossed.

`PLANTED` is larger than any step cost the tracker will see, so a held panel always wins. The recorded footing is the best chain of hypotheses (Viterbi), so later evidence can fix earlier steps. Each row's certainty is the share of that row's beam that agrees.

**Confidence** is the probability that the feet are where the best hypothesis puts them, summed over hypotheses with the same placements. It's only shown; the tracker never stops to ask the player. Rows decided with certainty below `UNSURE` (0.65) are marked `?`.

`tests/recorder.lua` drives it with simulated dancers:
- **rest:** feet stay on their panels until they move;
- **tap:** every panel is released 80ms after it's hit.

Each style dances three true footings (recommended, face forward, footswitches), and the test asserts accuracy and how many errors go unmarked. A tapping dancer's unusual choices (e.g. deliberate doublesteps) are physically indistinguishable on a pad, so those cases are reported, not asserted.

### Your footing (file format)

`Save/FootGuide/custom-<hash of the chart key>.txt`:

```
FootGuide custom footing 1
chart <simfile>|<stepstype>|<difficulty>|<description>|<turn mapping>
<row> <beat> <feet> <flag>      e.g. "12 16.5000 L ."    flag: "." recorded, "?" unsure, "!" set by hand
```

Rows not listed are left to the solver. Lines whose beat no longer matches the chart are ignored.

### Marked sections (file format)

`Save/FootGuide/sections-<hash of the chart key>.txt`:

```
FootGuide sections 1
chart <chart key>
<first measure> <last measure> <footing style key>     measures counted from 0; style: standard, nospin, forward, footswitch or custom
```

### Metronome

While the trainer's music plays, the beat comes from `TimingData:GetBeatFromElapsedTime` at the trainer's clock. While the music waits for a step, beats keep counting in real time at `GetBPMAtBeat` × Music Rate. A tick plays whenever the whole-beat number goes up, accented on every 4th beat. The on/off setting is stored in `Save/FootGuide.txt` as `metronome=on|off`, via `FootGuideSettings.Option` and `SetOption`.

### Footing styles

`Solver.Styles` lists alternative ways to foot a chart, as overrides of `Solver.Weights` passed to `Solver.Solve(rows, layout, yield, weights)`:

| Style | Overrides | Effect |
|---|---|---|
| `standard` | none | the recommended footing |
| `nospin` | `SPIN`, `DOUBLESTEP` 260, `FACE_AWAY` 300 beyond 100 degrees | crossovers allowed, never facing away; doublesteps instead of spinning |
| `forward` | `SPIN`, `CROSSOVER` 400, `DOUBLESTEP` 200, `FACE_AWAY` beyond 60 degrees | no crossovers or big turns; doublesteps instead |
| `footswitch` | cheaper `FOOTSWITCH` / `SLOW_FOOTSWITCH` (20 / 60), dearer jacks and `CROSSOVER` 160, `DOUBLESTEP` 1500, `FACE_AWAY` beyond 100 degrees | footswitches out of jacks, crossovers and turns |

`FACE_AWAY` makes the footing search track the body direction in its states, using `Solver.Facing` at a coarse 15-degree resolution and memoised. It's off (0) for the standard style, so the recommended footing and its tuning are unaffected.

The trainer solves each style once per chart (cached per style) and, for each section, keeps the alternatives whose footing differs there. It also drops any that break the style's promise:
- `STYLE_MAX_TURN` in `Trainer.lua`: the maximum body turn.
- For `footswitch`: it must use a footswitch and reduce the number of "hard" steps (crossovers, spins, doublesteps and fast jacks) without adding doublesteps. On its own, cheap footswitching adds needless swaps and even crossovers, so the trainer only offers it where it actually helps.

The weights were tuned with `tests/compare.lua`. It compares the solver's crossover, footswitch, bracket and doublestep counts against the `#TECHCOUNTS` that ITGmania stores in its song cache, and those come from ITGmania's own C++ StepParity solver.

## Engine details worth knowing

- **Input events.** `event.button` is the physical button (pad panels are `"Left"`, `"Down"`, ...). `event.GameButton` is its menu meaning (`"MenuUp"`, `"Start"`, `"Back"`, ...). Return `true` from an input callback when you have handled the input yourself.
- **Back on a ScreenWithMenuElements** does nothing by default; the trainer starts the transition itself, back to `ScreenPlayerOptions` for the same song (`SetNextScreenName("ScreenPlayerOptions"):StartTransitioningScreen("SM_GoToNextScreen")`).
- **Badges** are positioned with `ArrowEffects.GetYOffset / GetXPos / GetYPos / GetAlpha`, composed with the transforms of `PlayerP1` and its `NoteField` child. Mini comes from the NoteField's zoom. The code checks at runtime whether ArrowEffects columns are 1-based or 0-based.
- **Music in the trainer** uses `SOUND:PlayMusicPart(path, start, length, fadeIn, fadeOut, loop, applyRate)` and `SOUND:StopMusic()`, with its own clock (`GetTimeSinceStart()` × music rate).

## Tests

The Lua runs under [fengari](https://github.com/fengari-lua/fengari), a Lua VM in JavaScript, so no game or native Lua is needed. The code sticks to the subset of Lua shared by 5.1 (ITGmania) and 5.3 (fengari).

```bash
npm install

# Synthetic patterns with known footing: crossovers, footswitches, jacks, holds, brackets...
# Also runs the foot tracker test on one chart, if it's installed (skipped otherwise).
npm test

# The whole mod (settings row, gameplay badges, side panel, Ctrl+F, trainer in both modes)
# in a fake StepMania environment, on a real chart from your library.
# Paths to songs are relative to the first argument.
node tests/run.js tests/module_smoke.lua "C:/Games/ITGmania" "/Songs/Pack/Song/Song.ssc" StepsType_Dance_Single Difficulty_Hard
node tests/run.js tests/module_smoke.lua "C:/Games/ITGmania" "/Songs/Pack/Song/Song.ssc" StepsType_Dance_Double Difficulty_Hard "Mirror, Reverse"

# The foot tracker with simulated dancers (on any chart).
node tests/run.js tests/recorder.lua "C:/Games/ITGmania/Songs/Pack/Song/Song.sm" Hard

# Compare against ITGmania's own technique counts. The arguments are: the song cache,
# the folders that contain Songs/ (separated by ;), max songs, "verbose" or "",
# weight overrides, and "use every Nth song".
node tests/run.js tests/compare.lua "%APPDATA%/ITGmania/Cache/Songs" "C:/Games/ITGmania;%APPDATA%/ITGmania" 100000 "" "" 20
node tests/run.js tests/compare.lua "<cache>" "<roots>" 100000 "" "CROSSOVER=60,BRACKET=40" 20   # try other weights
```

In the smoke test, `module_smoke.lua` replaces the engine with small stubs: actors that record calls, a fake NoteField with `ArrowEffects`, fake input events, and a fake music player. If you use a new engine API, add a stub there.

## Ideas

- **Loop and ramp in Practice mode:** loop a section, speed it up after each clean pass, and slow it down after misses.
- **A pattern sheet** before the song: the whole chart with L/R written on every arrow.
- **Fading guidance:** badges fade out the more times you've seen a pattern.
- **More languages** for the option row.
