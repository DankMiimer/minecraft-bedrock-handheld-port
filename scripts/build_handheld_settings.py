#!/usr/bin/env python3
"""Double the settings-section glyph sizes for the Handheld UI pack.

Each settings section button sets its own `$glyph_size` (11x12 up to 20x14 in
1.21.51.01), so one template override cannot scale them. This reads the exact
installed build's `vanilla/ui/settings_sections/*_section.json` and writes one
override per button with the size doubled - integer factors only, so the icon
art stays sharp. Textures, bindings, toggle groups and focus are untouched.

The generated files are shipped, so the device never needs this tool:

    python3 scripts/build_handheld_settings.py <vanilla/ui> <pack/ui>
"""
import argparse
import json
from pathlib import Path
import re

SECTIONS = ("general_section", "controls_section", "world_section", "realms_world_section")

# Section-level layout variables that must double with the 2x option controls.
# Audio places each slider in a fixed 16-unit row with 36-unit gaps the label
# overflows into; leaving these at stock makes every slider touch the next label.
DOUBLED_VARIABLES = {
    ("general_section", "sound_section"): ("$spatialPatternsPadding", "$audioSlidersSize"),
}


def double(value):
    if isinstance(value, list):
        return [double(v) for v in value]
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return value * 2
    if isinstance(value, str):
        return re.sub(r'(-?\d+(?:\.\d+)?)px', lambda m: f'{float(m[1]) * 2:g}px', value)
    return value


def read_jsonc(path):
    text = path.read_text(encoding="utf-8-sig")
    text = re.sub(r'"(?:\\.|[^"\\])*"|/\*[\s\S]*?\*/|//[^\n]*',
                  lambda m: m[0] if m[0].startswith('"') else '', text)
    return json.loads(re.sub(r',\s*([}\]])', r'\1', text))


def glyph_overrides(doc):
    result = {"namespace": doc["namespace"]}
    for key, body in doc.items():
        if not isinstance(body, dict):
            continue
        size = body.get("$glyph_size")
        name = key.split("@")[0]
        if (isinstance(size, list) and len(size) == 2
                and all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in size)):
            result[name] = {"$glyph_size": [v * 2 for v in size]}
        for variable in DOUBLED_VARIABLES.get((doc["namespace"], name), ()):
            if variable not in body:
                raise SystemExit(f"{doc['namespace']}.{name} has no {variable}; re-check this build")
            result.setdefault(name, {})[variable] = double(body[variable])
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("vanilla_ui", type=Path)
    parser.add_argument("pack_ui", type=Path)
    args = parser.parse_args()
    for name in SECTIONS:
        source = args.vanilla_ui / "settings_sections" / f"{name}.json"
        overrides = glyph_overrides(read_jsonc(source))
        target = args.pack_ui / "settings_sections" / f"{name}.json"
        if len(overrides) == 1:
            if target.exists():
                target.unlink()
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(overrides, indent=2) + "\n", encoding="utf-8", newline="\n")
        print(f"{target}: {len(overrides) - 1} control overrides")


if __name__ == "__main__":
    main()
