function [intervals, summary] = runGBControllerExample(targets, options)
%RUN GBCONTROLLEREXAMPLE Exercise rolling dispatch on a dated GB trace.
% Previous-week background supply and fixed gas availability are modelling
% assumptions. See README for the ND boundary and the scoring limitations.

arguments
    targets string = "2025-01-14"
    options.capacityBasis (1,1) string {mustBeMember(options.capacityBasis, ["installed", "snapshot"])} = "installed"
    options.availabilityFraction (2,1) double {mustBeInRange(options.availabilityFraction, 0, 1)} = [1; 1]
    options.forcedOutageMW (2,48) double {mustBeFinite, mustBeNonnegative} = zeros(2,48)
    options.tripOutputLossMW (2,48) double {mustBeFinite, mustBeNonnegative} = zeros(2,48)
    options.inputSource (1,1) string {mustBeMember(options.inputSource, ["tables", "raw"])} = "tables"
end
mustBeNonempty(targets);
root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
src = fullfile(root, 'src');
nd = readDates(fullfile(root, 'data', '1b-incentive.csv'), 'Date');
if options.inputSource == "raw"
    [w, g, n] = loadGBControllerRawInputs(fullfile(root, 'data'));
else
    w = readDates(fullfile(src, 'wind', 'data', 'paired_wind_forecast_errors_2025.csv'), 'date');
    g = readDates(fullfile(src, 'thermal_plant', 'data', 'thermal_halfhour_2023_2025.csv'), 'date');
    n = readDates(fullfile(src, 'nuclear', 'data', 'nuclear_daily_level_bank_2023_2025.csv'), 'date');
end
snapshot = getSnapshotLimits(src);
if options.capacityBasis == "installed"
    inventory = readtable(fullfile(src, 'thermal_plant', 'data', ...
        'dukes_gb_thermal_stations_2023_2026.csv'), 'TextType', 'string');
end
dailyIntervals = cell(numel(targets), 1);
dailySummary = cell(numel(targets), 1);
for k = 1:numel(targets)
    fleet = snapshot;
    if options.capacityBasis == "installed"
        fleet.maxMW = getInstalledMW(inventory, str2double(extractBefore(targets(k), 5)));
    end
    fleet.maxMW = fleet.maxMW .* options.availabilityFraction;
    % Per-MW ramp capability is an illustrative proxy from the Elexon sample.
    fleet.rampUpMWPerPeriod = snapshot.rampUpMWPerPeriod ./ snapshot.maxMW .* fleet.maxMW;
    fleet.rampDownMWPerPeriod = snapshot.rampDownMWPerPeriod ./ snapshot.maxMW .* fleet.maxMW;
    [dailyIntervals{k}, dailySummary{k}] = replayDay(targets(k), nd, w, g, n, fleet, options);
end
intervals = vertcat(dailyIntervals{:});
summary = vertcat(dailySummary{:});
disp(summary);
end

function [intervals, summary] = replayDay(target, nd, w, g, n, fleet, options)
date = datetime(target, 'InputFormat', 'yyyy-MM-dd', 'Format', 'yyyy-MM-dd');
reference = string(date - caldays(7));
prior = string(date - caldays(1));

ndTarget = getDay(nd, target, 'Date', 'Settlement_Period');
ndReference = getDay(nd, reference, 'Date', 'Settlement_Period');
wTarget = getDay(w, target, 'date', 'period');
wReference = getDay(w, reference, 'date', 'period');
gReference = getDay(g, reference, 'date', 'period');
gPrior = getDay(g, prior, 'date', 'period');
referenceNuclearMW = getNuclearLevel(n, reference);
forecastNuclearMW = getNuclearLevel(n, prior);
targetNuclearMW = getNuclearLevel(n, target);

% Historical ND uses embedded wind/solar implicitly. Estimate the rest of
% the supply from last week's same weekday and hold it fixed in both runs.
otherMW = ndReference.Demand_Outturn - wReference.transmission_outturn_mw ...
    - referenceNuclearMW - gReference.ccgt_mw - gReference.ocgt_mw;
dayAheadMW = ndTarget.Demand_Forecast - wTarget.transmission_forecast_mw ...
    - forecastNuclearMW - otherMW;
realizedMW = ndTarget.Demand_Outturn - wTarget.transmission_outturn_mw ...
    - targetNuclearMW - otherMW;

% An illustrative nowcast uses only the last completed period's observed
% demand and wind forecast errors. Future columns retain the prior forecast.
residualMW = (ndTarget.Demand_Outturn - ndTarget.Demand_Forecast) ...
    - (wTarget.transmission_outturn_mw - wTarget.transmission_forecast_mw);
forecastMW = NaN(48, 4);
for t = 1:48
    active = t:min(t + 3, 48);
    forecastMW(t, 1:numel(active)) = dayAheadMW(active)';
    if t > 1, forecastMW(t, 1) = forecastMW(t, 1) + residualMW(t-1); end
end

initialMW = [gPrior.ccgt_mw(end); gPrior.ocgt_mw(end)];
assert(all(initialMW <= fleet.maxMW), 'Previous gas output exceeds the proxy fleet available MW.');
one = runRollingDispatch(forecastMW(:, 1), realizedMW, initialMW, fleet, 0.5, ...
    shortageCostPerMWh=10000, surplusCostPerMWh=1, ...
    forcedOutageMW=options.forcedOutageMW, tripOutputLossMW=options.tripOutputLossMW);
four = runRollingDispatch(forecastMW, realizedMW, initialMW, fleet, 0.5, ...
    shortageCostPerMWh=10000, surplusCostPerMWh=1, ...
    forcedOutageMW=options.forcedOutageMW, tripOutputLossMW=options.tripOutputLossMW);

tol = 1e-6;
for trace = {one, four}
    r = trace{1};
    changes = diff([initialMW, r.generationMW], 1, 2) + r.forcedLossOfOutputMW;
    balance = sum(r.generationMW, 1)' + r.shortageMW - r.surplusMW;
    assert(all(abs(balance - realizedMW) < tol));
    assert(all(changes <= fleet.rampUpMWPerPeriod + tol, 'all'));
    assert(all(changes >= -fleet.rampDownMWPerPeriod - tol, 'all'));
    assert(all(r.generationMW >= -tol & r.generationMW <= r.availableMaxMW + tol, 'all'));
    assert(all(sum(r.generationMW, 1)' <= r.reachableCapacityMW + tol));
end
oneBeyondReachMW = max(0, realizedMW - one.reachableCapacityMW);
fourBeyondReachMW = max(0, realizedMW - four.reachableCapacityMW);
intervals = table(repmat(target,48,1), (1:48)', dayAheadMW, forecastMW(:, 1), realizedMW, ...
    four.generationMW(1,:)', four.generationMW(2,:)', ...
    one.shortageMW, four.shortageMW, four.plannedShortageMW, four.reachableCapacityMW, fourBeyondReachMW, ...
    sum(four.forcedLossOfOutputMW, 1)', ...
    'VariableNames', {'Date','Period','DayAheadNetLoadMW','NowcastNetLoadMW','RealizedNetLoadMW', ...
    'CCGTMW','OCGTMW','OnePeriodGapMW','FourPeriodGapMW','FourPeriodForecastShortageMW', ...
    'FourPeriodReachableCapacityMW','FourPeriodGapAboveReachableCapacityMW','FourPeriodTripLossMW'});
summary = table(repmat(target,2,1), [1;4], [one.unservedMWh;four.unservedMWh], ...
    [nnz(one.shortageMW > 100);nnz(four.shortageMW > 100)], ...
    0.5 * [sum(oneBeyondReachMW);sum(fourBeyondReachMW)], ...
    [nnz(oneBeyondReachMW > 100);nnz(fourBeyondReachMW > 100)], ...
    [max(one.shortageMW);max(four.shortageMW)], repmat(fleet.maxMW(1),2,1), repmat(fleet.maxMW(2),2,1), ...
    'VariableNames', {'Date','WindowPeriods','PositiveScheduleGapMWh','PeriodsWithGapAbove100MW', ...
    'GapAboveReachableCapacityMWh','PeriodsAboveReachableCapacityBy100MW','PeakGapMW','CCGTCeilingMW','PeakingCeilingMW'});
end

function t = readDates(path, dateField)
options = detectImportOptions(path, 'TextType', 'string');
options = setvartype(options, dateField, 'string');
t = readtable(path, options);
end

function day = getDay(t, date, dateField, periodField)
day = sortrows(t(t.(dateField) == date, :), periodField);
assert(isequal(day.(periodField), (1:48)'), 'Expected 48 ordered periods for %s.', date);
end

function output = getNuclearLevel(t, date)
output = t.median_output_mw(t.date == date);
assert(isscalar(output) && isfinite(output), 'Missing nuclear level for %s.', date);
end

function cap = getInstalledMW(inventory, year)
gb = inventory(inventory.inventory_year == year & inventory.country ~= "Northern Ireland", :);
ccgt = gb.model_class == "CCGT";
gasSingleCycle = gb.model_class == "SINGLE_CYCLE" & gb.primary_fuel == "Natural Gas";
assert(any(ccgt) && any(gasSingleCycle), 'Missing GB installed capacity for %d.', year);
cap = [sum(gb.installed_capacity_mw(ccgt)); sum(gb.installed_capacity_mw(gasSingleCycle))];
end

function fleet = getSnapshotLimits(src)
t = readtable(fullfile(src, 'thermal_plant', 'data', 'elexon_gas_bmu_snapshot_2025_01_14.csv'), ...
    'TextType', 'string');
up = t{:, {'rure_rate1_mw_per_min','rure_rate2_mw_per_min','rure_rate3_mw_per_min'}};
down = t{:, {'rdre_rate1_mw_per_min','rdre_rate2_mw_per_min','rdre_rate3_mw_per_min'}};
up(up <= 0 | ~isfinite(up)) = Inf;
down(down <= 0 | ~isfinite(down)) = Inf;
up = min(up, [], 2);
down = min(down, [], 2);
mel = t.mel_mw_at_2025_01_14_0930;
usable = isfinite(up) & isfinite(down) & isfinite(mel) & mel > 0 & ...
    isfinite(t.sel_mw) & t.sel_mw <= mel & isfinite(t.mzt_min) & ...
    isfinite(t.mnzt_min) & isfinite(t.ndz_min);
fleet.minMW = [0; 0];
fleet.maxMW = zeros(2,1);
fleet.rampUpMWPerPeriod = zeros(2,1);
fleet.rampDownMWPerPeriod = zeros(2,1);
fleet.marginalCostPerMWh = [65; 110]; % Illustrative GBP/MWh, held across comparisons.
classes = ["CCGT", "OCGT"];
for k = 1:2
    rows = usable & t.fuel_type_reference_2026 == classes(k);
    assert(any(rows), 'Missing %s proxy fleet.', classes(k));
    fleet.maxMW(k) = sum(mel(rows));
    fleet.rampUpMWPerPeriod(k) = sum(min(mel(rows), 30 * up(rows)));
    fleet.rampDownMWPerPeriod(k) = sum(min(mel(rows), 30 * down(rows)));
end
end
