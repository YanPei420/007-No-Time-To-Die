function [forecast, validation] = runGBDayForecast(target, options)
%RUNGBDAYFORECAST Fit historical profiles and predict an ordinary GB day.
% Only pre-target dates enter the fit. Optional verification uses target
% outturns after the complete forecast has been generated and saved.

arguments
    target (1,1) string = "2025-12-09"
    options.outputFolder (1,1) string = ""
    options.verifyOutturn (1,1) logical = true
    options.basis (1,1) string {mustBeMember(options.basis,["dayahead","calendar"])} = "dayahead"
end
here = fileparts(mfilename('fullpath'));
src = fileparts(here);
data = fullfile(fileparts(src),'data');
folder = options.outputFolder;
if folder==""
    stem = target+"_forecast";
    if options.basis=="calendar", stem=target+"_calendar_forecast"; end
    folder = fullfile(here,'report',stem);
end
day = datetime(target,'InputFormat','yyyy-MM-dd','Format','yyyy-MM-dd','TimeZone','Europe/London');
assert(hours(day+caldays(1)-day)==24,'The forecast expects an ordinary GB day.');
first = string(day-caldays(120));
last = string(day-caldays(1));

[series,priorForecasts] = loadSeries(data,src);
gasSpecs = readtable(fullfile(src,'thermal_plant','data','elexon_gas_bmu_snapshot_2025_01_14.csv'), ...
    'TextType','string');
state = loadGBGasTrainingStates(data,gasSpecs,first,last);
before = series.Date>=first & series.Date<target;
training = innerjoin(series(before,:),state,'Keys',{'Date','Period'});
training.OtherMW = training.ND - training.TxWind - training.Nuclear - training.CCGT - training.OCGT;

variables = {'ND','TxWind','EmbeddedWind','Nuclear','CCGT','OCGT','OtherMW', ...
    'CCGTFraction','OCGTFraction','CCGTOnline','OCGTOnline'};
if options.basis=="dayahead"
    training = innerjoin(training,priorForecasts(priorForecasts.Date<target,:), 'Keys',{'Date','Period'});
    training.NDError = training.ND-training.NDBase;
    training.TxWindError = training.TxWind-training.TxWindBase;
    training.EmbeddedWindError = training.EmbeddedWind-training.EmbeddedWindBase;
    variables = [variables,{'NDError','TxWindError','EmbeddedWindError'}];
end
training = completeDays(training, variables);
[~,dates] = findgroups(training.Date);
calendar = datetime(dates,'InputFormat','yyyy-MM-dd','TimeZone','Europe/London');
sameType = ismember(weekday(calendar),[1 7])==ismember(weekday(day),[1 7]);
calendar = calendar(sameType);
training = training(ismember(training.Date,dates(sameType)),:);
assert(numel(calendar)>=12,'Only %d complete matching days prior to %s.',numel(calendar),target);
assert(all(calendar<day),'Training dates must precede the target date.');
history = reshape(training{:,variables},48,numel(calendar),numel(variables));
age = round(days(day-calendar));
weights = 2.^(-age/45);
weights = weights/sum(weights);
[central,p10,p90] = fitProfiles(history,weights);
if options.basis=="dayahead"
    base = completeDays(priorForecasts(priorForecasts.Date==target,:), ...
        {'NDBase','TxWindBase','EmbeddedWindBase','TxWindCap'});
    assert(height(base)==48,'No complete prior-day NESO forecasts for %s; use basis="calendar".',target);
    issuedPath = base{:,{'NDBase','TxWindBase','EmbeddedWindBase'}};
    bounds = [inf(48,1),base.TxWindCap,inf(48,1)];
    central(:,1:3) = min(bounds,max(0,issuedPath+central(:,12:14)));
    p10(:,1:3) = min(bounds,max(0,issuedPath+p10(:,12:14)));
    p90(:,1:3) = min(bounds,max(0,issuedPath+p90(:,12:14)));
end

% Embedded solar uses a separate seasonal fit with nearer calendar dates
% from earlier years. ND already incorporates embedded generation.
[solarMean,solarLow,solarHigh,solarDays] = fitSolar(src,day,target);
installed = installedCapacity(src,year(day));
available = central(:,8:9).*installed';
need = central(:,1)-central(:,2)-central(:,4)-central(:,7);
increments = diff(history(:,:,5:6),1,1);
up = zeros(2,1); down = up;
for k = 1:2
    delta = increments(:,:,k);
    up(k) = percentile(delta(delta>0),0.99);
    down(k) = percentile(-delta(delta<0),0.99);
end
fleet = struct('minMW',[0;0], 'maxMW',available', 'rampUpMWPerPeriod',up, ...
    'rampDownMWPerPeriod',down, 'marginalCostPerMWh',[65;110]);
initial = min(central(end,5:6)',available(1,:)');
window = nan(48,4);
for t = 1:48
    active = t:min(t+3,48);
    window(t,1:numel(active)) = need(active)';
end
dispatch = runRollingDispatch(window,need,initial,fleet,0.5, ...
    shortageCostPerMWh=10000,surplusCostPerMWh=1);
gasMW = dispatch.generationMW';
assert(all(gasMW<=available+1e-6,'all'));
assert(all(abs(sum(gasMW,2)+dispatch.shortageMW-dispatch.surplusMW-need)<1e-6));
time = day + minutes((0:47)'*30);
time.TimeZone = 'UTC';
time.Format = "yyyy-MM-dd'T'HH:mm:ss'Z'";
forecast = table(time,(1:48)',central(:,1),p10(:,1),p90(:,1), ...
    central(:,2),p10(:,2),p90(:,2),central(:,3),p10(:,3),p90(:,3), ...
    solarMean,solarLow,solarHigh,central(:,4),p10(:,4),p90(:,4),central(:,7), ...
    available(:,1),p10(:,8)*installed(1),p90(:,8)*installed(1), ...
    available(:,2),p10(:,9)*installed(2),p90(:,9)*installed(2), ...
    central(:,10),central(:,11),need,gasMW(:,1),gasMW(:,2),sum(available-gasMW,2), ...
    dispatch.shortageMW,dispatch.surplusMW, ...
    'VariableNames',{'UTC','Period','NDMW','NDP10MW','NDP90MW', ...
    'TxWindMW','TxWindP10MW','TxWindP90MW','EmbeddedWindMW','EmbeddedWindP10MW','EmbeddedWindP90MW', ...
    'EmbeddedSolarMW','EmbeddedSolarP10MW','EmbeddedSolarP90MW','NuclearMW','NuclearP10MW','NuclearP90MW','OtherMW', ...
    'CCGTAvailableMW','CCGTAvailableP10MW','CCGTAvailableP90MW', ...
    'OCGTAvailableMW','OCGTAvailableP10MW','OCGTAvailableP90MW','CCGTExpectedOnlineBMUs','OCGTExpectedOnlineBMUs', ...
    'GasRequirementMW','CCGTDispatchMW','OCGTDispatchMW','GasHeadroomMW','ModelShortfallMW','ModelSurplusMW'});

if ~isfolder(folder), mkdir(folder); end
writetable(forecast,fullfile(folder,'half_hour_forecast.csv'));
point = {'NDMW','TxWindMW','EmbeddedWindMW','EmbeddedSolarMW','NuclearMW','OtherMW', ...
    'CCGTAvailableMW','OCGTAvailableMW','CCGTExpectedOnlineBMUs','OCGTExpectedOnlineBMUs', ...
    'GasRequirementMW','CCGTDispatchMW','OCGTDispatchMW','GasHeadroomMW','ModelShortfallMW','ModelSurplusMW'};
hourly = groupsummary(addvars(forecast(:,point),dateshift(time,'start','hour'), ...
    'NewVariableNames','UTC'), 'UTC','mean',point);
writetable(hourly,fullfile(folder,'hourly_forecast.csv'));
writetable(table(string(calendar),weights,'VariableNames',{'TrainingDate','Weight'}), ...
    fullfile(folder,'training_days.csv'));

observed = table();
validation = table();
if options.verifyOutturn
    actual = completeDays(series(series.Date==target,:),{'ND','TxWind','EmbeddedWind','Nuclear','CCGT','OCGT'});
    observedSolar = readSolar(src);
    observedSolar = sortrows(observedSolar(observedSolar.Date==target,:),'Period');
    if height(actual)==48 && isequal(observedSolar.Period,(1:48)')
        observed = table(time,actual.ND,actual.TxWind,actual.EmbeddedWind, ...
            observedSolar.Power,actual.Nuclear,actual.CCGT,actual.OCGT, ...
            'VariableNames',{'UTC','NDMW','TxWindMW','EmbeddedWindMW','EmbeddedSolarMW','NuclearMW','CCGTMW','OCGTMW'});
        predicted = forecast{:,{'NDMW','TxWindMW','EmbeddedWindMW','EmbeddedSolarMW','NuclearMW', ...
            'CCGTDispatchMW','OCGTDispatchMW'}};
        error = predicted-observed{:,2:end};
        validation = table(string(observed.Properties.VariableNames(2:end))', ...
            mean(abs(error),1)',mean(error,1)', ...
            'VariableNames',{'Series','MAEMW','BiasMW'});
        writetable(observed,fullfile(folder,'held_out_observations.csv'));
        writetable(validation,fullfile(folder,'held_out_errors.csv'));
    end
end
plotGBDayForecast(target,forecast,observed,folder,options.basis);
fprintf('Forecast %s (%s): %d matched training days and %d solar analog days. Model shortfall %.1f MWh.\n', ...
    target,options.basis,numel(calendar),solarDays,dispatch.unservedMWh);
disp(validation);
end

function [s,prior] = loadSeries(data,src)
rawDemand = readDates(fullfile(data,'1b-incentive.csv'),{'Date','Publish_Datetime'});
d = renamevars(rawDemand(:,{'Date','Settlement_Period','Demand_Outturn'}), ...
    {'Settlement_Period','Demand_Outturn'},{'Period','ND'});
rawWind = readDates(fullfile(src,'wind','data','paired_wind_forecast_errors_2025.csv'), ...
    {'date','transmission_forecast_issued'});
w = renamevars(rawWind(:,{'date','period','transmission_outturn_mw','embedded_outturn_mw'}), ...
    {'date','period','transmission_outturn_mw','embedded_outturn_mw'},{'Date','Period','TxWind','EmbeddedWind'});
g = readDates(fullfile(src,'thermal_plant','data','thermal_halfhour_2023_2025.csv'),'date');
g = renamevars(g(:,{'date','period','ccgt_mw','ocgt_mw'}), ...
    {'date','period','ccgt_mw','ocgt_mw'},{'Date','Period','CCGT','OCGT'});
n = readDates(fullfile(src,'nuclear','data','nuclear_daily_level_bank_2023_2025.csv'),'date');
n = renamevars(n(:,{'date','median_output_mw'}),{'date','median_output_mw'},{'Date','Nuclear'});
s = innerjoin(d,w,'Keys',{'Date','Period'});
s = innerjoin(s,g,'Keys',{'Date','Period'});
s = innerjoin(s,n,'Keys','Date');

early = extractBefore(rawDemand.Publish_Datetime,11)<rawDemand.Date;
d = renamevars(rawDemand(early,{'Date','Settlement_Period','Demand_Forecast'}), ...
    {'Settlement_Period','Demand_Forecast'},{'Period','NDBase'});
early = extractBefore(rawWind.transmission_forecast_issued,11)<rawWind.date;
% Embedded wind in the paired table has already passed the prior-day gate.
w = renamevars(rawWind(early,{'date','period','transmission_forecast_mw', ...
    'embedded_forecast_mw','transmission_capacity_mw'}), ...
    {'date','period','transmission_forecast_mw','embedded_forecast_mw','transmission_capacity_mw'}, ...
    {'Date','Period','TxWindBase','EmbeddedWindBase','TxWindCap'});
prior = innerjoin(d,w,'Keys',{'Date','Period'});
end

function [point,lo,hi] = fitProfiles(history,weights)
point = squeeze(sum(history.*reshape(weights,1,[],1),2));
point = reshape(point,size(history,1),[]);
lo = zeros(size(point)); hi = lo;
for k = 1:size(history,3)
    for p = 1:size(history,1)
        [value,ix] = sort(history(p,:,k));
        cumulative = [0; cumsum(weights(ix(:)))];
        bounds = interp1(cumulative,[value(1);value(:)],[0.1,0.9]);
        lo(p,k)=bounds(1); hi(p,k)=bounds(2);
    end
end
end

function [point,lo,hi,count] = fitSolar(src,target,label)
t = readSolar(src);
t = t(t.Date<label,:);
t = completeDays(t,{'Power','Capacity'});
t = t(t.Capacity>0,:);
t = completeDays(t,{'Power','Capacity'});
[~,dates] = findgroups(t.Date);
d = datetime(dates,'InputFormat','yyyy-MM-dd');
anchor = datetime(2000,month(target),day(target));
aligned = datetime(2000*ones(size(d)),month(d),day(d));
distance = abs(days(aligned-anchor));
distance = min(distance,366-distance);
eligible = distance<=21;
samples = t(ismember(t.Date,dates(eligible)),:);
count = nnz(eligible);
assert(count>=12,'Insufficient seasonal PV data prior to the target.');
fraction = reshape(samples.Power./samples.Capacity,48,count,1);
weight = 1./(1+distance(eligible));
[point,lo,hi] = fitProfiles(fraction,weight/sum(weight));
capacity = median(t.Capacity(t.Date==dates(end)));
point=point*capacity; lo=lo*capacity; hi=hi*capacity;
end

function t = readSolar(src)
t = readDates(fullfile(src,'solar_panel','data','neso_embedded_solar_2023_2025.csv'),'settlement_date');
t = renamevars(t(:,{'settlement_date','settlement_period','embedded_solar_mw','embedded_capacity_mw'}), ...
    {'settlement_date','settlement_period','embedded_solar_mw','embedded_capacity_mw'},{'Date','Period','Power','Capacity'});
end

function t = readDates(path,field)
options = detectImportOptions(path,'TextType','string');
t = readtable(path,setvartype(options,field,'string'));
end

function t = completeDays(t,variables)
t = sortrows(t,{'Date','Period'});
if isempty(t), return; end
[groups,~] = findgroups(t.Date);
valid = all(isfinite(t{:,variables}),2);
keep = splitapply(@(p,x) isequal(p,(1:48)') && all(x),t.Period,valid,groups);
t = t(keep(groups),:);
end

function value = percentile(samples,p)
assert(~isempty(samples),'No positive gas movement samples.');
values = sort(samples);
index = 1+(numel(values)-1)*p;
value = values(floor(index))+(index-floor(index))*(values(ceil(index))-values(floor(index)));
end

function cap = installedCapacity(src,y)
t = readtable(fullfile(src,'thermal_plant','data','dukes_gb_thermal_stations_2023_2026.csv'), ...
    'TextType','string');
% Use the most recent inventory from before the whole target calendar year.
versions = t.inventory_year(t.inventory_year < y);
assert(~isempty(versions),'No installed-capacity inventory prior to target year %d.',y);
t = t(t.inventory_year==max(versions) & t.country~="Northern Ireland",:);
cap = [sum(t.installed_capacity_mw(t.model_class=="CCGT")); ...
       sum(t.installed_capacity_mw(t.model_class=="SINGLE_CYCLE" & t.primary_fuel=="Natural Gas"))];
assert(all(cap>0),'Missing GB gas installed capacity.');
end
