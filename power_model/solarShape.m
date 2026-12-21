function g = solarShape(Vfc)
% SOLARSHAPE  g(t) = forecast solar / that day's peak forecast (rows = days).
% 0 at night, 1 at the sunniest forecast half-hour.
peak = max(Vfc, [], 2);
g = Vfc ./ max(peak, 1e-9);
end
