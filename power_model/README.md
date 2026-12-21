# Power system model: MATLAB code

Run `main.m` from this folder. It does everything in order and saves
figures to `figures/` and numbers to `results.mat`.

## 1. Get the data (NESO Data Portal, all free)

Put these CSVs in a folder called `raw/`:

1. **Day Ahead Half Hourly Demand Forecast Performance**: day-ahead national demand forecast and outturn, from April 2021.
2. **Historic Demand Data**: one file per year you use (e.g. 2022–2025).
3. **Embedded Solar and Wind Forecast Archive**: the same years. Prefer the years whose file has a `Forecast_Datetime` column.

Then run once in MATLAB:

```matlab
prepareNESO('raw', 'gb_data.csv')
```

This writes `gb_data.csv`, the only file the model reads. `prepareNESO` has
not been tested on the real files. If it stops with "Column ... not found",
it prints the real column names: add the right name to the `findCol` call.

Until `gb_data.csv` exists, `main.m` runs on synthetic test data instead
(`makeSyntheticData.m`) and says so. Never report those numbers.

## 2. Settings

Every parameter is in `config.m`: capacities, costs, VoLL, scenario
counts, the search grid, and switches for the extensions.

- Case-study days: set `cfg.caseDates = [20240117 20240710]`, or leave it
  empty to pick the highest-peak day and the lowest-net-demand day.
- Xenon extension: `cfg.xe.use = true`. `main` always shows a comparison plot.
- If the grid search prints "Best plan is on the edge of the grid", widen
  `cfg.grid` in that direction.

## 3. Files

| File | Does |
|---|---|
| config.m | All parameters (system operator viewpoint) |
| prepareNESO.m | Raw NESO CSVs to gb_data.csv |
| loadData.m | Read gb_data.csv, drop days that do not have exactly 48 periods |
| fitOU.m, fitAllErrors.m | AR(1)/OU fits, residual correlation, Cholesky factor |
| genScenarios.m | Correlated OU scenarios, clipped to physical limits |
| makePlan.m, xenonLimit.m | Day-ahead plan: nuclear (+ xenon), battery rule, gas with headroom |
| simulateDay.m | Real-time dispatch: gas lag ODE, battery state-of-charge ODE, shortfall/curtailment |
| costOfDay.m | System cost per scenario |
| strategyTheta.m, gridSearch.m | Strategies S1–S4; our own grid-search optimiser |
| metrics.m, pairedTest.m, ksNormal.m | LOLP, EENS, CIs, paired t / Wilcoxon, KS test (no toolbox) |
| swingSim.m | Swing equation after a trip, with the ode45 vs ode15s stiffness check |
| validateGasODE.m | Exact gas-lag solution checked against ode45 |
| makeSyntheticData.m, solarShape.m, clamp.m, myQuantile.m | Helpers |

No Optimization or Statistics Toolbox is used. `ode45`/`ode15s` are base MATLAB.

## 4. Runtime

About 2 minutes in Octave; MATLAB is usually faster. Most of the time goes
on the VoLL sweep, which reruns the grid search four times per case day.
