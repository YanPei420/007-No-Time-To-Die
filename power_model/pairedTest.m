function r = pairedTest(x, y)
% PAIREDTEST  Compare two strategies on the SAME scenarios (written by hand,
% no toolbox needed).
%
%   r = pairedTest(J_S3, J_S1)
%
% d = x - y, one difference per scenario. Pairing cancels out what all
% strategies share (some days are expensive for everyone).
%   Paired t-test:      t = mean(d) / (std(d) / sqrt(n)),  df = n - 1
%   Wilcoxon signed-rank (if d is not normal), normal approximation.
% Also checks whether d looks normal (Kolmogorov-Smirnov), to choose between them.

d = x(:) - y(:);  n = numel(d);
if all(d == 0)                       % identical plans: no difference to test
    r = struct('meanDiff', 0, 'ciDiff', 0, 't', 0, 'pT', 1, 'z', 0, 'pW', 1, ...
               'pKS', 1, 'useT', true, 'p', 1, 'test', 'identical');
    return
end
r.meanDiff = mean(d);
r.ciDiff   = 1.96 * std(d) / sqrt(n);

% paired t-test, two-sided p-value from the t distribution (via betainc)
df = n - 1;
r.t = mean(d) / (std(d) / sqrt(n));
r.pT = betainc(df / (df + r.t^2), df / 2, 0.5);

% Wilcoxon signed-rank test
nz = d(d ~= 0);  m = numel(nz);
rk = tiedRank(abs(nz));
Wplus = sum(rk(nz > 0));
mu = m * (m + 1) / 4;  sd = sqrt(m * (m + 1) * (2 * m + 1) / 24);
r.z = (Wplus - mu) / sd;
r.pW = erfc(abs(r.z) / sqrt(2));

% is d normal?
[~, r.pKS] = ksNormal(d);
r.useT = r.pKS > 0.05;
if r.useT, r.p = r.pT; r.test = 'paired t'; else, r.p = r.pW; r.test = 'Wilcoxon'; end
end

function rk = tiedRank(v)
% ranks 1..n, ties get the average of their ranks
[s, idx] = sort(v);
n = numel(v);  rk = zeros(n, 1);  i = 1;
while i <= n
    j = i;
    while j < n && s(j + 1) == s(i), j = j + 1; end
    rk(idx(i:j)) = (i + j) / 2;
    i = j + 1;
end
end
