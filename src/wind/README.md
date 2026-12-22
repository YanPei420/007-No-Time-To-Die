# Wind: embedded and transmission-connected generation

The wind component keeps two accounting groups separate. **Embedded wind** is
estimated in NESO Historic Demand Data and reduces National Demand (ND).
**Transmission-connected wind** is separately metered in Elexon FUELHH
`WIND` and belongs on the generation side of an ND balance. Their 2025
day-ahead forecast errors are sampled as a paired **whole-day** path, retaining
their temporal and cross-category relationship.

## Data and reproducibility

To rebuild the wind data, download the NESO historic demand and Elexon
FUELHH files listed in the [data setup guide](../../docs/GB_Data_Setup.md).
The [2025 joint error table](../joint_forecast_errors/data/model_ready_errors_2025.csv)
is already in the repository. Run these commands from the repository root.

```bash
python src/wind/fetch_transmission_forecast.py
python src/wind/build_model.py
matlab -batch "addpath('src'); runSeparateComponentCheck"
```

If you change the underlying NESO inputs, [regenerate the joint table](../joint_forecast_errors/README.md)
before running `build_model.py`. To check the existing wind samples without
rebuilding them, run only the last command.

`fetch_transmission_forecast.py` caches 17,520 rows from NESO's historic
national day-ahead transmission wind forecast in
`data/gb/raw/neso/day-ahead-wind-forecast/`. The embedded wind outturn and
capacity are read from local NESO Historic Demand Data 2023–25; transmission
outturn from local Elexon FUELHH `WIND`; embedded forecasts from the screened
2025 paired archive in `../joint_forecast_errors/`. The modules produce
`data/daily_wind_features_2023_2025.csv` (1,088 complete paired outturn days),
`data/paired_wind_forecast_errors_2025.csv`,
`data/wind_distribution_check_q4_2025.csv`, `data/summary.json` and
`data/wind_q4_distribution_check.png`.

Sources: [NESO historic day-ahead wind forecasts](https://www.neso.energy/data-portal/day-ahead-wind-forecast/historic_day_ahead_wind_forecasts),
[NESO Historic Demand Data](https://www.neso.energy/data-portal/historic-demand-data),
[NESO embedded wind/solar forecast archive](https://www.neso.energy/data-portal/embedded-wind-and-solar-forecasts),
[Elexon FUELHH API](https://bmrs.elexon.co.uk/api-documentation/endpoint).
Elexon's [fuel-code definition](https://www.elexon.co.uk/documents/groups/isg/2022-meetings-isg/253-may/isg253-04b-cp1562-neta-idd-part-1-redline-text-v49/#page=98)
defines `WIND` as power park modules metered by the transmission operator.

## Model and check

Python `sample_wind_day()` and MATLAB `sampleWindDay()` accept both published
48-period forecasts and their
capacity paths. It draws a **same-date pair** of embedded and transmission
error paths from the archive, adds the errors to the supplied forecasts, and
clips each output to `[0, capacity]`. This is a simple empirical scenario
model, not a point forecast or a turbine physics model. The report feature
table records energy, embedded capacity factor and half-hour ramps. Whole-day
paths are used because independent half-hour noise destroys realistic
persistence. Scenario construction and temporal dependence are discussed by
[Olauson et al., *Applied Energy* (2020)](https://www.sciencedirect.com/science/article/pii/S0306261920304980);
our paired resampling and clipping are project choices.

The live NESO historical wind forecast resource has **48 ordinary dates**
where its `Forecast_Timestamp` is not the preceding day (several show 2026
timestamps for 2025 targets). Those dates are excluded rather than treated as
valid day-ahead forecasts. After joining with the joint embedded archive and
outturn, **311 complete 2025 days** remain. January–September supplies 265
fit days; October–December supplies 46 held-out days. On the held-out periods,
embedded wind forecast MAE is **233 MW**; transmission wind forecast MAE is
**1,854 MW** and its 95th percentile absolute error is **4,865 MW**. The
scenario mean daily energy differs from the 2025 outturn by **−0.89 GWh** for
embedded and **+9.45 GWh** for transmission wind. This Q4 check is limited by
the excluded dates and the small remaining October–November sample.
The exported MATLAB scenario bank includes all 311 valid days after this
chronological check; the statistics above use only the earlier 265-day fit.

For the combined risk model, use the **same source date** for the wind error
pair and the demand/solar joint errors. Drawing the wind and demand paths
separately would erase observed weather dependence. Embedded wind must appear
only once in the ND-to-underlying-demand accounting identity described in
[`../joint_forecast_errors/README.md`](../joint_forecast_errors/README.md).
