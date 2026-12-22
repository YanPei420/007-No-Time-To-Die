function [intervals, summary] = runGBMeasuredStateReplay(target, outputFolder)
%RUNGBMEASUREDSTATEREPLAY Replay upward balancing using historical BMU states.
% The model assumes the day-ahead balance is met and dispatches the covered
% online gas units against the ND minus transmission-wind forecast error.

arguments
    target (1,1) string = "2025-01-14"
    outputFolder (1,1) string = ""
end
here = fileparts(mfilename('fullpath'));
src = fileparts(here);
root = fileparts(src);
if outputFolder == "", outputFolder = fullfile(here,'report',target); end
state = loadElexonBMUDay(fullfile(root,'data'),target);
nd = loadDate(fullfile(root,'data','1b-incentive.csv'),target,'Date','Settlement_Period');
w = loadDate(fullfile(src,'wind','data','paired_wind_forecast_errors_2025.csv'),target,'date','period');
solar = loadDate(fullfile(src,'solar_panel','data','neso_embedded_solar_2023_2025.csv'), ...
    target,'settlement_date','settlement_period');
forecastNet = nd.Demand_Forecast - w.transmission_forecast_mw;
actualNet = nd.Demand_Outturn - w.transmission_outturn_mw;
netError = actualNet - forecastNet;
assert(all(isfinite(netError)), 'Forecast and actual net load must be finite.');

gasPath = fullfile(src,'thermal_plant','data','elexon_gas_bmu_snapshot_2025_01_14.csv');
gas = readtable(gasPath,'TextType','string');
isGas = ismember(state.roster.Fuel,["CCGT","OCGT"]);
units = state.roster(isGas,:);
argUp = {'rure_rate1_mw_per_min','rure_rate2_mw_per_min','rure_rate3_mw_per_min'};
argDown = {'rdre_rate1_mw_per_min','rdre_rate2_mw_per_min','rdre_rate3_mw_per_min'};
[found, index] = ismember(units.BMU,gas.bm_unit);
up = zeros(height(units),1);
down = up;
up(found) = 30*minimumRate(gas{index(found),argUp});
down(found) = 30*minimumRate(gas{index(found),argDown});

knownMEL = state.melStartKnownMW(isGas,:);
pnStart = state.pnStartMW(isGas,:);
pnMean = state.pnMeanMW(isGas,:);
online = (pnStart > 0) & isfinite(pnMean) & (knownMEL > 0);
usable = online & (up > 0) & (down > 0);
headroom = zeros(size(pnStart));
% Compare the start-of-interval MEL with the larger of the PN start and mean.
% Units without a positive start PN do not provide upward reserve in this run.
difference = knownMEL - max(pnStart,pnMean);
headroom(usable) = max(0,difference(usable));
assert(any(headroom > 0,'all'), 'No usable online gas headroom is available.');

cost = 65*ones(height(units),1);
cost(units.Fuel == "OCGT") = 110;
one = replay(netError, headroom, up, down, cost, 1);
four = replay(netError, headroom, up, down, cost, 4);

intervals = table(state.timeUTC, (1:48)', nd.Demand_Forecast, nd.Demand_Outturn, ...
    w.transmission_forecast_mw, w.transmission_outturn_mw, w.embedded_outturn_mw, ...
    solar.embedded_solar_mw, forecastNet, actualNet, netError, [0;netError(1:end-1)], ...
    sum(online,1)', sum(usable,1)', sum(headroom,1)', one.activationMW, four.activationMW, ...
    one.reachableMW, four.reachableMW, one.gapMW, four.gapMW, one.excessNeedMW, four.excessNeedMW, ...
    'VariableNames', {'UTC','Period','NDForecastMW','NDOutturnMW','TransmissionWindForecastMW', ...
    'TransmissionWindOutturnMW','EmbeddedWindOutturnMW','EmbeddedSolarOutturnMW', ...
    'NetForecastMW','NetOutturnMW','BalancingNeedMW','NowcastNeedMW','OnlineGasBMUs', ...
    'OnlineGasBMUsWithRates','GasHeadroomMW','ActivationOneMW','ActivationFourMW', ...
    'ReachableOneMW','ReachableFourMW','ResidualOneMW','ResidualFourMW', ...
    'BeyondReachableOneMW','BeyondReachableFourMW'});
summary = table([1;4], 0.5*[sum(one.gapMW);sum(four.gapMW)], ...
    0.5*[sum(one.excessNeedMW);sum(four.excessNeedMW)], ...
    [nnz(one.gapMW>100);nnz(four.gapMW>100)], [nnz(one.excessNeedMW>100);nnz(four.excessNeedMW>100)], ...
    'VariableNames', {'WindowPeriods','ResidualUpwardNeedMWh','BeyondReachableMWh', ...
    'ResidualAbove100MWPeriods','BeyondReachableAbove100MWPeriods'});

if ~isfolder(outputFolder), mkdir(outputFolder); end
saveUnitStates(state,isGas,usable,headroom,four,outputFolder);
writetable(intervals,fullfile(outputFolder,'intervals.csv'));
writetable(summary,fullfile(outputFolder,'summary.csv'));
plotGBMeasuredStateReplay(state,intervals,outputFolder);
disp(summary);
end

function result = replay(errorMW, headroom, up, down, cost, window)
periods = numel(errorMW);
adjustment = zeros(size(headroom));
reachable = zeros(periods,1);
previous = zeros(size(up));
for t = 1:periods
    steps = min(window,periods-t+1);
    cap = headroom(:,t);
    % Rebase supplemental activation when MEL or the underlying PN changes.
    start = min(previous,cap);
    forecast = 0;
    if t > 1, forecast = errorMW(t-1); end
    forecast = forecast*0.75.^(0:steps-1)';
    fleet = struct('minMW',zeros(size(cap)), 'maxMW',cap, ...
        'rampUpMWPerPeriod',up, 'rampDownMWPerPeriod',down, 'marginalCostPerMWh',cost);
    schedule = dispatchWindow(forecast,start,fleet,0.5, ...
        shortageCostPerMWh=10000,surplusCostPerMWh=1);
    previous = schedule.generationMW(:,1);
    accessible = min(cap,start+up);
    assert(all(previous <= accessible+1e-6 & previous >= max(0,start-down)-1e-6), ...
        'Reserve activation violates a current output or ramp limit.');
    assert(abs(sum(previous)+schedule.shortageMW(1)-schedule.surplusMW(1)-forecast(1)) < 1e-5, ...
        'The balancing forecast failed to close.');
    adjustment(:,t) = previous;
    reachable(t) = sum(accessible);
end
result.unitMW = adjustment;
result.activationMW = sum(adjustment,1)';
result.reachableMW = reachable;
result.gapMW = max(0,errorMW-result.activationMW);
result.excessNeedMW = max(0,errorMW-result.reachableMW);
end

function saveUnitStates(state,gas,included,headroom,trace,folder)
units = height(state.roster);
unitIndex = repmat((1:units)',48,1);
t = repelem(state.timeUTC,units);
period = repelem((1:48)',units);
eligible = false(units,48);
eligible(gas,:) = included;
head = zeros(units,48);
head(gas,:) = headroom;
activation = zeros(units,48);
activation(gas,:) = trace.unitMW;
out = table(t,period,state.roster.BMU(unitIndex),state.roster.Fuel(unitIndex), ...
    state.melMeanMW(:),state.melStartKnownMW(:),state.melUpdatedAfterStart(:), ...
    state.pnMeanMW(:),state.pnStartMW(:),state.meteredMW(:),eligible(:),head(:),activation(:), ...
    'VariableNames', {'UTC','Period','BMU','Fuel','MELMeanMW','MELKnownAtStartMW', ...
    'MELUpdatedAfterStart','PNMeanMW','PNStartMW','MeteredMW','EligibleGas', ...
    'UpwardHeadroomMW','RollingActivationMW'});
writetable(out,fullfile(folder,'unit_states.csv'));
end

function value = minimumRate(rates)
rates(~isfinite(rates) | rates <= 0) = Inf;
value = min(rates,[],2);
value(~isfinite(value)) = 0;
end

function t = loadDate(path,date,dateField,periodField)
options = detectImportOptions(path,'TextType','string');
options = setvartype(options,dateField,'string');
t = readtable(path,options);
t = sortrows(t(t.(dateField) == date,:),periodField);
assert(isequal(t.(periodField),(1:48)'), 'Missing %s periods for %s.', path, date);
end
