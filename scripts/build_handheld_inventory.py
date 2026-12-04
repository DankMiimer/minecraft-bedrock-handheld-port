#!/usr/bin/env python3
"""Build Pocket inventory and Classic inventory and crafting geometry overrides.

No textures, collection bindings, actions, grid counts or animation timings are
copied. Pixel lengths double; percentages keep the layout responsive at 720x480.
Shared crafting controls keep stock geometry unless a screen sets its own values.
The resulting files are shipped, so the device does not need this build tool.
"""
import argparse
import json
from pathlib import Path
import re


CLASSIC_SLOT_LAYOUT = {
    "$hh_classic_slot_size": [36, 36],
    "$cell_image_size": [36, 36],
    "$item_renderer_panel_size": [36, 36],
    "$item_renderer_size": [32, 32],
    "$durability_bar_size": [24, 2],
    "$durability_bar_offset": [0, 10],
    "$hh_classic_text_scale": 2,
    "$hh_classic_hotbar_size": [324, 36],
    "$hh_classic_hotbar_offset": [0, -10],
    "$hh_classic_inventory_panel_size": [176, 166],
    "$hh_classic_inventory_grid_size": [324, 108],
    "$hh_classic_inventory_grid_offset": [0, -52],
}


def read_jsonc(path):
    text = path.read_text(encoding="utf-8-sig")
    text = re.sub(r'"(?:\\.|[^"\\])*"|/\*[\s\S]*?\*/|//[^\n]*',
                  lambda m: m[0] if m[0].startswith('"') else '', text)
    return json.loads(re.sub(r',\s*([}\]])', r'\1', text))


def double_pixels(value):
    if isinstance(value, list):
        return [double_pixels(v) for v in value]
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return value * 2
    if isinstance(value, str):
        return re.sub(r'(-?\d+(?:\.\d+)?)px',
                      lambda m: f'{float(m[1]) * 2:g}px', value)
    return value


def geometry_property(key):
    if key in {"size", "min_size", "max_size", "offset", "clip_offset"}:
        return True
    # Variables used for actual layout dimensions, not atlas/UV dimensions.
    bare = key.partition('|')[0]
    return key.startswith('$') and (bare.endswith(('_size', '_offset')) or bare in {
        '$top_tab_anim_start', '$top_tab_anim_end', '$offset'})


def scoped_override(path, key, stock, scaled, screen_variables):
    property_name = key.partition('|')[0].lstrip('$')
    variable = '$hh_' + path.replace('/', '_') + '_' + property_name
    screen_variables[variable] = scaled
    return {variable + '|default': stock, key: variable}


def overrides(doc, selected=None, screen_variables=None):
    result = {"namespace": doc["namespace"]}

    def visit(path, control):
        edit = {}
        for key, value in control.items():
            if geometry_property(key):
                scaled = double_pixels(value)
                if scaled != value:
                    edit[key] = scaled
        if control.get('type') == 'label':
            edit['font_scale_factor'] = 2
        if edit:
            if screen_variables is not None:
                scoped = {}
                for key, scaled in edit.items():
                    scoped.update(scoped_override(path, key, control.get(key, 1),
                                                  scaled, screen_variables))
                edit = scoped
            result[path] = edit
        for child in control.get('controls', []):
            for name, body in child.items():
                if isinstance(body, dict):
                    visit(path + '/' + name.split('@')[0], body)

    for name, body in doc.items():
        name = name.split('@')[0]
        if isinstance(body, dict) and (selected is None or name in selected):
            visit(name, body)
    return result


def classic_inventory(crafting, shared, pocket_variables):
    classic = dict(CLASSIC_SLOT_LAYOUT)
    # Reuse Pocket's aliases for shared labels and recipe controls. Keep the
    # left pane's existing margins so six 36-unit recipe cells still fit.
    for control in ('grid_item_for_recipe_book', 'scroll_grid_panel', 'crafting_label',
                    'icon_image', 'creative_label', 'filter_toggle'):
        for key in shared[control]:
            if key.startswith('$hh_') and key.endswith('|default'):
                variable = key.removesuffix('|default')
                classic[variable] = pocket_variables[variable]

    stack = 'recipe_inventory_screen_content/content_stack_panel'
    tabs = 'tab_navigation_panel_layout'
    search = 'tab_content/tab_content_search_bar_panel'
    # A fixed strip also leaves space for the toolbar when the recipe book is
    # the only pane in Creative.
    tab_strip_width = 216
    for path, stock, scaled in (
        (stack, [326, 166], [604, 332]),
        (stack + '/center_fold', [4, 166], [8, 332]),
        (stack + '/survival_padding', [75, '100%'], [126, '100%']),
        (stack + '/player_inventory', [176, 166], [352, 332]),
        ('recipe_book/tab_navigation_panel', [146, 23], [tab_strip_width, 36]),
        ('recipe_book/gamepad_helper_bumpers', [146, 16], [tab_strip_width, 16]),
        (tabs, ['100%', 27], ['100%', 40]),
        ('empty_tab_panel', [24, 25], [38, 36]),
        (search + '/creative_label_and_filter_toggle_holder', ['100% + 1px', 10], ['100% + 1px', 34]),
        (search + '/search_and_filter_panel', ['100% + 1px', 16], ['100% + 1px', 36]),
    ):
        shared.setdefault(path, {}).update(scoped_override(path, 'size', stock, scaled, classic))

    for name in ('construction_tab_panel', 'equipment_tab_panel', 'items_tab_panel',
                 'nature_tab_panel', 'search_tab_holder'):
        path = tabs + '/navigation_tabs/content/' + name
        shared[path] = scoped_override(path, 'size', [25, '100%'], [40, '100%'], classic)

    edit_box = search + '/search_and_filter_panel/text_edit_control'
    for key in ('text_edit_box_label_size', 'text_edit_box_label_offset', 'magnifying_glass_size',
                'text_clear_button_size', 'text_clear_button_offset'):
        variable = shared[edit_box]['$' + key]
        classic[variable] = pocket_variables[variable]
    shared[edit_box].update(scoped_override(edit_box, '$font_size', 'normal', 'large', classic))

    player = dict(classic)
    player_geometry = {
        'player_armor_panel', 'armor_overlay', 'offhand_overlay', 'crafting_panel_2x2',
        'crafting_grid_2x2', 'crafting_grid_2x2_with_label', 'crafting_arrow', 'output_grid_2x2',
    }
    shared.update(overrides(crafting, player_geometry, player))
    shared['inventory_screen'] = player

    table = dict(classic)
    table_geometry = {
        'crafting_panel_top_half', 'work_bench_panel_3x3', 'inventory_label',
        'crafting_arrow_large', 'crafting_grid_3x3_with_label', 'crafting_grid_3x3',
        'output_grid_3x3',
    }
    shared.update(overrides(crafting, table_geometry, table))
    output = 'output_grid_3x3/work_bench_output'
    shared[output].update(scoped_override(output, '$item_renderer_panel_size',
                                          [18, 18], [52, 52], table))
    shared['crafting_screen'] = table


def build(vanilla, output):
    pocket = read_jsonc(vanilla / 'inventory_screen_pocket.json')
    crafting = read_jsonc(vanilla / 'inventory_screen.json')
    definitions = {k.split('@')[0]: (k,v) for k,v in crafting.items() if isinstance(v,dict)}
    # Follow the shared crafting prototypes actually referenced by Pocket UI.
    refs = set(re.findall(r'crafting\.([\w]+)', json.dumps(pocket)))
    pending = list(refs)
    while pending:
        name = pending.pop()
        if name not in definitions:
            raise ValueError(f'Missing crafting prototype: {name}')
        for dependency in re.findall(r'crafting\.([\w]+)', json.dumps(definitions[name])):
            if dependency not in refs:
                refs.add(dependency)
                pending.append(dependency)

    result = overrides(pocket)
    pocket_variables = {}
    shared = overrides(crafting, refs, pocket_variables)
    classic_inventory(crafting, shared, pocket_variables)
    result['inventory_screen_pocket_base'] = pocket_variables
    # Close-button and native paper-doll bounds are inherited from other files.
    result['right_tab_navigation_panel_pocket/content/close/close_button'] = {'size': [30,30]}
    # Restore the 1.16 proportional category spacing, retaining 1.21 factories.
    for name in ['search_tab_panel','construction_tab_panel','equipment_tab_panel','items_tab_panel','nature_tab_panel']:
        result['left_tab_navigation_panel_pocket/content/' + name] = {'size': ['100%', '16%']}
    result['left_tab_navigation_panel_pocket/content/inventory_tab'] = {'size': ['100%', '16%']}
    output.mkdir(parents=True, exist_ok=True)
    for name, data in [('inventory_screen_pocket.json',result),('inventory_screen.json',shared)]:
        # newline='' keeps LF on a Windows build host; the device wants LF.
        with open(output/name,'w',encoding='utf-8',newline='') as stream:
            stream.write(json.dumps(data,indent=2)+'\n')
        print(f'{name}: {len(data)-1} geometry overrides')


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--vanilla',type=Path,required=True,help='Exact 1.21.51 vanilla/ui directory')
    p.add_argument('--output',type=Path,required=True)
    args=p.parse_args()
    build(args.vanilla,args.output)
