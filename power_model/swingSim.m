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
% time of nadir, steady-state frequency, and a solver check.
%
% Solver check: the system is linear, dx/dt = A x + b with x(0) = 0, so it
% has the exact solution x(t) = A^-1 (e^{At} - I) b (expm). s.check holds
% the eigenvalues of A, the stiffness ratio max|Re(lambda)| / min|Re(lambda)|,
% and for ode45 and ode15s at RelTol 1e-3, 1e-6 and 1e-9 the largest
% frequency error against the exact solution and the solver work counts
% (the same counts odeset('Stats','on') prints).

sw = cfg.sw;
Kb = sw.Kb * withBattery;
rhs = @(~, x) [ (x(2) + x(3) - lossPU - sw.D * x(1)) / (2 * H);
                (-sw.K  * x(1) - x(2)) / sw.Tgov;
                (-Kb    * x(1) - x(3)) / sw.Tb ];
x0 = [0; 0; 0];

% Default tolerances (RelTol 1e-3, AbsTol 1e-6), checked below. The solution
% is read on a 0.01 s grid so the nadir is not limited to the solver's steps.
tg = linspace(0, sw.tEnd, 3001);
sol = ode45(rhs, [0 sw.tEnd], x0);
t = tg(:);  x = deval(sol, tg)';
s.t = t;
s.f = sw.f0 * (1 + x(:, 1));
s.RoCoF = -lossPU * sw.f0 / (2 * H);
[s.nadir, i] = min(s.f);  s.tNadir = t(i);
s.fss = sw.f0 * (1 - lossPU / (sw.D + sw.K + Kb));
s.H = H;  s.lossPU = lossPU;  s.withBattery = withBattery;

% Solver check against the exact solution. Without the battery its state
% stays 0, so only the first two states are used.
n = 2 + withBattery;
A = [-sw.D / (2 * H), 1 / (2 * H), 1 / (2 * H);
     -sw.K / sw.Tgov, -1 / sw.Tgov, 0;
     -Kb / sw.Tb,     0,            -1 / sw.Tb];
b = [-lossPU / (2 * H); 0; 0];
A = A(1:n, 1:n);  b = b(1:n);
xr = [1e-3; -2e-3; 3e-3];                       % A and b must reproduce rhs
assert(norm(rhs(0, [xr(1:n); zeros(3 - n, 1)]) - [A * xr(1:n) + b; zeros(3 - n, 1)]) < 1e-12);
lam = eig(A);
fExact = zeros(size(tg));
for i = 1:numel(tg)
    xe = A \ ((expm(A * tg(i)) - eye(n)) * b);
    fExact(i) = sw.f0 * (1 + xe(1));
end
f = @(~, y) A * y + b;
tols = [1e-3 1e-6 1e-9];  solvers = {'ode45', 'ode15s'};
rows = cell(0, 9);
for k = 1:2
    for rt = tols
        opts = odeset('RelTol', rt, 'AbsTol', 1e-3 * rt);
        sol = feval(solvers{k}, f, [0 sw.tEnd], zeros(n, 1), opts);
        y = deval(sol, tg);
        fk = sw.f0 * (1 + y(1, :));
        st = sol.stats;
        if ~isfield(st, 'npds'), st.npds = 0; end   % explicit ode45 forms no Jacobian
        rows(end+1, :) = {solvers{k}, rt, 1e-3 * rt, max(abs(fk - fExact)), ...
            abs(min(fk) - min(fExact)), ...
            st.nsteps, st.nfailed, st.nfevals, st.npds}; %#ok<AGROW>
    end
end
s.check.eigenvalues = lam;
s.check.stiffnessRatio = max(abs(real(lam))) / min(abs(real(lam)));
s.check.exactNadir = min(fExact);
s.check.solvers = cell2table(rows, 'VariableNames', {'solver', 'relTol', 'absTol', ...
    'maxFrequencyErrorHz', 'nadirErrorHz', 'steps', 'failedSteps', ...
    'functionEvaluations', 'jacobianEvaluations'});
end
