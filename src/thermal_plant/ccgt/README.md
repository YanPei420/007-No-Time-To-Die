# CCGT unit model

Use the checked-in declaration tables for the example. The
[data setup guide](../../../docs/GB_Data_Setup.md) describes the original data sources.

`simulateCCGTUnit.m` accepts a 48-period **operator command**, a dated Elexon
BMU declaration, and an explicit initial operating state. The shared
minute-grid solver applies that unit's MEL (available maximum), SEL (minimum
stable export), declared run-up/run-down rates, and minimum zero/non-zero
times. A CCGT can be dispatched while online; a start from zero also needs its
declared notice-to-deviate-from-zero interval. The model is an operational
dispatch envelope, not a detailed gas/steam thermodynamic model.

Example: Elexon `T_CARR-1`, Carrington unit 1, at 09:30 UTC on 14 January
2025: MEL 443 MW, SEL 176 MW, conservative declared run-up 15.7 MW/min,
run-down 16.4 MW/min, MZT 240 min, MNZT 360 min, NDZ 55 min. Carrington's
**site** capacity is 884 MW in DESNZ DUKES May 2025; the site contains more
than this BMU, so the two quantities must not be interchanged. The raw
declarations and retrieval URLs are in `../data/elexon_unit_parameters_2025_01_14.json`.

The solver currently uses the slowest positive rate among a BMU's up to three
declared operating-range segments. This is conservative and does not implement
the exact piecewise ramp curve. In an accident-probability simulation, use a
time-matched MEL and initial commitment, and test sensitivity to unavailable
units. One dated declaration cannot represent a whole year.
`../loadGasBMUSnapshot.m` accepts any complete CCGT BMU in the wider dated
parameter audit; it leaves DUKES site capacity unknown until a station-to-BMU
match is verified.

Sources: [DESNZ DUKES 5.11](https://www.gov.uk/government/statistics/electricity-chapter-5-digest-of-united-kingdom-energy-statistics-dukes),
[Elexon RURE](https://bmrs.elexon.co.uk/api-documentation/endpoint/datasets/RURE),
[Elexon RDRE](https://bmrs.elexon.co.uk/api-documentation/endpoint/datasets/RDRE),
[Elexon SEL](https://www.elexon.co.uk/bsc/glossary/stable-export-limit/),
[Elexon MEL](https://www.elexon.co.uk/bsc/glossary/maximum-export-limit/).
