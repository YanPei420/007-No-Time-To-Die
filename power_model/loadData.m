function data = loadData(file)
% LOADDATA  Read the standard data file and keep only complete days.
%
% Returns a struct of (days x 48) matrices:
%   data.date   (days x 1, yyyymmdd)
%   data.D_act, data.D_fc            underlying demand (MW)
%   data.Wcf_act, data.Wcf_fc        wind capacity factor (0..1)
%   data.Vcf_act, data.Vcf_fc        solar capacity factor (0..1)
%
% Cleaning: a day is kept only if it has exactly 48 settlement periods
% (drops clock-change days with 46 or 50, and days with gaps) and no
% missing values.

M = dlmread(file, ',', 1, 0);              % skip the header row
dates = unique(M(:, 1));
keep = false(numel(dates), 1);
for i = 1:numel(dates)
    rowsOfDay = M(M(:, 1) == dates(i), :);
    keep(i) = size(rowsOfDay, 1) == 48 && all(sort(rowsOfDay(:, 2))' == 1:48) ...
              && ~any(isnan(rowsOfDay(:)));
end
fprintf('Loaded %d days; dropped %d (not exactly 48 periods or missing values).\n', ...
        sum(keep), sum(~keep));
dates = dates(keep);

n = numel(dates);
cols = {'D_act', 'D_fc', 'Wcf_act', 'Wcf_fc', 'Vcf_act', 'Vcf_fc'};
data.date = dates;
for c = 1:numel(cols), data.(cols{c}) = zeros(n, 48); end
for i = 1:n
    R = M(M(:, 1) == dates(i), :);
    R = sortrows(R, 2);
    for c = 1:numel(cols)
        data.(cols{c})(i, :) = R(:, c + 2)';
    end
end
% clip capacity factors into the physical range 0..1
for c = 3:6, data.(cols{c}) = min(max(data.(cols{c}), 0), 1); end
end
