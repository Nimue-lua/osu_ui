# osu! UI Reborn

A fresh rewrite of the osu!-inspired Rizu interface using the retained `gui` framework.

This initial package contains:

- a modern `rizu.app.UserInterface` entry point;
- a registered main screen stub;
- package-local sprite atlas and image loading;
- a 768 logical-pixel viewport matching osu!'s sprite coordinate space;
- initial main-menu artwork copied from the previous `osu_ui` package;
- a song select screen: Chart tree, Chart info header, score list, MSD table, sort/group/collection
  controls, search by typing, the bottom bar and the logo.

It talks to the game only through `ui.api` (see `rizu/api/`).

Song select is not finished: the Mode, Mods and Options buttons do nothing yet, and starting a Chart
or opening a score needs gameplay and result screens that this package does not have.

The package is discovered automatically from `userdata/pkg/osu_ui_reborn/pkg.json`. Select **osu! UI Reborn** in the game's user-interface setting.
