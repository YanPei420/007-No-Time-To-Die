# OCGT unit model

Use the checked-in declaration tables for the example. The
[data setup guide](../../../docs/GB_Data_Setup.md) describes the original data sources.

`simulateOCGTUnit.m` has its own data-backed unit interface. Unlike a sampled
solar output, an OCGT may remain at zero and respond to an operator command.
The model requires an explicit initial on/off state. From zero, it enforces the
BMU's declared minimum zero time and notice-to-deviate-from-zero, then applies
the declared run-up rate. Once running, it respects the minimum non-zero time
before a zero-output request can stop it. A brief sub-SEL trajectory during
startup/shutdown represents a transition, not stable operation.

Example: Elexon `E_BURGH-1`, Burghfield, at 09:30 UTC on 14 January 2025:
MEL 45 MW, SEL 35 MW, conservative run-up 6.5 MW/min, run-down 7.5 MW/min,
MZT 60 min, MNZT 120 min, NDZ 13 min. DESNZ DUKES lists **site installed
capacity** as 50 MW in May 2025. `E_CHICK-1` has the same retrieved parameter
values for this snapshot. These are individual examples, not assumed values
for every OCGT.

DUKES calls this station class "single cycle"; that broader category includes
some oil-fired and engine sites, so its national capacity total is not a clean
one-to-one equivalent of Elexon's OCGT fuel-type outturn. The current model
uses BMUs explicitly classified `OCGT` by Elexon for its unit examples.

NDZ is an operational notice parameter, not a measured mechanical startup
time. MZT/MNZT concern accepted Balancing Mechanism actions. Site commitment
and availability must still be supplied to the simulator.
`../loadGasBMUSnapshot.m` can load other OCGT BMUs with complete dated
declarations, without inventing missing values or site matches.

Sources: [DESNZ DUKES 5.11](https://www.gov.uk/government/statistics/electricity-chapter-5-digest-of-united-kingdom-energy-statistics-dukes),
[Elexon NDZ definition](https://bscdocs.elexon.co.uk/bsc-module/category-3-documents/loss-of-load-probability-calculation-methodolgy-statement),
[Elexon MZT](https://www.elexon.co.uk/bsc/glossary/minimum-zero-time/),
[Elexon MNZT](https://www.elexon.co.uk/bsc/glossary/minimum-non-zero-time/).
