function [D, p] = ksNormal(x)
% KSNORMAL  Kolmogorov-Smirnov test: does x look normally distributed?
% Written by hand (no toolbox). x is standardised with its own mean and std,
% which makes the p-value conservative (the Lilliefors correction would be
% stricter). Small p (< 0.05) = evidence the data are NOT normal.
x = sort((x(:) - mean(x)) / std(x));
n = numel(x);
Phi = 0.5 * erfc(-x / sqrt(2));          % normal CDF
D = max(max((1:n)' / n - Phi), max(Phi - (0:n-1)' / n));
lam = (sqrt(n) + 0.12 + 0.11 / sqrt(n)) * D;
k = 1:100;
p = 2 * sum((-1).^(k - 1) .* exp(-2 * k.^2 * lam^2));
p = min(max(p, 0), 1);
end
