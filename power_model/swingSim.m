function s = swingSim(H, lossPU, cfg, withBattery)
% SWINGSIM  Extension B: grid frequency in the seconds after a sudden loss.
% Its OWN simulation over cfg.sw.tEnd seconds - never stepped at 0.5 h inside
% the day loop (seconds vs half-hours are different timescales).
%
% Per-unit (power as a fraction of demand, df as a fraction of 50 Hz):
%   swing equation:     2H d(df)/dt = Pr + Pbat - Ploss - D df
%   gas/nuclear resp.:  Tgov dPr/dt  = -K df - Pr
%   battery response:   Tb dPbat/dt  = -Kb df - Pbat   (only if withBattery)
%
% Outputs: time (s), frequency (Hz), RoCoF (Hz/s, initial slope), nadir (Hz),
% time of nadir, steady-state frequency, and a stiffness check comparing
% ode45 with ode15s.

sw = cfg.sw;
Kb = sw.Kb * withBattery;
rhs = @(~, x) [ (x(2) + x(3) - lossPU - sw.D * x(1)) / (2 * H);
                (-sw.K  * x(1) - x(2)) / sw.Tgov;
                (-Kb    * x(1) - x(3)) / sw.Tb ];
x0 = [0; 0; 0];

tic; [t45, x45] = ode45(rhs, [0 sw.tEnd], x0);  s.time45 = toc;
tic; [t15, x15] = ode15s(rhs, [0 sw.tEnd], x0); s.time15 = toc;
s.steps45 = numel(t45);  s.steps15 = numel(t15);
% Stiffness check: if ode45 needs many more steps than ode15s for the same
% answer, the system is stiff -> use ode15s.
s.stiff = s.steps45 > 3 * s.steps15;

if s.stiff, t = t15; x = x15; else, t = t45; x = x45; end
s.t = t;
s.f = sw.f0 * (1 + x(:, 1));
s.RoCoF = -lossPU * sw.f0 / (2 * H);
[s.nadir, i] = min(s.f);  s.tNadir = t(i);
s.fss = sw.f0 * (1 - lossPU / (sw.D + sw.K + Kb));
s.H = H;  s.lossPU = lossPU;  s.withBattery = withBattery;
end
