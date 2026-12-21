# Joint forecast-error validation

This study checks whether the integrated model reproduces the size, persistence
and joint behaviour of demand, wind, solar and net demand forecast errors.
It does not optimise schedules or estimate loss-of-load probability.

## Reproduction

Use base MATLAB R2020b or later in `power_model/`. Follow the [input preparation
instructions](../../README.md) first. Keep the two extracted solar source CSVs
in the repository's `data/` directory. The reader requires the real
`gb_data.csv` and the reduced one-row-per-period forecast archive.

```matlab
S = validateErrorModels();
```

This command creates or replaces the validation CSV, JSON and PNG files here.
To redraw just the figures from existing CSVs, run `plotErrorValidation()`.
Neither command calls `main`. Running `main` does not run this study.

## Historical sample and model boundary

NESO National Demand forecasts and outturns are paired with embedded generation
by settlement date and period. The integrated input adds embedded wind and
solar back to National Demand before scaling renewable capacity factors to
the assumed fleet. Wind represents the embedded wind proxy. All physical
errors use outturn minus forecast in MW. Net error is demand error minus wind
and solar errors. Estimated renewable outturns carry measurement uncertainty.

The supplied sample has 271 complete training days through September 2025
and 91 complete held-out days from October through December. Days must have
periods 1 to 48 exactly once. The JSON files record the dates and counts
actually read. Q4 represents one part of the seasonal cycle. Choosing a model
using this comparison leaves no independent final test period.

Each historical Q4 forecast conditions 500 simulated paths per variant.
The 45,500 paths per variant still represent just 91 observed days. Period
counts in the tables include repeated simulations where indicated. They
are not independent historical sample sizes. The generator resets Twister to
1000 plus the one-based validation day index for each variant. It shares
Gaussian draws across variants and restores the caller's random state on exit.

## Fitting and scenario construction

- Fit only on January to September. The A models estimate intercept
  c and slope a, then computes the equilibrium mean c/(1-a). The B models
  use the sample mean of eligible errors and regress centred consecutive
  observations through the origin. Both require 0 < a < 1 and positive
  innovation scale b. The reported OU parameters are lambda = -log(a)/dt
  and sigma = b sqrt(2 lambda / (1-a squared)), with dt in hours.
- Each fit uses within-day pairs. Solar fitting divides by the forecast
  daylight shape g (forecast divided by its daily peak) where g > 0.1.
  Solar training parameters are in peak-equivalent units. The one-step
  diagnostic uses the preceding observed error and scores predictions in
  MW. It is separate from all day-ahead path generation.
- The two estimators are each evaluated with Gaussian and standardised
  Student-t innovations. A Cholesky factor correlates the Gaussian draws.
  Separate random scale factors can change that dependence. Degrees of
  freedom are estimated from excess kurtosis, rounded and bounded below by
  five. A rounded value of 100 or above, or infinite degrees of freedom,
  uses Gaussian noise. The Q–Q reference uses the effective law and unit
  variance. The Student-t version is a heavy-tailed AR(1) extension of OU.
- Both variants initialise each day with mean plus b/sqrt(1-a squared)
  times the first standardised draw. This matches stationary marginal
  moments. For Gaussian noise the marginal distribution is stationary.
  A scaled Student-t draw need not have the exact stationary AR(1) law.
  Period one is excluded from innovation correlations.
- Validation passes only forecasts and training-derived quantities to the
  generator. The upper solar limit is the larger of the forecast and the
  training maximum at that period. This avoids using Q4 outturns in the
  monthly envelope in `dayForecast.m`. The pooled training envelope may be
  generous in winter. The integrated simulation keeps its original limits.
- Historical errors come from paired observations. Latent errors are simulated
  before clipping, with solar already multiplied by g exactly once. Physical
  errors are recovered from bounded generation minus forecast. Solar clipping
  compares the daylight-scaled unconstrained output to zero and the envelope.
  Solar statistics use g > 0.1 unless labelled all periods. Net errors always
  include all periods. Correlations involving solar use the daylight mask.
- The separate solar denominators use the published outturn and forecast
  capacities. The common alternatives use the forecast or historical capacity
  for both values. The latter is retrospective. These sensitivity fits use
  the original forecast daylight shape and do not change the four main runs.

## Validation findings and model selection

The 271 training days and 91 held-out days give the following Q4 comparison.
The table uses net demand errors after physical limits and signed upper
percentiles. Solar coverage uses the 1,395 eligible daylight periods.

| Model | Net mean (MW) | Net SD (MW) | Net 99th percentile (MW) | Net 90% coverage | Solar 90% coverage |
|---|---:|---:|---:|---:|---:|
| Observed | 140 | 1,601 | 3,827 | — | — |
| A1 intercept, Gaussian | 207 | 1,691 | 4,054 | 89.63% | 70.54% |
| A2 intercept, Student-t | 205 | 1,704 | 4,213 | 89.26% | 70.54% |
| B1 sample mean, Gaussian | 289 | 1,645 | 4,080 | 90.32% | 81.72% |
| B2 sample mean, Student-t | 288 | 1,659 | 4,256 | 90.22% | 81.43% |

B1 is the provisional scheduling default. It matches net spread most closely
and improves solar coverage, although solar intervals remain too narrow.
The sample estimator reduces mean simulated daylight solar error from
about 746 to 90 MW against an observed −27 MW. A1 is closer on net bias
and the signed 99th percentile. All four overestimate this upper percentile.

B2 better represents heavy tails in the training residual Q–Q plots.
Net errors above 4 GW occur in 0.69% of Q4 periods, compared with 1.14%
under B1 and 1.39% under B2. These rare-event estimates are uncertain.
In integrated scheduling, main fits the available year and tests B1 plans
under B2 without a second optimisation. Here both models fit training days only.

### Temporal and cross-source dependence

At 30 minutes the wind correlations are 0.979 in training, 0.983 in Q4 and
0.985 under B1. At six hours they are 0.564, 0.529 and 0.837 respectively.
The observed six-hour values for Q1 through Q4 are 0.417, 0.556, 0.647 and
0.529 (see `quarterly_autocorrelation.csv`). B1 exceeds every quarter.
The single AR(1) slope fits short lags better than long ones. Net errors
may consequently persist too long, affecting battery depletion estimates.

Gaussian innovations reproduce the fitted demand–wind residual correlation
(0.117 versus 0.116). Physical demand–wind correlations are 0.140 in training,
0.243 in Q4 and 0.079 under B1. Wind–solar correlations are −0.016, −0.153
and 0.005. Dependence varies by period and each source has its own persistence.
Matching innovation correlations alone cannot guarantee matching output
correlations. A single year cannot establish a repeatable seasonal pattern.

### Solar capacity convention

Separate published denominators remain the baseline. The Q4 daylight mean
is −26.5 MW with separate capacities, +59.1 MW with common forecast capacity
and +55.2 MW with common historical capacity. Differences in capacity estimates
therefore affect the inferred bias as well as generation forecast errors.

## Interpreting the files

`experiment_settings.json` records inputs to the experiment, including seeds,
dates, capacities and the envelope. `validation_summary.json` records sample
counts, input checks and distribution summaries. The CSVs distinguish the
historical reference from simulations by method, noise and stage.

| PNG stem | Supporting CSV stems |
|---|---|
| historical_error_statistics | historical_period_statistics, historical_monthly_statistics |
| ou_estimator_comparison | estimator_comparison |
| residual_qq | residual_qq |
| error_distributions_q4_2025 | distribution_bins, error_quantiles |
| error_autocorrelation_q4_2025 | autocorrelation |
| error_correlation_matrices | correlation_matrices |
| net_error_distribution | distribution_bins, error_quantiles, reserve_exceedance, net_error_statistics |
| error_interval_coverage | interval_coverage |
| solar_capacity_sensitivity | solar_capacity_comparison, solar_capacity_statistics |
| held_out_scenario_examples | scenario_examples |

The distribution, correlation and persistence figures compare B1 and B2.
The example figure uses B1 Gaussian scenarios for the first
complete day of each validation month. Tables retain both estimators.
Histograms omit the two overflow bins visually but retain their counts in
the CSV. Daily maxima and minima are averaged over paths for each date.
Theoretical a^k describes the unscaled AR(1) state. Daylight scaling and
physical clipping can change observed persistence. Lags never cross midnight.
A missing correlation indicates insufficient pairs or zero variation.

Additional CSVs contain sample statistics (`historical_error_statistics`),
training fits (`fitted_parameters`, `solar_capacity_fits`), distribution
moments (`distribution_comparison`), daily calibration (`daily_validation_statistics`)
and the frequency and magnitude of physical adjustments (`clipping_statistics`).
Standard deviations use the sample correction. Prediction intervals use
linearly interpolated empirical quantiles for each date and period.
Reserve exceedance is the share of net errors above a threshold. It excludes
dispatch dynamics, battery response and scheduled headroom.
