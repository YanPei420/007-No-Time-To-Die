function result = runGBDayOutageRisk(target, options)
%RUNGBDAYOUTAGERISK Sample new forced outages during a fitted 24-hour GB day.
% Condition on the fitted demand, wind and starting availability. Compare
% each outage realization against the same day with no additional failures.

arguments
    target (1,1) string = "2025-12-09"
    options.scenarios (1,1) double {mustBeInteger,mustBePositive} = 50000
    options.seed (1,1) double {mustBeInteger,mustBeNonnegative} = 20251209
    options.shortfallThresholdMW (1,1) double {mustBeFinite,mustBeNonnegative} = 100
    options.gasAvailability (1,1) string {mustBeMember(options.gasAvailability,["central","p10"])} = "central"
    options.forecastFile (1,1) string = ""
    options.outputFolder (1,1) string = ""
end
here = fileparts(mfilename('fullpath'));
src = fileparts(here);
day = datetime(target,'InputFormat','yyyy-MM-dd','TimeZone','Europe/London');
assert(hours(day+caldays(1)-day)==24,'The simulation expects an ordinary GB day.');
dt = 0.5;
periods = 24 / dt;

forecastFile = options.forecastFile;
if forecastFile==""
    forecastFolder = fullfile(here,'report',target+"_forecast");
    forecastFile = fullfile(forecastFolder,'half_hour_forecast.csv');
    if ~isfile(forecastFile)
        runGBDayForecast(target,outputFolder=forecastFolder,verifyOutturn=false);
    end
end
forecast = readtable(forecastFile,'TextType','string','DatetimeType','text');
utc = string(forecast.UTC);
expectedUTC = day + hours((0:periods-1)'*dt);
expectedUTC.TimeZone = 'UTC';
expectedUTC.Format = "yyyy-MM-dd'T'HH:mm:ss'Z'";
assert(isequal(utc,string(expectedUTC)) && isequal(forecast.Period,(1:periods)'), ...
    'The forecast must contain the 48 ordered UTC intervals of the target GB day.');
gasColumns = {'CCGTAvailableMW','OCGTAvailableMW'};
if options.gasAvailability=="p10"
    gasColumns = {'CCGTAvailableP10MW','OCGTAvailableP10MW'};
end
capacityMW = [forecast{:,gasColumns}, forecast.NuclearMW];
residualMW = forecast.NDMW - forecast.TxWindMW - forecast.OtherMW;
assert(all(isfinite(capacityMW) & capacityMW>=0,'all') && all(isfinite(residualMW)), ...
    'The fitted capacity and net demand must be finite.');
initial = min([forecast.CCGTDispatchMW(1), forecast.OCGTDispatchMW(1)],capacityMW(1,1:2))';
[up,down,trainingDays] = gasRamps(src,day);
costs = gbUnitOperatingCosts();
assert(costs.TotalGBPPerMWh(1)<costs.TotalGBPPerMWh(2), ...
    'The controller expects CCGT to precede OCGT in the merit order.');
[units,rates] = outageFleet(src,year(day),costs.Technology);

stream = RandStream('mt19937ar','Seed',options.seed);
startHours = -log1p(-rand(stream,height(units),options.scenarios)) ./ units.HazardPerUpHour;
firstUnavailable = floor(startHours / dt) + 1;
threshold = max(options.shortfallThresholdMW,1e-6);
baseline = dispatchDay(residualMW,capacityMW,initial,up,down,units, ...
    inf(height(units),1),dt,threshold);
sample = dispatchDay(residualMW,capacityMW,initial,up,down,units, ...
    firstUnavailable,dt,threshold);

failed = any(firstUnavailable<=periods,1);
shortfall = sample.PeakShortfallMW>threshold;
baselineShortfall = baseline.PeakShortfallMW>threshold;
counts = [nnz(failed); nnz(shortfall); nnz(failed & shortfall); ...
    nnz(failed & shortfall); nnz(shortfall & ~baselineShortfall)];
trials = [repmat(options.scenarios,3,1); nnz(failed); options.scenarios];
metric = ["AnyNewForcedOutage"; "AnyShortfall"; "OutageAndShortfall"; ...
    "ShortfallGivenOutage"; "ShortfallOnlyWithOutages"];
[lower,upper] = binomial95(counts,trials);
probability = table(metric,counts,trials,counts./trials,lower,upper, ...
    'VariableNames',{'Metric','Events','Trials','Probability','Lower95','Upper95'});

units.SimulatedDailyFaultCount = sum(firstUnavailable<=periods,2);
units.BaselineEnergyMWh = baseline.UnitEnergyMWh;
units.MeanEnergyMWh = sample.UnitEnergyMWh;
unitCosts = costs(units.ClassIndex,:);
unitAccount = costAccount(units.MeanEnergyMWh,units.BaselineEnergyMWh,unitCosts);
units = [removevars(units,{'ClassIndex','BaselineEnergyMWh','MeanEnergyMWh'}),unitAccount];
classMean = zeros(height(costs),1);
classBaseline = classMean;
for k = 1:height(costs)
    selected = unitCosts.Technology==costs.Technology(k);
    classMean(k) = sum(sample.UnitEnergyMWh(selected));
    classBaseline(k) = sum(baseline.UnitEnergyMWh(selected));
end
fleetAccount = [costs(:,{'Technology'}),costAccount(classMean,classBaseline,costs)];
totals = fleetAccount{:,2:end};
fleetAccount(end+1,:) = [{"Total"},num2cell(sum(totals,1))];

halfHour = table(utc,forecast.Period,residualMW, ...
    baseline.MeanMW(:,1),baseline.MeanMW(:,2),baseline.MeanMW(:,3), ...
    sample.MeanMW(:,1),sample.MeanMW(:,2),sample.MeanMW(:,3), ...
    sample.MeanLostMW(:,1),sample.MeanLostMW(:,2),sample.MeanLostMW(:,3), ...
    baseline.MinMarginMW,sample.MinMarginMW,sample.MeanShortfallMW,sample.ShortfallProbability, ...
    'VariableNames',{'UTC','Period','NetRequirementBeforeNuclearMW', ...
    'BaselineCCGTMW','BaselineOCGTMW','BaselineNuclearMW','MeanCCGTMW','MeanOCGTMW','MeanNuclearMW', ...
    'MeanUnavailableCCGTMW','MeanUnavailableOCGTMW','MeanUnavailableNuclearMW', ...
    'BaselineReachableMarginMW','MinSimulatedReachableMarginMW','MeanShortfallMW','ShortfallProbability'});
summary = table(target,options.gasAvailability,options.scenarios,options.seed,options.shortfallThresholdMW, ...
    -expm1(-24*sum(rates.NumUnits.*rates.HazardPerUpHour)), ...
    baselineShortfall,baseline.UnservedMWh,mean(sample.UnservedMWh),max(sample.UnservedMWh), ...
    min(baseline.MinMarginMW),trainingDays,up(1),up(2),down(1),down(2), ...
    'VariableNames',{'Date','GasAvailability','Scenarios','Seed','ShortfallThresholdMW', ...
    'AnalyticAnyOutageProbability','BaselineHasShortfall','BaselineUnservedMWh','ExpectedUnservedMWh','MaxUnservedMWh', ...
    'BaselineMinReachableMarginMW','RampTrainingDays','CCGTUpMWPerPeriod','OCGTUpMWPerPeriod', ...
    'CCGTDownMWPerPeriod','OCGTDownMWPerPeriod'});

folder = options.outputFolder;
if folder==""
    stem = target+"_outage_risk";
    if options.gasAvailability=="p10", stem=stem+"_p10"; end
    folder = fullfile(here,'report',stem);
end
if ~isfolder(folder), mkdir(folder); end
writetable(summary,fullfile(folder,'summary.csv'));
writetable(probability,fullfile(folder,'daily_probabilities.csv'));
writetable(costs,fullfile(folder,'cost_parameters.csv'));
writetable(rates,fullfile(folder,'failure_parameters.csv'));
writetable(fleetAccount,fullfile(folder,'fleet_costs.csv'));
writetable(units,fullfile(folder,'unit_costs_and_faults.csv'));
writetable(halfHour,fullfile(folder,'half_hour_risk.csv'));
result = struct('summary',summary,'probability',probability,'rates',rates, ...
    'costs',costs,'fleetAccount',fleetAccount,'units',units,'halfHour',halfHour);
disp(probability);
disp(fleetAccount);
end

function [units,rates] = outageFleet(src,yearOfDay,technology)
path = fullfile(src,'thermal_plant','data','elexon_gas_bmu_snapshot_2025_01_14.csv');
gas = readtable(path,'TextType','string');
gas = gas(gas.reference_2026_generation_capacity_mw>0 & gas.mel_mw_at_2025_01_14_0930>0,:);
path = fullfile(src,'nuclear','data','nuclear_stations_2023_2025.csv');
nuclear = readtable(path,'TextType','string');
nuclear = nuclear(nuclear.inventory_year==yearOfDay,:);
assert(~isempty(nuclear),'No DUKES nuclear inventory for %d.',yearOfDay);
assert(all(ismember(nuclear.reactor_technology,["AGR","PWR"])),'Unknown reactor technology.');
reactorCount = 1 + (nuclear.reactor_technology=="AGR");
stations = repelem((1:height(nuclear))',reactorCount);
reactorNumber = (1:numel(stations))' - repelem(cumsum(reactorCount)-reactorCount,reactorCount);
labels = [gas.bm_unit; nuclear.station_name(stations)+" / Reactor "+reactorNumber];
types = [gas.fuel_type_reference_2026; repmat("Nuclear",numel(stations),1)];
ratings = [gas.reference_2026_generation_capacity_mw; ...
    nuclear.installed_capacity_mw(stations)./reactorCount(stations)];
[known,group] = ismember(types,technology);
assert(all(known) && numel(unique(labels))==numel(labels),'Invalid outage fleet roster.');
numUnits = accumarray(group,1,[numel(technology),1]);
assert(all(numUnits>0),'Each technology needs a nonempty outage fleet.');
sumRatings = accumarray(group,ratings,[numel(technology),1]);
shares = ratings ./ sumRatings(group);

% NESO Resource Adequacy in the 2030s, Table 13.
forcedOutageFraction = [0.05;0.08;0.05];
durationHours = [60;60;168];
hazard = forcedOutageFraction ./ ((1-forcedOutageFraction).*durationHours);
daily = -expm1(-24*hazard);
rates = table(technology,numUnits,forcedOutageFraction,durationHours,hazard,daily, ...
    'VariableNames',{'Technology','NumUnits','ForcedOutageTimeFraction','MeanDownHours', ...
    'HazardPerUpHour','UnitDailyFaultProbability'});
units = table(labels,types,group,ratings,shares,hazard(group),daily(group), ...
    'VariableNames',{'Unit','Technology','ClassIndex','ReferenceMW','ClassCapacityShare', ...
    'HazardPerUpHour','UnitDailyFaultProbability'});
end

function [up,down,daysUsed] = gasRamps(src,day)
path = fullfile(src,'thermal_plant','data','thermal_halfhour_2023_2025.csv');
history = readtable(path);
dates = datetime(history.date,'TimeZone',day.TimeZone);
sameType = ismember(weekday(dates),[1 7])==ismember(weekday(day),[1 7]);
ordinary = hours(dates+caldays(1)-dates)==24;
history.Date = dates;
eligible = dates>=day-caldays(120) & dates<day & sameType & ordinary;
history = sortrows(history(eligible,:),{'Date','period'});
[group,~] = findgroups(history.Date);
complete = splitapply(@(p,c,o) isequal(p,(1:48)') && all(isfinite(c) & isfinite(o)), ...
    history.period,history.ccgt_mw,history.ocgt_mw,group);
daysUsed = nnz(complete);
assert(daysUsed>=12,'Insufficient complete historical days for the gas ramp limits.');
values = reshape(history{complete(group),{'ccgt_mw','ocgt_mw'}},48,daysUsed,2);
changes = reshape(diff(values,1,1),[],2);
up = zeros(2,1); down = up;
for k = 1:2
    movement = changes(:,k);
    up(k) = prctile(movement(movement>0),99);
    down(k) = prctile(-movement(movement<0),99);
end
assert(all(isfinite([up;down]) & [up;down]>0),'Invalid ramp limits.');
end

function trace = dispatchDay(residualMW,capacityMW,initial,up,down,units,firstUnavailable,dt,threshold)
scenarios = size(firstUnavailable,2);
periods = size(capacityMW,1);
previous = repmat(initial,1,scenarios);
lastShare = ones(2,scenarios);
trace.UnservedMWh = zeros(1,scenarios);
trace.PeakShortfallMW = zeros(1,scenarios);
trace.UnitEnergyMWh = zeros(height(units),1);
trace.MeanMW = zeros(periods,3);
trace.MeanLostMW = zeros(periods,3);
trace.MinMarginMW = zeros(periods,1);
trace.MeanShortfallMW = zeros(periods,1);
trace.ShortfallProbability = zeros(periods,1);
members = arrayfun(@(k) find(units.ClassIndex==k),1:3,'UniformOutput',false);
for t = 1:periods
    available = cellfun(@(ix) firstUnavailable(ix,:)>t,members,'UniformOutput',false);
    share = zeros(3,scenarios);
    for k = 1:3
        share(k,:) = units.ClassCapacityShare(members{k})' * available{k};
    end
    cap = capacityMW(t,:)' .* share;
    % The failed portion of previous output can disappear immediately.
    operating = share(1:2,:);
    prior = min(cap(1:2,:),previous .* (operating ./ max(eps,lastShare)));
    low = max(0,prior-down.*operating);
    high = min(cap(1:2,:),prior+up.*operating);
    gasNeed = residualMW(t)-cap(3,:);
    ccgt = min(high(1,:),max(low(1,:),gasNeed-low(2,:)));
    ocgt = min(high(2,:),max(low(2,:),gasNeed-ccgt));
    generation = [ccgt;ocgt;cap(3,:)];
    shortage = max(0,gasNeed-ccgt-ocgt);
    shortage(shortage<1e-6) = 0;
    trace.PeakShortfallMW = max(trace.PeakShortfallMW,shortage);
    trace.UnservedMWh = trace.UnservedMWh + dt*shortage;
    trace.MeanMW(t,:) = mean(generation,2)';
    trace.MeanLostMW(t,:) = mean(capacityMW(t,:)'-cap,2)';
    trace.MinMarginMW(t) = min(sum(high,1)-gasNeed);
    trace.MeanShortfallMW(t) = mean(shortage);
    trace.ShortfallProbability(t) = mean(shortage>threshold);
    for k = 1:3
        ix = members{k};
        perShare = generation(k,:) ./ max(eps,share(k,:));
        contribution = available{k} * perShare';
        trace.UnitEnergyMWh(ix) = trace.UnitEnergyMWh(ix) + ...
            (dt/scenarios) * units.ClassCapacityShare(ix) .* contribution;
    end
    previous = generation(1:2,:);
    lastShare = operating;
end
assert(abs(sum(trace.UnitEnergyMWh)-dt*sum(trace.MeanMW,'all'))<1e-6, ...
    'Unit energy does not reconcile with fleet generation.');
end

function account = costAccount(energy,baseline,costs)
fuel = energy.*costs.FuelGBPPerMWh;
carbon = energy.*costs.CarbonGBPPerMWh;
variableOM = energy.*costs.VariableOMGBPPerMWh;
baselineCost = baseline.*costs.TotalGBPPerMWh;
total = fuel+carbon+variableOM;
account = table(baseline,energy,baselineCost,fuel,carbon,variableOM,total,total-baselineCost, ...
    'VariableNames',{'BaselineEnergyMWh','MeanEnergyMWh','BaselineVariableCostGBP', ...
    'MeanFuelGBP','MeanCarbonGBP','MeanVariableOMGBP','MeanVariableCostGBP','ChangeInVariableCostGBP'});
end

function [lower,upper] = binomial95(k,n)
% Exact Clopper-Pearson limits, including the zero-count case.
observed = n>0;
lower = nan(size(k));
upper = lower;
lower(observed & k==0) = 0;
upper(observed & k==n) = 1;
take = observed & k>0;
lower(take) = betaincinv(0.025,k(take),n(take)-k(take)+1);
take = observed & k<n;
upper(take) = betaincinv(0.975,k(take)+1,n(take)-k(take));
end
