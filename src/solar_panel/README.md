# Solar PV: data audit and modelling choice

**Data update:** The repository now also contains a reduced 2025 day-ahead
embedded wind/solar forecast archive. All-year matched solar forecast errors,
their quality screen and their joint relationship with demand and wind are in
[`../joint_forecast_errors/README.md`](../joint_forecast_errors/README.md).
The four-day comparison below remains the original diagnostic for forecasts
issued around noon, rather than an annual estimate.

This folder is the first, separate component study. It does not yet change the
whole-system balancing simulation. The target is **aggregate embedded PV power
in Great Britain**, because the course project asks about grid supply. The
available series is not the electrical output of an individual panel.

## Extracted data

Run from the repository root:

```bash
python src/solar_panel/extract_solar_data.py
python src/solar_panel/fetch_day_ahead_examples.py
python src/solar_panel/benchmark_reconstruction.py
python src/solar_panel/plot_model_performance.py
python src/solar_panel/diagnose_solar_shape.py
python src/solar_panel/solar_scenario_model.py
matlab -batch "addpath('src/solar_panel'); plotSolarExamples"
```

| File | Contents | Provenance |
| --- | --- | --- |
| `data/neso_embedded_solar_2023_2025.csv` | 52,608 settlement periods: date, period, estimated embedded PV output (MW), estimated installed capacity (MW), output/capacity | Local NESO Historic Demand Data 2023–2025 |
| `data/outturn_summary.json` | Counts, capacity range, annual energy and capacity factors | Calculated from the above |
| `data/neso_solar_day_ahead_examples_2025.csv` | Four complete 2025 days paired with the forecast published around 12:12 GMT on the preceding day | NESO Embedded Solar and Wind Forecast Archive 2025 plus local outturn |
| `data/solar_forecast_examples_2025.png` | Forecast and estimated outturn for those four days | Plot of the paired CSV |
| `data/calendar_reconstruction_2025.csv` | 2025 predictions from a model fitted to 2023–2024 only | Calendar baseline |
| `data/reconstruction_metrics.json` | Chronological validation and test errors | Calculated by the benchmark script |
| `data/model_vs_outturn_scatter_2025.png` | 2025 half-hour model versus estimated outturn | Held-out model evaluation |
| `data/monthly_errors_2025.png` | Monthly active-period MAE and bias | Held-out model evaluation |
| `data/daily_energy_2025.png` | Actual and modelled daily PV energy | Held-out model evaluation |
| `data/performance_by_month_2025.csv`, `data/performance_summary_2025.json` | Exact values behind the performance plots | Calculated by plotting script |
| `data/solar_shape_diagnostic_2025.png` | Four daily curves with an ex-post fitted amplitude | Shape diagnostic |
| `data/daily_amplitude_fits_2025.csv`, `data/solar_shape_diagnostic_2025.json` | Daily amplitude and shape-error summary | Calculated by diagnostic script |
| `data/daily_solar_features_2023_2025.csv` | Energy, peak, daylight window, ramp and fitted daily amplitude for 1,089 complete days | Extracted from historical PV estimates |
| `data/solar_model_shape_2023_2025.csv`, `data/solar_model_amplitudes_2023_2025.csv` | Final seasonal shape and monthly amplitude bank using all three years | Inputs for future scenarios |
| `data/solar_scenario_validation_2025.csv`, `data/solar_scenario_examples_2025.png` | 2023–24 fitted scenario distributions compared with unseen 2025 | Distribution check |

Settlement date and period are retained as published. Clock-change days have
46 or 50 periods, so period 1–48 must not be assumed for every day. MW is power;
one half-hour contributes `MW × 0.5 h` of energy. Capacity factor is the ratio
of output to installed capacity, not a panel's conversion efficiency.

NESO describes `EMBEDDED_SOLAR_GENERATION` as an **estimate** for PV connected
within the distribution network; the true output is not fully metered by NESO.
Capacity is also estimated. Sheffield Solar's PV_Live contributes to GB solar
outturn estimation. Thus the paired forecast error is the difference between a
published forecast and a later **estimated** outturn, not ground truth from
every physical panel.

Sources: [NESO Historic Demand Data](https://www.neso.energy/data-portal/historic-demand-data),
[2025 field definitions](https://www.neso.energy/data-portal/historic-demand-data/historic_demand_data_2025),
[NESO forecast archive](https://www.neso.energy/data-portal/embedded-wind-and-solar-forecasts/embedded_solar_and_wind_forecast_archive_2025),
[Sheffield Solar PV_Live](https://www.solar.sheffield.ac.uk/pvlive/).

## First inspection

| Year | Half-hour records | Estimated PV energy | Maximum output | Mean output/capacity |
| --- | ---: | ---: | ---: | ---: |
| 2023 | 17,520 | 13.45 TWh | 11.12 GW | 0.097 |
| 2024 | 17,568 | 13.95 TWh | 11.50 GW | 0.090 |
| 2025 | 17,520 | 18.66 TWh | 14.05 GW | 0.103 |

In 2025, the average output/capacity ratio was 0.025 in December and 0.175 in
May. About 49% of half-hours have zero output. This makes a stationary Gaussian
OU model for *raw PV power* unsuitable: it would ignore night and seasonality
and can generate negative power.

The four prior-noon forecast examples have daytime mean absolute errors of
299 MW (14 Jan), 401 MW (15 Apr), 313 MW (1 Jul) and 779 MW (14 Oct). Four days
are enough to prove the pairing method, but not to estimate a reliable annual
error distribution.

## What is currently modelled?

`src/+components/solarPower.m` is a **scenario generator**: it takes the
historical outturn curve for a chosen day and adds assumed correlated noise.
Because that curve is already the observed output, it must not be scored as a
reconstruction or day-ahead forecast. Its 20% error fraction is not calibrated.

`benchmark_reconstruction.py` is the first independent reconstruction
benchmark. It estimates

`P_hat(date, period) = installed_capacity(date, period) × mean_capacity_factor(day_of_year ± window, period)`.

The mean capacity factor uses only earlier years; 2023 trains, 2024 selects the
window, and the selected model is refitted to 2023–2024 before testing 2025.
The chosen window is ±45 days. Leap day and six clock-change days are omitted;
all other 2025 periods are held out. The evaluation counts active periods where
either modelled or estimated power exceeds 100 MW, avoiding an inflated score
from night-time zeros.

| Evaluation | Active-period MAE | Active-period RMSE |
| --- | ---: | ---: |
| Calendar baseline, 2025 held-out year | 1,336 MW | 1,844 MW |
| Calendar baseline, four sample days | 1,132 MW | 1,607 MW |
| NESO prior-noon forecast, same four days and periods | 433 MW | 607 MW |

The four-day comparison shares exactly the same 101 active periods. It
illustrates the value of weather-informed forecasts but is not an annual
performance estimate. A calendar-only model cannot recover day-specific cloud
conditions; in 2025 it has a -359 MW active-period bias (prediction minus
estimated outturn).

The scatter, monthly and daily-energy plots use all 363 non-clock-change days
in held-out 2025. The scatter and monthly metrics use 9,064 active half-hours
(`outturn > 100 MW` or `model > 100 MW`). The full-year active-period MAE is
1.335 GW, RMSE 1.844 GW, and bias -0.359 GW; the all-period MAE is only
0.697 GW because night-time zeros make roughly half the observations easy.
The daily-energy MAE is 15.12 GWh/day. April has the largest monthly
active-period MAE, 1.97 GW, with strong underprediction. On 7.9% of active
periods the model overpredicts by more than 2 GW; that positive forecast error
is especially relevant to supply-shortfall risk.

The daily-energy plot joins consecutive *days* and therefore looks jagged.
Within each day the estimated GB PV curve is usually much smoother. To
separate daily amplitude from within-day shape, the shape diagnostic fits one
multiplier to each 2025 day using that **same day's outturn**. The active-period
MAE then falls from 1.327 GW to 0.451 GW (66% reduction, under a common
evaluation mask). This is an ex-post decomposition, not a forecast: the daily
multiplier is unknown before the day. It suggests a simple structure for the
next model: `capacity × seasonal daylight shape × daily weather amplitude`,
with only a slowly varying within-day correction if supported by forecast
errors. The current per-period AR(1) noise in `src/+components/solarPower.m`
has not been validated for realistic solar smoothness.

## Simple stochastic component model

For the simulation goal, the model need not reproduce every historical day.
`solar_scenario_model.py` implements a smooth generator:

`P_solar(d,p) = C(d,p) × clip[S(d,p) × A_d, 0, 1]`,

where `S` is a 45-day-smoothed seasonal half-hour capacity-factor shape and
`A_d` is drawn from empirical daily amplitudes in the same month. This keeps
nights at zero, follows the daylight season, allows sunny/cloudy days and
avoids artificial half-hour noise. Extracted daily features also include
energy, peak, active-period window and largest ramp.

For a distributional check, only 2023–24 are used to fit the shape and
amplitude bank; 2025 is held out. Across 12 months, the mean absolute
difference between modelled and observed *monthly mean daily energy* is
6.42 GWh. March and April 2025 are substantially sunnier than the 2023–24
feature bank predicts. This is not a same-day forecast score. The script then
refits final shape and amplitude parameters using all 2023–25 data and saves
them in the parameter CSVs above.

This model supports random solar supply scenarios for the cost/reliability
comparison. When dispatch uses a known day-ahead solar forecast, the daily
amplitude should instead be conditioned on that forecast.

### Literature attribution for the implemented model

The national **yield × capacity** viewpoint is consistent with
[Huxley et al. (2022)](https://doi.org/10.1016/j.rser.2021.112000) and the
more detailed [Huxley thesis, section 3.2](https://etheses.whiterose.ac.uk/id/eprint/30536/).
Our 45-day calendar smoothing and month-wise empirical amplitude resampling
are project modelling choices, not equations copied from that publication.
PV_Live uses representative site measurements and capacity metadata; our
generator uses only published national aggregate estimates. The NESO historic
demand files are the source of the output and capacity data.

[Dobos (2014), PVWatts v5](https://www.nrel.gov/docs/fy14osti/62641.pdf) and
[De Soto et al. (2006)](https://doi.org/10.1016/j.solener.2005.06.010) are
background references for irradiance/temperature and module-level physics.
Neither physical model is implemented in this folder.

## Candidate models from the literature

1. **PVWatts-style physical model.** DC output is approximately
   `P_dc = P_rated × (G_POA / 1000) × [1 + gamma × (T_cell - 25)]`, followed by
   system losses and inverter conversion. This needs plane-of-array irradiance,
   cell or ambient temperature, installed-system characteristics and ideally
   panel orientation. None of those are in the extracted NESO data. It is a
   sensible later extension with matched weather data, but it cannot be fitted
   credibly from PV output/capacity alone. See the
   [NREL PVWatts v5 technical manual](https://www.nrel.gov/docs/fy14osti/62641.pdf).
2. **Detailed single-diode panel model.** De Soto et al. (2006) estimate I–V
   curve parameters for PV modules under different irradiance and temperature.
   This is appropriate for a known module and datasheet, but too fine-grained
   for a national fleet without module specifications. See
   [De Soto et al., *Solar Energy* 80, 78–88](https://doi.org/10.1016/j.solener.2005.06.010).
3. **Aggregate, data-driven model (recommended for this project).** Normalise
   output by time-varying installed capacity, model a day/season-dependent
   expected profile, then model deviations using matched prior-day forecasts
   and estimated outturn. Keep output between zero and capacity, and preserve
   correlation across consecutive daylight periods. This directly supplies the
   random solar trajectories needed for the balancing-risk study. The full
   2025 forecast archive is available; the next data step is to select a
   consistent forecast issue time for *every* day before fitting errors.

For a directly relevant GB model, Owen Huxley's
[PV_Live modelling thesis, section 3.2](https://etheses.whiterose.ac.uk/id/eprint/30536/1/Huxley__Owen_170198492__Corrections_%20%282%29.pdf)
gives the representative-yield and capacity-scaling equations used for
national PV estimation. It requires a representative sample of site-level PV
readings and plant metadata; those inputs are not in our extracted national
series. Sheffield Solar also describes the operational
[PV_Live service](https://www.solar.sheffield.ac.uk/pvlive/).

**Proposed next modelling step:** extract the same prior-noon issue from the
2024 and 2025 NESO forecast archives, pair all periods with estimated outturn,
and test whether a simple bias correction improves the raw forecast on later
months. Fit the forecast residual's daylight autocorrelation and tail
distribution for Monte Carlo supply-risk scenarios. The existing 20%
solar-error parameter in `src/balancingConfig.m` is provisional and should be
replaced by this fitted distribution before interpreting system reliability
results.

## References for the report

The implemented model draws its **capacity-normalised, national aggregation
perspective** from references 1–2. The seasonal smoothing window and empirical
monthly amplitude sampling are our own simplified statistical choices.
References 3–4 are physical-model background and are **not implemented**.
References 5–7 document the data and the status of the PV outturn estimates.

1. Huxley, O. T., Taylor, J., Everard, A., Briggs, J., Tilley, K., Harwood,
   J., & Buckley, A. (2022). “The uncertainties involved in measuring national
   solar photovoltaic electricity generation.” *Renewable and Sustainable
   Energy Reviews*, 156, 112000.
   [https://doi.org/10.1016/j.rser.2021.112000](https://doi.org/10.1016/j.rser.2021.112000).
   **Used for:** GB-wide PV yield and capacity scaling context.
2. Huxley, O. T. (2021). *Measuring the uncertainty associated with estimating
   national photovoltaic electricity generation: A Great Britain case study*.
   PhD thesis, University of Sheffield, §3.2.
   [University repository](https://etheses.whiterose.ac.uk/id/eprint/30536/).
   **Used for:** Detailed description of the PV_Live national upscaling method;
   our model does not reproduce its site-level sampling.
3. Dobos, A. P. (2014). *PVWatts Version 5 Manual*. National Renewable Energy
   Laboratory, NREL/TP-6A20-62641.
   [https://doi.org/10.2172/1158421](https://doi.org/10.2172/1158421).
   **Background only:** Irradiance- and temperature-based physical PV model.
4. De Soto, W., Klein, S. A., & Beckman, W. A. (2006). “Improvement and
   validation of a model for photovoltaic array performance.” *Solar Energy*,
   80(1), 78–88.
   [https://doi.org/10.1016/j.solener.2005.06.010](https://doi.org/10.1016/j.solener.2005.06.010).
   **Background only:** Module-level current–voltage model.
5. National Energy System Operator (NESO). *Historic Demand Data*, 2023–2025
   annual CSV resources.
   [Dataset and field definitions](https://www.neso.energy/data-portal/historic-demand-data).
   **Data source:** Estimated embedded solar generation and capacity.
6. National Energy System Operator (NESO). *Embedded Solar and Wind Forecast
   Archive 2025*.
   [Dataset](https://www.neso.energy/data-portal/embedded-wind-and-solar-forecasts/embedded_solar_and_wind_forecast_archive_2025).
   **Data source:** Four prior-noon forecast examples.
7. Sheffield Solar. *PV_Live: GB solar PV generation estimates*.
   [Project documentation](https://www.solar.sheffield.ac.uk/pvlive/).
   **Data interpretation:** Context for the estimated national PV outturn,
   rather than direct metering of every panel.
