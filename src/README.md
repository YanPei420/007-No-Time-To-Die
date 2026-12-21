# GB balancing and frequency models

## Separate supply components

- [`solar_panel/README.md`](solar_panel/README.md): empirical embedded-solar
  outturn features and stochastic daily scenarios.
- [`thermal_plant/README.md`](thermal_plant/README.md): Elexon 2023–25
  CCGT/OCGT dispatch features, DESNZ station capacities, and separate
  controlled CCGT/OCGT unit models using dated Elexon declarations. The
  historical day bank and older aggregate lag model remain exploratory.

## Half-hour balancing baseline (main pre-presentation question)

The component equations, data status and suggested report structure are in
[`MODEL_ARCHITECTURE.md`](MODEL_ARCHITECTURE.md). The code for the separate
sources is in `src/+components/`; `simulateBalancingDay.m` couples them.

Run from the repository root:

```bash
matlab -batch "addpath('src'); runBalancingBaseline"
```

The script reads a 48-period historical operating profile from NESO's
generation-mix series (14 January 2025). It fits a period mean and AR(1),
equivalently an exact half-hour OU update, to 31 complete days of January 2025
NESO day-ahead demand forecast errors. It generates 500 random demand-error
days and applies assumed wind and solar forecast errors. The same 500 days are
used to compare three illustrative gas reserve settings. Scheduled gas is the
historical gas profile; only unplanned changes follow a 30-minute first-order
lag. A 2 GW / 4 GWh storage device handles the remaining imbalance within
charge, discharge and energy limits.

`src/output/balancing_baseline.csv` and `.png` report operating cost, half-hour
LOLP (fraction of periods with >100 MW shortage), probability of at least one
such period per simulated day, and EENS (mean unserved MWh per day). Operating
cost excludes the unserved-energy penalty; total cost includes it. The model
also tracks curtailment. The cost constants, gas lag, storage size and renewable
error fractions are illustrative assumptions in `balancingConfig.m`.

**Interpretation:** the generation-mix total, with historical storage removed,
is a constructed reference balance. It is not an observed day-ahead demand
forecast or the reported GB demand. The demand forecast errors are applied as
additive perturbations to that reference. This avoids subtracting NESO demand
and generation series that use different accounting boundaries, but the results
are conditional model outcomes, not empirical blackout probabilities. Wind and
solar forecast-error parameters still require a matching forecast archive.
The next step is to replace the illustrative reserve sweep with S1-S4, using
separate optimization and evaluation scenario sets.

Sources:
- NESO historic generation mix: `data/gb/raw/neso/historic-generation-mix/df_fuel_ckan.csv`
- NESO day-ahead half-hourly demand forecast performance:
  `data/gb/raw/neso/day-ahead-half-hourly-demand-forecast-performance/1b-incentive.csv`

## Aggregate frequency response model (separate extension)

This is a fresh MATLAB model. `power_model/` is reference material only.

`simulateFrequency` uses a single aggregate swing equation. Its inputs are
system inertia (GVA s), a sudden generation loss (MW), gas reserve, and
battery power/energy. Gas and battery use frequency-dependent droop commands
with response delays and explicit limits. The model simulates an illustrative
under-frequency event, not the operation of a specific GB plant.

## Run

From the repository root:

```bash
matlab -batch "addpath('src'); runHistoricalDemo"
```

The script reads `data/gb/raw/neso/system-inertia/inertia_2024_2025.csv` and
`data/gb/raw/neso/historic-demand-data/demanddata_2025.csv`. It selects the
roughly 10th and 90th percentile Q1 2025 inertia operating points, applies the
same hypothetical 1500 MW loss to each, and saves a table and plot in
`src/output/`. The demand value provides context; the swing equation uses
NESO's direct aggregate inertia estimate.

`frequencyConfig.m` contains illustrative controller gains, time constants,
reserve, battery size, and damping. These need calibration and sensitivity
analysis before drawing conclusions about real GB frequency events. The
historical demo is a counterfactual comparison, not event validation.

## Data provenance

- NESO System Inertia, GB System Inertia 2024-2025, outturn inertia per
  settlement period: https://www.neso.energy/data-portal/system-inertia
- NESO Historic Demand Data 2025: https://www.neso.energy/data-portal/historic-demand-data

NESO notes that its published inertia estimate omits Stability Pathfinder
units. The source file is kept in `data/gb/raw/`; `src/` contains model code.
