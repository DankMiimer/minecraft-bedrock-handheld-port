"""Protect other packs and shared profiles when the optional UI changes version."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

PAYLOAD = Path(__file__).resolve().parents[1] / "portmaster/minecraftbedrock/minecraftbedrock"
spec = importlib.util.spec_from_file_location("handheld_ui", PAYLOAD / "handheld_ui.py")
ui = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ui)


class ActivationTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.profile = Path(self.tmp.name)
        self.activation = self.profile / "mcpelauncher/games/com.mojang/minecraftpe/global_resource_packs.json"
        self.other = {"pack_id": "other-user-pack", "version": [4, 2, 1], "subpack": "custom"}
        ui.atomic_json(self.activation, [self.other])

    def sync(self, request=None, version=ui.TARGET_VERSION, digest=ui.TARGET_SHA256, abi="arm64"):
        return ui.sync(PAYLOAD, self.profile, version, digest, request, abi)

    def packs(self):
        return json.loads(self.activation.read_text())

    def test_default_off_does_not_rewrite_user_state(self):
        before = self.activation.read_bytes()
        self.assertFalse(self.sync()["enabled"])
        self.assertEqual(before, self.activation.read_bytes())

    def test_on_off_preserves_other_pack_fields(self):
        self.assertTrue(self.sync(True)["enabled"])
        self.assertEqual(self.packs()[1], self.other)
        self.sync()
        self.assertEqual(len(self.packs()), 2)
        self.sync(False)
        self.assertEqual(self.packs(), [self.other])
        self.assertFalse(self.sync()["enabled"])
        self.assertTrue(list((self.profile / "handheld-ui-backups").iterdir()))

    def test_unused_feature_does_not_require_valid_unrelated_pack_state(self):
        self.activation.write_text("unrelated preexisting state")
        self.assertFalse(self.sync()["enabled"])
        self.assertEqual(self.activation.read_text(), "unrelated preexisting state")

    def test_version_switch_disables_then_restores_requested_pack(self):
        with patch.object(ui.time, "time_ns", return_value=1):
            self.sync(True)
            self.assertFalse(self.sync(version="1.16.221.01-971622101-arm64")["enabled"])
            self.assertEqual(self.packs(), [self.other])
            self.assertTrue(self.sync()["enabled"])
        self.assertEqual(len(list((self.profile / "handheld-ui-backups").iterdir())), 3)

    def test_wrong_library_and_abi_disable_pack(self):
        self.sync(True)
        self.assertFalse(self.sync(digest="different-library")["enabled"])
        self.assertEqual(self.packs(), [self.other])
        self.assertFalse(self.sync(abi="armhf")["enabled"])
        with self.assertRaises(ValueError):
            self.sync(True, digest="different-library")

    def test_menu_request_on_an_older_version_disables_instead_of_failing(self):
        """A saved menu toggle must never fail the launch on another version.

        Typing `on` against an untested build is an error; replaying the saved
        setting is not, or switching to 1.16 with the toggle left on would
        break starting the game at all.
        """
        result = ui.sync(PAYLOAD, self.profile, "1.16.221.01-971622101-arm64",
                         "different-library", True, "arm64", strict=False)
        self.assertFalse(result["enabled"])
        self.assertFalse(result["compatible"])
        self.assertEqual(self.packs(), [self.other])
        # The preference is still recorded, so returning to the tested build
        # brings the pack back without the player setting it again.
        self.assertTrue(json.loads(
            (self.profile / "handheld-ui.json").read_text())["enabled"])
        self.assertTrue(self.sync()["enabled"])

    def test_malformed_activation_is_preserved(self):
        self.activation.write_text("{broken user state")
        before = self.activation.read_bytes()
        with self.assertRaises(ValueError):
            self.sync(True)
        self.assertEqual(self.activation.read_bytes(), before)
        self.assertFalse((self.profile / "handheld-ui.json").exists())

    def installed(self, relative):
        return (self.profile / "mcpelauncher/games/com.mojang/resource_packs/handheld-ui"
                / relative).read_bytes()

    def test_surface_scale_variant_overlays_and_reverts(self):
        """1.5 surface scale: stock menus plus the 2x hotbar; a normal launch restores all."""
        native = (PAYLOAD / "packs/handheld-ui/ui/hud_screen.json").read_bytes()
        scaled = (PAYLOAD / "packs/handheld-ui-variants/surface-1.5/ui/hud_screen.json").read_bytes()
        self.assertNotEqual(native, scaled)
        self.assertIsNone(self.sync(True)["variant"])
        self.assertEqual(self.installed("ui/hud_screen.json"), native)
        result = ui.sync(PAYLOAD, self.profile, ui.TARGET_VERSION, ui.TARGET_SHA256,
                         None, "arm64", True, "1.5")
        self.assertEqual(result["variant"], "surface-1.5")
        self.assertEqual(self.installed("ui/hud_screen.json"), scaled)
        # The surface already enlarges menus 1.5x; the native 2x layouts overflow
        # its 480x320 units, so only the manifest and the variant's files remain.
        pack = self.profile / "mcpelauncher/games/com.mojang/resource_packs/handheld-ui"
        self.assertEqual(sorted(p.relative_to(pack).as_posix() for p in pack.rglob("*") if p.is_file()),
                         ["manifest.json", "ui/hud_screen.json"])
        self.assertIsNone(self.sync()["variant"])
        self.assertEqual(self.installed("ui/hud_screen.json"), native)
        self.assertEqual(self.installed("ui/play_screen.json"),
                         (PAYLOAD / "packs/handheld-ui/ui/play_screen.json").read_bytes())

    def test_unmeasured_surface_scale_keeps_native_layout(self):
        for scale in ("1.25", "2", "", "garbage"):
            result = ui.sync(PAYLOAD, self.profile, ui.TARGET_VERSION, ui.TARGET_SHA256,
                             True, "arm64", True, scale)
            self.assertIsNone(result["variant"], scale)

    def test_files_dropped_from_the_pack_are_removed(self):
        """An override an older pack version shipped must not outlive it."""
        self.sync(True)
        stale = self.profile / "mcpelauncher/games/com.mojang/resource_packs/handheld-ui/ui/old_screen.json"
        stale.write_text("{}")
        (stale.parent / "old_dir").mkdir()
        (stale.parent / "old_dir/x.json").write_text("{}")
        self.sync()
        self.assertFalse(stale.exists())
        self.assertFalse((stale.parent / "old_dir").exists())
        self.assertTrue((stale.parent / "settings_sections/settings_common.json").exists())

    def test_existing_unrelated_directory_is_not_overwritten(self):
        manifest = self.profile / "mcpelauncher/games/com.mojang/resource_packs/handheld-ui/manifest.json"
        ui.atomic_json(manifest, {"header": {"uuid": "someone-elses-pack"}})
        with self.assertRaises(ValueError):
            self.sync(True)
        self.assertEqual(self.packs(), [self.other])
        self.assertEqual(json.loads(manifest.read_text())["header"]["uuid"], "someone-elses-pack")


class InventoryLayoutTests(unittest.TestCase):
    def test_shared_crafting_geometry_keeps_stock_defaults(self):
        pack_ui = PAYLOAD / "packs/handheld-ui/ui"
        crafting = json.loads((pack_ui / "inventory_screen.json").read_text())
        pocket = json.loads((pack_ui / "inventory_screen_pocket.json").read_text())
        pocket_geometry = pocket["inventory_screen_pocket_base"]
        shared_defaults = {
            key.removesuffix("|default"): value
            for control in crafting.values() if isinstance(control, dict)
            for key, value in control.items()
            if key.startswith("$hh_") and key.endswith("|default")
        }
        self.assertLessEqual(pocket_geometry.keys(), shared_defaults.keys())
        icon_size = crafting["icon_image"]["size"]
        self.assertEqual(shared_defaults[icon_size], [17, 17])
        self.assertEqual(pocket_geometry[icon_size], [34, 34])

    def test_classic_inventory_and_table_keep_nine_inventory_columns(self):
        pack_ui = PAYLOAD / "packs/handheld-ui/ui"
        crafting = json.loads((pack_ui / "inventory_screen.json").read_text())
        stack = "recipe_inventory_screen_content/content_stack_panel"
        for screen, side in (("inventory_screen", 2), ("crafting_screen", 3)):
            with self.subTest(screen=screen):
                geometry = crafting[screen]
                stack_width, stack_height = geometry[crafting[stack]["size"]]
                player_width, player_height = geometry[crafting[stack + "/player_inventory"]["size"]]
                divider_width, _ = geometry[crafting[stack + "/center_fold"]["size"]]
                padding_width, _ = geometry[crafting[stack + "/survival_padding"]["size"]]
                cell_width, cell_height = geometry["$hh_classic_slot_size"]
                self.assertEqual(stack_height, player_height)
                self.assertLessEqual(stack_width, 640)
                self.assertEqual(stack_width, player_width + 2 * padding_width)
                recipe_width = stack_width - player_width - divider_width
                self.assertGreaterEqual(recipe_width, 6 * cell_width)
                tabs = crafting["recipe_book/tab_navigation_panel"]
                self.assertLessEqual(geometry[tabs["size"]][0], recipe_width)
                grid = f"crafting_grid_{side}x{side}"
                self.assertEqual(geometry[crafting[grid]["size"]], [side * cell_width, side * cell_height])
                self.assertEqual(geometry["$hh_classic_inventory_grid_size"], [9 * cell_width, 3 * cell_height])
                self.assertLessEqual(9 * cell_width, player_width)

        inventory = crafting["inventory_screen"]
        player_height = inventory[crafting[stack + "/player_inventory"]["size"]][1]
        for slot, count in (("armor_grid", 4), ("offhand_grid", 1)):
            grid = crafting[f"player_armor_panel/{slot}"]
            width, height = inventory[grid["size"]]
            self.assertEqual([width, height], [36, count * 36])
            self.assertLessEqual(inventory[grid["offset"]][1] + height, player_height // 2)
            self.assertNotIn(grid["size"], crafting["crafting_screen"])

    def test_classic_container_grids_fit_their_panels(self):
        pack_ui = PAYLOAD / "packs/handheld-ui/ui"
        chest = json.loads((pack_ui / "chest_screen.json").read_text())
        common = json.loads((pack_ui / "ui_common.json").read_text())
        self.assertEqual(common["container_item"]["$hh_classic_slot_size|default"], [18, 18])
        title_top = chest["chest_label"]["offset"][1]
        title_height = chest["chest_label"]["max_size"][1]
        for capacity, rows in (("small", 3), ("large", 6)):
            root = chest[f"{capacity}_chest_panel/root_panel"]
            grid_width, grid_height = chest[f"{capacity}_chest_grid"]["size"]
            cell_width, cell_height = root["$hh_classic_slot_size"]
            self.assertEqual((grid_width, grid_height), (9 * cell_width, rows * cell_height))
            grid_path = f"{capacity}_chest_panel_top_half/{capacity}_chest_grid"
            grid_left, grid_top = chest[grid_path]["offset"]
            _, panel_top = chest[f"{capacity}_chest_panel_top_half"]["offset"]
            root_width, root_height = root["size"]
            _, inventory_height = root["$hh_classic_inventory_section_size"]
            _, inventory_label_top = root["$hh_classic_inventory_label_offset"]
            self.assertLessEqual(title_top + title_height, grid_top)
            self.assertLessEqual(grid_left + grid_width, root_width)
            self.assertLessEqual(panel_top + grid_top + grid_height,
                                 root_height - inventory_height + inventory_label_top)
            self.assertLessEqual(root_height, 452)

    def test_pocket_storage_grids_and_title_fit_without_scrolling(self):
        pack_ui = PAYLOAD / "packs/handheld-ui/ui"
        storage = json.loads((pack_ui / "pocket_containers.json").read_text())
        furnace = json.loads((pack_ui / "furnace_screen_pocket.json").read_text())
        cell = storage["storage_item@common.pocket_ui_container_item"]
        self.assertEqual(cell["$hh_classic_text_scale"], 2)
        cell_width, cell_height = cell["size"]
        width, _ = storage["handheld_storage_grid@pocket_containers.inventory_grid"]["size"]
        self.assertEqual(width, 6 * cell_width)
        self.assertEqual(furnace["inventory_grid"]["size"], [width, "default"])
        for panel in (storage["inventory_panel"], furnace["inventory_content"]):
            self.assertLess(width, panel["size"][0])
            self.assertNotIn("scroll", json.dumps(panel))
        title_height = storage["header_panel/title_label"]["max_size"][1]
        header_height = int(storage["header_panel"]["size"][1].removesuffix("px"))
        self.assertLess(title_height, header_height)
        small_height = storage["panel"]["$hh_storage_card_size|default"][1]
        large_height = storage["large_chest_panel"]["$hh_storage_card_size"][1]
        self.assertLessEqual(6 * cell_height + header_height + 16, small_height)
        self.assertLessEqual(9 * cell_height + header_height + 16, large_height)
        self.assertLessEqual(large_height, 480)

    def test_trading_slots_fit_both_profiles(self):
        pack_ui = PAYLOAD / "packs/handheld-ui/ui"
        classic = json.loads((pack_ui / "trade_2_screen.json").read_text())
        pocket = json.loads((pack_ui / "trade_2_screen_pocket.json").read_text())
        common = json.loads((pack_ui / "ui_common.json").read_text())
        total_width = sum(classic[panel]["size"][0] for panel in ("left_panel", "center_fold", "right_panel"))
        self.assertLessEqual(total_width, 640)
        trade_cell_width = classic["item_slot"]["size"][0]
        self.assertLess(3 * trade_cell_width, classic["item_slots_stack_panel"]["size"][0])
        pocket_slot_width = pocket["trade_slots_panel/item_slots_stack_panel"]["max_size"][0]
        self.assertLess(3 * trade_cell_width, pocket_slot_width)
        for name in ("trade_button", "how_to_play_button"):
            button = classic[name]
            text_height = button["$button_text_max_size"][1]
            self.assertLessEqual(10 * button["$button_font_scale_factor"], text_height)
            self.assertLessEqual(text_height, button["size"][1])

        pocket_hotbar = pocket["pocket_hotbar_and_content_panels"]
        hotbar_cell_width = pocket["handheld_hotbar_item@common.pocket_ui_container_item"]["size"][0]
        hotbar_width = pocket_hotbar["$hh_pocket_hotbar_grid_size"][0]
        self.assertEqual(hotbar_width, 9 * hotbar_cell_width)
        self.assertLessEqual(hotbar_width, pocket_hotbar["$hh_pocket_hotbar_panel_size"][0])
        self.assertEqual(common["pocket_hotbar_panel/hotbar_grid"]["$hh_pocket_hotbar_grid_size|default"], [252, 28])


if __name__ == "__main__":
    unittest.main()
