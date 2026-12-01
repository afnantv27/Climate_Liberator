#!/usr/bin/env python3
"""Screen company sites for flood and heat hazards with OS-Climate physrisk.

Reads a sites CSV exported by Climate Liberator, samples the hazard indicators
listed in a screening config, and writes a hazard screening pack (JSON, schema 1)
that the app imports. The app never talks to physrisk directly, so the model or
the data behind it can change without touching Swift code.

    python screen_sites.py sites.csv -o pack.json
    python screen_sites.py sites.csv -o pack.json --config my_config.json
    python screen_sites.py sites.csv -o pack.json --zarr-store /path/to/hazard.zarr

Without --zarr-store, physrisk reads the public OS-Climate hazard bucket on S3
(anonymous access, internet required).
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import statistics
import sys
from datetime import datetime, timezone
from importlib import metadata
from pathlib import Path
from typing import Any

PACK_SCHEMA_VERSION = 1
HERE = Path(__file__).resolve().parent
DEFAULT_CONFIG = HERE / "screening_config.json"


# MARK: - Inputs

def load_sites(path: Path, warnings: list[str]) -> list[dict[str, Any]]:
    """Sites with valid coordinates. Columns: site_id, client, site, latitude, longitude."""
    sites = []
    with path.open(newline="", encoding="utf-8-sig") as handle:
        for row_number, row in enumerate(csv.DictReader(handle), start=2):
            site_id = (row.get("site_id") or "").strip()
            label = (row.get("site") or site_id or f"row {row_number}").strip()
            try:
                lat, lon = float(row["latitude"]), float(row["longitude"])
            except (KeyError, TypeError, ValueError):
                warnings.append(f"Skipped {label}: no valid coordinates.")
                continue
            if not site_id or not (-90 <= lat <= 90 and -180 <= lon <= 180):
                warnings.append(f"Skipped {label}: missing ID or coordinates out of range.")
                continue
            sites.append({"siteID": site_id, "client": (row.get("client") or "").strip(),
                          "site": label, "latitude": lat, "longitude": lon})
    return sites


def load_config(path: Path) -> dict[str, Any]:
    config = json.loads(path.read_text(encoding="utf-8"))
    if config.get("configVersion") != 1:
        raise ValueError(f"Unsupported config version in {path}")
    return config


# MARK: - physrisk access (the only part that knows about physrisk)

def make_requester(zarr_store: Path | None):
    from physrisk.container import Container

    container = Container()
    if zarr_store is not None:
        import zarr
        from dependency_injector import providers

        container.override_providers(zarr_store=providers.Object(zarr.DirectoryStore(str(zarr_store))))
    return container.requester()


def sample(requester, indicator: dict, run: dict, path: str, sites: list[dict]) -> list[tuple[list, list]]:
    """(intensities, index values) for each site, from one hazard data set."""
    request = {"items": [{
        "request_item_id": indicator["id"],
        "hazard_type": indicator["hazardType"],
        "indicator_id": indicator["indicatorID"],
        "path": path,
        "scenario": run["scenario"],
        "year": run["year"],
        "latitudes": [site["latitude"] for site in sites],
        "longitudes": [site["longitude"] for site in sites],
    }]}
    response = json.loads(requester.get(request_id="get_hazard_data", request_dict=request))
    curves = response["items"][0]["intensity_curve_set"]
    return [(curve.get("intensities") or [], curve.get("index_values") or []) for curve in curves]


# MARK: - Reduction to one value per site

def pick(intensities: list, index_values: list, target: float) -> tuple[float | None, float | None]:
    """Value at the index (return period or threshold) closest to the target."""
    pairs = [(float(i), v) for i, v in zip(index_values, intensities)
             if v is not None and not (isinstance(v, float) and math.isnan(v))]
    if not pairs:
        return None, None
    index, value = min(pairs, key=lambda pair: abs(pair[0] - target))
    return float(value), index


def combine(values: list[float | None], aggregate: str) -> float | None:
    present = [value for value in values if value is not None]
    if not present:
        return None
    if aggregate == "median":
        return statistics.median(present)
    if aggregate == "max":
        return max(present)
    return present[0]


def screen(sites: list[dict], config: dict, requester, warnings: list[str]) -> list[dict]:
    readings: dict[str, list[dict]] = {site["siteID"]: [] for site in sites}
    for indicator in config["indicators"]:
        for run in indicator["runs"]:
            per_path = []
            for path in run["paths"]:
                try:
                    curves = sample(requester, indicator, run, path, sites)
                except Exception as error:  # one missing data set must not stop the rest
                    warnings.append(f"{indicator['id']} {run['scenario']} {run['year']}: {path} unavailable ({error}).")
                    curves = [([], [])] * len(sites)
                per_path.append([pick(i, x, indicator["indexValue"]) for i, x in curves])
            for position, site in enumerate(sites):
                picks = [results[position] for results in per_path]
                values = [value for value, _ in picks]
                used = next((index for value, index in picks if value is not None), None)
                readings[site["siteID"]].append({
                    "indicatorID": indicator["id"],
                    "scenario": run["scenario"],
                    "year": run["year"],
                    "value": combine(values, run.get("aggregate", "first")),
                    "indexUsed": used,
                    "modelCount": sum(value is not None for value in values),
                })
    return [{**site, "readings": readings[site["siteID"]]} for site in sites]


# MARK: - Output

def build_pack(sites: list[dict], config: dict, results: list[dict], warnings: list[str]) -> dict:
    try:
        version = metadata.version("physrisk-lib")
    except metadata.PackageNotFoundError:
        version = "unknown"
    indicators = [{key: indicator.get(key) for key in
                   ("id", "hazard", "name", "unit", "indexValue", "indexName", "bands", "source", "licence", "caveat")}
                  for indicator in config["indicators"]]
    return {
        "schemaVersion": PACK_SCHEMA_VERSION,
        "generatedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "provider": {"id": "physrisk", "name": "OS-Climate physrisk", "version": version},
        "indicators": indicators,
        "sites": results,
        "warnings": warnings,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("sites", type=Path, help="Sites CSV exported from Climate Liberator")
    parser.add_argument("-o", "--output", type=Path, required=True, help="Pack JSON to write")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG, help="Indicator config")
    parser.add_argument("--zarr-store", type=Path, help="Local hazard Zarr store instead of public S3")
    args = parser.parse_args(argv)

    warnings: list[str] = []
    sites = load_sites(args.sites, warnings)
    if not sites:
        print("No sites with coordinates to screen.", file=sys.stderr)
        return 2
    config = load_config(args.config)
    results = screen(sites, config, make_requester(args.zarr_store), warnings)
    pack = build_pack(sites, config, results, warnings)
    args.output.write_text(json.dumps(pack, indent=2), encoding="utf-8")

    missing = sum(reading["value"] is None for site in results for reading in site["readings"])
    total = sum(len(site["readings"]) for site in results)
    print(f"Screened {len(sites)} site(s); {total - missing}/{total} readings have data. Wrote {args.output}")
    for warning in warnings:
        print(f"warning: {warning}", file=sys.stderr)
    return 0 if missing < total else 1


if __name__ == "__main__":
    sys.exit(main())
