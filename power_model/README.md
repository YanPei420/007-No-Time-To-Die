# Power system model: how to run it

This folder holds the MATLAB code for our project *Balancing Cost and
Reliability in a Low-Carbon Power System*. These steps are written for
anyone running it from a fresh copy of the repository, including markers.

## Requirements

- MATLAB R2020b or later.
- No toolboxes. Everything, including the optimiser and the statistical
  tests, is written by hand in base MATLAB. To check, run this from this folder:
  ```matlab
  [~, p] = matlab.codetools.requiredFilesAndProducts('main.m'); {p.Name}
  ```
  It should list only "MATLAB".

## Run it in four steps

1. **Unzip the data.** In the repository's `data/` folder, unzip
   `demanddata_2025.csv.zip` and `embedded_archive_2025_dayahead.zip`, so
   their two `.csv` files sit directly in `data/` next to `1b-incentive.csv`.
2. **Open MATLAB in this folder.** Set MATLAB's Current Folder to `power_model`.
3. **Build the model's input file** (once, a few seconds):
   ```matlab
   prepareNESO('../data', 'gb_data.csv')
   ```
   It lists the three NESO files it found, skips `FUELHH.csv` (not used),
   and writes `gb_data.csv` into this folder.
4. **Run the model:**
   ```matlab
   main
   ```
   This takes a few minutes. Most of the time goes on the VoLL sensitivity
   sweep, which repeats the strategy search for four VoLL values.

## What you get

- **Command Window:** the fitted error models, a results table for each of
  the two case-study days (strategies S1 to S4 with 95% confidence
  intervals), paired tests between strategies, the VoLL sensitivity, and the
  checks and results for both extensions.
- **`figures/`:** Q–Q plots of the residuals, the plan, cost distributions,
  VoLL sensitivity and Monte Carlo convergence for each case day, plus the
  xenon and frequency (swing equation) figures.
- **`results.mat`:** all numbers, for further analysis.

If `gb_data.csv` is missing, `main` runs on synthetic test data instead and
says so at the start and end of the output. Those numbers are only a test
that the code runs.

## The data (all from the NESO Data Portal, 2025)

| File in `data/` | NESO dataset | Used for |
|---|---|---|
| `1b-incentive.csv` | Day Ahead Half Hourly Demand Forecast Performance | Day-ahead demand forecast and outturn |
| `demanddata_2025.csv` | Historic Demand Data 2025 | Embedded wind and solar outturn and capacity |
| `embedded_archive_2025_dayahead.csv` | Embedded Solar and Wind Forecast Archive 2025 | Embedded wind and solar day-ahead forecasts |

The original forecast archive (646 MB) holds every forecast NESO issued,
hourly up to 14 days ahead. We kept only the forecast the model uses, so the
file fits in the repository: for each half-hour, the latest forecast issued
by 09:00 the day before. That is the same rule `prepareNESO` applies, so the
result is identical to running it on the full archive.

## Baseline system and data boundary

The integrated model represents a hypothetical GB electricity system
operating over 48 half-hour periods. Its installed capacities are assumed
scenario values. Historical NESO data supplies the demand forecasts,
renewable capacity factors and forecast errors.

The baseline uses 6 GW of nuclear capacity, 35 GW of gas, 30 GW of wind
and 20 GW of solar. Gas has a response time constant of 0.08 hours.
Battery charging and discharging efficiencies are both 94%.

### Demand and renewable generation

NESO National Demand already reflects the effect of embedded wind and
solar generation. The model adds these quantities back to construct an
underlying demand proxy before including renewables as explicit supply.

```text
Underlying demand = National Demand + embedded wind + embedded solar
Modelled net demand = underlying demand - modelled wind - modelled solar
```

The same reconstruction is applied to forecasts and outturns. Historical
embedded wind and solar capacity factors are scaled to the assumed system
capacities. Using embedded wind as a proxy for the wider wind fleet is a
modelling assumption.

The demand forecast and outturn come from the NESO demand forecast
performance dataset. Renewable forecasts use the latest available issue
by 09:00 on the previous day. Forecast and outturn capacity factors use
their respective published capacity estimates.

### Historical sample

The supplied data provides 362 complete 48-period days from 2 January
to 31 December 2025. The two clock-change days are excluded.

The demand, wind and solar error models are fitted to historical data.
System capacities, operating costs, response times and operating limits
are assumptions specified in `config.m`.

### Scheduling experiment

The default experiment uses 500 search scenarios and 500 independent
evaluation scenarios, with fixed seeds 1 and 2. Strategies are compared
on common evaluation scenarios.

S1 and S2 use a fixed 2 GW / 4 GWh battery. S3 searches over reserve,
battery size and operating thresholds. S4 also allows nuclear output
to vary within the specified ramp and minimum-output limits.

The reserve search covers 0 to 14 GW in 1 GW increments. By default the
model estimates bias directly from historical errors and uses Gaussian
innovations (B1). It evaluates the same plans with Student-t innovations
(B2) to check sensitivity to heavy tails. See the [validation study](data/error_validation/README.md).

The optimisation minimises expected system cost, including penalties
for unserved energy and unresolved surplus above the configured surplus
tolerance. Reliability is evaluated separately using loss-of-load
probability and expected energy not served.

### Relationship with the component studies

The component studies in `../src/` provide historical analysis and
independent models of demand, renewable generation, nuclear availability
and thermal operation.

The integrated model uses forecast-conditioned AR(1) scenarios, an
aggregated gas fleet and controlled nuclear flexibility. These choices
allow the scheduling strategies to be evaluated together. Their
assumptions and limitations should be assessed against the component
studies.

## Settings

All parameters are in `config.m`: capacities, costs, value of lost load,
scenario counts, the search grid, and switches for the extensions.

- Case-study days: leave `cfg.caseDates = []` to pick the highest-peak day
  and the lowest-net-demand day automatically, or set dates such as
  `cfg.caseDates = [20250115 20250702]`.
- Xenon extension inside S4: `cfg.xe.use = true`. `main` always draws the
  xenon comparison figure.
- If the search prints "Best plan is on the edge of the grid", widen that
  range in `cfg.grid`.
- `cfg.meanMethod = 'sample'` uses the mean of eligible errors. Set it to
  `'intercept'` for the regression estimate. With `cfg.noise = 'normal'`,
  the search uses Gaussian innovations. Setting it to `'t'` switches the
  search to Student-t. In either case, `main` also tests the selected
  plans with the other distribution without repeating the search.
- Random seeds are fixed (`cfg.seedSearch`, `cfg.seedEval`), so every run
  gives the same numbers.

## Files

| File | Does |
|---|---|
| main.m | Runs everything, in order |
| config.m | All parameters (system operator viewpoint: production costs only) |
| prepareNESO.m | Raw NESO CSVs to `gb_data.csv` |
| loadData.m | Reads `gb_data.csv`, drops days without exactly 48 periods (clock changes) |
| fitOU.m, fitAllErrors.m | AR(1)/OU fits, residual correlation, Cholesky factor |
| genScenarios.m | Correlated OU scenarios, clipped to physical limits |
| makePlan.m, xenonLimit.m | Day-ahead plan: nuclear (+ xenon), battery rule, gas with reserve headroom |
| simulateDay.m | Real-time dispatch: gas lag ODE, battery state-of-charge ODE, shortfall and curtailment |
| costOfDay.m | System cost per scenario |
| strategyTheta.m, gridSearch.m | Strategies S1 to S4; our own grid-search optimiser |
| metrics.m, pairedTest.m, ksNormal.m | LOLP, EENS, confidence intervals, paired t / Wilcoxon, KS test |
| swingSim.m | Swing equation after a sudden loss, with an ode45 vs ode15s stiffness check |
| validateGasODE.m | Checks the exact gas-lag solution against ode45 |
| makeSyntheticData.m, dayForecast.m, solarShape.m, clamp.m, myQuantile.m | Helpers |
