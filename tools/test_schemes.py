import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zlib
from pathlib import Path

TOOLS = Path(__file__).resolve().parent


class SchemeGeneration(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.schemes = self.root / 'tools/schemes'
        self.schemes.mkdir(parents=True)
        self.classic = self.schemes / 'classic.toml'
        shutil.copy(TOOLS / 'fixtures/classic.toml', self.classic)

    def generate(self):
        return subprocess.run([sys.executable, "-B", TOOLS / 'gen_schemes.py', self.root],
                              capture_output=True, text=True)

    def assert_rejected(self, *messages):
        def snapshot():
            return {p: p.read_bytes() for p in self.root.rglob('*') if p.is_file()}

        before = snapshot()
        result = self.generate()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(snapshot(), before)
        for message in messages:
            self.assertIn(message, result.stderr)
        return result.stderr

    def test_reports_all_invalid_roles_and_backdrop_entries_before_writing(self):
        bad = self.classic.read_text().replace('minutesAlwaysOn', 'unknown').replace(
            '"#FFFFFF", "#969EA8"', '"#FFFFFF"').replace('"#EB8418"', '"EB8418"').replace(
            '"#133B53"', '"#133B5Z"').replace('"#00040B"', '["#00040B"]')
        self.classic.write_text(bad + '\n[other]\n')
        self.assert_rejected('classic.toml: clock.minutesAlwaysOn: missing',
                             'classic.toml: clock.unknown: unknown',
                             'classic.toml: clock.hours: expected 2',
                             'classic.toml: battery.low: expected #RRGGBB',
                             'classic.toml: backdrop.left[1]: expected #RRGGBB',
                             'classic.toml: backdrop.shadow: expected #RRGGBB',
                             'classic.toml: other: unknown')

    def test_reports_contrast_on_both_sizes_alongside_structural_errors(self):
        bad = self.classic.read_text().replace('"#FFFFFF", "#969EA8"', '"bad", "#202020"').replace(
            '#5A6577', '#202020').replace('#040B13', '#FFFFFF').replace(
            '#070B12', '#E0E0E0').replace('markerHalo', 'typo')
        self.classic.write_text(bad)
        self.assert_rejected('classic.toml: weather.markerHalo: missing',
                             'classic.toml: clock.hours[0]: expected #RRGGBB',
                             'classic.toml: clock.hours[1]: contrast',
                             'classic.toml: connection.unknown: contrast',
                             'classic.toml: seconds.text: contrast',
                             'classic.toml: text.value: contrast',
                             '454', '466', 'dial.disc', 'seconds.disc', '2.6:1', '1.7:1')

    def test_bright_end_of_classic_panels_allows_quiet_icons_but_not_quiet_auth(self):
        self.classic.write_text(self.classic.read_text().replace('#E05252', '#5A6577'))
        errors = self.assert_rejected('classic.toml: fallback.unauthorized: contrast', 'against top')
        ratio = errors.split('contrast ')[1].split(':')[0]
        self.assertAlmostEqual(float(ratio), 1.73, places=2)
        self.assertNotIn('fallback.icon:', errors)

    def test_reports_duplicate_ids_and_names_across_files(self):
        (self.schemes / 'second.toml').write_text('id = 0\nname = "Classic"\n')
        (self.schemes / 'broken.toml').write_text('id = [')
        self.assert_rejected('second.toml: id: duplicate', 'second.toml: name: duplicate',
                             'broken.toml: TOML:')

    def test_requires_an_active_id_zero(self):
        self.classic.unlink()
        self.assert_rejected('schemes: id: missing 0')
        self.classic.write_text('id = 0\nname = "Classic"\nretired = true\n')
        self.assert_rejected('classic.toml: retired: cannot retire id 0')

    def test_add_and_retire_a_scheme_without_reusing_its_number(self):
        extra = self.schemes / 'extra.toml'
        extra.write_text(self.classic.read_text().replace('id = 0', 'id = 7').replace('Classic', 'Extra'))
        settings = self.root / 'resources-schemes/schemes.xml'
        lookup = self.root / 'source/render/ColorSchemes.mc'
        ids = self.root / 'test/ActiveSchemeIds.mc'
        result = self.generate()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('Extra', settings.read_text())
        self.assertIn('return [0, 7] as Array<Number>', ids.read_text())
        self.assertEqual(lookup.read_text().count('case 7:'), 2)
        self.assertEqual(len(list(self.root.rglob('bg_extra.png'))), 2)

        extra.write_text(extra.read_text().replace('id = 7', 'id = 7\nretired = true'))
        result = self.generate()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(list(self.root.rglob('bg_extra.png')))
        for path in [settings, lookup, *self.root.rglob('backdrop.xml')]:
            self.assertNotIn('Extra', path.read_text())
        self.assertNotIn('case 7:', lookup.read_text())
        self.assertIn('return [0] as Array<Number>', ids.read_text())
        self.assertIn('default: _applyClassic()', lookup.read_text())
        self.assertIn('default: return Rez.Drawables.BgClassic', lookup.read_text())

        extra.write_text('id = 7\nname = "Extra"\nretired = true\nunused = 1\n')
        (self.schemes / 'reuse.toml').write_text('id = 7\nname = "Reuse"\nretired = true\n')
        errors = self.assert_rejected('reuse.toml: id: duplicate')
        self.assertNotIn('extra.toml:', errors)

    def test_check_is_read_only_and_compares_pixels_after_an_edit(self):
        shutil.copy(TOOLS.parent / 'Makefile', self.root)
        for script in ('gen_backdrop.py', 'gen_schemes.py'):
            shutil.copy(TOOLS / script, self.root / 'tools')

        def check(success, *messages):
            def snapshot():
                return {p: p.stat().st_mtime_ns for p in self.root.rglob('*')}

            before = snapshot()
            result = subprocess.run(['make', 'check-schemes'], cwd=self.root, capture_output=True, text=True)
            self.assertEqual(result.returncode == 0, success, result.stderr)
            self.assertEqual(snapshot(), before)
            for message in messages:
                self.assertIn(message, result.stderr)

        subprocess.run(['make', 'schemes'], cwd=self.root, check=True)
        self.classic.write_text(self.classic.read_text().replace('#FFA618', '#FFA619'))
        (self.root / 'resources-schemes/schemes.xml').unlink()
        folder = self.root / 'resources-round-454x454/drawables'
        (folder / 'bg_old.png').write_bytes(b'old')
        (folder / 'bg_classic.png').write_bytes(b'broken')
        check(False, 'ColorSchemes.mc', 'schemes.xml', 'bg_old.png', 'bg_classic.png')
        subprocess.run(['make', 'schemes'], cwd=self.root, check=True)
        check(True)

        # Encode the solid black 4x4 overlay (alpha 128) with Sub, Up, Average and Paeth.
        overlay = self.root / 'resources/drawables/aod_dim.png'
        original = overlay.read_bytes()
        rows = bytearray(4 * 17)
        rows[::17] = bytes([1, 2, 3, 4])
        rows[4] = 128
        rows[2 * 17 + 4] = 64

        def idat(data):
            chunk = b'IDAT' + data
            return struct.pack('>I', len(data)) + chunk + struct.pack('>I', zlib.crc32(chunk))

        for delta in (1, 2):
            rows[-1] = delta
            data = zlib.compress(rows, level=1)
            overlay.write_bytes(original[:33] + idat(data[:5]) + idat(data[5:]) + original[-12:])
            if delta == 1:
                check(True)
            else:
                check(False, 'aod_dim.png')

    def test_classic_is_the_default_and_has_both_backdrops(self):
        result = self.generate()
        self.assertEqual(result.returncode, 0, result.stderr)
        settings = ET.parse(self.root / 'resources-schemes/schemes.xml')
        self.assertEqual(settings.findtext('.//property[@id="scheme"]'), '0')
        label = settings.findtext('.//listEntry[@value="0"]').removeprefix('@Strings.')
        self.assertEqual(settings.findtext(f'.//string[@id="{label}"][@scope="settings"]'), 'Classic')
        for size in (454, 466):
            folder = self.root / f'resources-round-{size}x{size}/drawables'
            bitmap = ET.parse(folder / 'backdrop.xml').find('bitmap')
            png = (folder / bitmap.get('filename')).read_bytes()
            rows = zlib.decompress(png[41:-16])  # Generator writes one unfiltered RGB stream.
            cx = size // 2
            top, dial = cx - 2, size - 131
            # The highlighted lip starts immediately below the clock.
            stride = 3 * size + 1
            at = top * stride + 1 + 3 * cx + 1
            self.assertGreaterEqual(rows[at] - rows[at - stride], 45)
            self.assertLess(rows[at] - rows[at - stride], 65)
            for y in (top, (top + dial) // 2, dial):
                start = y * stride + 1
                blue = rows[start + 2:start + 3 * size:3]
                fade = blue[cx - 26:cx + 26]
                self.assertEqual(fade[14:38], bytes([min(fade)]) * 24)
                self.assertGreater(min(fade[0], fade[-1]), min(fade))
                self.assertLessEqual(max(abs(a - b) for a, b in zip(fade, fade[1:])), 3)
                self.assertLessEqual(abs(fade[0] - fade[-1]), 10)
