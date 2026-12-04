#!/usr/bin/env python3
"""Build container and villager trading overrides for Handheld UI.

Reads this exact build's `vanilla/ui` and doubles pixel geometry in the selected
definitions with the same rules as `build_handheld_inventory.py`: pixel lengths
double, percentages stay, and labels get a 2x font. Pocket storage fits six
42-unit cells per row in matching panes. Classic uses 36-unit cells in the
original nine columns, including on large chests. Slot counts, collections,
bindings and actions come from the existing game definitions. The generated
files are shipped, so the device never runs this script:

    python3 scripts/build_handheld_containers.py <vanilla/ui> <pack/ui>
"""
import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_handheld_inventory import CLASSIC_SLOT_LAYOUT, overrides, read_jsonc  # noqa: E402

CELL = {
    "size": [56, 56],
    "$cell_image_size": [56, 56],
    "$item_renderer_panel_size": [56, 56],
    "$item_renderer_size": [48, 48],
    "$durability_bar_size": [36, 2],
    "$durability_bar_offset": [0, 16],
    "$hh_classic_text_scale": 2,
}
POCKET_STORAGE_COLUMNS = 6
POCKET_STORAGE_CELL = 42
POCKET_STORAGE_WIDTH = POCKET_STORAGE_COLUMNS * POCKET_STORAGE_CELL
POCKET_STORAGE_WELL = [POCKET_STORAGE_WIDTH + 24, "100% - 12px"]
POCKET_CARD_WIDTH = "100% - 24px"
POCKET_CARD_MAX_WIDTH = 636
POCKET_CARD_HEIGHT = 334
POCKET_DOUBLE_CHEST_HEIGHT = 460
STORAGE_CELL = {
    "size": [POCKET_STORAGE_CELL, POCKET_STORAGE_CELL],
    "$cell_image_size": [POCKET_STORAGE_CELL, POCKET_STORAGE_CELL],
    "$item_renderer_panel_size": [POCKET_STORAGE_CELL, POCKET_STORAGE_CELL],
    "$item_renderer_size": [32, 32],
    "$durability_bar_size": [28, 2],
    "$durability_bar_offset": [0, 11],
    "$hh_classic_text_scale": 2,
}
LARGE_CELL = {
    "size": [64, 64],
    "$cell_image_size": [64, 64],
    "$item_renderer_panel_size": [64, 64],
    "$item_renderer_size": [48, 48],
    "$durability_bar_size": [36, 2],
    "$durability_bar_offset": [0, 16],
    "$hh_classic_text_scale": 2,
}
LARGE_BASE = "@common.pocket_ui_large_container_item"

# These values are inherited by the stock Classic bindings under the container's
# root. Shared controls keep their stock defaults on other screens.
CLASSIC_LAYOUT = {
    **CLASSIC_SLOT_LAYOUT,
    "$hh_classic_close_size": [42, 42],
    "$close_button_panel_size": [30, 30],
    "$hh_classic_inventory_section_size": ["100%", 186],
    "$hh_classic_inventory_label_offset": [14, 6],
}


def large_slots(path, control, result):
    """Give fixed furnace slots a 64-unit cell (stock 32) wherever they sit."""
    for child in control.get("controls", []):
        for key, body in child.items():
            if not isinstance(body, dict):
                continue
            child_path = path + "/" + key.split("@")[0]
            if key.endswith(LARGE_BASE):
                result[child_path] = {**result.get(child_path, {}), **LARGE_CELL}
            large_slots(child_path, body, result)


def storage_grid_panel(grid):
    """Mount the existing item collection in a centred well with no scroll viewport."""
    return {
        "size": POCKET_STORAGE_WELL,
        "offset": [0, 0],
        "anchor_from": "center",
        "anchor_to": "center",
        "controls": [
            {"well@pocket_containers.storage_well": {}},
            {f"inventory_grid@{grid}": {
                "anchor_from": "top_middle", "anchor_to": "top_middle", "offset": [0, 4], "layer": 1,
            }},
        ],
    }


def containers(vanilla):
    doc = read_jsonc(vanilla / "pocket_containers.json")
    result = overrides(doc, {"generic_label", "header_panel", "half_screen"})
    # Trading uses the larger Pocket cell in a dedicated scrollable panel.
    result["handheld_container_item@common.pocket_ui_container_item"] = dict(CELL)
    result["storage_item@common.pocket_ui_container_item"] = dict(STORAGE_CELL)
    result["storage_well@pocket_containers.background_panel"] = {
        "size": ["100%", "100%"], "color": [0.77, 0.77, 0.77], "layer": 0,
    }
    result["inventory_grid"] = {
        "grid_item_template": "pocket_containers.handheld_container_item",
    }
    result["inventory_panel"] = storage_grid_panel("pocket_containers.handheld_storage_grid")
    result["handheld_storage_grid@pocket_containers.inventory_grid"] = {
        "size": [POCKET_STORAGE_WIDTH, "default"],
        "grid_item_template": "pocket_containers.storage_item",
    }
    result["panel"] = {
        "$hh_storage_card_size|default": [POCKET_CARD_WIDTH, POCKET_CARD_HEIGHT],
        "size": "$hh_storage_card_size",
        "max_size": [POCKET_CARD_MAX_WIDTH, "100%"],
    }
    result["large_chest_panel"] = {
        "$hh_storage_card_size": [POCKET_CARD_WIDTH, POCKET_DOUBLE_CHEST_HEIGHT],
    }
    result["header_area/x"] = {"size": [36, 36], "offset": [0, 2]}
    result["header_panel/title_label"] = {"max_size": ["100% - 72px", 42], "text_alignment": "center"}
    return result


def furnace(vanilla):
    doc = read_jsonc(vanilla / "furnace_screen_pocket.json")
    result = overrides(doc, {"generic_label", "furnace_content", "header"})
    for key, body in doc.items():
        if key.split("@")[0] == "furnace_content":
            large_slots("furnace_content", body, result)
    # The progress arrows only re-anchor the classic furnace's 22x15 images.
    classic = {k.split("@")[0]: v for k, v in read_jsonc(vanilla / "furnace_screen.json").items()
               if isinstance(v, dict)}
    for pocket_name, classic_name in (("empty_arrow", "furnace_arrow_empty_image"),
                                      ("full_arrow", "furnace_arrow_full_image")):
        result[pocket_name] = {"size": [v * 2 for v in classic[classic_name]["size"]]}
    result["inventory_content"] = storage_grid_panel("furnace_pocket.inventory_grid")
    result["inventory_grid"] = {
        "size": [POCKET_STORAGE_WIDTH, "default"],
        "grid_item_template": "pocket_containers.storage_item",
    }
    for path in ("background_image", "header_and_content_stack_panel", "furnace_panel/root_panel"):
        result[path] = {"size": [POCKET_CARD_WIDTH, POCKET_CARD_HEIGHT],
                        "max_size": [POCKET_CARD_MAX_WIDTH, "100%"]}
    result["inventory_and_furnace_panel/furnace_half_screen"] = {"controls": [
        {"well@pocket_containers.storage_well": {"size": POCKET_STORAGE_WELL}},
        {"furnace_content@furnace_pocket.furnace_content": {"layer": 1}},
    ]}
    result["header/close_button"] = {**result.get("header/close_button", {}), "size": [36, 36]}
    return result


def classic_containers(vanilla):
    doc = read_jsonc(vanilla / "chest_screen.json")
    result = overrides(doc, {
        "chest_label", "small_chest_grid", "large_chest_grid",
        "small_chest_panel_top_half", "large_chest_panel_top_half", "large_chest_panel",
    })
    result["chest_label"].update(offset=[14, -16], max_size=["100% - 60px", 40])
    result["small_chest_panel/root_panel"] = {"size": [352, 332], **CLASSIC_LAYOUT}
    result["large_chest_panel/root_panel"].update(CLASSIC_LAYOUT)
    # Give the first-row tooltip room between the heading and the slot.
    for capacity in ("small", "large"):
        root = result[f"{capacity}_chest_panel/root_panel"]
        grid = result[f"{capacity}_chest_panel_top_half/{capacity}_chest_grid"]
        root["size"][1] += 12
        grid["offset"][1] += 12
    return result


def classic_furnace(vanilla):
    doc = read_jsonc(vanilla / "furnace_screen.json")
    result = overrides(doc, {
        "flame_panel", "furnace_label", "furnace_input_panel",
        "furnace_ingredient_panel", "furnace_fuel_panel", "furnace_output_panel",
        "furnace_panel_top_half",
    })
    result["furnace_panel/root_panel"] = {"size": [352, 332], **CLASSIC_LAYOUT}
    result["furnace_ingredient_panel/ingredient_item"] = {"$hh_hover_text_offset": [0, -32]}
    output = result["furnace_output_panel/output_item"]
    output["$item_renderer_panel_size"] = output["size"]
    # Pocket also inherits these arrows. Enlarge only the Classic instances.
    for name in ("furnace_arrow_empty_image", "furnace_arrow_full_image"):
        result[f"furnace_panel_top_half/{name}"] = {
            "size": [value * 2 for value in doc[name]["size"]],
        }
    return result


def trading(vanilla):
    doc = read_jsonc(vanilla / "trade_2_screen.json")
    result = overrides(doc, {
        "arrow_left_image", "arrow_right_image", "cross_out_image", "lock_image",
        "stack_count_label", "changed_item_count_label", "single_item_grid", "arrow_holder",
        "toggle_content", "tier_label", "tier_label_locked", "tier_stack_panel", "exp_progress_bar",
        "trade_details", "trade_details_button", "item_slot_holder", "item_slots_stack_panel",
        "top_half_stack_panel", "top_half_panel", "villager_name_label", "center_fold",
    })
    result["left_panel"] = {"size": [248, 332]}
    result["right_panel"] = {"size": [352, 332], **CLASSIC_LAYOUT}
    result["trade_toggle"] = {"$toggle_size|default": ["100%", 44]}
    result["item_slot"] = dict(CELL)
    result["item_slots_stack_panel"]["size"] = [208, "100%cm"]
    result["top_half_panel"]["size"] = ["100% - 20px", "50% - 44px"]
    button_text = {"$button_font_scale_factor": 2, "$button_text_max_size": ["100%", 22]}
    result["trade_button"] = {"size": [84, 40], **button_text}
    result["how_to_play_button"] = {"size": [36, 40], **button_text}
    return result


def pocket_trading(vanilla):
    doc = read_jsonc(vanilla / "trade_2_screen_pocket.json")
    # The two panes already fill the screen. Enlarge their contents and keep
    # the stock tab widths, inventory bindings and footer clearance.
    result = overrides(doc, {
        "arrow_right_image", "trade_slots_panel", "trade_and_help_buttons",
        "name_and_trade_slots_stack_panel", "arrow_holder", "toggle_content",
    })
    result["trade_and_help_buttons"]["size"] = ["100%", 52]
    result["trade_and_help_buttons/how_to_play_button_holder/how_to_play_button"].update({
        "size": [48, "100%"], "$button_font_size": "normal",
    })
    result["left_panel/content/trade_scroll_panel"] = {
        "$toggle_size": ["100%", 48],
        "$item_renderer_size": [32, 32],
    }
    result["handheld_inventory_item@pocket_containers.handheld_container_item"] = {
        "$hh_classic_text_scale": 2,
    }
    result["handheld_inventory_grid@common.pocket_container_grid"] = {
        "$grid_item_template": "trade2_pocket.handheld_inventory_item",
    }
    result["inventory_scroll_panel"] = {"$scrolling_content": "trade2_pocket.handheld_inventory_grid"}
    result["handheld_hotbar_item@common.pocket_ui_container_item"] = {
        "size": [40, 40],
        "$cell_image_size": [40, 40],
        "$item_renderer_panel_size": [40, 40],
        "$item_renderer_size": [32, 32],
        "$durability_bar_size": [28, 2],
        "$durability_bar_offset": [0, 10],
        "$hh_classic_text_scale": 2,
    }
    result["pocket_hotbar_and_content_panels"] = {
        "$hh_pocket_hotbar_panel_size": [368, 48],
        "$hh_pocket_hotbar_grid_size": [360, 40],
        "$hh_pocket_hotbar_grid_item": "trade2_pocket.handheld_hotbar_item",
    }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("vanilla_ui", type=Path)
    parser.add_argument("pack_ui", type=Path)
    args = parser.parse_args()
    for name, data in (("pocket_containers.json", containers(args.vanilla_ui)),
                       ("furnace_screen_pocket.json", furnace(args.vanilla_ui)),
                       ("chest_screen.json", classic_containers(args.vanilla_ui)),
                       ("furnace_screen.json", classic_furnace(args.vanilla_ui)),
                       ("trade_2_screen.json", trading(args.vanilla_ui)),
                       ("trade_2_screen_pocket.json", pocket_trading(args.vanilla_ui))):
        target = args.pack_ui / name
        target.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8", newline="\n")
        print(f"{target}: {len(data) - 1} overrides")


if __name__ == "__main__":
    main()
