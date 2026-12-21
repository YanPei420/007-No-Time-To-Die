function fit = fitDemandErrorOU(cfg)
% Fit period mean plus AR(1)/OU residuals to January demand forecast errors.
root = fileparts(fileparts(mfilename('fullpath')));
file = fullfile(root, 'data', 'gb', 'raw', 'neso', ...
    'day-ahead-half-hourly-demand-forecast-performance', '1b-incentive.csv');
opts = detectImportOptions(file);
opts.SelectedVariableNames = {'Date','Settlement_Period', ...
    'Demand_Forecast','Demand_Outturn'};
raw = readtable(file, opts);
dates = string(raw.Date);
take = startsWith(dates, cfg.fitMonth) & ...
    isfinite(raw.Demand_Forecast) & isfinite(raw.Demand_Outturn);
dates = dates(take);
period = raw.Settlement_Period(take);
errorMW = raw.Demand_Outturn(take) - raw.Demand_Forecast(take);
uniqueDays = unique(dates, 'stable');
E = nan(numel(uniqueDays), cfg.periods);
for i = 1:numel(uniqueDays)
    here = dates == uniqueDays(i);
    p = period(here);
    if numel(p) == cfg.periods && isequal(sort(p(:)), (1:cfg.periods)')
        E(i,p) = errorMW(here);
    end
end
E = E(all(isfinite(E),2), :);
assert(size(E,1) >= 20, 'Too few complete days for demand-error fit.');

fit.periodMeanMW = mean(E, 1);
X = E - fit.periodMeanMW;
x = X(:,1:end-1);
y = X(:,2:end);
fit.rho = sum(x(:).*y(:)) / sum(x(:).^2);
assert(fit.rho > 0 && fit.rho < 1, 'AR(1) fit is not mean reverting.');
innovation = y - fit.rho*x;
fit.innovationStdMW = std(innovation(:));
fit.initialStdMW = std(X(:,1));
fit.lambdaPerHour = -log(fit.rho) / cfg.dt;
fit.nDays = size(E,1);
fit.source = file;
end
