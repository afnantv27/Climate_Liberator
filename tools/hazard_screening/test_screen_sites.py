"""End-to-end test of screen_sites.py against a small synthetic hazard store.

The store mimics the layout of the OS-Climate bucket (same array paths and
attributes) so the full physrisk request path runs offline:

    python -m unittest test_screen_sites.py
"""

import csv
import json
import tempfile
import unittest
from pathlib import Path

import numpy as np
import zarr

import screen_sites

RETURN_PERIODS = [2, 5, 10, 25, 50, 100, 250, 500, 1000]
THRESHOLDS = [25, 30, 35, 40]
# A 0.5° grid over part of South India: lon 76–81 E, lat 10–14 N.
TRANSFORM = [0.5, 0.0, 76.0, 0.0, -0.5, 14.0, 0.0, 0.0, 1.0]
SHAPE = (8, 10)  # rows (lat), columns (lon)
RIVER_GCMS = ["00000NorESM1-M", "0000GFDL-ESM2M", "0000HadGEM2-ES", "00IPSL-CM5A-LR", "MIROC-ESM-CHEM"]


def write_array(group, path, index_values, value_at_index):
    data = np.stack([np.full(SHAPE, value_at_index(index), dtype="f4") for index in index_values])
    array = group.create_dataset(path, data=data, overwrite=True)
    array.attrs.update({"transform_mat3x3": TRANSFORM, "crs": "epsg:4326", "index_values": index_values})


def build_store(root: Path):
    group = zarr.open_group(zarr.DirectoryStore(str(root)), mode="w")
    # Riverine depth = RP/100 m historically; each GCM adds 0.1 m × its position (median → +0.2 m).
    write_array(group, "inundation/wri/v2/inunriver_historical_000000000WATCH_1980", RETURN_PERIODS, lambda rp: rp / 100)
    for scenario in ("rcp4p5", "rcp8p5"):
        for position, gcm in enumerate(RIVER_GCMS):
            write_array(group, f"inundation/wri/v2/inunriver_{scenario}_{gcm}_2050", RETURN_PERIODS,
                        lambda rp, p=position: rp / 100 + 0.1 * p)
    write_array(group, "inundation/wri/v2/inuncoast_historical_nosub_hist_0", RETURN_PERIODS, lambda rp: 0.0)
    for scenario in ("rcp4p5", "rcp8p5"):
        write_array(group, f"inundation/wri/v2/inuncoast_{scenario}_nosub_2050_0_perc_50", RETURN_PERIODS, lambda rp: 0.05)
    # Heat: days above threshold = 200 − 5 × threshold; +20 days under ssp585.
    for indicator in ("days_tasmax_above", "days_wbgt_max_above"):
        for scenario, year, extra in (("historical", 2005, 0), ("ssp245", 2050, 10), ("ssp585", 2050, 20)):
            write_array(group, f"chronic_heat/osc/v3/{indicator}_multi_model_0_{scenario}_{year}", THRESHOLDS,
                        lambda t, e=extra: 200 - 5 * t + e)


class ScreenSitesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = Path(tempfile.mkdtemp())
        build_store(cls.folder / "hazard.zarr")
        sites_csv = cls.folder / "sites.csv"
        with sites_csv.open("w", newline="") as handle:
            writer = csv.writer(handle)
            writer.writerow(["site_id", "client", "site", "latitude", "longitude"])
            writer.writerow(["s1", "Example Precision Moulders", "Injection moulding shop", "13.098", "80.162"])
            writer.writerow(["s2", "Example Polymer Recyclers", "Re-pelletising line", "12.7409", "77.8253"])
            writer.writerow(["s3", "Example Tooling & Moulds", "Tool room", "", ""])
        cls.pack_path = cls.folder / "pack.json"
        cls.exit_code = screen_sites.main([str(sites_csv), "-o", str(cls.pack_path),
                                           "--zarr-store", str(cls.folder / "hazard.zarr")])
        cls.pack = json.loads(cls.pack_path.read_text())

    def reading(self, site_id, indicator_id, scenario):
        site = next(site for site in self.pack["sites"] if site["siteID"] == site_id)
        return next(r for r in site["readings"] if r["indicatorID"] == indicator_id and r["scenario"] == scenario)

    def test_pack_header(self):
        self.assertEqual(self.exit_code, 0)
        self.assertEqual(self.pack["schemaVersion"], 1)
        self.assertEqual(self.pack["provider"]["id"], "physrisk")
        self.assertEqual(len(self.pack["indicators"]), 4)

    def test_site_without_coordinates_is_skipped_with_warning(self):
        self.assertEqual([site["siteID"] for site in self.pack["sites"]], ["s1", "s2"])
        self.assertTrue(any("Tool room" in warning for warning in self.pack["warnings"]))

    def test_flood_reads_one_in_hundred_year_depth(self):
        historical = self.reading("s1", "flood.riverine.depth_rp100", "historical")
        self.assertAlmostEqual(historical["value"], 1.0, places=4)
        self.assertEqual(historical["indexUsed"], 100)

    def test_future_flood_is_median_of_models(self):
        future = self.reading("s1", "flood.riverine.depth_rp100", "rcp8p5")
        self.assertAlmostEqual(future["value"], 1.2, places=4)
        self.assertEqual(future["modelCount"], 5)

    def test_heat_reads_requested_threshold(self):
        self.assertAlmostEqual(self.reading("s2", "heat.days_tasmax_above_35c", "historical")["value"], 25, places=3)
        self.assertAlmostEqual(self.reading("s2", "heat.days_tasmax_above_35c", "ssp585")["value"], 45, places=3)
        self.assertEqual(self.reading("s2", "heat.days_wbgt_max_above_30c", "ssp245")["indexUsed"], 30)

    def test_pick_uses_nearest_index_and_ignores_missing(self):
        self.assertEqual(screen_sites.pick([1.0, 2.0, float("nan")], [50, 100, 250], 240), (2.0, 100.0))
        self.assertEqual(screen_sites.pick([], [], 100), (None, None))


if __name__ == "__main__":
    unittest.main()
