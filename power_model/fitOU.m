function fit = fitOU(E, use, dt)
% FITOU  Fit an Ornstein-Uhlenbeck (OU) error model by AR(1) regression.
%
%   fit = fitOU(E, use, dt)
%
%   E    (days x 48) forecast errors
%   use  (days x 48) logical, which half-hours to use (e.g. daylight only for solar)
%   dt   step length in hours (0.5)
%
% Model, exact half-hour form of dX = lambda (mu - X) dt + sigma dW:
%   e(k+1) = c + a e(k) + b xi,   xi ~ N(0,1)
% Only consecutive pairs inside the same day are used.
%
% Returns a, b, c, mu = c/(1-a), lambda = -ln(a)/dt,
% sigma = b sqrt(2 lambda / (1 - a^2)), standard errors of a and c,
% the standardised residuals xi (days x 48, NaN where unused) and the
% stationary standard deviation sd = b / sqrt(1 - a^2), the residuals' excess
% kurtosis and the Student-t degrees of freedom nu that match it.

x = E(:, 1:end-1);  y = E(:, 2:end);
ok = use(:, 1:end-1) & use(:, 2:end) & ~isnan(x) & ~isnan(y);
X = [ones(sum(ok(:)), 1) x(ok)];
Y = y(ok);

coef  = X \ Y;                       % least squares: [c; a]
res   = Y - X * coef;
n     = numel(Y);
b     = sqrt(sum(res.^2) / (n - 2)); % residual standard deviation
covC  = b^2 * inv(X' * X);           %#ok<MINV> 2x2, fine

fit.c = coef(1);
fit.a = coef(2);
fit.b = b;
fit.se_c = sqrt(covC(1, 1));
fit.se_a = sqrt(covC(2, 2));
fit.n = n;
assert(fit.a > 0 && fit.a < 1, 'Fitted a = %.3f is outside (0,1): not mean-reverting.', fit.a);
fit.mu     = fit.c / (1 - fit.a);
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
