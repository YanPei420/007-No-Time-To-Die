# GB electricity data setup

Run commands from the repository root unless otherwise indicated. The files
tracked in `data/` are sufficient for the integrated simulation and the NESO
joint error table. The component analyses use additional source files in
`data/gb/raw/`, a local cache ignored by Git.

## Integrated simulation and joint errors

The checkout includes `data/1b-incentive.csv`, `data/demanddata_2025.csv.zip`
and `data/embedded_archive_2025_dayahead.zip`. Use the checkout's versions to
reproduce the report numbers. Extract both ZIPs next to `1b-incentive.csv`
before calling `prepareNESO` from `power_model/`.

The [2025 joint error table](../src/joint_forecast_errors/data/model_ready_errors_2025.csv)
is included in the checkout. To regenerate it after changing the NESO inputs,
run the [joint error builder](../src/joint_forecast_errors/README.md).
It extracts the ZIPs into a temporary directory.

## Component studies

| Component | Required inputs | How to get them |
| --- | --- | --- |
| [Demand](../src/demand/README.md) | Historical NESO demand and forecast | Use the tracked `data/1b-incentive.csv`. |
| [Embedded solar](../src/solar_panel/README.md) | NESO historic demand data 2023–25 and solar forecasts | Download the three historic demand CSVs using the URLs and paths in the [source catalog](../data/gb/source_catalog.json). Use the tracked forecast ZIP for the joint errors. The four illustrative prior-noon forecasts are already in the component folder. |
| [Wind](../src/wind/README.md) | NESO historic demand, Elexon `WIND` FUELHH, NESO transmission wind forecast and the joint table | Fetch the three historic demand files and FUELHH archives. Run `src/wind/fetch_transmission_forecast.py` for the transmission forecast. The wind build reads the checked-in joint table automatically. |
| [Nuclear](../src/nuclear/README.md) | Elexon `NUCLEAR` FUELHH and DUKES 5.11 | Fetch FUELHH as below. Download the 2026 DUKES 5.11 workbook with its historical 2023–25 sheets and save it as `data/gb/raw/reference/dukes_5_11_2026.xlsx`. [DESNZ workbook used](https://assets.publishing.service.gov.uk/media/6a6a365b0ddb7e4831c629f3/DUKES_5.11.xlsx) |
| [Thermal](../src/thermal_plant/README.md) | Elexon FUELHH, DUKES 5.11 and BMU declarations | Fetch FUELHH and the same DUKES workbook. The four verified units and wider snapshot ship as processed tables. The component README lists the original scripts for refreshing the declarations. |
| [State replay and fitted forecast](../src/controller/README.md) | Elexon operations and the checked-in component tables | Run the MATLAB downloader below. The measured-state replay also needs the B1610 archive for the replay day. The fitted forecast uses the component tables and the preceding MEL/PN archives. |

The existing FUELHH archive downloader populates the expected cache by
month. It uses Python and `requests` for the legacy preprocessor inputs.

```bash
python scripts/download_gb_data.py --dataset FUELHH --start 2023-01-01 --end 2025-12-31
python scripts/download_gb_data.py --dataset B1610 --start 2025-01-14 --end 2025-01-14
```

## MATLAB operations download and replay

The MATLAB downloader obtains the 2025 MEL, PN and REMIT archives. The
forecast uses MEL and PN. REMIT provides events and revisions for later
outage analysis. Cached downloads can be resumed.

```matlab
addpath('scripts')
downloadElexonOperations
```

To obtain the single B1610 archive for the report replay directly in MATLAB:

```matlab
folder = fullfile('data','gb','raw','elexon','b1610','2025');
if ~isfolder(folder), mkdir(folder); end
file = fullfile(folder,'2025-01-14.json');
api = 'https://data.elexon.co.uk/bmrs/api/v1/datasets/B1610/stream';
websave(file,api,'settlementDateFrom','2025-01-14','settlementDateTo','2025-01-14', ...
    'settlementPeriodFrom',1,'settlementPeriodTo',50,weboptions('Timeout',90));
gzip(file);
```

The report's dated day forecast and replay use the versioned component
tables by default. The controller's optional `inputSource="raw"` small
example needs the twelve 2025 FUELHH archives and the cached 2025 NESO
transmission forecast as well.
