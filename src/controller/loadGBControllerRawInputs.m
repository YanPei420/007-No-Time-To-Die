function [wind, gas, nuclear] = loadGBControllerRawInputs(dataRoot)
%LOADGBCONTROLLERRAWINPUTS Build the 2025 replay inputs in MATLAB.
% Inputs are the local Elexon and NESO archives under data/.

arguments
    dataRoot (1,1) string
end

temp = tempname;
mkdir(temp);
cleanup = onCleanup(@() rmdir(temp, 's')); %#ok<NASGU>
fuelPath = fullfile(dataRoot, 'gb', 'raw', 'elexon', 'fuelhh');
archives = fullfile(fuelPath, compose("2025-%02d.json.gz", 1:12));
assert(all(isfile(archives)), 'Expected 12 FUELHH monthly archives for 2025 in %s.', fuelPath);
monthly = cell(numel(archives), 1);
types = ["WIND", "CCGT", "OCGT", "COAL", "NUCLEAR"];
for k = 1:numel(archives)
    path = gunzip(archives(k), temp);
    records = jsondecode(fileread(path{1}));
    keep = ismember(string({records.fuelType}), types);
    records = records(keep);
    monthly{k} = table(string({records.settlementDate})', [records.settlementPeriod]', ...
        string({records.fuelType})', [records.generation]', ...
        'VariableNames', {'date','period','fuel','powerMW'});
    delete(path{1});
end
fuel = vertcat(monthly{:});
assert(height(unique(fuel(:, {'date','period','fuel'}))) == height(fuel), ...
    'Duplicate FUELHH date/period/fuel records.');
fuel = unstack(fuel, 'powerMW', 'fuel');

gas = ordinaryDays(fuel, all(isfinite(fuel{:,{'CCGT','OCGT','COAL'}}) & ...
    fuel{:,{'CCGT','OCGT','COAL'}} >= 0, 2));
groups = findgroups(gas.date);
normalGas = splitapply(@(p) all(abs(diff(p)) <= 5000), gas.CCGT, groups);
gas = gas(normalGas(groups), {'date','period','CCGT','OCGT'});
gas = renamevars(gas, {'CCGT','OCGT'}, {'ccgt_mw','ocgt_mw'});

nuclear = ordinaryDays(fuel, isfinite(fuel.NUCLEAR));
[groups, dates] = findgroups(nuclear.date);
nuclear = table(dates, splitapply(@median, nuclear.NUCLEAR, groups), ...
    'VariableNames', {'date','median_output_mw'});

txPath = fullfile(dataRoot, 'gb', 'raw', 'neso', 'day-ahead-wind-forecast', ...
    'historic_day_ahead_wind_2025.csv');
tx = readDates(txPath, {'Date','Forecast_Timestamp'});
tx = renamevars(tx, {'Date','Settlement_period','Incentive_forecast','Capacity','Forecast_Timestamp'}, ...
    {'date','period','transmission_forecast_mw','transmission_capacity_mw','transmission_forecast_issued'});
previous = datetime(tx.date, 'InputFormat','yyyy-MM-dd', 'Format','yyyy-MM-dd') - caldays(1);
tx = ordinaryDays(tx, extractBefore(tx.transmission_forecast_issued, 11) == string(previous) ...
    & isfinite(tx.transmission_forecast_mw));

unzip(fullfile(dataRoot, 'embedded_archive_2025_dayahead.zip'), temp);
unzip(fullfile(dataRoot, 'demanddata_2025.csv.zip'), temp);
embedded = readDates(fullfile(temp, 'embedded_archive_2025_dayahead.csv'), {'SETTLEMENT_DATE','Forecast_Datetime'});
embedded.date = extractBefore(embedded.SETTLEMENT_DATE, 11);
embedded.period = embedded.SETTLEMENT_PERIOD;
cutoff = datetime(embedded.date, 'InputFormat','yyyy-MM-dd', 'TimeZone','UTC') - caldays(1) + hours(9);
issued = datetime(embedded.Forecast_Datetime, 'InputFormat',"yyyy-MM-dd'T'HH:mm:ss'Z'", 'TimeZone','UTC');
age = hours(cutoff - issued);
embedded = ordinaryDays(embedded, age >= 0 & age <= 24 ...
    & isfinite(embedded.EMBEDDED_WIND_FORECAST) & isfinite(embedded.EMBEDDED_SOLAR_FORECAST));
historic = readDates(fullfile(temp, 'demanddata_2025.csv'), {'SETTLEMENT_DATE'});
historic.date = extractBefore(historic.SETTLEMENT_DATE + "T", 11);
historic.period = historic.SETTLEMENT_PERIOD;
historic = ordinaryDays(historic, isfinite(historic.EMBEDDED_WIND_GENERATION) ...
    & isfinite(historic.EMBEDDED_SOLAR_GENERATION));
nd = readDates(fullfile(dataRoot, '1b-incentive.csv'), {'Date'});
nd.date = nd.Date;
nd.period = nd.Settlement_Period;
nd = ordinaryDays(nd, startsWith(nd.date, "2025-") & isfinite(nd.Demand_Forecast) & isfinite(nd.Demand_Outturn));

outturn = ordinaryDays(fuel, isfinite(fuel.WIND));
outturn = renamevars(outturn, 'WIND', 'transmission_outturn_mw');
wind = innerjoin(tx, outturn(:, {'date','period','transmission_outturn_mw'}), 'Keys', {'date','period'});
wind = innerjoin(wind, embedded(:, {'date','period','EMBEDDED_WIND_FORECAST'}), 'Keys', {'date','period'});
wind = innerjoin(wind, historic(:, {'date','period','EMBEDDED_WIND_GENERATION'}), 'Keys', {'date','period'});
wind = innerjoin(wind, nd(:, {'date','period'}), 'Keys', {'date','period'});
wind = renamevars(wind, {'EMBEDDED_WIND_FORECAST','EMBEDDED_WIND_GENERATION'}, ...
    {'embedded_forecast_mw','embedded_outturn_mw'});
wind.embedded_error_mw = wind.embedded_outturn_mw - wind.embedded_forecast_mw;
wind.transmission_error_mw = wind.transmission_outturn_mw - wind.transmission_forecast_mw;
end

function t = readDates(path, fields)
options = detectImportOptions(path, 'TextType','string');
options = setvartype(options, fields, 'string');
t = readtable(path, options);
end

function t = ordinaryDays(t, valid)
t = sortrows(t(valid, :), {'date','period'});
groups = findgroups(t.date);
keep = splitapply(@(p) isequal(p, (1:48)'), t.period, groups);
t = t(keep(groups), :);
end
