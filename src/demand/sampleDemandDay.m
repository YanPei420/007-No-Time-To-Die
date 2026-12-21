function [nationalDemandMW, sourceDate] = sampleDemandDay(forecastMW, month, isWeekend)
%SAMPLEDEMANDDAY Add one historical 48-period ND forecast-error trajectory.
% Stand-alone diagnostic only. For the coupled risk model, select the error
% path by date from joint_forecast_errors instead of drawing independently.

forecastMW = forecastMW(:);
assert(numel(forecastMW) == 48 && all(isfinite(forecastMW)));
assert(isscalar(month) && month >= 1 && month <= 12);
here = fileparts(mfilename('fullpath'));
bank = readtable(fullfile(here, 'data', 'demand_error_day_bank_2023_2025.csv'));
eligible = bank(bank.month == month & bank.weekend == double(isWeekend), :);
dates = unique(string(eligible.date), 'stable');
assert(~isempty(dates), 'No historical demand paths for this calendar class');
sourceDate = dates(randi(numel(dates)));
day = eligible(string(eligible.date) == sourceDate, :);
day = sortrows(day, 'settlement_period');
assert(height(day) == 48 && isequal(day.settlement_period, (1:48)'));
nationalDemandMW = max(0, forecastMW + day.error_mw);
end
