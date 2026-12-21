function fit = fitOU(E, use, dt, meanMethod)
% FITOU  Fit an Ornstein-Uhlenbeck (OU) error model by AR(1) regression.
%
%   fit = fitOU(E, use, dt, meanMethod)
%
%   meanMethod: intercept (default) or sample (mean of all usable errors)
%   E    (days x 48) forecast errors
%   use  (days x 48) logical, which half-hours to use (e.g. daylight only for solar)
%   dt   step length in hours (0.5)
%
% Model, exact half-hour form of dX = lambda (mu - X) dt + sigma dW:
%   e(k+1) = c + a e(k) + b xi,   xi ~ N(0,1)
% Only consecutive pairs inside the same day are used.
%
% Returns a, b, c, mu = c/(1-a), lambda = -ln(a)/dt,
% sigma = b sqrt(2 lambda / (1 - a^2)), regression SEs (se_c unavailable for sample),
% the standardised residuals xi (days x 48, NaN where unused) and the
% stationary standard deviation sd = b / sqrt(1 - a^2), the residuals' excess
% kurtosis and the Student-t degrees of freedom nu that match it.

if nargin < 4, meanMethod = 'intercept'; end
validateattributes(dt, {'numeric'}, {'scalar','positive','finite'});
assert(isequal(size(E), size(use)), 'Expected one mask entry per error.');
valid = use & isfinite(E);
x = E(:, 1:end-1);  y = E(:, 2:end);
ok = valid(:, 1:end-1) & valid(:, 2:end);
X = x(ok); Y = y(ok);
n = numel(Y);
assert(n > 2 && max(X) > min(X), 'Need at least three pairs and varying predictors.');

switch meanMethod
    case 'intercept'
        A = [ones(n, 1) X];
        coef = A \ Y;
        a = coef(2);
        res = Y - A * coef;
    case 'sample'
        mu = mean(E(valid));
        xc = X - mu;
        a = (xc' * (Y - mu)) / (xc' * xc);
        res = (Y - mu) - a * xc;
    otherwise
        error('Unknown mean estimator.');
end
assert(isfinite(a) && a > 0 && a < 1, 'AR(1) slope %.6g must be in (0,1).', a);
b = sqrt(sum(res.^2) / (n - 2));
assert(isfinite(b) && b > 0, 'Invalid innovation standard deviation.');

fit.a = a;
fit.b = b;
fit.n = n;
if strcmp(meanMethod, 'intercept')
    fit.c = coef(1);
    fit.mu = fit.c / (1 - a);
    covC = b^2 * inv(A' * A); %#ok<MINV>
    fit.se_c = sqrt(covC(1, 1));
    fit.se_a = sqrt(covC(2, 2));
else
    fit.mu = mu;
    fit.c = mu * (1 - a);
    fit.se_c = NaN;
    fit.se_a = b / sqrt(xc' * xc);  % conditional on fixed sample mean
end
fit.lambda = -log(fit.a) / dt;
fit.sigma  = b * sqrt(2 * fit.lambda / (1 - fit.a^2));
fit.sd     = b / sqrt(1 - fit.a^2);

% Heavy tails: excess kurtosis of the standardised residuals. A Student-t
% with nu degrees of freedom has excess kurtosis 6 / (nu - 4), so
% nu = 4 + 6 / kurtosis. Normal residuals (kurtosis <= 0) give nu = Inf.
z = res / b;
fit.kurt = mean(z.^4) - 3;
if fit.kurt > 0, fit.nu = 4 + 6 / fit.kurt; else, fit.nu = Inf; end

xi = nan(size(E));
tmp = nan(size(x)); tmp(ok) = res / b;
xi(:, 2:end) = tmp;
fit.xi = xi;
end
