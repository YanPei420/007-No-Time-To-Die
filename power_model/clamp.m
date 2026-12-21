function y = clamp(x, lo, hi)
% CLAMP  Force x into the range [lo, hi]:  clamp(x, lo, hi) = min(max(x, lo), hi).
y = min(max(x, lo), hi);
end
