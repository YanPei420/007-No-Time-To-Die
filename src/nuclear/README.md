# Nuclear: aggregate available output

This component represents GB nuclear generation as a slowly changing daily
available output. Nuclear is treated as **non-dispatchable on the balancing
timescale** in this project. An imposed reactor trip can be added as a separate
scenario; its probability is not estimated from the aggregate series.

## Data and reproducibility

Download the FUELHH archives and the DUKES 5.11 workbook first. The
[data setup guide](../../docs/GB_Data_Setup.md) gives the source paths.

```bash
python src/nuclear/extract_station_inventory.py
python src/nuclear/build_model.py
matlab -batch "addpath('src'); runSeparateComponentCheck"
```

The half-hour outturn comes from the local Elexon `FUELHH` `NUCLEAR` files for
2023–25. The annual station inventory is extracted from DESNZ DUKES 5.11,
historical 2023–25 worksheets in the 2026 workbook. It lists **five GB
stations, 5,883 MW installed** in each year: Hartlepool, Heysham 1,
Heysham 2, Torness and Sizewell B. Installed capacity is a nameplate total,
not the actual available MW. The station inventory does not identify which
station caused any change in aggregate FUELHH output.

Sources: [Elexon FUELHH API](https://bmrs.elexon.co.uk/api-documentation/endpoint),
[DESNZ DUKES electricity tables, table 5.11](https://www.gov.uk/government/statistics/electricity-chapter-5-digest-of-united-kingdom-energy-statistics-dukes).

## Model and check

Python `sample_nuclear_day()` and MATLAB `sampleNuclearDay()` draw one observed
**daily median MW**
from that month and holds it constant over the ordinary 48-period day.
`trip_mw` and `trip_period` allow an explicit step loss if an external outage
scenario is supplied. Output is bounded below by zero. The feature file also
records daily energy, within-day variation and maximum half-hour ramp.

The 2023–24 fit contains **725 complete days**; 2025 has **363 held-out
days**. Median daily output moved from **4,527 MW** in the fitting years to
**3,875 MW** in 2025. The model overestimates the 2025 daily level by
**475 MW on average**. On a typical day the 95th percentile deviation from
its own median is only **16 MW**, supporting a flat *within-day* baseline;
however, the 95th percentile of the *daily largest* half-hour ramp is
**466 MW**, so ramps/outages must be handled as distinct events. See
`data/nuclear_daily_levels.png` and `data/summary.json`.

The 2023–24 to 2025 shift is a material limitation: a future study should
condition the baseline on dated plant availability rather than treating the
historical month bank as stationary. The final bank includes all 2023–25
levels for exploratory simulation; the reported check uses 2023–24 only.

For accident probability, **do not infer a forced-outage rate from low
aggregate output**: planned maintenance and unplanned failure are mixed.
NESO's [resource adequacy modelling approach](https://www.neso.energy/document/358111/download#page=18)
models plant failures as random events separately from planned maintenance.
The next input would be dated unit outage records and a justified trip-rate
estimate. The empirical daily-level model and the trip input are our project
choices, not a fitted reactor failure model.
