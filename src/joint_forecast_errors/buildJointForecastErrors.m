function [ready, audit] = buildJointForecastErrors()
%BUILDJOINTFORECASTERRORS Pair 2025 NESO ND and embedded renewable errors.

here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(here));
source = fullfile(root,'data');
temp = tempname;
mkdir(temp);
cleanup = onCleanup(@() rmdir(temp,'s')); %#ok<NASGU>
unzip(fullfile(source,'demanddata_2025.csv.zip'),temp);
unzip(fullfile(source,'embedded_archive_2025_dayahead.zip'),temp);

d = readStrings(fullfile(source,'1b-incentive.csv'),{'Date','Publish_Datetime'});
d = d(startsWith(d.Date,"2025-"),{'Date','Settlement_Period','Demand_Forecast','Demand_Outturn','Publish_Datetime'});
d.Properties.VariableNames = {'date','period','national_demand_forecast_mw', ...
    'national_demand_outturn_mw','demand_forecast_published_utc'};

actual = readStrings(fullfile(temp,'demanddata_2025.csv'),{'SETTLEMENT_DATE'});
actual = actual(:,{'SETTLEMENT_DATE','SETTLEMENT_PERIOD','EMBEDDED_WIND_GENERATION','EMBEDDED_SOLAR_GENERATION'});
actual.Properties.VariableNames = {'date','period','embedded_wind_estimated_outturn_mw','embedded_solar_estimated_outturn_mw'};

fc = readStrings(fullfile(temp,'embedded_archive_2025_dayahead.csv'),{'SETTLEMENT_DATE','Forecast_Datetime'});
fc = fc(:,{'SETTLEMENT_DATE','SETTLEMENT_PERIOD','EMBEDDED_WIND_FORECAST','EMBEDDED_SOLAR_FORECAST','Forecast_Datetime'});
fc.Properties.VariableNames = {'date','period','embedded_wind_forecast_mw','embedded_solar_forecast_mw','embedded_forecast_published_utc'};
fc.date = extractBefore(fc.date,11);
target = datetime(fc.date,'InputFormat','yyyy-MM-dd','TimeZone','UTC');
issued = datetime(fc.embedded_forecast_published_utc,'InputFormat',"yyyy-MM-dd'T'HH:mm:ss'Z'",'TimeZone','UTC');
fc.forecast_age_hours = hours(target-caldays(1)+hours(9)-issued);
assert(all(isfinite(fc.forecast_age_hours) & fc.forecast_age_hours >= 0),'An embedded forecast is newer than the gate.');

keys = {'date','period'};
for sourceTable = {d,actual,fc}
    t = sourceTable{1};
    assert(height(unique(t(:,keys)))==height(t),'Duplicate settlement keys in a raw input.');
end
paired = sortrows(innerjoin(innerjoin(d,actual,'Keys',keys),fc,'Keys',keys),keys);
paired.national_demand_error_mw = paired.national_demand_outturn_mw - paired.national_demand_forecast_mw;
paired.embedded_wind_error_mw = paired.embedded_wind_estimated_outturn_mw - paired.embedded_wind_forecast_mw;
paired.embedded_solar_error_mw = paired.embedded_solar_estimated_outturn_mw - paired.embedded_solar_forecast_mw;
paired.underlying_demand_error_mw = paired.national_demand_error_mw + ...
    paired.embedded_wind_error_mw + paired.embedded_solar_error_mw;
[groups,dates] = findgroups(paired.date);
errorFields = {'national_demand_error_mw','embedded_wind_error_mw','embedded_solar_error_mw','underlying_demand_error_mw'};
finite = all(isfinite(paired{:,errorFields}),2);
keep = splitapply(@(p,a,v) isequal(p,(1:48)') && max(a)<=24 && all(v), ...
    paired.period,paired.forecast_age_hours,finite,groups);
ready = paired(keep(groups),:);
assert(~isempty(ready),'No complete 48-period days with valid forecasts.');
e = ready{:,errorFields};
assert(max(abs(e(:,4)-e(:,3)-e(:,2)-e(:,1)))<1e-8,'Demand accounting identity does not close.');

audit = struct('pairedPeriods',height(paired),'pairedDays',numel(dates), ...
    'readyPeriods',height(ready),'readyDays',nnz(keep), ...
    'errorFields',{errorFields},'meanAbsoluteErrorMW',mean(abs(e),1), ...
    'nationalDemandErrorStdMW',std(e(:,1)), ...
    'independentErrorStdMW',sqrt(sum(var(e(:,2:4),0,1))));
out = fullfile(here,'data');
if ~isfolder(out), mkdir(out); end
writetable(ready,fullfile(out,'model_ready_errors_2025.csv'));
writelines(jsonencode(audit,PrettyPrint=true),fullfile(out,'audit_2025.json'));
fprintf('NESO joint errors: %d paired periods, %d complete model-ready days.\n',height(paired),nnz(keep));
end

function t = readStrings(path,fields)
opts = detectImportOptions(path,'TextType','string');
t = readtable(path,setvartype(opts,fields,'string'));
end
