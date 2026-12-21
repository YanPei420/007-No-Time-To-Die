function q = myQuantile(x, p)
% MYQUANTILE  p-th quantile of vector x (linear interpolation), written by hand
% so no toolbox is needed.  myQuantile(x, 0.99) = 99th percentile.
x = sort(x(~isnan(x(:))));
n = numel(x);
q = zeros(size(p));
for i = 1:numel(p)
    pos = 1 + (n - 1) * p(i);
    lo = floor(pos); hi = ceil(pos);
    q(i) = x(lo) + (pos - lo) * (x(hi) - x(lo));
end
end
