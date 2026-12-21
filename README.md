# Modelling_and_Simulation
Year 2 Term 1

Raw electricity data downloaded into `data/gb/raw/` and API probes in
`data/gb/metadata/` are local caches and are not stored in Git. The source
catalog is in `data/gb/source_catalog.json`; `scripts/download_gb_data.py`
downloads the Elexon archives used by the models. Processed model inputs and
results are kept under `src/`.

## Running the power system model (MATLAB)

The project's model is in `power_model/`. Its [README](power_model/README.md)
gives the steps for running it from a fresh copy of this repository: unzip
the two data files in `data/`, then in MATLAB, from `power_model/`, run
`prepareNESO('../data', 'gb_data.csv')` followed by `main`. Base MATLAB
R2020b or later, no toolboxes.
