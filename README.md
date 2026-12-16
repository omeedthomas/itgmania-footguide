# FootGuide

**Learn foot patterns in ITGmania.** FootGuide is a mod for the [Simply Love](https://github.com/itgmania/itgmania/tree/release/Themes/Simply%20Love) theme in [ITGmania](https://www.itgmania.com/). It works out the best way to foot every step of a chart (which foot hits which arrow) and shows it to you while you play, or walks you through the hard parts in a practice trainer.

## Why it helps

Reading arrows and hitting them on time is only half of dance games. The other half is **footing**: which foot takes each arrow. Bad footing is what turns a playable chart into a mess of doublesteps, spins and missed notes. Good players do it without thinking, but nobody tells you how. The game only knows *which arrow* you pressed, never *which foot* you used.

FootGuide fills that gap:

- **It finds the footing.** For any dance single or double chart, it searches every way of placing your feet and picks the one that flows best. It avoids doublesteps, keeps crossovers to where they're needed, and handles holds, jumps, brackets and footswitches. This is the same idea ITGmania uses internally to count crossovers and footswitches. FootGuide's results were tuned to agree with ITGmania's own counts on hundreds of charts.
- **It shows you while you play,** without cluttering the screen: a small **L** or **R** rides on each arrow in your own notefield. A "tricky only" mode marks just the hard spots.
- **It learns your footing.** Record how *you* dance a chart. The trainer tracks your feet from the pad's presses, then lets you fix any step by hand and practise your own footing like any other.
- **It teaches the hard parts.** The trainer finds the trickiest sections of a chart. It animates each move on a big pad and explains footswitches, crossovers and brackets in plain words. Then it lets you drill them with the song playing and pausing whenever you haven't taken the next step yet.

## What you get

Pick a mode for each player on the **Player Options** screen (press Start again after choosing a song). The **Foot Guide** row is on the first page:

| Mode | What it does |
|---|---|
| **Off** | Nothing. This is the default. |
| **On Notes** | An **L** (blue) or **R** (orange) badge on every arrow in your notefield. Tricky steps get a yellow ring and a tag: `XO` crossover, `FS` footswitch, `BR` bracket, `SPIN`, and `DS` (unavoidable doublestep). |
| **Tricky Only** | The same badges, but only on tricky steps and the two steps leading into each. Use this once the basics are automatic. |
| **Side Panel** | A dance-pad diagram showing where your feet should be and how your body is turned, plus a scrolling L/R lane, beside the notefield. |
| **Trainer** | Practise instead of playing (see below). |

The badges follow your speed mod, Mini, Reverse, notefield offset and Hidden/Sudden. Each player's choice is remembered. With a keyboard, **Ctrl+F** turns the guide on and off for everyone.

### The trainer

1. **Pick a section, and how to foot it.** The trainer lists the whole chart, then its trickiest 2-measure stretches, labelled with what's in them (for example "Measures 6-7: 2 crossovers, 1 spin (2 ways)").

   Many sections can be footed more than one way, and **Left/Right** switches between them. Each option says what it involves, so you can pick the one that suits you:

   | Footing | What it does | Example (Break Down!, measures 6-7) |
   |---|---|---|
   | **Recommended** | The smoothest footing overall: crossovers and spins where the chart flows that way. | 2 crossovers, 1 spin; body turns up to 155 degrees |
   | **No spins** | Never turns your back to the screen. Crossovers are fine, but it doublesteps instead of spinning: the "half crossover, then doublestep" approach. | (same as Face forward here) |
   | **Face forward** | Stays square to the screen. Avoids crossovers and turns, and doublesteps instead. | 2 doublesteps; body turns up to 45 degrees |
   | **Footswitches** | Swaps feet on a repeated arrow to get out of a jack, a crossover or a big turn. | (offered elsewhere: e.g. Could It Be You, measures 39-40: 1 crossover + 2 footswitches, turning 55 degrees, instead of 2 crossovers turning 160 degrees) |

   An alternative is only listed if it actually differs in that section and keeps its promise. For example:
   - "No spins" is hidden if it would still turn you away from the screen.
   - "Footswitches" only appears where its footswitches replace harder steps: fewer crossovers, spins, doublesteps and fast jacks in total, and never more doublesteps.
2. **Practise with the music.** The song plays at your chosen Music Rate and the arrows scroll up to a line. If an arrow reaches the line before you've stepped, the music **pauses and waits** while the pad demonstrates the move. Keep up, and it never stops. To go slower, lower the Music Rate on Player Options.

   The scrolling lane shows the rhythm and the holds, so you can see *why* a footing is the way it is:
   - **Note types:** arrows are coloured like in the game: red 4ths, blue 8ths, purple 12ths, yellow 16ths, pink 24ths, orange 32nds and so on. A key on the left lists the types in the section.
   - **Feet:** each arrow carries an **L** or **R** badge in that foot's colour.
   - **Beat lines** cross the lane on every beat, brighter at the start of each measure, so you can count how many notes fall in a beat.
   - **Holds and rolls** are drawn as bars, in the colour of the foot holding them, down to where they end; a roll's bar pulses. After you step on the head, the bar keeps shrinking toward the line until the hold is over.
   - **On the pad,** the next arrow says **HOLD** or **ROLL** if it's one, and a panel that's still held down from an earlier step glows in the holding foot's colour. The tips say so too, e.g. *"Keep holding RIGHT with your RIGHT foot (it's busy, so the other foot takes this step)."*
3. **Watch, then step.** A large pad demonstrates each move:
   - **The moving foot** slides along a dotted path to where it lands.
   - **Footswitches:** the foot already on the panel visibly lifts off as the other one lands.
   - **Jumps:** both feet move together.
   - **Brackets:** the foot sits heel-and-toe across two panels.
   - **The body:** a see-through body, seen from above, turns along with the step: legs from the hips to each foot, plus shoulders and a head with a small arrow showing which way you face. When your legs cross, the leg that goes **in front** is drawn brighter and on top, so you can tell a front crossover from a behind one, and a crossover from a spin. The body never twists further than real hips can.

   Plain-language tips explain what's going on, for example:
   - *"Footswitch: lift your RIGHT foot off DOWN as your LEFT foot lands on it."*
   - *"Crossover: turn your hips about 75 degrees to your right and bring your LEFT leg across in front of your RIGHT leg."*

   Press the wrong panel and it buzzes and counts a mistake.
4. **Repeat until clean.** The trainer counts your clean runs in a row. **Back** returns to the section list, and from there to Player Options for the same song, where you can start the trainer again or switch Foot Guide to another mode and play the song.

### Marking the parts you find hard

Not every hard part is a named technique. While you practise, including the whole chart, press **Select** to mark the part you're on: the current measure and the one before it, where you probably just stumbled.
- **Where it shows up:** marked parts are saved for that chart and listed near the top of the section list as **"Marked: Measures 23-24"**.
- **It keeps your footing:** a marked part opens with the footing you were practising when you marked it (Recommended, an alternative, or Your footing). You can still switch with Left/Right.
- **Unmarking:** press **Select** again while practising a marked part.

### Metronome

Press **Select on the section list** to turn the metronome on or off; the setting is remembered.
- **When it ticks:** on every beat while the song plays, with an accent on the first beat of each measure.
- **While the music waits for your step:** it keeps ticking at the song's tempo, so you don't lose the rhythm.
- **BPM shown:** the current BPM appears at the bottom left of the lane, adjusted for your Music Rate.

The Select button is on cabinets and home dance pads; on a keyboard, map it in ITGmania's key config.

### Your own footing

The top item in the trainer's list is **Your footing**. It offers:

- **Record it by dancing.** Start with your feet on Left and Right as usual, then dance the whole chart your way, with the music waiting for each step. You never have to say which foot you used: FootGuide works it out as you go. The pad shows which foot it thinks took each step, along with how sure it is.

  **How it tracks your feet:** a dance pad only knows which panels are pressed, not which foot is on them. So FootGuide works it out from clues:
  - a foot that's **still standing on a panel** keeps that panel pressed, so it can't be the foot that just stepped;
  - a foot that **lets go of its panel** just before an arrow is pressed is probably the one that moved;
  - and where the clues run out, it uses which footing is **physically natural**.

  It keeps several guesses at once, so a clear clue a few steps later can correct an earlier step. It never stops to ask: steps it isn't sure about are marked **?** so you can check them afterwards if you want.

  **Resting your feet on the panels between steps helps.** Hovering feet don't press anything, so the pad can't tell them apart. In tests with simulated dancers, feet resting on the panels were read 95-100% correctly, and tapping dancers who use the natural footing 99-100%. With hovering feet, unusual choices (like a deliberate doublestep) look exactly like the natural footing on the pad; fix those in the editor.
- **Edit it step by step.** Up/Down moves between steps, and Left/Right changes which foot takes each arrow (including brackets). Steps the recording wasn't sure about are marked **?**, and **Start** jumps to the next one. Back saves.
- **Start from the recommended footing, then edit.** Use this if you mostly agree with the recommended footing and only do a few steps differently.
- **Delete it.**

Your footing is saved per chart, in `Save/FootGuide/` in ITGmania's data folder. In every section it's offered as **Your footing**, and chosen by default. You practise it with the same moving feet, body and tips as the built-in footings. The solver works out the brackets, techniques and body turns around your choices.

A good learning routine:
1. Learn a section in the trainer at a **low Music Rate**, letting it pause as often as you need.
2. Raise the rate until you get it clean without pauses.
3. Play the song with **Tricky Only**, at a lower Music Rate if needed.

## Requirements

- **ITGmania** with the **Simply Love** theme. Tested on ITGmania 1.1.0 with Simply Love 5.7.0. Other recent versions should work.
- **Dance single or double charts** (`.sm` or `.ssc`).

## Installation

**Windows**

1. On this page, click the green **Code** button, then **Download ZIP**.
2. Right-click the downloaded ZIP and choose **Extract All**.
3. In the extracted folder, double-click **Install FootGuide.bat**. If Windows shows a "protected your PC" warning, click **More info**, then **Run anyway**.
4. Restart ITGmania.

The installer finds ITGmania by itself. If it can't, it asks for your ITGmania folder: the one that contains `Themes`. To remove the mod, double-click **Uninstall FootGuide.bat**.

**macOS, Linux, or manual install:** copy the `mod` folder's contents into your Simply Love folder and make five small text edits. See **[INSTALL.md](INSTALL.md)** for step-by-step instructions, uninstalling, updating and troubleshooting.

## First use

1. Choose a song, and press **Start** again when the game offers it to open **Player Options**.
2. On the first page, set **Foot Guide** to **On Notes**.
3. Play. Every arrow now carries an **L** or an **R**: that's the foot to use.

To practise the hard parts instead, set **Foot Guide** to **Trainer**.

## Limitations

- **It can't see your feet directly.** Dance pads only report which panel was pressed. When you record your own footing, FootGuide infers your feet from which panels stay pressed and when they're let go. That works well if your feet rest on the panels, but it can only guess when they hover, so check the steps marked "?". During practice, the trainer checks that you press the right *panels*, not which foot you used.
- **"Best" footing is a model.** Some patterns have more than one good answer, such as jumping vs bracketing an adjacent jump. FootGuide picks one consistent style, close to how ITGmania counts techniques.
- **Unsupported options:**
  - Shuffle and the Left, Right and Backwards turn mods (the remapped chart can't be predicted). Mirror is supported.
  - Simply Love's tilted 3D perspectives, where the badges can't follow the arrows. FootGuide switches to the side panel automatically in that case.
  - Courses, in the trainer.
- **Mines are ignored.**

## How it works

FootGuide reads the chart from its simfile and uses ITGmania's timing data, so BPM changes, stops, warps and fakes are handled. It then runs a dynamic-programming search over every possible foot position. Each step adds a cost for things that are awkward:

- doublesteps
- spins
- slow footswitches
- tapping with a foot that's holding
- crossovers
- fast footswitches
- jacks
- brackets
- distance travelled

The cheapest path through the whole chart is the suggestion. The search takes a fraction of a second and runs over a few frames during the screen's intro, and results are cached.

Across about 200 charts, FootGuide's totals compared with ITGmania's own technique counts:

| | FootGuide | ITGmania |
|---|---|---|
| crossovers | 1169 | 1155 |
| doublesteps | 45 | 149 |
| footswitches | 173 | 320 |
| brackets | 435 | 612 |

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for the details, the code layout and how to run the tests.

## Credits

- Built on Simply Love's **Modules** system and ITGmania's Lua API.
- The footing search follows the same approach as ITGmania's built-in StepParity technique counter.
- FootGuide is an independent fan project. It isn't affiliated with or endorsed by the ITGmania or Simply Love developers.

## License

[MIT](LICENSE) © 2026 omeedthomas
