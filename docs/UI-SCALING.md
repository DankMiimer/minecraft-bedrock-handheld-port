# UI scaling

Measured on the reference RG34XX-SP (Knulli Scarab, H700, Mali-G31, 720x480
panel) against `1.21.51.01-972105101-arm64` and `1.16.221.01-971622101-arm64`.

Bedrock draws its interface with two independent systems, and they answer to
different things. Treating them as one is what made UI work on this port
frustrating for so long: a change would appear to do nothing, then turn out to
have moved two screens and nothing else.

| | JSON UI | Ore UI |
|---|---|---|
| Screens | HUD, inventory and containers, chat, pause, main menu, world list, in-world Game settings | Create New World, death, sign-in, some settings screens, achievements |
| Drawn by | the engine | cohtml |
| Answers to | stock scale: real render surface; individual controls: JSON layout overrides | the reported Android DPI |
| Resource packs | can override | cannot touch it at all |

## Ore UI: the client density setting, and why everything "only affected two screens"

The port used to write `scale=2` into `mcpelauncher-client-settings.txt`
(upstream default is 1). That value reaches the game only as an Android DPI --
`getPlatformDpi` returns `96 * 2 * scale` -- and **1.21.51.01 never asks for
it** when laying out JSON UI. So every measurement taken against the HUD or the
main menu showed it doing nothing, and it looked inert.

cohtml does read the DPI. At `scale=2` the Ore UI screens were rendered at
double scale and overflowed the panel: on Create New World the title was
clipped and the game-mode row fell off the bottom; on the death screen the text
ran past both edges and RESPAWN collided with "Game Menu". Both got worse with
the UI zoom, because a smaller surface enlarges them further.

`scale=1` fixes both, on 1.21.51.01 and 1.16.221.01 alike -- confirmed by
screenshot on each. The port now leaves the setting at its stock value, and
`mcpe_apply_arm64_defaults` documents why. Raise `MCPE_UI_DENSITY_SCALE` only
to make Ore UI screens *bigger*; it cannot enlarge anything else.

## JSON UI: only the render surface moved the stock layout in these tests

Every other lever was measured against the start screen, whose green Play
button is JSON UI. Its width as a fraction of the framebuffer is the effective
UI scale; a control run repeated at the end of the matrix reproduced the
reference number exactly.

| Setting under test | Play button | Share of screen width | Effect |
|---|---|---|---|
| Control: 720x480, `scale=2` | 146 px | 20.3% | reference |
| client `scale` 1 / 3 | 146 px | 20.3% | none |
| `gfx_guiscale_offset` +1 / -1 | 146 px | 20.3% | none |
| `gfx_pixeldensity=4` | 146 px | 20.3% | none |
| `MCPE_REPORTED_DISPLAY_SCALE=0.5` | 146 px | 20.3% | none |
| `gfx_resizableui=1` | 146 px | 20.3% | none |
| `gfx_upscaling` + `upscaling_enabled` + `upscaling_percentage=50` | 146 px | 20.3% | none |
| **fb 576x384** | 146 px of 576 | **25.3%** | **1.25x** |
| **fb 480x320** | 146 px of 480 | **30.4%** | **1.5x, 55% fewer pixels** |
| fb 600x400 | 146 px | 20.3% | mode does not hold; renders native |
| fb 360x240 | — | — | geometry and content disagree; unusable |

The button is exactly 146 physical pixels wide at every surface size tested.
The engine is not choosing a different scale for a smaller surface; it keeps the
same scale and the panel scaler enlarges everything.

`1.21.51.01` never calls `getPixelsPerMillimeter` -- its log carries only
`getScreenWidth/Height` and `getDisplayWidth/Height` -- while `1.16.221.01` on
the same device logs `getPixelsPerMillimeter -> 15.118 (scale=2.000)`.
`MCPE_REPORTED_DISPLAY_SCALE` was removed from the client patch after measuring
that the lie lands (`getScreenWidth -> 360`) and the rendered pixels do not
move: 1.21 lays out from the real EGL surface, which `fake_window.cpp` reports
truthfully.

## UI zoom

Launcher menu, **Settings** -> **UI zoom**: `Off`, `1.25x` (576x384 here) or
`1.5x` (480x320 here). The port renders below the panel and the display scaler
enlarges the result. This is the only measured launcher setting that enlarges
the stock JSON UI on 1.21; it does not rule out changing the layout itself with
a resource pack. See [the handheld UI proposal](HANDHELD-UI-PLAN.md) for the
1.21.51.01 asset inspection and the native HUD renderer limitation.

At 1.5x the HUD, inventory, chat and menus are half again as large and the GPU
draws 55% fewer pixels, so it is also the cheapest way to raise the frame rate.
The costs are a softer image and **larger Ore UI screens**, which are already
tight at native size -- if world creation or the death screen feel cramped, that
is the trade, and `Off` restores them.

`fbset` cannot be trusted here: every size tested survives the call and an
immediate read-back while the device is idle, and `/sys/class/graphics/fb0/modes`
is a log of previously requested modes rather than a capability list. What
separates the sizes that hold from the ones that do not is alignment --
480x320 and 576x384 are multiples of 16 and survive a session, 600x400 reverts
to the panel size once the game has a surface, and 360x240 leaves the geometry
and the rendered content disagreeing. `mcpe_fb_mode_aligned` enforces that and
the read-back is kept as a second gate.

## Screenshots

**menu+L3** writes a PNG to `ports/minecraftbedrock/screenshots/`. There is no
compositor screenshot key on the framebuffer path, so `screenshot_watch.py`
reads the evdev nodes alongside the client.

Pads whose printed labels disagree with the `BTN_` names their driver sends need
a `LAYOUTS` entry. On the RG34XX-SP the labels sit one place off -- L3 arrives as
`0x139`, R3 as `0x13c`, L2 as `0x13a`, R2 as `0x13b` -- and one press of MENU
emits both `0x138` and `0x162`. Map new hardware by running with
`MCPE_SCREENSHOT_DEBUG=1`, which logs every code and the live held-set.
`MCPE_SCREENSHOT_COMBO=menu+r3` overrides the chord in the pad's own labels and
`MCPE_SCREENSHOTS=0` disables it.

## Bedrock 1.21.51.01 screen audit, 2026-12-01

Captured on the RG34XX-SP with KNULLI Scarab, the Standard `2.1.0-compat.4`
client, the hash-pinned ARM64 game, Handheld UI On, native 720×480, launcher
UI zoom Off, and Android density 1. The game ran with a disposable profile
and a new test world. The local directory
`build/diagnostics/ui-audit-1.21.51.01-20261201/` contains 18 full-size
screenshots and a ZIP of the set.
Measured from the rendered glyphs, Play is 16 pixels high, Sign In is
8 pixels, and Create New on the world list is 7 pixels. The ten red hearts
span 79 × 7 pixels, beside a hotbar about 546 pixels wide. The inventory
already uses 56-pixel cells in the capture.

| Screen | What the pack enlarged | What still needs work |
|---|---|---|
| Title and pause | The main button groups and labels | Sign In, Profile, Dressing Room, the avatar name, the pause player list, and the quit confirmation. Increase those controls and their focus and hit bounds individually. Reflow the pause sidebar so it keeps clear of the main controls. |
| Play and world list | The title-screen Play button that leads here | The tabs, labels, counts, Create New and Recover Worlds text, world-row details, and warning dialogs. Start in `play_screen.json` with the tab stack, local-row templates, and their heights and scroll viewport. The list already has a broad panel, so use the space for larger text and taller rows. |
| Survival HUD | The nine-slot hotbar, selected-slot frame, and XP bar | Hearts and hunger retain their native size. Contextual help and incoming chat text still have small bitmap glyphs. Use HUD-specific overrides for prompts and text. Share their safe area with status rows so neither obscures the other. |
| Pocket inventory | The 2× recipe cells, crafting grid, inventory strip, and category buttons | The close glyph, search/filter details and creative item tooltip lag behind their panels. Scale the remaining glyphs and tooltip bounds. Verify the high-contrast focus frame, count placement and long item names. Keep the current cell sizes. |
| Chat | Stock chat geometry | Chat/Exit header, messages, keyboard/settings/send glyphs, and the bottom input strip. Start with `chat_header`, `chat_bottom_panel` and `text_edit_box` in `chat_screen.json`. Increase the title and input row together, then give the history the remaining height and keep it scrollable. Include slash autocomplete and text entry in acceptance. |
| In-world Game settings | The pause Settings button that leads here | The captured Game tab uses the JSON settings layout. Its category labels, control values, switches and achievement confirmation are still small. Scale category rows and form controls together and preserve independent left/right scrolling. |
| Create New World | Stock Ore UI geometry | Text and buttons are already large. The initial viewport cuts off part of the Difficulty control under the controller footer. Verify the last setting can scroll fully above the footer before increasing its density. |

For the next resource-pack pass, use the exact installed build's UI definitions.
Expand bitmap labels and their bounds together, use the stock focus and action
bindings, and allow longer text to wrap in scrollable areas. Start at 2× text
where it fits. When a container cannot fit an entire doubled layout, keep
both grids usable by reflowing them rather than cropping slots. A nine-column
grid with 32-pixel art in 36-pixel cells needs 324 pixels before padding. Use
both panels' budgets when checking side-by-side layouts at 640×480 and 720×480.
Measure Classic inventory, chest, crafting table, furnace and trading screens
independently of the Pocket inventory generator. The fresh captures cover
Pocket survival and creative inventory.

For native status icons, use the existing viewport experiment as a separate
work item. The historic 1.5× run increased hearts from roughly 79 to 119 pixels
wide. On a 720×480 panel it reports a 480×320 logical surface. Pair it with
2× hotbar art to keep the ninth slot visible. Gate any release on
pointer-coordinate conversion, a fully usable Create New World form, and
normal gamepad focus. Instrument `cohtml::ViewImpl::Resize` and confirm its
actual calls on the installed binary before trying a per-view layout change.
[Coherent View API](https://docs.coherent-labs.com/cpp-gameface/api_reference/classes/classcohtml_1_1_view/)

Use the main menu, saved-world list, survival HUD, Pocket and Classic
inventory, crafting table, chest, furnace, trade, chat, Game settings, Create
New World, and death/respawn as the release screenshot matrix. Include long
localized labels, cursor navigation, all nine hotbar slots, the last item in
each scroll area, and health/hunger/armour/air transitions in the manual
controller pass. [Bedrock JSON UI element reference](https://learn.microsoft.com/en-us/minecraft/creator/reference/content/jsonuireference/examples/jsonuicomponents/ui_element?view=minecraft-bedrock-stable)

### Second Handheld UI pass, 2026-12-01 (on device, not yet released)

Same device, build, client (`2.1.0-compat.4`) and settings as the audit, in an
isolated QA directory with the game bind-mounted read-only and a disposable
profile. Before/after captures: `build/diagnostics/handheld-ui-pass2-20261201/`.
All overrides derive from this build's stock values (checked byte-identical to
the device's `vanilla/ui`) at integer text factors.

Verified on device with gamepad focus:

- **World list** (`play_screen.json`): 60-unit tabs with 2× labels, counts and
  icons; Create New and Recover Worlds 60 units with 2× labels; Realms row and
  section labels 2×; the recovery text wraps instead of clipping. **Saved-world
  rows** are 58 units with 2× name/date/mode/size, a screenshot that scales with
  the row and a 44×32 edit icon. Focus moves Create New → Realms → row → edit.
- **Common dialogs** (`popup_dialog.modal_dialog_popup`): 428 units wide with 2×
  title, body and 60-unit buttons. The stock hollow nine-slice has a fixed 23 px
  title strip, so the 2× dialog uses the opaque background plus a drawn text well
  with the same 1 px bevel colours. Checked: exit, External Storage warning,
  "Turn off achievements?" (focus and Continue work). Its button panels are
  separate `handheld_*` copies so `progress_dialog_popup` keeps stock geometry.
  The online-play warning (`common_dialogs.main_panel_two_buttons` via
  `online_safety_dialog`) gets the same treatment on its own instance.
- **Chat**: 2× header, back chevron, messages (with inline glyphs), 54-unit input
  strip and glyphs. `$font_size: large` measured exactly 2× in the edit box and
  the settings World Name (`extra_large` is 4×). The cheats-only host "/" button
  is 54 units with a 2× glyph (`host_options_screen.json`, not re-captured).
  A resource-pack path naming a variable child (`$text_edit_text_control`)
  silently invalidated the whole file - avoid such keys.
- **Pocket tooltips**: `hover_text_renderer` ignores `font_scale_factor`, like the
  heart renderer. The pack replaces it inside `common.highlight_slot_panel` with
  a JSON label bound to the same `$hover_text_binding_name` collection value,
  2×, `purpleBorder` background, `allow_clipping: false`, hidden when empty.
  Verified on recipe-book, creative and empty hotbar slots.
- **Settings** (`settings_sections/`): 60-unit section buttons, 2× labels and
  group headers, generated 2× section glyphs
  (`scripts/build_handheld_settings.py`), 60×32 toggles, 32-unit sliders,
  60-unit dropdowns with 2× option lists; left list scrolls with focus. Audio
  places each slider in a fixed 16-unit row with 36-unit gaps, so the generator
  doubles both (`sound_section`) and the labels no longer touch the slider above.
- **Pause sidebar**: 240-unit info panel, 2× world/player rows, 48-unit Invite,
  2× Dressing Room and Profile; the menu column reflows narrower.
- **Pocket containers** (`scripts/build_handheld_containers.py`): fresh 1×
  captures first, then 2×. Chest family: 56-unit cells with 48-unit item art
  (3× of 16; stock is 24), 2× headers and close button; the horizontal-rescaling
  grids reflow to 4 and 5 columns and focus scrolls the inventory to its last
  row. Furnace: the same inventory grid; the fixed block doubles to 208×220 with
  64-unit Input/Fuel/Result slots, 2× labels, flames and arrow. The standalone
  crafting table already used the earlier 56-unit Pocket cells and fits.

Fresh Classic captures (UI profile 0 in the disposable profile): Classic
inventory and crafting table show the shared `crafting` recipe-book overrides
at 2× with overlapping category tabs beside a 1× panel (the known namespace
ownership blocker); Classic chest and furnace are stock 1×. The Classic world
list holds a fixed 282-unit panel that cannot fit the 2× tabs and row, so
`common_play_screen_panel` now uses the Pocket proportion in both profiles
(not re-captured in Classic after the change).

Open: the title-screen Sign In/Profile/Dressing Room overrides broke their
form-fitting layout (full-width bar over Dressing Room) and were reverted to
stock; settings header titles stay 1× (the strip is part of the hollow
texture), and the Global Resources / Resource Packs section buttons, the
"cannot earn achievements" info line and the Touch control-mode preview use
other templates and stay 1×; the "Create…" chooser and loading screen are
stock; Classic containers need their own layouts; slash autocomplete is
unverified because this client keeps only the first key from a uinput keyboard
per text-box selection (the keyboard emits every key; checked with an evdev
reader). Trading and respawn were not captured: both need a trader or a death
that the gamepad-only creative flow did not reach in time.

Test-harness notes for the next pass: stop EmulationStation for SSH-launched
QA (it otherwise receives every injected pad event) and restart it after; the
launcher's frontend restore starts it again after each client exit. After a
reboot, Knulli's `/tmp/gamecontrollerdb.txt` lacks the pad's mapping until ES
launches a port, and the port's fallback
`controls/rg34xxsp.sdl.gamecontrollerdb.txt` used label-based roles
(`a:b3,b:b4,x:b6,y:b5`) where configgen uses positional ones
(`a:b4,b:b3,x:b5,y:b6`; `es_input.cfg` puts the A label on code 304), so confirm
and back swapped on launches without that file. The fallback now copies
configgen's roles and `tests/test_controls.sh` pins them.

### Classic inventory and title controls follow-up, 2026-12-01

The shared `crafting` geometry now defaults to stock. The Pocket screen sets
the larger values through `inventory_screen_pocket_base`, so the generated
overrides keep the 56-unit Pocket cells, enlarged recipe controls and text
without crowding the Classic recipe book. Classic survival inventory renders
at stock size and D-pad focus can move into the crafting grid. The wider
Classic world list shows the saved-world details and accepts focus on the row.
Dedicated enlarged Classic container layouts are still open.

The title screen uses 40-unit, content-fitting buttons with 2× labels for
Sign In, Profile and Dressing Room. The skin panel sits lower to clear the
main menu. The gamepad Dressing Room prompt in pause also has wider text
bounds. The final German capture shows the full `Ankleidezimmer` label on
both screens at 720×480.

The QA client logged the fallback SDL roles `a:b4,b:b3,x:b5,y:b6` with no
RG34XX-SP entry in the firmware's temporary mapping file. Injected inputs on
the handheld confirmed A and B in the launcher, A to open Play, Y to open
inventory and X to open Dressing Room from pause. B returned to pause.
Captures and the private QA handoff are under
`build/diagnostics/handheld-ui-pass3-20261201/`. The preceding launcher mapping
captures are in the second-pass directory.

### Classic storage and furnace, 2026-12-01

Classic chests and furnaces now use 36-unit cells with 32-unit item art and
2× headings and counts. Chests keep nine columns, plus the three player
inventory rows and hotbar. The chest and furnace roots set the dimensions
of their inherited `common` controls. Pocket and the other Classic panels
use their existing sizes. Regenerate the container overrides with
`scripts/build_handheld_containers.py` against this build's vanilla UI.

On the RG34XX-SP at 720×480, injected gamepad input moved between the first
and last single-chest slots and quick-moved their stacks. The double chest
displayed all 54 slots and let the player quick-move the emeralds in slot 54.
The furnace showed its active flame and progress arrow and let the player
quick-move an iron ingot stack from the output. The raised furnace input
tooltip and the space above the chest grid keep the headings visible.
Respawn returned the player to the disposable world.
Screenshots and the fixture are in
`build/diagnostics/handheld-ui-pass4-20261201/`.

### World-loading screen, 2026-12-01

The world-loading dialog was 290 units wide with 1× title and tip text.
`progress_screen.json` widens its loading/conversion instance to 468 units
and doubles the text and bar heights. The tip has a separate wrapped area,
and the progress bar uses the original loading-state binding.

The RG34XX-SP captured the enlarged card during a real 720×480 local-world
load. The earlier card is in `handheld-ui-pass4-20261201/fixture-current.png`
and the larger version is in `handheld-ui-loading-20261201/` under
`build/diagnostics/`.

### Experimental surface scale 1.5 with the pack, 2026-12-01

Same device, `MCPE_UI_LAYOUT_SCALE=1.5` (the compat.4 client logs
`viewport scaling active at 1.500`, surface 480×320).

- With the native pack on top, every 2× layout lands at 3× and overflows the
  480×320 units: title rows over the skin, pause buttons truncated, Pocket
  inventory losing its output slot, hotbar row and half its tabs. So the
  manager's `surface-1.5` variant (`--surface-scale`, wired from
  `MCPE_UI_LAYOUT_SCALE` in `run_bedrock.sh`) installs **only** the manifest and
  a 2× hotbar HUD, derived from stock ×2 (40×44 slots, 360×100 Classic row).
- Measured: hearts 79×7 → 119×10 px; the hotbar keeps all nine slots at the
  native 3× size. Stock title, world list, pause and Pocket inventory fit at
  1.5× with gamepad focus working; their text is 12 px instead of the native
  pack's 16 px and lands on half-pixels.
- Create New World (Ore UI) now renders at one consistent scale and reflows to
  the narrow surface. CREATE is reachable, the form scrolls with focus, but
  descriptions wrap one word per line. One capture showed the view drawn
  unstretched at 480×320 in a corner for a single frame; it recovered on its
  own.

Keep it a developer setting: menus get smaller text than the native pack, Ore UI
is cramped, and touch pointer conversion is still unimplemented.

## What a mod could still do

The 2026-09-04 resource-pack experiment confirmed that individual menu buttons,
labels and hotbar slots can be enlarged at native 720x480. The prototype is in
`portmaster/minecraftbedrock/minecraftbedrock/packs/handheld-ui/`, with opt-in
activation and an exact version/library guard in `handheld_ui.py`. Its text
overrides also enlarge label bounds: increasing font scale alone clipped the
main menu labels against their original 10-unit maximum height.

In a separate simultaneous HUD probe, three `heart_renderer` instances with
sizes `[1,1]`, `[1.5,1.5]` and `[16,16]` produced identically sized hearts. The
probe was removed from the usable pack. This establishes that changing this
renderer's nominal size is insufficient; it does not establish that every
possible native rendering approach is impossible. Existing health feedback
remains intact while the client-side scaling investigation below remains open.

The remaining JSON escape route is closed too. Rebuilding the status icons as
ordinary image controls would need the player's state as bindings, and this
build exposes none: `heart_renderer`, `hunger_renderer`, `armor_renderer` and
`bubbles_renderer` are all `"type": "custom"` carrying only visibility bindings
(`#show_survival_ui`, `#is_armor_visible`), and no `#health`, `#hunger`,
`#absorption`, `#armor_value` or air-supply binding name occurs anywhere in the
version's `vanilla/ui` tree. So health, hunger, armour and bubbles keep their
stock size at native resolution no matter what a resource pack does. Their
position is stock as well: in this HUD mode `not_centered_gui_elements` anchors
hearts and armour to `top_left [2,2]` and hunger and bubbles to
`top_right [-2,2]`, which is why they sit in the corners rather than above the
hotbar. UI zoom is the only shipping setting that enlarges them, and the
viewport override below is the only way to do it without giving up sharpness.

## Scale factors must be integers

Two rules came out of the 2026-09-04 device iteration, and both show up as
softness rather than as anything obviously broken:

- **Text.** The UI font is a bitmap font. A `font_scale_factor` of 1.5 lands
  glyph edges on half-pixels and reads as blurry and "not like Minecraft"; 2 and
  3 stay crisp. The first prototype scaled the menus by 1.5 and this was the
  visible result.
- **Item icons.** Item art is 16x16, so an `item_icon` size that is not a
  multiple of 16 resamples. 32 and 48 are sharp; 40 and 50 are not. This is what
  makes hotbar sizing coarse: between a 2x and a 3x slot there is no sharp
  intermediate step.

- **Not every number in a control is a layout dimension.** Some are insets tied
  to the artwork, and scaling those is wrong however consistent it looks. The
  XP bar sits inside `[4, 16]` and `"100%c +/- 10px"`: the `16` positions the
  hotbar below the bar and must scale with it, while the `4` and the `10px` are
  end-cap insets belonging to the bar texture and must not. Scaling all of them
  by 3 pushed the hotbar 6 px right of the XP bar and pinched the bar 26 px
  narrow. Keeping the insets at stock brought the width mismatch to 4 px, which
  is the stock relationship itself -- vanilla's nub sits slightly inside the
  hotbar frame. Ask what a number is measuring before multiplying it.

Scaling a whole screen by one integer factor also preserves vanilla proportion,
which is what makes an enlarged screen still look like Minecraft. Derive each
number from this build's own stock value rather than from the previous
override, or the roundings compound.

The renderer draws the entire frame into the default framebuffer: an
`LD_PRELOAD` shim over the host GL library counted 240000+ draw calls, every one
into framebuffer 0 at the full viewport, with **no offscreen render target ever
allocated** -- no `glRenderbufferStorage`, no null-data `glTexImage2D`, no
`glFramebufferTexture2D` -- in menus and in a loaded world alike.

That means the UI could be enlarged without giving up world resolution:
`mcpelauncher` owns both places the game learns its surface size
(`ANativeWindow_getWidth/getHeight`, `eglQuerySurface`) and hands the game its
GL entry points through `fake_egl::hostProcOverrides`, where upstream already
leaves a commented `glViewport` override as a skeleton. Reporting a smaller
surface and scaling `glViewport`/`glScissor` back up would lay the UI out
coarser while every draw still rasterises across the full panel. The viewport
override must apply only while framebuffer 0 is bound, and pointer input needs
the inverse factor.

### Phase 1: which query does 1.21 actually lay out from?

The `MCPE_REPORTED_DISPLAY_SCALE` result above is easy to over-read. That build
lied in `MainActivity::getScreenWidth`, the Android display-metrics route, and
nothing moved -- which says the display metrics are ignored, not that the
approach fails. Two other functions report the drawing surface, both reading the
same `GameWindow::getWindowSize`, and neither had been touched:

| Reports the surface | Where | Lied to in that test |
|---|---|---|
| `eglQuerySurface` (`EGL_WIDTH`/`EGL_HEIGHT`) | `mcpelauncher-client/src/fake_egl.cpp` | no |
| `ANativeWindow_getWidth` / `getHeight` | `mcpelauncher-client/src/fake_window.cpp` | no |
| `getScreenWidth/Height`, `getDisplayWidth/Height` | `src/jni/main_activity.cpp` | yes, no effect |

`MCPE_UI_LAYOUT_SCALE` (in `src/ui_layout_scale.h`, from the client patch)
shrinks exactly the first two answers and nothing else. `1.5` reports a surface
two thirds the real size. Unset, empty, unparsable, `<= 1.0` or `> 4.0` all mean
off, so a default build is unchanged; `weston_launch.sh` forwards the variable
only when it is explicitly set.

**This is a diagnostic, not a usable mode.** Rendering is deliberately not
corrected, so the game draws into part of the panel and pointer mapping keeps
the old factor. It answers one question -- does the interface lay out coarser? --
before any of the viewport and input work is written. If the UI does not change
size, the surface-reporting route is dead and only the display scaler remains.

#### Result, RG34XX-SP / Knulli, 2026-09-04: the route works

Measured on `1.21.51.01-972105101-arm64` at `MCPE_UI_LAYOUT_SCALE=1.5`, panel
720x480, density 1, launcher UI zoom Off.

    [UIScale] eglQuerySurface EGL_WIDTH  -> 480 (real 720, scale 1.500)
    [UIScale] eglQuerySurface EGL_HEIGHT -> 320 (real 480, scale 1.500)
    [UIDiag]  getScreenWidth  -> 720

The engine drew its whole frame, world and interface together, into a measured
**480x321** region of the 720x480 panel: the surface size it was told about.
`getScreenWidth` still answered 720 throughout, so the display-metrics route was
not involved and the cause is isolated to the EGL/native-window query. That is
the lever the `MCPE_REPORTED_DISPLAY_SCALE` attempt never pulled.

**The native status renderers follow the surface**, which is the part that
matters for health and hunger. The heart row measured identically in both modes
-- 79x7 px starting at x=3 -- so it is drawn in surface units, not in panel
pixels. Against a 720-wide surface that is 11.0% of the width; against a
480-wide surface it is 16.5%. Stretching the viewport by the same 1.5 therefore
lands the hearts at about 118 physical pixels, and a resource pack is not
involved at any point. This is the only route found so far that enlarges them.

Two consequences for the handheld-ui pack, which composes multiplicatively with
this and must come down when a surface scale is in use:

- Its 3x hotbar is 546 units wide, which does not fit a 480-wide surface, and
  the ninth slot was visibly clipped. At a 1.5 surface scale the pack wants its
  2x hotbar (364 units) instead, which lands at the same 546 physical pixels.
- Sharpness improves rather than degrades: a 2x item icon is 32 units, and
  32 x 1.5 = 48 physical pixels, an exact 3x of the 16x16 source. The viewport
  scale multiplies geometry before rasterisation, so this is not an image
  upscale and does not soften the way launcher UI zoom does.

The client override is reachable on this hardware. The device reports
`renderer=legacy_gles_no_renderdragon` on `OpenGL ES 3.2`, which is the ES2 path
in `main.cpp`: `MinecraftUtils::setupGLES2Symbols(fake_egl::eglGetProcAddress)`
builds the fake `libGLESv2.so` by calling `eglGetProcAddress`, and that consults
`hostProcOverrides` first. So the commented `glViewport` skeleton in
`FakeEGL::setupGLOverrides()` intercepts the real game's calls, and phase 2 has
somewhere to live. The glcore path reaches the same map through
`GLCorePatch::installGL`.

### Phase 2: scale rasterisation back up to the panel

Written against the same header. When `MCPE_UI_LAYOUT_SCALE` is active,
`setupGLOverrides` replaces four entry points:

| Override | Why |
|---|---|
| `glViewport`, `glScissor` | the rectangles the game sets are in surface space; scaling them up makes the result cover the panel |
| `glBindFramebuffer` | tracks the draw binding, because only the default framebuffer was lied about |
| `glGetIntegerv` | converts a `GL_VIEWPORT`/`GL_SCISSOR_BOX` read-back to the space the caller set it in |

Details that are easy to get wrong, and how this handles them:

- **Ordering.** `FakeEGL::setupGLOverrides()` is the last statement of
  `FakeLooper::initializeWindow()`, which `main.cpp` calls immediately before
  `MinecraftUtils::setupGLES2Symbols`. The overrides are therefore in the map
  before the fake `libGLESv2` table is built from it.
- **Chaining, not bypassing.** The wrapped functions are captured through
  `fake_egl::eglGetProcAddress`, so an override installed earlier stays in the
  chain. Resolving through the raw host resolver would silently drop the armhf
  ABI wrappers.
- **Seams.** Rectangle edges are converted, not `(origin, size)` pairs, so two
  rectangles sharing an edge round it identically. A round-trip check confirms
  720 -> 480 -> 720 and a zero gap between adjacent rectangles.
- **Offscreen targets.** The `LD_PRELOAD` trace found none is ever allocated
  here, so the framebuffer-0 guard should always hold; it is enforced anyway
  rather than assumed, since a different version may not behave the same.
- **armhf is excluded.** Its wrappers bridge a calling convention, and dropping
  a plain function into that chain would be an ABI mismatch. The surface half of
  the experiment still applies there; the rendering half logs a warning and does
  nothing.

**Pointer input is still not converted.** The same `WindowCallbacks` handlers
feed both the game and the launcher's ImGui overlay, and the overlay lives in
panel space, so scaling them wholesale would break it. The conversion belongs
where coordinates enter the game's input queue. Nothing on the reference
handheld depends on it -- it has no touchscreen and navigates menus by
gamepad focus -- but a touch device does, and that remains phase 3.

#### One thread_local aborted the game before it drew a frame

Worth recording, because the failure looked nothing like its cause. The first
phase 2 build died at about seven seconds with `stack corruption has been
detected` and SIGABRT out of `shim::assert_impl`, **with `MCPE_UI_LAYOUT_SCALE`
unset as well as set**. With the variable unset no override is installed and
none of the new code runs, so the crash came from the code being present rather
than from it executing.

The cause was a single `thread_local bool` added to `fake_egl.cpp`. Removing it
fixed the crash completely. The Android libraries arrive through
`mcpelauncher-linker` with `libc-shim` emulating bionic's fixed TLS slots, and
that arrangement does not tolerate this executable's TLS segment growing.
`fake_egl.cpp` already carries three upstream `thread_local`s, so the fourth
being fatal is not intuitive -- do not assume there is headroom. A plain global
was the right thing anyway: the game issues its GL on one thread and a context
is current on one thread at a time.

#### Result, RG34XX-SP / Knulli, 2026-09-04: rendering follows

Same build, panel 720x480, `MCPE_UI_LAYOUT_SCALE=1.5`.

| | phase 1 | phase 2 |
|---|---|---|
| rendered region | 480x321 in a corner | **720x480, the whole panel** |
| start-screen Play button | 146 px | **218 px** |
| heart row | 79 x 7 px | **119 x 10 px** |

The Play button is the measurement the table further up this document is built
on: it is 146 physical pixels at every surface size and every client setting
tested there, and none of those levers moved it. This one does, by 1.49x.

The heart row moving with it, 79 px to 119 px, is the result that matters most.
Health, hunger, armour and bubbles cannot be reached from a resource pack on
this build at all, and this is the only route measured that enlarges them.

With the handheld-ui pack at 2x on top of a 1.5 surface scale, the hotbar
measured 537 px against 546 predicted -- the same physical size the 3x pack has
at native resolution, but with hearts, hunger and menus 1.5x larger alongside
it. Pack factors and the surface scale multiply, so a pack tuned for a native
surface wants reducing when a scale is in use.

### Ore UI under a surface scale: measured, and not yet solved

Checked on 2026-09-04 at `MCPE_UI_LAYOUT_SCALE=1.5`, with a native capture of
the same screen for comparison rather than a lone "looks cramped" screenshot.

- The **Create** screen (the marketplace list behind Play) grew from a 273 px
  green button to 395 px, a factor of 1.45. It stays usable because it scrolls.
- **Create New World** does not survive it. That screen already overflows at
  native size, and at 1.5 only its top-left corner is reachable. This is the
  screen `scale=2` broke in the earlier DPI experiment, and a surface scale
  breaks it the same way.

**Lowering the reported DPI does not fix it.** Ore UI answers to the Android
DPI, so cancelling a 1.5 surface scale with `MCPE_UI_DENSITY_SCALE=0.667` looks
like it should restore Ore UI while leaving JSON UI alone -- and no rebuild is
needed to try it, because `Settings::scale` is a float and `run_bedrock.sh`
writes it straight into `mcpelauncher-client-settings.txt`. Tried: JSON UI was
correctly unaffected, confirming the two systems really are independent, but
Create New World came back with content drawn at two different scales
overlapping rather than at one consistent smaller one. Whether that is a real
render fault or an artifact of capturing a partially repainted framebuffer was
not established. Either way the DPI is not a sufficient lever on its own.

So the cohtml route stands, and it is easier than `CreateView` first suggested.
`CreateView` takes `const ViewSettings&`, and where the dimensions sit inside
that struct is an ABI this repository has no header for and must not guess at.
It does not have to be hooked, because this build also exports

    _ZN6cohtml8ViewImpl6ResizeEjj      cohtml::ViewImpl::Resize(unsigned, unsigned)
    _ZTVN6cohtml8ViewImplE             vtable for cohtml::ViewImpl
    _ZTVN6cohtml4ViewE                 vtable for cohtml::View

Two plain unsigned ints and a vtable to put the replacement in. That is the
shape `PatchUtils::VtableReplaceHelper` already exists for, and the same
mechanism `CorePatches` uses for the `AppPlatform` hooks this port logs on every
launch -- no pattern search, no struct layout, no offset arithmetic.

The correction that makes it work is counter-intuitive and worth stating
explicitly. cohtml renders a view into a texture that is then drawn as a quad in
surface space. Under a surface scale the quad is surface-sized and the viewport
stretches it, so the fix is to make the *view* bigger, not smaller: resize it to
the real panel, leave the quad alone, and the stretch lands it back at one texel
per pixel. Ore UI would then be native-sized and sharper than it is today,
because it would be laid out at full panel resolution.

What is still unverified is whether the game calls `Resize` at all on this path,
or only sizes the view once through `CreateView`. A hook that logs its arguments
without changing them answers that in one build, and that is the next step --
the same order phase 1 used, measure the hook point before relying on it.

**Until that is solved, a surface scale is not shippable**, however good it
looks on the HUD and menus: it trades an unusable world-creation screen for a
larger interface. The JSON-UI-only alternative -- keep the resource pack and
leave the surface alone -- remains the option that works today, with the native
status renderers as its known cost.

This would enlarge JSON UI and shrink nothing, so Ore UI screens would grow with
it -- they need the opposite treatment. cohtml is the one library this binary
still exports symbols for (`cohtml::SystemImpl::CreateView(const ViewSettings&)`
is in `.dynsym`, where no Mojang symbol is), so an Ore-UI-only viewport override
is reachable by `dlsym` without offset patching. Building the client is a CI
job: the `clients` matrix in `.github/workflows/release.yml`.
