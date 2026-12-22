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
   This took about 13 minutes on our machine. Most of the time goes on
   the strategy search, which the VoLL sensitivity sweep repeats for four
   VoLL values.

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

### Reserve holding cost

The model reserves upward headroom on gas for the full day. We use the
2025 mean Positive Balancing Reserve (PBR) clearing price as a proxy for
the cost of keeping 1 MW available for an hour. The mean is **£4.9702/MW/h**,
rounded to **£5/MW/h** in [config.m](config.m). This is a common annual
assumption for both case days. Actual procurement prices vary by period
and need not equal the production cost of holding gas headroom.

| NESO summary | 2025 PBR half-hours by delivery start |
|---|---:|
| [EAC-BR archive](https://www.neso.energy/data-portal/eac-br-auction-results/neso_balancing-reserve_results_summary_2023-2024) | 14,494 |
| [Response-Reserve FY2025 archive](https://www.neso.energy/data-portal/eac-auction-results/neso_response-reserve_results_summary_fy2025_archive) | 3,026 |

Despite its 2023–2024 label, the first download contains PBR deliveries
through 29 October 2025 at 22:30. The second continues at 23:00.
Filter both CSVs to `auctionProduct = PBR` and calendar year 2025 by
`deliveryStart`. All 17,520 half-hours have positive cleared volume.
Each interval gets equal weight because the plan holds the same MW
throughout the day. Volume weighting would instead reflect NESO's
varying procurement quantities.

For example, [costOfDay.m](costOfDay.m) charges 6,000 MW × 24 h × £5/MW/h
= **£720,000/day** for winter S3. Gas output already includes any activated
reserve. No second activation charge is added.

To reproduce the calculation from the repository root, run
`python scripts/check_reserve_price.py` with Python 3.8 or later.
The [script](../scripts/check_reserve_price.py) downloads both summaries
and checks for duplicate or missing periods. The MATLAB model runs offline
with the rounded parameter. Supported by National Energy SO Open Data.
[NESO Open Licence](https://www.neso.energy/data-portal/neso-open-licence)

### Scheduling experiment

The default experiment uses 2,000 search scenarios and 500 independent
evaluation scenarios, with fixed seeds 1 and 2. With 2,000 search scenarios
the selected plans were the same for search seeds 1 and 3; with 500 they
were not. Strategies are compared on common evaluation scenarios.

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

## Results

From `main` with the default settings (2,000 search scenarios, 500
evaluation scenarios, VoLL £6,000/MWh). Costs are in £ thousand per day.
Every value has a 95% confidence interval over the evaluation scenarios.
LOLP is the share of half-hours with more than 100 MW unserved; its
interval treats each scenario day as one sample.

**Winter peak (9 January 2025)**

| Strategy | Plan | Cost | LOLP | EENS (MWh/day) | Curtailment (MWh/day) |
|---|---|---:|---:|---:|---:|
| S1 | R 3,965 MW, battery 2 GW / 4 GWh | 61,304 ± 862 | 0.0305 ± 0.0051 | 375 | 90 |
| S2 | R 4,237 MW, battery 2 GW / 4 GWh | 61,073 ± 695 | 0.0310 ± 0.0043 | 330 | 90 |
| S3 = S4 | R 6,000 MW, battery 2 GW / 8 GWh, quantiles 0.05 / 0.95 | 59,437 ± 278 | 0.0027 ± 0.0007 | 24 | 43 |

S3 costs 1,867 ± 707 less per day than S1 on the same scenarios. S4
chooses no nuclear flexibility on this day, so it equals S3.

**Low net demand (25 May 2025)**

| Strategy | Plan | Cost | LOLP | EENS (MWh/day) | Curtailment (MWh/day) |
|---|---|---:|---:|---:|---:|
| S1 | R 2,391 MW, battery 2 GW / 4 GWh | 11,129 ± 770 | 0.0173 ± 0.0036 | 439 | 163,664 |
| S2 | R 4,237 MW, battery 2 GW / 4 GWh | 9,094 ± 148 | 0.0046 ± 0.0012 | 57 | 163,671 |
| S3 | R 0, battery 8 GW / 48 GWh | 7,851 ± 88 | 0.0000 ± 0.0001 | 0.6 | 140,081 |
| S4 | R 0, battery 8 GW / 64 GWh, nuclear down to 50% | 5,544 ± 90 | 0.0007 ± 0.0006 | 8 | 81,352 |

S4 costs 2,308 ± 45 less per day than S3, mainly because it curtails
far less wind and solar.

**Heavy-tailed errors.** Evaluating the same plans with Student-t errors
(B2) raises EENS: winter S3 from 24 to 57, May S3 from 0.6 to 8 and May
S4 from 8 to 73 MWh/day. Selecting the plans under B2 instead
(`runSensitivity`, search seeds 1 and 3) gives the same plans, with one
exception: for May S4, seed 1 picks a 12 GW / 72 GWh battery. On the
same scenarios that plan costs 155 ± 48 more per day under B1 and
27 ± 254 less under B2, which is within its interval. The numbers are in
[`data/sensitivity/`](data/sensitivity/README.md).

**Validation.** The checks behind these results are documented in
[`data/error_validation/`](data/error_validation/README.md) (forecast-error
model), [`data/dispatch_validation/`](data/dispatch_validation/README.md)
(dispatch physics and cost) and [`data/frequency_validation/`](data/frequency_validation/README.md) (swing-equation
solver against the exact solution).

## Limitations

- Batteries longer than 8 hours were not searched. On 25 May, S4 chooses
  the 8-hour maximum (8 GW / 64 GWh), so a longer battery might be cheaper.
- S4 chooses a nuclear minimum of 50%, the lowest value searched. This is
  treated as a physical limit of the reactors, not a search setting.
- Wind forecast errors stay correlated for too long in the model beyond a
  few hours: at six hours the simulated correlation is 0.837, against
  0.417 to 0.647 observed by quarter.
- Simulated solar error intervals are too narrow in autumn: in October to
  December, 81.7% of daylight periods fall inside the 90% interval.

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
| swingSim.m | Swing equation after a sudden loss, with a solver check against the exact solution |
| validateGasODE.m | Checks the exact gas-lag solution against ode45 |
| makeSyntheticData.m, dayForecast.m, solarShape.m, clamp.m, myQuantile.m | Helpers |

Run separately (`main` does not call them):

| File | Does |
|---|---|
| validateErrorModels.m, loadValidationData.m, plotErrorValidation.m | Held-out check of the forecast-error models (`data/error_validation/`) |
| validateDispatch.m | Controlled checks of the dispatch and cost (`data/dispatch_validation/`) |
| validateFrequency.m | Swing-equation solver against the exact solution (`data/frequency_validation/`) |
| runSensitivity.m | Re-optimises S3 and S4 under Student-t errors (`data/sensitivity/`) |
