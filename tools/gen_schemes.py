#!/usr/bin/env python3
"""Compile Color Schemes into watchface code, settings and bitmaps."""

import argparse
import re
import sys
import tomllib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from xml.sax.saxutils import escape

from gen_backdrop import EDGES, LIGHTS, Backdrop, luminance, overlay, png, same_pixels

ROLES = {
    "clock": "hours minutes minutesAlwaysOn shadow",
    "battery": "low mid high unlit",
    "connection": "synced failed unknown disconnected",
    "seconds": "topRight middle bottomLeft disc text",
    "date": "text weekday today",
    "text": "value label",
    "fallback": "noData error unauthorized icon",
    "gauge": "low mid high track trackInner notch",
    "dial": "disc tick",
    "tile": "heart steps bodyBattery sun",
    "fx": "up down flat upFill downFill flatFill",
    "weather": "cold mild warm hot thermometer wind rain marker markerHalo",
}
PAIRS = {
    "clock.hours": ("Top", "Bottom"),
    "clock.minutes": ("Top", "Bottom"),
    "clock.shadow": ("Outer", "Inner"),
}


@dataclass
class Scheme:
    path: Path
    data: dict
    valid: dict[str, dict[int, float]]  # Entry and original index to luminance, even for partially valid pairs.

    @property
    def key(self):
        stem = self.path.stem
        return stem[0].upper() + stem[1:]

    def colors(self):
        for group, entries in ROLES.items():
            for entry in entries.split():
                name = group + entry[0].upper() + entry[1:]
                value = self.data[group][entry]
                suffixes = PAIRS.get(f"{group}.{entry}")
                if suffixes:
                    for suffix, color in zip(suffixes, value, strict=True):
                        yield name + suffix, color[1:]
                else:
                    yield name, value[1:]


def color_errors(data, valid):
    groups = {group: entries.split() for group, entries in ROLES.items()}
    groups["backdrop"] = [*LIGHTS, "shadow"]
    for key in data.keys() - groups.keys() - {"id", "name", "retired"}:
        yield f"{key}: unknown entry"
    for group, entries in groups.items():
        table = data.get(group, {})
        if not isinstance(table, dict):
            yield f"{group}: expected a table"
            continue
        for unknown in table.keys() - set(entries):
            yield f"{group}.{unknown}: unknown entry"
        for entry in entries:
            key = f"{group}.{entry}"
            if entry not in table:
                yield f"{key}: missing entry"
                continue
            value = table[entry]
            count = 1 + len(LIGHTS.get(entry, ())) if group == "backdrop" else len(PAIRS.get(key, ("",)))
            if count > 1 and (not isinstance(value, list) or len(value) != count):
                yield f"{key}: expected {count} colors"
            if count == 1 or not isinstance(value, list):
                value = [value]
            for i, color in enumerate(value):
                if not isinstance(color, str) or not re.fullmatch(r"#[0-9A-Fa-f]{6}", color):
                    label = key if count == 1 else f"{key}[{i}]"
                    yield f"{label}: expected #RRGGBB"
                elif len(value) == count:
                    valid.setdefault(key, {})[i] = luminance(bytes.fromhex(color[1:]))


QUIET = {'fallback.noData', 'fallback.icon', 'connection.unknown', 'fx.flat'}
AREAS = {
    'top': 'battery.low battery.mid battery.high',
    'clock': 'clock.hours clock.minutes connection.*',
    'bottom': 'date.*',
    'seconds.disc': 'seconds.text',
    'slots': 'text.* tile.* fallback.* gauge.low gauge.mid gauge.high fx.up fx.down fx.flat '
             'weather.cold weather.mild weather.warm weather.hot weather.thermometer weather.wind weather.rain',
}


def contrast_errors(scheme, size, bright):
    for key in ('seconds.disc', 'dial.disc'):
        if key in scheme.valid:
            bright[key] = scheme.valid[key][0]
    slots = [area for area in ('top', 'clock', 'left', 'right', 'dial.disc') if area in bright]
    for area, entries in AREAS.items():
        if area == 'slots' and slots:
            area = max(slots, key=bright.get)
        if area not in bright:
            continue
        background = bright[area]
        roles = entries.split()
        for key, colors in scheme.valid.items():
            if key not in roles and key.split('.')[0] + '.*' not in roles:
                continue
            limit = 1.7 if key in QUIET else 2.6
            for i, foreground in colors.items():
                ratio = (max(foreground, background) + .05) / (min(foreground, background) + .05)
                if ratio < limit:
                    label = f'{key}[{i}]' if key in PAIRS else key
                    yield (f'{scheme.path}: {label}: contrast {ratio:.3f}:1 against {area} '
                           f'at {size}px, requires {limit}:1')


def render(scheme, size):
    bright, image = {}, None
    if scheme.valid.get('text.label') and all(
            len(scheme.valid.get(f'backdrop.{key}', {})) == 1 + len(lights)
            for key, lights in {**LIGHTS, 'shadow': []}.items()):
        pixels, bright = Backdrop(size, scheme.data['backdrop'], scheme.data['text']['label']).render()
        image = png(size, pixels)
    return image, list(contrast_errors(scheme, size, bright))


def monkey_c(schemes):
    lines = ["// Generated by tools/gen_schemes.py. Edit tools/schemes/*.toml instead.",
             "import Toybox.Lang;", "", "module Colors {"]
    classic = schemes[0]
    for name, color in classic.colors():
        lines.append(f"    var {name} as Number = 0x{color};")
    lines.extend(["}", "", "(:extendedCode)", "module ColorSchemes {",
                  "    function apply(id as Number) as Void {", "        switch (id) {"])
    for scheme in schemes[1:]:
        lines.append(f'            case {scheme.data["id"]}: _apply{scheme.key}(); break;')
    lines.extend([f"            default: _apply{classic.key}(); break;", "        }", "    }", "",
                  "    function backdrop(id as Number) as Lang.ResourceId {", "        switch (id) {"])
    for scheme in schemes[1:]:
        lines.append(f'            case {scheme.data["id"]}: return Rez.Drawables.Bg{scheme.key};')
    lines.extend([f"            default: return Rez.Drawables.Bg{classic.key};", "        }", "    }"])
    for scheme in schemes:
        lines.extend(["", f"    function _apply{scheme.key}() as Void {{"])
        for name, color in scheme.colors():
            lines.append(f"        Colors.{name} = 0x{color};")
        lines.append("    }")
    return "\n".join(lines) + "\n}\n"


def settings(schemes):
    labels = "\n".join(
        f'        <string id="Scheme{s.key}" scope="settings">{escape(s.data["name"])}</string>'
        for s in schemes)
    choices = "\n".join(
        f'                <listEntry value="{s.data["id"]}">@Strings.Scheme{s.key}</listEntry>'
        for s in schemes)
    return f'''<resources>
    <strings>
        <string id="SettingSchemeTitle" scope="settings">Color Scheme</string>
{labels}
    </strings>
    <properties>
        <property id="scheme" type="number">0</property>
    </properties>
    <settings>
        <setting propertyKey="@Properties.scheme" title="@Strings.SettingSchemeTitle">
            <settingConfig type="list">
{choices}
            </settingConfig>
        </setting>
    </settings>
</resources>
'''


def outputs(root, schemes, images):
    yield root / "source/render/ColorSchemes.mc", monkey_c(schemes).encode()
    ids = [scheme.data["id"] for scheme in schemes]
    yield root / "test/ActiveSchemeIds.mc", f"""// Generated by tools/gen_schemes.py.
import Toybox.Lang;

function activeSchemeIds() as Array<Number> {{
    return {ids} as Array<Number>;
}}
""".encode()
    yield root / "resources-schemes/schemes.xml", settings(schemes).encode()
    yield root / "resources/drawables/aod_dim.png", overlay()
    for size in EDGES:
        folder = root / f"resources-round-{size}x{size}/drawables"
        lines = ['<drawables xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
                 'xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">']
        for scheme in schemes:
            filename = f"bg_{scheme.path.stem}.png"
            lines.append(f'    <bitmap id="Bg{scheme.key}" filename="{filename}" packingFormat="default" '
                         'automaticPalette="true" dithering="floyd_steinberg" compress="true" />')
            yield folder / filename, images[scheme.path, size]
        yield folder / "backdrop.xml", ("\n".join(lines) + "\n</drawables>\n").encode()


def load_schemes(folder):
    schemes, errors = [], []
    seen = {"id": {}, "name": {}}
    for path in sorted(folder.glob("*.toml")):
        try:
            data = tomllib.loads(path.read_text(encoding="utf-8"))
        except (ValueError, OSError) as exc:
            errors.append(f"{path}: TOML: {exc}")
            continue
        for key, used in seen.items():
            value = data.get(key)
            if key not in data:
                errors.append(f"{path}: {key}: missing entry")
            elif key == "id" and not (type(value) is int and 0 <= value <= 2147483647):
                errors.append(f"{path}: id: expected a nonnegative 32-bit signed integer")
            elif key == "name" and not (isinstance(value, str) and value.strip() and value.isprintable()):
                errors.append(f"{path}: name: expected nonempty display text")
            elif value in used:
                errors.append(f"{path}: {key}: duplicate {value!r} from {used[value]}")
            else:
                used[value] = path
        if data.get("retired") is True:
            if data.get("id") == 0:
                errors.append(f"{path}: retired: cannot retire id 0")
            continue
        if data.get("retired", False) is not False:
            errors.append(f"{path}: retired: expected true or false")
        if not re.fullmatch(r"[a-z][a-z0-9_]*", path.stem):
            errors.append(f"{path}: filename: expected a lowercase identifier")
        valid = {}
        errors.extend(f"{path}: {error}" for error in color_errors(data, valid))
        schemes.append(Scheme(path, data, valid))
    if 0 not in seen["id"]:
        errors.append(f"{folder}: id: missing 0 (Classic)")
    return schemes, errors


def main(root, check):
    schemes, errors = load_schemes(root / "tools/schemes")
    images = {}
    with ProcessPoolExecutor() as pool:
        jobs = {(s.path, size): pool.submit(render, s, size) for s in schemes for size in EDGES}
        for key, job in jobs.items():
            images[key], problems = job.result()
            errors.extend(problems)
    if errors:
        sys.exit("\n".join(errors))
    schemes.sort(key=lambda s: s.data['id'])
    expected = dict(outputs(root, schemes, images))
    existing = {p for size in EDGES
                for p in (root / f'resources-round-{size}x{size}/drawables').glob('bg_*.png')}
    obsolete = existing - expected.keys()
    if check:
        for path, content in expected.items():
            if not path.is_file():
                errors.append(f'{path}: missing')
                continue
            actual = path.read_bytes()
            if actual != content and not (path.suffix == '.png' and same_pixels(actual, content)):
                errors.append(f'{path}: stale')
        errors.extend(f'{path}: obsolete' for path in sorted(obsolete))
        if errors:
            sys.exit('\n'.join([*errors, 'Run make schemes to regenerate.']))
        return
    for path, content in expected.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
    for path in obsolete:
        path.unlink()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path, nargs='?', default=Path(__file__).resolve().parents[1])
    parser.add_argument('--check', action='store_true', help='report stale outputs without writing')
    args = parser.parse_args()
    main(args.root, args.check)
