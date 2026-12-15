# osu_ui_reborn repair plan

Reviewed at `8e30f2e`. Paths start inside the package's Lua directory unless marked **Rizu**. Keep the retained GUI, artwork, 768-unit layout, transitions and Game API. Make each numbered change reviewable on its own. Start with the font failure.

## 1. Fix the fallback chain and retire the global substitution

Commit `7f3c5a5` replaced every U+FFFD with a question mark in `Font.lua`. Its local `sanitize` scans every measurement, wrap and draw, and copies every coloured text array. U+FFFD is valid Unicode. Substituting it loses information and doesn't validate malformed UTF-8.

A read-only check of local `chartmetas` found zero titles and one distinct artist containing U+FFFD. The title is **ZHRO**. The artist contains replacement characters and combining marks. The tree draws `artist // creator` at 16, the header puts the artist first at 25, and Result also combines the fields. A row can trigger the issue before selection.

### Reproduce without a chart database

Decode this artist fixture in hex pairs to preserve the original bytes.

    efbfbdefbfbdefbfbdd782cc94de95efbfbdefbfbdefbfbdefbfbd6fefbfbdefbfbdefbfbdefbfbdefbfbdefbfbd202f20efbfbd63efbfbddd82c68f64efbfbddd82c996e382a6efbfbdefbfbd46efbfbdefbfbdcc91efbfbdefbfbdefbfbd

I ran the bundled Linux LÖVE 12.0 offscreen in fresh processes, bypassing the wrapper. Create the plugin fonts with `love.graphics.newFont(path, 16, "normal", 1)`. Call `setFallbacks` in the order below. For the artist alone, then with `" // creator"` and `" - ZHRO"` appended, call `love.graphics.print(text, font, 0, 0)`, present and measure with `font:getWidth(text)`. Compare the first width across runs. For reliable exit status use the extracted AppImage's `AppRun` directly.

| Font chain and input | Observed result |
| --- | --- |
| Aller regular → Noto Sans JP regular → FontAwesome, original artist | Three SIGSEGVs in five direct runs, one FreeType glyph error and one width of 160687. Other runs returned zero. |
| Same chain, lone U+FFFD | 8/8 runs returned width 8 |
| Same chain, substitution with question marks | 8/8 returned 455 |
| Aller regular → Noto Sans JP regular, original artist | 8/8 returned 281 |
| Zen Maru Gothic regular → Noto Sans CJK regular at 24, original artist | 8/8 returned 684 |

The last row uses the default list's fonts with the same direct draw probe. **Rizu** `ui/screens/song_select_v2/ChartList.lua` also fits text, sometimes omits the artist and uses text batches. `ui/formatters/ChartviewFormatter.lua` only substitutes missing or blank fields here. The probe implicates the fallback configuration. It doesn't establish a native root cause or prove the default UI immune.

### Implementation and acceptance

- [ ] In `Resources.lua` try Aller with only the matching Noto Sans JP fallback for ordinary text. Give FontAwesome its own cached, scaled font with the same release lifecycle. Route `views/settings/SettingsTab.lua` and `views/Dropdown.lua` arrows to it. Split the mixed icon and query in `views/SettingsOverlay.lua`, keeping the pair centred and preserving hint colour. Check all private-use glyph callers.
- [ ] Repeat the probe with the candidate chain, each weight, row and header sizes, and a fractional UI scale. Test measurement first as well as drawing first. Check successful exit **and** plausible, stable widths. Lua protected calls cannot catch SIGSEGV. If this still fails, minimize the input and compare the default pair at the same size before choosing another fallback.
- [ ] Once verified, delete `sanitize` and its four calls. Add a LÖVE regression using the public wrapper for width, wrap, print and printf, including coloured text. Compare to the raw candidate font on the unchanged fixture to catch silent substitution. Exercise tree, header, result, CJK, accents, icons and resize. Keep the known crashing old chain out of routine tests.
- [ ] Keep chart data intact. Investigate decoding separately only with original source bytes and an importer regression. Do not infer the encoding from replacement characters.

## 2. Make tests runnable and fix input delivery

- [ ] Establish a package test command before merging step 1. **Rizu** `test_resty.lua` and `main.lua` blacklist `userdata` before applying filters. A green filtered run can execute zero tests. Run the existing testing modules explicitly on this package or stage a temporary discoverable copy with the package on the Lua path. Preserve the resource path used by the current tests. Keep arbitrary installed plugins out of host test discovery.
- [ ] Document the command and counts in README. Confirm all four existing headless files and three LÖVE files run, plus new regressions. Fail on zero tests or reported failures. Use `FakeGameApi` with individual overrides. Keep graphics out of headless tests.
- [ ] Fix **Rizu** `ui/ScreenManager.lua` in a separate host change. `gui/UserInterface.lua` queues modifiers, but the manager passes only the event to both receivers. Forward the same snapshot to both, preserving overlay priority. Test both paths and consumption in `ui/ScreenManager_test.lua`. Verify Ctrl+Enter autoplay and Shift+Escape through the queue. Direct screen calls hide this bug. Remove duplicated live Ctrl polling in MainScreen and SongSelect after the host fix.

## 3. Give overlays one owner

- [ ] Keep the single `setOverlay` registration in `UserInterface:rebuild`. Use the existing overlay screen to host shared content below its transition blocker, fade and spinner. Review **Rizu** `ui/Overlay.lua`, `ui/ModalManager.lua` and `ui/views/PopupContainer.lua` for routing and clipping. Avoid importing the default UI's whole modal catalogue. Leave gameplay pause and retry with Gameplay.
- [ ] Move the two `SettingsOverlay` instances to one shared panel. Route both Options buttons and Ctrl+O to it. Allow one active modal and its popup. Escape dismisses the innermost open control first, then follows existing search and panel behaviour. Close on navigation, restore focus and text input on dismissal, and clear stale capture on rebuild. Keep notifications passive. Route user-facing errors through `api.notifications:post` once the overlay renders them.
- [ ] Cover raw events, view dispatch, semantic actions **and** polling. Actions update before raw receive, and the manager handles both screens each frame. Blocking raw events alone leaves shortcuts active. Guard SongSelect's right-button scrub and return-area focus while covered. Test that dismissal cannot also start play, scroll the list, type into chart search or navigate back.
- [ ] Test resizing during a delayed play or score load. Today rebuild clears `loading` and the play callback holds the old overlay. Keep pending work owned by the UI across rebuild, finish against the current overlay once, and restore the screen on failure. Verify a second request cannot start during the first.
- [ ] Prove the design with the currently inert Mods button. Open a small modal backed by existing `api.play` toggles and rate controls. Verify the mods line and preview stay in sync after closing. Keep Mode separate until its intended behaviour is defined.

## 4. Make local changes stay local

- [ ] Keep `screens/SongSelect.lua` responsible for navigation, subscriptions and coordinating selected data. Move top-bar sort, group, collection controls and their synchronization together into a view. Keep bottom buttons and their layout together with callbacks to screen actions. Preserve entry and exit animation targets. Test search, empty collections and changing sort during a list refresh.
- [ ] In `views/ChartTreeList.lua` extract panel drawing and stars first. Leave scrolling, hit testing, selection and animation state together, with `ChartTreeProjection.lua` still responsible for row mapping. Check wheel inertia, dragging, expansion, keyboard focus, unloaded rows and click-to-play. Avoid a new allocation per visible row.
- [ ] Keep settings declarations in `SettingsSections.lua`. Move section layout and filtering together if changing controls still requires editing overlay input code. Compare `ComboBox` and `Dropdown` before merging anything. Preserve their different scrolling, popup clipping, selection and hover behaviour. Share only proven duplicate logic.
- [ ] Review by making a small edit. Adding one option, moving one bottom button or changing a row label should each have one obvious home. Compare before and after at 4:3 and 16:9. Avoid a wholesale screen rewrite.

## 5. Add configurable bindings and UI sounds

- [ ] Inventory existing hardcoded shortcuts before migration. Use `gui.input.ActionMap` and `Inputs:setActionMap` for menu actions. Bind buttons and keys to the same handlers. Preserve Ctrl+O, Enter/keypad Enter, Ctrl+Enter, F2/Shift+F2, F6/F7, navigation and result shortcuts. Keep text input separate. Test repeats, chord conflicts, modal capture and releases. Keep timing-sensitive gameplay events and held retry on their existing press/release path.
- [ ] Add UI shortcut capture, reset and conflict feedback under Input. Persist overrides in package `Config.lua`, preserving `stats_source`. Gameplay column bindings are a separate operation via `api.input` using selected mode, columns and slots. Verify reload, cancellation and reset without changing unrelated bindings.
- [ ] Start with **Rizu** `ui/Sounds.lua` and available cues in `resources/yi/sounds.zip`. Reuse its master × UI volume, cache and throttling. Load once per UI lifetime, check subscriptions across reload, and keep tests silent. Trigger hover on entry and confirm, back or toggle once per accepted action, regardless of input device. Avoid sounds during layout, initial synchronization or every slider frame. Verify mute, live volume changes and repeated navigation.

## Handoff

For each change record the files touched, test counts, manual checks and remaining failures. Run package tests explicitly, the host suite for shared changes and the `luals` skill on edited Lua files. Check real gameplay, return from result, UI switching and the original artist in song select. Update README with implemented behaviour and the shortest path to add a modal, binding or cue. Keep unrelated untracked sprites out of commits.
