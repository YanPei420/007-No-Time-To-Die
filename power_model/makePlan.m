function plan = makePlan(fc, theta, cfg)
% MAKEPLAN  The day-ahead plan, made from the FORECAST only (doc section 4).
%
% theta (the decisions):
%   .R      reserve held as headroom on gas (MW)
%   .Pb     battery max power (MW)
%   .Emax   battery energy capacity (MWh)
%   .qc,.qd battery charge / discharge thresholds, as quantiles of the
%           forecast residual after nuclear M = N - Pn
%   .alpha  nuclear minimum output fraction (1 = constant nuclear, S1-S3)
%
% Steps:
%   1. Nuclear: constant, or (S4) follows net demand within a band
%      alpha*Pcap..Pcap and a ramp limit, starting from full power at the
%      end of the previous day; optionally capped by xenon.
%   2. Battery rule on the forecast: charge when M < theta_c, discharge
%      when M > theta_d, otherwise idle  -> planned power Bhat.
%   3. Gas fills the rest, but is capped at Gmax - R so that R MW of
%      headroom stays free:   G = clamp(N - Pn - Bhat, Gmin, Gmax - R).

T = numel(fc.N);  dt = cfg.dt;  b = cfg.batt;

%% 1. Nuclear
Pcap = cfg.nuc.Pcap;
if theta.alpha >= 1
    Pn = Pcap * ones(1, T);
else
    target = clamp(fc.N - cfg.gas.Gmin, theta.alpha * Pcap, Pcap);
    ramp = cfg.nuc.ramp * Pcap;
    Pn = zeros(1, T);
    prev = Pcap;                        % the day starts from full power
    for t = 1:T
        Pn(t) = clamp(target(t), prev - ramp, prev + ramp);
        prev = Pn(t);
    end
end
plan.X = [];
if cfg.xe.use && theta.alpha < 1
    [Pn, plan.X, plan.I] = xenonLimit(Pn, cfg);   % extension A
end

%% 2. Battery plan (rule run on the forecast)
M = fc.N - Pn;
plan.thetaC = myQuantile(M, theta.qc);
plan.thetaD = myQuantile(M, theta.qd);
Emax = theta.Emax;  Emin = b.Emin * Emax;
E = zeros(1, T + 1);  E(1) = b.E0frac * Emax;
Bhat = zeros(1, T);
if theta.Pb > 0 && Emax > 0
    for t = 1:T
        if M(t) < plan.thetaC                                   % charge
            Bhat(t) = -min(theta.Pb, (Emax - E(t)) / (b.etaC * dt));
        elseif M(t) > plan.thetaD                               % discharge
            Bhat(t) = min([theta.Pb, (E(t) - Emin) * b.etaD / dt, max(0, M(t) - cfg.gas.Gmin)]);
        end
        E(t+1) = E(t) - dt * battRate(Bhat(t), b);
    end
end

%% 3. Gas plan, leaving R of headroom
G = clamp(fc.N - Pn - Bhat, cfg.gas.Gmin, cfg.gas.Gmax - theta.R);

plan.Pn = Pn;  plan.Bhat = Bhat;  plan.Ehat = E;  plan.G = G;
plan.R = theta.R;  plan.Pb = theta.Pb;  plan.Emax = Emax;  plan.Emin = Emin;
plan.E0 = E(1);  plan.theta = theta;
end

function rate = battRate(B, b)
% dE/dt: discharging (B >= 0) loses B/etaD; charging (B < 0) gains -etaC*B.
rate = (B >= 0) .* B / b.etaD + (B < 0) .* B * b.etaC;
end
