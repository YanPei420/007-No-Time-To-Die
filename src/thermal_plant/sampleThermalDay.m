function [referenceMW, sampledDate] = sampleThermalDay(month, weekend, bankPath)
% Sample one actual 48-period CCGT/OCGT dispatch pair from 2023-24.
% Use rng(seed) in the caller for reproducibility.
if nargin < 3 || isempty(bankPath)
    bankPath = fullfile(fileparts(mfilename('fullpath')), 'data', ...
        'thermal_day_bank_train_2023_2024.csv');
end
if ~isscalar(month) || month < 1 || month > 12 || month ~= floor(month)
    error('month must be an integer from 1 to 12');
end
if ~isscalar(weekend) || ~ismember(weekend, [0 1])
    error('weekend must be 0 or 1');
end
bank = readmatrix(bankPath);
matches = find(bank(:, 2) == month & bank(:, 4) == weekend);
if isempty(matches)
    error('No historical dispatch day for this month and weekend flag');
end
row = bank(matches(randi(numel(matches))), :);
referenceMW = [row(5:52)', row(53:100)'];
sampledDate = datetime(row(1), row(2), row(3));
end
