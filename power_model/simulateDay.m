function out = simulateDay(plan, sc, cfg)
% SIMULATEDAY  Real-time operation of one plan on N scenarios (doc section 5).
% All N scenarios are run at once (rows), stepping through the 48 half-hours.
%
% Each half-hour:
%  (a) gap = N - Pn - G - Bhat*, where Bhat* is the planned battery power
%      limited to what the battery can deliver now   (positive = short)
%  (b) gas is asked to cover the gap: up to R above its plan (reserve), or
%      down to its minimum when there is a surplus:  du = clamp(gap, -(G - Gmin), R)
%  (c) gas output = plan G + an unplanned change dg that follows the request
%      with a first-order lag (scheduled changes are known a day ahead, so
%      plants start ramping in time; only the surprise lags):
%        tau d(dg)/dt = du - dg
%      solved exactly over the half-hour; the AVERAGE enters the balance
%  (d) the battery is fast, so it fills what gas has not delivered (the lag,
%      or a gap bigger than R), within its power and energy limits. One signed
%      B means it cannot charge and discharge at the same time.
%  (e) power balance: what is still missing = shortfall S, what is still
%      extra = curtailment C (wind and solar only)
% Battery state of charge:  dE/dt = -B/etaD (discharging), -etaC B (charging).

[N, T] = size(sc.D);  dt = cfg.dt;  b = cfg.batt;
tau = cfg.gas.tau;  lagE = exp(-dt / tau);  lagA = (tau / dt) * (1 - lagE);

E  = plan.E0 * ones(N, 1);
dg = zeros(N, 1);                          % unplanned gas change, starts at 0
Z = zeros(N, T);
out.S = Z; out.C = Z; out.Pg = Z; out.B = Z; out.r = Z; out.over = Z;
out.E = zeros(N, T + 1);  out.E(:, 1) = E;

for t = 1:T
    Bdis = min(plan.Pb, max(E - plan.Emin, 0) * b.etaD / dt);
    Bchg = min(plan.Pb, max(plan.Emax - E, 0) / (b.etaC * dt));
    Bfeas = clamp(plan.Bhat(t), -Bchg, Bdis);   % planned battery power the battery can deliver now
    % (a)
    gap = sc.N(:, t) - plan.Pn(t) - plan.G(t) - Bfeas;
    % (b)
    du = clamp(gap, -(plan.G(t) - cfg.gas.Gmin), plan.R);
    % (c) gas lag ODE on the unplanned part, exact solution
    % Scheduled setpoint changes are anticipated. At each settlement boundary,
    % constrain the carried correction so actual gas stays within fleet limits.
    dg = clamp(dg, cfg.gas.Gmin - plan.G(t), ...
                   cfg.gas.Gmax - plan.G(t));
    dgBar = du + (dg - du) * lagA;        % average over the half-hour
    dg    = du + (dg - du) * lagE;        % value at the end of the half-hour
    Pbar  = plan.G(t) + dgBar;
    % (d)
    B = clamp(Bfeas + gap - dgBar, -Bchg, Bdis);
    % (e)
    imb = sc.D(:, t) - (plan.Pn(t) + Pbar + sc.W(:, t) + sc.V(:, t) + B);
    ren = sc.W(:, t) + sc.V(:, t);
    out.S(:, t)    = max(0, imb);
    out.C(:, t)    = min(max(0, -imb), ren);
    out.over(:, t) = max(0, -imb - ren);  % surplus even with all wind/solar off
    % battery state of charge
    E = E - dt * ((B >= 0) .* B / b.etaD + (B < 0) .* B * b.etaC);
    out.E(:, t+1) = E;
    out.Pg(:, t) = Pbar;  out.B(:, t) = B;  out.r(:, t) = max(dgBar, 0);
end
end
