"""Tests de daily_prices.py, sans réseau : python -I .github/daily_prices_test.py"""
import json
import pathlib
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import daily_prices as daily  # noqa: E402

NOW = 1798000000
PRIX = """-- Prix de l'addon Forever Auction (région {region}), générés par tool\\build_addon_data.cmd
-- le 2026-12-21T09:31:38.235279Z : ne pas modifier à la main.
-- Données : Blizzard Entertainment (relevés horaires de l'hôtel des ventes).
local addon = ForeverAuction
if not addon then return end
addon.data = {{
    format = 3,
    region = "{region}",
    regionId = {id},
    generatedAt = 1797845498,
    rules = {{ minChange = 0.1, maxDrop = 0.6, maxRise = 1.0, minQuantity = 10 }},
    houses = {{
        [111] = {{ faction = "Alliance", ruleset = "Normal", asOf = 1797843751, items = "p:dy:4:gq,a:1do:1" }},
        [114] = {{ faction = "Horde", ruleset = "Normal", asOf = 1797843749, items = "z:1p4:8:3wi,1:12w:2" }},
    }},
    defaults = {{
        Alliance = 111,
        Horde = 114,
    }},
    vendor = "4f:5,sc:p",
    gearTypes = {{ "CHEST", "CLOAK" }},
    gear = "p:k:2:7:2:1::b",
}}
"""


class DailyPrices(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.addons = pathlib.Path(folder.name) / "addons"
        self.server = pathlib.Path(folder.name) / "server"
        for name in ("ForeverAuction", "ForeverAuction_PrixEU", "ForeverAuction_PrixUS"):
            self.put(self.addons / name / f"{name}.toc", "## Interface: 16001\r\n## Version: 1.1.0\r\n## Author: é\r\n")
        self.put(self.addons / "CHANGELOG.md", "# Forever Auction\n\n## 1.1.0 (21 December 2026)\n\n- Old.\n")
        for region, id in (("eu", 3), ("us", 1)):
            folder, addon = daily.REGIONS[region]
            self.put(self.addons / addon / "Prix.lua", PRIX.format(region=region, id=id))
            self.edit_index(region, {
                "format": 1, "items": 3, "source": "Blizzard Entertainment", "region": region, "regionId": id,
                "generatedAt": NOW - 600, "defaults": {"Alliance": 111, "Horde": 114},
                "houses": {"111": {"faction": "Alliance", "ruleset": "Normal", "asOf": NOW - 1800},
                           "114": {"faction": "Horde", "ruleset": "Jeu de rôle JcJ", "asOf": NOW - 1800}}})
            for house, items in ((111, "p:dz:5:gq:1a,a:1dp:2::u,1:5:5"), (114, "z:1p5:9")):
                self.edit_house(region, house, items)
        self.before = self.snapshot()

    def put(self, path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode("utf-8"))

    def edit_index(self, region, index):
        self.put(self.server / daily.REGIONS[region][0] / "v1/live/index.json", json.dumps(index))

    def index(self, region):
        return json.loads((self.server / daily.REGIONS[region][0] / "v1/live/index.json").read_bytes())

    def edit_house(self, region, house, items, as_of=NOW - 1800):
        self.put(self.server / daily.REGIONS[region][0] / f"v1/live/{house}.json",
                 json.dumps({"format": 1, "house": house, "asOf": as_of, "items": items}))

    def snapshot(self):
        return {p: p.read_bytes() for p in self.addons.rglob("*") if p.is_file()}

    def run_daily(self, now=NOW):
        return daily.run(self.addons, str(self.server), "20261223", now=now)

    def refused(self, message, now=NOW):
        with self.assertRaisesRegex(daily.Refused, message):
            self.run_daily(now)
        # Rien d'écrit, même pour la région sans problème.
        self.assertEqual(self.before, self.snapshot())

    def test_fresh_prices_in_the_published_addon(self):
        version, lines = self.run_daily()
        self.assertEqual("1.1.0-prix.20261223", version)
        self.assertEqual(2, len(lines))
        for region, (_, addon) in daily.REGIONS.items():
            text = (self.addons / addon / "Prix.lua").read_text(encoding="utf-8")
            data = daily.load_lua(text)
            self.assertEqual(region, data.region)
            self.assertEqual(NOW - 600, data.generatedAt)
            self.assertEqual("p:dz:5:gq:1a,a:1dp:2::u,1:5:5", data.houses[111]["items"])
            self.assertEqual("Jeu de rôle JcJ", data.houses[114].ruleset)
            self.assertEqual(NOW - 1800, data.houses[114].asOf)
            self.assertEqual(114, data.defaults.Horde)
            # Le reste vient de la version publiée.
            self.assertEqual("4f:5,sc:p", data.vendor)
            self.assertEqual("p:k:2:7:2:1::b", data.gear)
            self.assertEqual("CLOAK", data.gearTypes[2])

    def test_versions_and_changelog(self):
        self.run_daily()
        for name in ("ForeverAuction", "ForeverAuction_PrixEU", "ForeverAuction_PrixUS"):
            self.assertEqual("## Interface: 16001\r\n## Version: 1.1.0-prix.20261223\r\n## Author: é\r\n".encode(),
                             (self.addons / name / f"{name}.toc").read_bytes())
        log = (self.addons / "CHANGELOG.md").read_text(encoding="utf-8")
        self.assertTrue(log.startswith("# Forever Auction\n\n## 1.1.0-prix.20261223\n\nDaily price update: "
                                       "auction house prices of 23 December 2026"))
        self.assertIn("\n\n## 1.1.0 (21 December 2026)\n\n- Old.\n", log)

    def test_lua_injection_is_refused(self):
        for items in ('p:dz:5" }, x = os.exit() --', "p:dz", "p:dz:5,", "", "P:1:1", "p:dz:5\n"):
            with self.subTest(items):
                self.edit_house("us", 111, items)
                self.refused("prix illisibles")

    def test_unexpected_names_are_refused(self):
        for field, value in (("ruleset", 'Normal" }'), ("ruleset", "a\\"), ("faction", "Pirate")):
            with self.subTest(value):
                index = self.index("us")
                index["houses"]["114"][field] = value
                self.edit_index("us", index)
                self.refused(field)

    def test_old_prices_are_refused(self):
        self.refused("vieux de", now=NOW + 7 * 3600)

    def test_missing_default_house_is_refused(self):
        index = self.index("eu")
        del index["defaults"]["Horde"]
        self.edit_index("eu", index)
        self.refused("Horde")

    def test_half_of_the_prices_gone_is_refused(self):
        big = PRIX.format(region="us", id=1).replace("p:dy:4:gq,", "p:dy:4:gq," + "1:1:1," * 20)
        self.put(self.addons / "ForeverAuction_PrixUS/Prix.lua", big)
        self.before = self.snapshot()
        self.refused("prix au lieu de")

    def test_another_format_is_refused(self):
        self.edit_index("eu", {**self.index("eu"), "items": 4})
        self.refused("format 4")

    def test_missing_file_is_refused(self):
        (self.server / "us/v1/live/114.json").unlink()
        self.refused("inattendu")


if __name__ == "__main__":
    unittest.main()
