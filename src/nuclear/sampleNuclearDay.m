function [nuclearMW, sourceDate] = sampleNuclearDay(month, tripMW, tripPeriod)
%SAMPLENUCLEARDAY Daily nuclear level with an optional imposed trip.
% The trip's probability is not estimated by this component.

if nargin < 2, tripMW = 0; end
if nargin < 3, tripPeriod = 1; end
assert(isscalar(month) && month >= 1 && month <= 12);
assert(isscalar(tripMW) && isfinite(tripMW) && tripMW >= 0);
assert(isscalar(tripPeriod) && tripPeriod >= 1 && tripPeriod <= 48 && mod(tripPeriod,1) == 0);
here = fileparts(mfilename('fullpath'));
bank = readtable(fullfile(here, 'data', 'nuclear_daily_level_bank_2023_2025.csv'));
eligible = bank(bank.month == month, :);
assert(height(eligible) > 0, 'No historical nuclear levels for this month');
row = eligible(randi(height(eligible)), :);
sourceDate = string(row.date);
nuclearMW = repmat(row.median_output_mw, 48, 1);
nuclearMW(tripPeriod:end) = max(0, nuclearMW(tripPeriod:end) - tripMW);
end
