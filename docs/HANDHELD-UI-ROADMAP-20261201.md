# Handheld UI roadmap

**Updated 2 December 2026 · Bedrock 1.21.51.01 · RG34XX-SP**

The Classic crafting table and player inventory share the nine-column layout
and larger recipe controls. Villager trading now has larger prices, inputs and
results in both profiles. The remaining container checks start with the barrel,
ender chest and shulker box.

The current user build is Standard `2.1.0-compat.4` (`ui-20261202-trading`),
with the updated trading, Classic inventory and world-loading screens. Open **Ports → Minecraft Bedrock Compatibility
→ Play** on KNULLI. Keep that entry available and publish each tested refresh
to it. Use the isolated QA copy for fixture worlds and leave the persistent
Compatibility profile available for player testing. The pack targets the
hash-pinned ARM64 Bedrock `1.21.51.01-972105101` build.
[Pack scope and activation](../portmaster/minecraftbedrock/minecraftbedrock/packs/handheld-ui/README.md)
· [Illustrated plan and full gallery](../build/diagnostics/handheld-ui-roadmap-20261201/index.html)

## Current coverage

| Screen | On-device evidence at 720×480 | Remaining acceptance |
| --- | --- | --- |
| Title, world list and pause | Larger main and secondary controls, 2× saved-world details, Classic world-row focus, and the full German Dressing Room label. | Check long world and player names, the edit shortcut, and focus back from every secondary control. |
| World loading and dialogs | Local world opened with live progress, 2× title and tip text in a 468-unit panel, and wrapped tips. Quit, storage and online-play dialogs were exercised separately. | Capture a new-world load and save-and-quit. Check a long translated tip and a warning that uses three buttons. |
| HUD and inventory | Nine hotbar slots fit. Classic has larger 2×2 crafting, armour, offhand, tabs, search and filter controls. The last inventory slot, a long item tooltip and the inventory-only view were exercised. Pocket crafts from its 56-unit recipe cells. | Check search text entry and 640×480. |
| Classic crafting table | Six recipe columns, nine inventory columns, enlarged 3×3 input and result, single-batch and stack crafting, and quick-move from the last inventory slot. The recipe tabs, search and filter share the inventory update. | Check the full set of controller paths at 640×480. |
| Chests and furnace | Classic 36-unit slots, 54-slot double chest, quick-move from slot 54, and active furnace flame, progress and output. Pocket chest and furnace have enlarged layouts. | Open barrel, ender chest and shulker box individually. Check both profiles with long titles and the final inventory row. |
| Villager trading | Larger prices, tier labels, progress bar, inventory and 56-unit trade cells. The fixture completed payable trades, rejected the diamond offer, and scrolled to Journeyman in Classic. | Check touch and translated vendor names. |
| Chat and settings | Enlarged chat controls and input field. Game and Audio settings have larger rows and controls. | Verify typing multiple characters and slash completion on the real input path. Check remaining settings headings, resource packs, touch preview and left/right scroll. |
| Create New World and respawn | The Ore UI form and stock death screen have captures. Respawn returned to the disposable world. | Exercise the bottom of the world form at native scale. Capture both death actions and return destinations. |

The detailed measurements, experiments and capture conditions are recorded in
[UI scaling](UI-SCALING.md) and [Testing](../TESTING.md).

## Work in order

### 1. Classic crafting table and inventory

The standalone table uses a 604-unit panel with a narrower, reflowing recipe
list and a 352-unit crafting and inventory pane. Its recipe and input cells are
36 units wide. The output is 52 units wide, and the inventory keeps nine
columns with 32-unit item art. The overrides inherit from the Classic crafting
root and retain the stock recipe collections, navigation, output and quick-move
actions. The 2×2 player inventory uses the same layout with enlarged armour,
offhand and player preview. Both screens use larger recipe tabs, a larger search
field and a larger craftable filter. Use the
[inventory generator](../scripts/build_handheld_inventory.py) as a reference.

The 720×480 controller pass reached the last recipe in Items, crafted four
sticks with one press and a full stack with the bulk action, took a smithing
table from the output, quick-moved all seven bread from the last inventory
slot, and reopened the screen. The 2×2 pass used the armour and shield slots,
transferred a helmet and the last inventory stack, switched between inventory
layouts, and crafted a table. The full-width Creative browser kept Search clear
of the layout buttons and supplied a stack of raw gold. The standalone table
also opened in Creative and switched to its centred crafting-only view. A
Pocket recipe pass crafted a batch of sticks.
[Crafting captures](../build/diagnostics/handheld-ui-crafting-20261201/)
· [Inventory captures](../build/diagnostics/handheld-ui-inventory-20261201/)

### 2. Trading and other containers

The same disposable librarian supplied baseline and updated captures in both
profiles. Classic keeps a nine-column inventory beside a scrollable offer list.
Pocket uses larger slots in the inventory tab and a nine-slot hotbar. The
test fixture covers paper for emeralds, two-input bookshelves, an unaffordable
diamond offer and rank unlocks. The Classic pass filled both inputs from the
hotbar, took the result directly and scrolled to the final unlocked offer.
[Trading captures](../build/diagnostics/handheld-ui-trading-20261202/)

Put barrel, ender chest, shulker box and furnace variants through the same
first-slot, last-slot and return checks. Group new overrides by the screens
that actually inherit them.

### 3. World setup, settings and text entry

Raise the remaining labels in the Create… chooser, then check the Ore UI world
form separately. The last setting and its description must scroll above the
controller footer with Create and Back reachable. For settings, preserve
independent category and form scrolling and restore the last focused row.
Start with the resource-pack headings and the touch preview. Test a long
German or Norwegian label anywhere text sits next to a slider, button or icon.

Verify a multi-character chat entry with actual supported input, then check
slash suggestions, scrolling history, send and cancel. Keep the earlier
single-character QA injection failure in the test notes until the path is
reproduced or fixed.

### 4. HUD prompts and experimental scaling

Improve contextual prompt and incoming chat legibility at native 720×480.
Fit prompts around hearts, hunger, armour and air, and keep all nine hotbar
slots visible. Test damage, armour, underwater air and low durability on one
repeatable route. Use integer scaling for bitmap text and item art.

Keep the 1.5× surface mode in developer settings. Its 2× hotbar variant fits
and enlarged the heart row from roughly 79 × 7 to 119 × 10 pixels on the
RG34XX-SP. Promotion needs a complete Create New World scroll pass, pointer
coordinate conversion and a repeatable first-frame/redraw check.
[Surface-scale evidence](UI-SCALING.md#experimental-surface-scale-15-with-the-pack-2026-12-01)

## Ideas from the Rust Edition

The Rust Edition entry opens Horizon, its own Java Edition client. The
installed H700 build was previously matched to Horizon muOS v1.09, whose
release restored vanilla crafting and the recipe book. Treat the newer
multiplatform Horizon docs as design references for the next Bedrock pass.
[Installed build evidence](PORT-IMPROVEMENT-PLAN-20261201.md#horizon-build-identity)
· [H700 v1.09 release](https://github.com/gamecorner-033/horizon-muos/releases/tag/v1.09)

| Horizon pattern | Bedrock experiment |
| --- | --- |
| Settings combine grouped rows, controller bumper shortcuts and a description for the focused option. A single undo reverts the screen's changes. [Graphics settings](https://github.com/gamecorner-033/horizon-launcher/blob/main/docs/graphics.md) · [Official settings screenshot](https://github.com/gamecorner-033/horizon-launcher/blob/main/docs/media/settings-graphics.png) | Prototype bumper jumps between categories and a short description for the focused row in the port launcher. Label changes that take effect at the next launch. Reuse the launcher settings file and consider a session undo only where settings can be restored together. |
| Horizon's native test interface reports screen state and widget bounds, waits for transitions and captures the next presented frame. [Native client test interface](https://github.com/gamecorner-033/horizon-launcher/blob/main/docs/native-client.md#agent-control-horizon-ctl-and-mcp) | Adapt the workflow in the Bedrock QA harness. Trigger the action, wait for a named state or stable visible frame, then capture the active framebuffer page and record focus, resolution and build. Start with the paths we already control. |
| Horizon uses a shared focus and sizing vocabulary for its launcher and custom overlays. [Design system](https://github.com/gamecorner-033/horizon-launcher/blob/main/docs/design-system.md) | Keep a small common set of Bedrock text, slot and focus sizes. Scope shared JSON defaults to the intended screen and verify a compact fallback on other resolutions. |

## Release checks

1. Start Compatibility from Ports with the pack on. Load a saved world, run
   the changed screen's controller checks, save and quit, then reopen it.
   Record the exact client, game version, UI profile, resolution and language.
2. Repeat with the pack off and switch to an older game to verify the
   fingerprint gate. Return to the supported build and confirm the stored
   preference reapplies. Keep the experimental surface mode separate.
3. Run host tests and collect baseline, final and focused-control captures.
   Include a last-slot or last-row screenshot for each navigable grid and
   compare the active framebuffer after a state change.
4. Refresh **Minecraft Bedrock Compatibility**, verify it still appears in
   Ports and test the normal launch and return. Capture at 640×480 and on a
   touch-capable device before claiming support for those paths.
