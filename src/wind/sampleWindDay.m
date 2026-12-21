function [embeddedMW, transmissionMW, sourceDate] = sampleWindDay( ...
    embeddedForecastMW, transmissionForecastMW, embeddedCapacityMW, ...
    transmissionCapacityMW, sourceDate)
%SAMPLEWINDDAY Sample a shared-date embedded/transmission wind-error pair.
% Pass sourceDate to align this path with demand and solar joint errors.

paths = {embeddedForecastMW, transmissionForecastMW, embeddedCapacityMW, transmissionCapacityMW};
for k = 1:4
    paths{k} = paths{k}(:);
    assert(numel(paths{k}) == 48 && all(isfinite(paths{k})));
end
assert(all(paths{3} >= 0) && all(paths{4} >= 0));
here = fileparts(mfilename('fullpath'));
bank = readtable(fullfile(here, 'data', 'paired_wind_forecast_errors_2025.csv'));
dates = unique(string(bank.date), 'stable');
if nargin < 5 || isempty(sourceDate)
    sourceDate = dates(randi(numel(dates)));
else
    sourceDate = string(sourceDate);
    assert(any(dates == sourceDate), 'Wind source date is absent from the validated archive');
end
day = bank(string(bank.date) == sourceDate, :);
day = sortrows(day, 'period');
assert(height(day) == 48 && isequal(day.period, (1:48)'));
embeddedMW = min(paths{3}, max(0, paths{1} + day.embedded_error_mw));
transmissionMW = min(paths{4}, max(0, paths{2} + day.transmission_error_mw));
end
