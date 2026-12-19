# osu! UI Reborn

A fresh rewrite of the osu!-inspired Rizu interface using the retained `gui` framework.

This initial package contains:

- a modern `rizu.app.UserInterface` entry point;
- a registered main screen stub;
- package-local sprite atlas and image loading;
- a 768 logical-pixel viewport matching osu!'s sprite coordinate space;
- initial main-menu artwork copied from the previous `osu_ui` package;
- the main menu copied from osu!stable: the pulsing logo and tier buttons over the menu background, which
  parallaxes opposite the cursor like song select's; the player card from song select and the
  general-information line (beatmap count, uptime, clock) in the top bar; FontAwesome music controls with a
  seek bar and the now-playing line at the top right (previous/next follow the default UI: undo/random set,
  the preview follows the selection and picks a random chart when this one's preview ends); the permission
  icons in the bottom bar; and the idle behaviour — after 6 s without cursor activity the tier buttons slide
  away, the logo recentres, the overlay decays and the background undims, and moving, clicking or pressing
  a key wakes it (a click while idle only wakes, as in stable);
- a song select screen: Chart tree, Chart info header, score list, difficulty and pattern overview, sort/group/collection
  controls, search by typing, the bottom bar and the logo. Enter plays, Ctrl+Enter plays with autoplay;
- a gameplay screen: the skin's playfield and HUD, osu!'s pause screen, held retry, skip intro,
  scroll speed (F3/F4) and offset (-, =, Delete);
- osu!'s ranking screen after a play or for a score from the list. Left/Right change the judge,
  Up/Down count the play with another judging system;
- transitions between screens crossfade and slide like the legacy UI: leaving song select slides
  the top and bottom bars, chart tree and score list back out, the main menu closes behind its
  fade, and the chart list fades out when the search, sort or grouping changes. Trips between the
  main menu and song select, between song select and the ranking screen, leaving a play for
  song select and finishing a play instead fade to black and back, as in osu!; starting a Chart plays
  song select's exit animation (the panels slide out as it fades) under a spinning loading
  sprite while the Chart loads;
- song select's background parallaxes opposite the cursor and dims to osu!'s level, easing in on
  entry, with the selected Chart's video and notes preview on the current skin stretched over it;
  changing the Chart flashes the screen white briefly, reveals the Chart info line by line
  and pops the ranked icon, as in osu!;
- osu!'s options panel, from the main menu and song select: section tabs, search by typing, checkboxes,
  sliders and dropdowns. Only settings that are saved and applied are shown. It is an overlay, not a
  modal: it covers only the left ~40% of the screen, so the rest of the screen stays clickable and
  keyboard shortcuts still work while it is open (only typing, Backspace and Escape go to its search).
  Its Input section's Layout button opens the gameplay key binding modal (see below);
- the legacy mods modal, ported to `api.play`: categorised available/applied mutator lists (click to
  add, insertion point marked in the applied list, value steppers, right-click to remove), the music
  speed slider, constant scroll speed and taps only toggles, and the long numbered option buttons
  (1 Reset All Mods, also back to 1x; 2 Cancel). Like the legacy modal it sits on a fullscreen dim
  under its description header;
- the legacy key binding modal, ported to `api.input`: the selected chart's columns as a key diagram;
  press a key to bind the highlighted column (focus advances), click a cell to focus it, right-click
  a key to clear it, Escape or the long Back button goes back. Texts come from the legacy
  localization files in `resources/localization/`, taken from the old `osu_ui` plugin: Graphics →
  Language picks English or Español from its `list.lua`, keys a translation lacks fall back to
  English, and switching rebuilds the screens;
- osu!stable's volume dials (master, effect and music) in the bottom-right corner, over every screen.
  They appear only after Alt+wheel (changes the active volume by 5%, or 1 dB steps when the volume
  scale is logarithmic) or a volume change in the settings, and hide again after a second. While they
  show, hovering a dial makes it the active one and the wheel over it or dragging it up/down adjusts
  it; while hidden they take no input.
- osu! UI skins (Graphics → Skin → "UI skin:"): pick any osu! skin from `userdata/skins` or
  `userdata/dlc/skins_osu` and its sprites replace the builtin ones by name (`@2x` preferred, missing
  or broken files keep the builtin sprite), its `menu-background` becomes the main menu background, and
  its `skin.ini` `MenuGlow`, score-font prefix and `AnimationFramerate` are honoured. A skin's
  `menu-back` (the `menu-back-0`, `menu-back-1`, ... animation when present) replaces the default back
  button on song select and result, as in osu!; the settings panel keeps the default one. **Default**
  is the builtin skin.
  Sprites load lazily — screens build on first entry and preload their whole sprite set under the
  entry fade, so first frames never stall decoding — because some skins export textures at insane
  resolutions (a 4384px icon for a 64px slot takes ~0.5 s just to decode; one such skin took 7 s to
  load eagerly). Sprites decoding over 10 ms are logged with their size and time
  (`[osu_ui_reborn] slow skin sprite …`), with cumulative timings in `Resources.diagnostics`. Skin
  sounds are not played yet: this UI has no sound cues (see `REPAIR_PLAN.md` §5).

It talks to the game only through `ui.api` (see `rizu/api/`).

Song select is not finished: the Mode button does nothing yet. The ranking screen
plays osu!stable's entrance in (judge cascade, scrambling score, grade pop and flash) on
every entry, keeps the ranking dialog's background sprites on its scrollable second page
(wheel or drag; the dialog's info is not there yet) and has no mod icons.

The package is discovered automatically from `userdata/pkg/osu_ui_reborn/pkg.json`. Select **osu! UI Reborn** in the game's user-interface setting.

## Tests

Run everything from the package root (Linux; uses the host's bundled LÖVE AppImage, takes about two minutes):

```
./test
```

This runs the host's `./test-love` filtered to this package: 31 headless tests in 7 files (`Grade`, `ChartTreeProjection`,
`SettingsSearch`, `SettingsSections`, `SkinFiles`, `Volume`, `Localization`) and 40 LÖVE tests in 7 files (`Font`, `Spectrum`, `ScoreList`, `Result`, `Transitions`, `Resources`, `MainScreen`). The host
runners blacklist `userdata`, so the script stages copies of the test files in a temporary `osu_reborn_stage/` directory at
the Rizu root and symlinks the package there so `osu_ui_reborn.*` requires resolve; both are removed when the run finishes.
Memory is capped at 2 GB, and the script exits non-zero if either suite reports failures or runs zero tests. Other installed
plugins' tests are not discovered.
