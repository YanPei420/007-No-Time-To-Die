function v = validateGasODE(cfg)
% VALIDATEGASODE  Check the exact gas-lag formula against ode45.
%
%   tau d(dg)/dt = du - dg,  dg(0) = 0,  du = 1000 MW step
% Exact: dg(t) = du (1 - exp(-t/tau)); half-hour average =
%        du (1 - (tau/dt)(1 - exp(-dt/tau))).
% Report both numbers: they should agree to a few decimal places.

tau = cfg.gas.tau;  dt = cfg.dt;  du = 1000;
exactEnd = du * (1 - exp(-dt / tau));
exactAvg = du * (1 - (tau / dt) * (1 - exp(-dt / tau)));

rhs = @(~, y) [(du - y(1)) / tau; y(1)];      % y(2) = integral of dg
opts = odeset('RelTol', 1e-8, 'AbsTol', 1e-8);
[~, y] = ode45(rhs, [0 dt], [0; 0], opts);
v.exactEnd = exactEnd;  v.odeEnd = y(end, 1);
v.exactAvg = exactAvg;  v.odeAvg = y(end, 2) / dt;
v.maxErr = max(abs([exactEnd - v.odeEnd, exactAvg - v.odeAvg]));
end
