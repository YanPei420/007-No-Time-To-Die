function sc = genScenarios(fc, F, N, seed)
% GENSCENARIOS  N random versions of the day: forecast + simulated OU errors.
%
% 1. Draw independent standard normals z, then correlate them with the
%    Cholesky factor L of the residual correlation matrix: xi = L z.
% 2. Step each error with its fitted AR(1) (exact OU) equation:
%       e(k+1) = mu + a (e(k) - mu) + b xi(k+1)
%    starting from the stationary distribution N(mu, sd^2).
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

eD = stepOU(F.D, xi(:, :, 1));
eW = stepOU(F.W, xi(:, :, 2));
eV = stepOU(F.V, xi(:, :, 3)) .* fc.g;      % daylight scaling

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
