function [sc, diagnostic] = genScenarios(fc, F, N, seed, noise)
% GENSCENARIOS  N random versions of the day: forecast + simulated OU errors.
%
% 1. Draw independent standard normals z, then correlate them with the
%    Cholesky factor L of the residual correlation matrix: xi = L z.
% 2. Step each error with its fitted AR(1) (exact OU) equation:
%       e(k+1) = mu + a (e(k) - mu) + b xi(k+1)
%    Period one uses mu + sd * xi for both distributions. This gives
%    stationary marginal mean and variance. Only the Gaussian case has
%    the exact Gaussian stationary marginal law. Later periods use b.
%    With noise = 't', each kick is made Student-t with the source's fitted
%    degrees of freedom nu (heavy tails), keeping unit variance:
%       xi_t = xi / sqrt(W / n) * sqrt((n - 2) / n),  W ~ chi-squared(n)
%    where n = nu rounded, and W is a sum of n squared standard normals.
%    The correlated normals xi are drawn first in both cases, so 'normal'
%    and 't' scenarios share the same underlying random numbers.
% 3. Solar errors are scaled by g(t), so there is no error at night.
% 4. Clip wind to [0, capacity] and solar to [0, clear-sky maximum].
%
% Same seed = same scenarios, so every strategy sees identical days
% (common random numbers).
%
% Returns N x 48 matrices sc.D, sc.W, sc.V, sc.N (MW).

rng(seed, 'twister');            % explicit generator: works even after legacy rand('seed') calls
T = numel(fc.D);
z = randn(N, T, 3);
xi = zeros(N, T, 3);
for k = 1:T
    xi(:, k, :) = reshape(squeeze(z(:, k, :)) * F.L', N, 1, 3);
end
if nargout > 1, diagnostic.gaussianInnovations = xi; end
if nargin < 5, noise = 'normal'; end
if strcmp(noise, 't')
    fits = {F.D, F.W, F.V};
    for s = 1:3
        n = round(fits{s}.nu);
        if isfinite(n) && n < 100
            n = max(n, 5);                  % n >= 5 keeps the kurtosis finite
            W = sum(randn(N, T, n).^2, 3);  % chi-squared with n degrees of freedom
            xi(:, :, s) = xi(:, :, s) ./ sqrt(W / n) * sqrt((n - 2) / n);
        end
    end
end

eD = stepOU(F.D, xi(:, :, 1));
eW = stepOU(F.W, xi(:, :, 2));
solarState = stepOU(F.V, xi(:, :, 3));
eV = solarState .* fc.g;  % apply daylight scaling exactly once
if nargout > 1
    diagnostic.innovations = xi;
    diagnostic.solarState = solarState;
    diagnostic.rawDemandError = eD;
    diagnostic.rawWindError = eW;
    diagnostic.rawSolarError = eV;
    diagnostic.windClipped = fc.W + eW < 0 | fc.W + eW > fc.Wcap;
    diagnostic.solarClipped = fc.V + eV < 0 | fc.V + eV > fc.Vclear;
end

sc.D = fc.D + eD;
sc.W = clamp(fc.W + eW, 0, fc.Wcap);
sc.V = clamp(fc.V + eV, 0, fc.Vclear);
sc.N = sc.D - sc.W - sc.V;
end

function e = stepOU(fit, xi)
[N, T] = size(xi);
e = zeros(N, T);
e(:, 1) = fit.mu + fit.sd * xi(:, 1);
for k = 1:T-1
    e(:, k+1) = fit.mu + fit.a * (e(:, k) - fit.mu) + fit.b * xi(:, k+1);
end
end
