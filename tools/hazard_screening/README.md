# Hazard screening tool

Flood and heat screening for client sites, using [OS-Climate physrisk](https://github.com/os-climate/physrisk) (Apache-2.0). The app exports a sites CSV, this tool samples hazard indicators at each site, and writes a **screening pack** (JSON) that the app imports. The app never calls physrisk directly.

## Set up (once)

Needs Python 3.11 or later (`brew install python@3.12` if `python3 --version` is older).

In the app: **Climate Risk › Site Screening › Set Up Screening… › Install Screening Tool**. This runs `setup.sh`, which creates `.venv` here and downloads physrisk and its libraries from PyPI (about 700 MB). Or in Terminal:

```bash
bash tools/hazard_screening/setup.sh
```

Then **Screen Sites** runs the tool from the app. If the app can't find this folder, choose it under **⋯ › Screening Tool…**.

## Run by hand

```bash
tools/hazard_screening/.venv/bin/python tools/hazard_screening/screen_sites.py sites.csv -o pack.json
```

Import `pack.json` with **⋯ › Import Screening Pack…**. Results attach to sites by ID, so use a CSV exported from the app (**⋯ › Export Sites CSV…**). `examples/example_sites.csv` is only for checking data access.

Data comes from the public OS-Climate bucket on S3 (anonymous, internet needed). Only site coordinates leave the machine. `--zarr-store PATH` reads a local copy instead.

## What it screens (defaults in `screening_config.json`)

| Indicator | Data | Horizons |
|---|---|---|
| Riverine flood depth, 1-in-100-year | WRI Aqueduct Floods v2, ~1 km, unprotected | Baseline (1980); 2050 RCP 4.5 / 8.5, median of 5 models |
| Coastal flood depth, 1-in-100-year | WRI Aqueduct Floods v2, no subsidence, median sea-level rise | Baseline; 2050 RCP 4.5 / 8.5 |
| Days with max temperature > 35 °C | OS-Climate, NEX-GDDP-CMIP6 multi-model mean, 0.25° | Baseline (1995–2014); 2050 SSP2-4.5 / SSP5-8.5 |
| Days with max WBGT > 30 °C | Same, in-shade WBGT estimate | Same |

**Bands (medium / high) are illustrative defaults, not standards.** Change them in the config to suit the client, and state the thresholds in any disclosure.

## Limits

- Screening, not loss modelling: no damage curves, asset values or insurance terms.
- Flood depth ignores defences, so it may be overstated; ~1 km cells are not property-specific.
- No pluvial (rainfall) flooding, cyclone or open wildfire data in this configuration. physrisk's own fire and some other indicators are commercial (Jupiter, Alpha-Klima) and are not used.

## Maintain and extend

- **Change indicators, scenarios or thresholds:** edit `screening_config.json`. Each run lists data-set `paths` (from physrisk's hazard inventory); several paths with `"aggregate": "median"` combine models. No Swift change needed.
- **Update physrisk:** bump the pin in `requirements.txt`, rerun `setup.sh`, run the tests, then run `examples/example_sites.csv` and compare with the previous pack. Data-set paths can change between physrisk versions.
- **Add another tool:** write the same pack format (schema 1, see `docs/hazard-screening.md`), or add a Swift `HazardScreeningProvider`.

## Tests

```bash
cd tools/hazard_screening && .venv/bin/python -m unittest test_screen_sites.py
```

The test builds a small synthetic hazard store with the same layout as the S3 bucket and runs the full physrisk request path offline.
