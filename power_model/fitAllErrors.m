function F = fitAllErrors(data, cfg, meanMethod)
% FITALLERRORS  Compute forecast errors from the data and fit all three OU models.
%
% Errors are in MW of the MODELLED system:
%   demand: D_act - D_fc
%   wind:   (Wcf_act - Wcf_fc) x wind capacity
%   solar:  (Vcf_act - Vcf_fc) x solar capacity, divided by g(t) so that
%           morning and midday errors are on the same scale. g(t) is the
%           forecast solar divided by that day's peak forecast (0 at night,
%           1 at midday). Solar is fitted on daylight periods only.
%
% Also builds the correlation matrix of the three residual series and its
% Cholesky factor L (used to draw correlated random numbers).

if nargin < 3, meanMethod = 'intercept'; end
dt = cfg.dt;
eD = data.D_act - data.D_fc;
eW = (data.Wcf_act - data.Wcf_fc) * cfg.wind.cap;

g  = solarShape(data.Vcf_fc);
day = g > 0.1;
eV = (data.Vcf_act - data.Vcf_fc) * cfg.solar.cap;
eVn = eV ./ max(g, 0.1);                % normalised solar error

all48 = true(size(eD));
F.D = fitOU(eD, all48, dt, meanMethod);
F.W = fitOU(eW, all48, dt, meanMethod);
F.V = fitOU(eVn, day, dt, meanMethod);

% Raw errors kept for S2 (quantile reserve) and for plots
F.eD = eD; F.eW = eW; F.eV = eV; F.eVn = eVn; F.day = day;

% Correlation of residuals, pairwise on rows where both exist
Xi = {F.D.xi, F.W.xi, F.V.xi};
Sigma = eye(3);
for i = 1:3
    for j = i+1:3
        m = ~isnan(Xi{i}) & ~isnan(Xi{j});
        r = corrcoef(Xi{i}(m), Xi{j}(m));
        Sigma(i, j) = r(1, 2); Sigma(j, i) = r(1, 2);
    end
end
[L, p] = chol(Sigma, 'lower');
if p > 0                                 % not positive definite: nudge it
    Sigma = Sigma + 1e-6 * eye(3);
    L = chol(Sigma, 'lower');
end
F.Sigma = Sigma;
F.L = L;
end
