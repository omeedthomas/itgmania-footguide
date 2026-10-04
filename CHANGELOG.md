# Changelog

## 1.2.0

- **Alternative footings in the trainer.** Besides the recommended footing, each section can now be practised:
  - **No spins:** crossovers but never your back to the screen; it doublesteps instead of spinning.
  - **Face forward:** no crossovers or big turns; it doublesteps instead.
  - **Footswitches:** swaps feet on a repeated arrow to get out of jacks, crossovers or big turns. It's only offered where it's genuinely easier: fewer crossovers, spins, doublesteps and fast jacks, and never more doublesteps.

  Left/Right on the section list switches footing. Each option shows what it involves (crossovers, spins, doublesteps, and how far the body turns), and sections are marked "(2 ways)" or "(3 ways)". Alternatives that don't differ, or that don't keep their promise, aren't shown.
- **Solver:** weights can be overridden per solve (`Solver.Solve(rows, layout, yield, weights)`), and `Solver.Styles` defines the footing styles. A new `FACE_AWAY` / `FACE_LIMIT` cost (off for the recommended footing) lets a style avoid turning the body away from the screen.
- Doublestep tips in an alternative footing say the doublestep is a deliberate choice.

## 1.1.0

- **Body on the pad diagrams** (trainer and side panel): see-through legs from the hips to each foot, plus shoulders, a head and a facing arrow, seen from above. They turn with every step, and when the legs cross, the leg in front is drawn brighter and on top.
- **Anatomically possible:** the body direction is worked out per step, preferring to face the screen, never twisting the hips more than 120 degrees against the feet, and turning smoothly so a spin keeps going the same way.
- **Clearer trainer tips:**
  - Crossovers now say how far to turn your hips and whether the leg goes **across in front of** or **around behind** the other one.
  - Spins say which way to turn.
  - Other big turns get a "Body:" line.
- **New setting:** `ShowBody` in `Modules/FootGuide.lua`, to turn the body off.
- **Body turns that are actually possible:** the body only turns along paths where the hips never twist further than real hips can, at every point of the step. Spins now keep turning the same way, about 90 degrees a step, instead of swinging back through the screen. (Reported from Break Down!, measures 6-7.)
- **Tips describe the turn you make** ("still turning about 45 degrees to your right, ending facing the right wall"), not an absolute angle.
- **The trainer always practises with the music.** The step-by-step option is gone: it couldn't start a section, and music practice covers the same need, because it pauses for as long as you need at every step you haven't taken. The Player Options help text was updated to match; re-run `install.ps1`.
- The section menu's text no longer overflows the panel, and the body is drawn bolder.

## 1.0.1

- **Trainer:** Back on the section list now returns to **Player Options** for the same song instead of song select. From there, Start goes back into the trainer, or you can change Foot Guide to another mode and play the song.
- **Updating from 1.0.0:** re-run `install.ps1`. If you installed by hand, change the two `PrevScreen` / `NextScreen` lines in the `[ScreenFootGuideTrainer]` section of `metrics.ini` to `"ScreenPlayerOptions"` (see INSTALL.md).

## 1.0.0

First public release.

- **Footing solver:** a dynamic-programming search over foot positions for dance single and double. It handles holds, jumps, brackets, footswitches, crossovers and spins, and it's tuned against ITGmania's own technique counts.
- **Foot Guide row** on Player Options, chosen per player and saved:
  - **On Notes:** L/R badges on every arrow in the real notefield. They follow speed mods, Mini, Reverse, notefield offset and Hidden/Sudden.
  - **Tricky Only:** badges only around crossovers, footswitches, brackets, spins and doublesteps.
  - **Side Panel:** a pad diagram and a scrolling L/R lane beside the notefield.
  - **Trainer:** a practice screen instead of the song.
- **Trainer:**
  - Sections are picked automatically from the chart's trickiest measures.
  - Each move is demonstrated with animation (moving foot, dotted path, footswitch hand-off) and explained in plain words.
  - **Step by step** mode waits for each correct press.
  - **With music** mode plays the song and pauses only when you're late.
  - Counts mistakes and clean runs in a row.
- **Ctrl+F** keyboard toggle.
- **Windows installer and uninstaller,** plus manual install steps for any OS.
