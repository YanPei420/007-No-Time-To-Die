# Joint day-ahead errors for 2025

The [wind preprocessing script](../wind/build_model.py) reads the checked-in
[joint error table](data/model_ready_errors_2025.csv) directly. It contains
17,232 half-hourly records across 359 complete days.

## Optional regeneration

To rebuild the table from the three NESO files in `data/`, follow the
[data setup guide](../../docs/GB_Data_Setup.md) and run from the repository root:

```matlab
addpath('src/joint_forecast_errors')
[errors, audit] = buildJointForecastErrors;
```

The builder pairs the demand, estimated embedded wind and estimated embedded
solar series by settlement date and period. The embedded archive supplies the
last issue by 09:00 UTC on the preceding day. The model-ready table keeps
complete 48-period days and drops entire days when the selected embedded
forecast is more than 24 hours older than that gate. Running the builder
overwrites the tracked table and writes quality statistics to the local
file `data/audit_2025.json`, which Git ignores.

The three published data sources have 17,472 matched half-hours and yield
359 complete days after screening. Errors are outturn minus forecast, in MW.
The data use the following accounting convention:

```text
underlying demand proxy = National Demand + embedded wind + embedded solar
underlying demand error = ND error + embedded wind error + embedded solar error
```

When simulating the underlying proxy and embedded generation together, take
all three error paths from the same source date. Across the screened rows,
ND error standard deviation is about 910 MW. Combining the same three
component variances with zero covariance gives about 1,072 MW. These are
descriptive calculations for this archive. The integrated comparison in
[`power_model/`](../../power_model/README.md) has its own data preparation and
error model.
