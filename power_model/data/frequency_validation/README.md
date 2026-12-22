# Frequency solver validation

How closely does the simulated frequency follow the linear swing equation?
For a 1,500 MW loss, the reference nadir rises by **0.2162 Hz** when the
battery responds. The default `ode45` nadir differs from the reference by
less than 0.000023 Hz in either run. This checks numerical accuracy for
one disturbance. It cannot establish how closely the model follows the GB grid.

## Reproduce the experiment

From `power_model/`, use the [NESO input instructions](../../README.md)
to unzip the two archives in the repository's top-level `data/` folder.
Run in MATLAB with default settings. Skip the first two commands if
`results.mat` already contains the matching NESO run.

```matlab
prepareNESO('../data', 'gb_data.csv')
main
S = validateFrequency();
```

[validateFrequency.m](../../validateFrequency.m) reads S3 from the last
case day in `results.mat` and chooses the half-hour with minimum inertia.
For the saved run this is period 27 on 25 May 2025, with H = 1.2573 s.
It applies the same loss with battery response disabled and enabled.
To preserve the files here, use `S = validateFrequency(config(), tempname);`.

## Read the results

[swingSim.m](../../swingSim.m) compares both solvers with the matrix
exponential solution of the linear system, starting at 50 Hz with zero
deviations. All trajectories use the same 3,001 comparison times from
0 to 30 s, spaced by 0.01 s. The nadir is the lowest value on that grid.

| Battery response | Reference nadir (Hz) | Default ode45 nadir (Hz) | Maximum absolute trace error, default ode45 (Hz) |
|---|---:|---:|---:|
| Off | 49.359350 | 49.359373 | 0.0003225 |
| On | 49.575548 | 49.575559 | 0.0002613 |

- [experiment_settings.json](experiment_settings.json) records the disturbance, response parameters, solver tolerances and MATLAB version.
- [validation_summary.json](validation_summary.json) gives the nadirs, inertia and stiffness ratio. Its `maxErrorHz` is the worst trace error across **all** solver and tolerance combinations for that run.
- [solver_accuracy.csv](solver_accuracy.csv) gives 12 comparisons across two battery settings, two solvers (`ode45`, `ode15s`) and three relative tolerances (1e-3, 1e-6, 1e-9). Absolute tolerance is 0.001 times relative tolerance. Compare `nadirErrorHz` with `maxFrequencyErrorHz` to distinguish the minimum from the full trace.
- [eigenvalues.csv](eigenvalues.csv) lists the two active modes without the battery and three with it, including decay times in seconds.
- [solver_work_precision.png](solver_work_precision.png) plots maximum frequency error against function evaluations. This measures solver work independently of machine speed.
