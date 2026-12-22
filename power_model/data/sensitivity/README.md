# Does heavier-tailed forecast error change the plan?

In **seven of eight** comparisons, Gaussian (B1) and Student-t (B2)
searches select the same plan. The exception is S4 on 25 May with search
seed 1. Under B2 it selects a higher-power battery with more energy but
shorter duration. Seed 3 selects the original battery under both laws.

## Reproduce the experiment

Unzip the [NESO inputs](../../README.md) in the repository's top-level
`data/` folder. From `power_model/`, run the following in MATLAB.

```matlab
prepareNESO('../data', 'gb_data.csv')
T = runSensitivity(config(), fullfile('data','sensitivity'), [1 3]);
```

Skip the first line if the NESO file is ready. Use `tempname` as the
second argument to keep the archived outputs intact. Calling
`runSensitivity()` alone uses only the default search seed and rewrites
the settings file. [runSensitivity.m](../../runSensitivity.m) runs
independently of `main`, which evaluates existing plans under B2.
This experiment also **reselects** plans under B2.

## How to compare rows

Each search uses 2,000 scenarios. The two selected plans are then scored
on the same 500 fresh scenarios within each evaluation law (seed 2).
The case days are 9 January 2025 (winter peak) and 25 May 2025 (low net
demand). The [settings](experiment_settings.json) record the fitted
degrees of freedom, seeds, scenario counts and value of lost load.

- In the results for [seed 1](sensitivity_results_seed1.csv) and [seed 3](sensitivity_results_seed3.csv), each file has 16 rows. Hold `selectedUnder` fixed and change `evaluatedUnder` to stress-test one plan. Hold `evaluatedUnder` fixed and change `selectedUnder` to compare the two plans.
- Power and reserve are in MW, energy in MWh and daily cost in thousands of pounds. LOLP is a fraction of half-hours with more than 100 MW unserved. EENS and curtailment are in MWh/day. The CI columns give approximate 95% half-widths.
- The paired differences for [seed 1](paired_differences_seed1.csv) and [seed 3](paired_differences_seed3.csv) each contain eight rows. The sign is **B2-selected cost minus B1-selected cost**. A negative mean favours B2 selection.

## May S4, search seed 1

| Selection law | Battery | Mean cost under B1 (£k/day) | Mean cost under B2 (£k/day) | EENS under B2 (MWh/day) |
|---|---|---:|---:|---:|
| B1 | 8 GW / 64 GWh | 5,543.56 | 5,932.73 | 73.29 |
| B2 | 12 GW / 72 GWh | 5,698.39 | 5,906.21 | 34.69 |

The paired change in mean daily cost is **+£154.83k ± £47.89k** under
B1 and **−£26.53k ± £254.15k** under B2. The B2 interval includes zero,
so the mean saving is uncertain. [pairedTest.m](../../pairedTest.m)
uses a normal approximation for the mean interval. The Wilcoxon p-value
in these rows tests signed ranks and answers a different question.
