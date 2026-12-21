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
- Forecast-error kicks: `cfg.noise = 't'` (default) uses Student-t kicks
  whose degrees of freedom match the heavy tails of the fitted residuals;
  `'normal'` uses Gaussian kicks. `main` also re-runs the final plans with
  the other choice and prints both.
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
