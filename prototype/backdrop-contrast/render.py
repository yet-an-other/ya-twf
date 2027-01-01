"""Throwaway sources for the backdrop study. Run from the repo root, e.g.
python -B prototype/backdrop-contrast/render.py classic 454 B B > /tmp/study.png
The two letters select the center fade and the edge lighting, respectively.
"""
import math
from pathlib import Path
import sys
import tomllib

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools'))
from gen_backdrop import Backdrop, _cast, _mix, png

# Dark center width, then smoothstep distance on each side, in watch pixels.
FADE = {'A': (4, 28), 'B': (24, 40), 'C': (56, 48)}
# Light strength, falloff distance, strength of the opposing shadow.
EDGE = {'A': (.22, 14, .52), 'B': (.47, 7, .78), 'C': (.82, 4, .94)}


class Study(Backdrop):
    def __init__(self, size, scheme, fade, edge):
        super().__init__(size, scheme['backdrop'], scheme['text']['label'])
        self.core, self.shoulder = FADE[fade]
        self.lift, self.falloff, self.depth = EDGE[edge]
        self.rim = _mix(self.surfaces['caps'][2][-1], bytes.fromhex(scheme['text']['label'][1:]), .25)
        self.floor = _mix(self.surfaces['left'][0], self.shadow, .55)

    def _shade(self, x, y, panel=None):
        u = min(x, self.size - x)
        panel = panel or self._panel(x, y, u)
        e = self.edges
        # Signed distances normal to the cuts, positive on the lit side.
        top = min(e.top - y, (u - 16 - y) / math.sqrt(2))
        mid = max(y - e.middle_inner, min(y - e.middle_outer,
                  (3 * (y - e.middle_outer) - 4 * (u - 132 - self.shift)) / 5))
        bottom = min(y - e.bottom, (9 * (y - e.bottom) + 8 * (u - 125 - self.shift)) / math.sqrt(145))
        if panel in ('left', 'right'):
            d = abs(x - self.cx)
            rgb = self._light(self.surfaces[panel], x, y)
            # Mirror some of the extra light on the right so both shoulders start together.
            if panel == 'left' and d < 96:
                rgb = _mix(rgb, self._light(self.surfaces['right'], self.cx + d, y), (1 - d / 96) ** 2)
            t = min(1, max(0, (d - self.core / 2) / self.shoulder))
            rgb = _mix(self.floor, rgb, t * t * (3 - 2 * t))
            rgb = _mix(rgb, self.shadow, _cast(self._bottom, u, y + 7, 28, -1))
            light, dark = mid, -bottom
        else:
            rgb = self._base_shade(x, y, u, panel)
            if panel == 'clock':
                light, dark = math.inf, min(-top, -mid)
            else:
                light, dark = (top if panel == 'top' else bottom), math.inf

        # The clock cut needs the full highlight, the brighter caps need less.
        strength = self.lift if panel in ('left', 'right') else self.lift * .65
        rgb = _mix(rgb, self.rim, strength * math.exp(-light / self.falloff))
        return _mix(rgb, (0, 0, 0), self.depth * math.exp(-dark / 5))


if __name__ == '__main__':
    name, size, fade, edge = sys.argv[1:]
    scheme = tomllib.loads(Path(f'tools/schemes/{name}.toml').read_text())
    data, _ = Study(int(size), scheme, fade, edge).render()
    sys.stdout.buffer.write(png(int(size), data))
