function runSeparateComponentCheck()
%RUNSEPARATECOMPONENTCHECK Exercise the checked-in component model inputs.

here = fileparts(mfilename('fullpath'));
addpath(fullfile(here,'demand'),fullfile(here,'wind'),fullfile(here,'nuclear'));
before = rng;
restoreRng = onCleanup(@() rng(before)); %#ok<NASGU>
rng(17);
forecast = @(mw) repmat(mw,48,1);
demand = sampleDemandDay(forecast(30000),1,false);
nuclear = sampleNuclearDay(1,1000,25);
assert(numel(demand)==48 && all(isfinite(demand) & demand>=0));
assert(numel(nuclear)==48 && all(isfinite(nuclear) & nuclear>=0));
assert(nuclear(25)==max(0,nuclear(24)-1000));

[embedded, transmission, date] = sampleWindDay(forecast(2000),forecast(10000),forecast(7000),forecast(22000));
[sameEmbedded, sameTransmission] = sampleWindDay(forecast(2000),forecast(10000),forecast(7000),forecast(22000),date);
assert(numel(embedded)==48 && all(embedded>=0 & embedded<=7000));
assert(numel(transmission)==48 && all(transmission>=0 & transmission<=22000));
assert(isequal(embedded,sameEmbedded) && isequal(transmission,sameTransmission));
fprintf('Demand, nuclear and same-date wind paths passed the 48-period checks.\n');
end
