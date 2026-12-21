function [Pn, X, I] = xenonLimit(Pn, cfg)
% XENONLIMIT  Extension A: cap nuclear output by xenon-135 build-up.
%
% Iodine I and xenon X as fractions of their full-power equilibrium,
% p = Pn / Pcap (power fraction):
%   dI/dt = lamI (p - I)
%   dX/dt = (lamX + beta) [fd p + (1 - fd) I] - (lamX + beta p) X
% After a power cut, burn-off (beta p X) drops at once while iodine keeps
% feeding xenon, so X rises above 1. The reactor can then only reach
%   pmax = 1 - k (X - 1).
% Integrated with ode45 over each half-hour (power constant within it).
% Assumes the reactor ran at full power before the day starts (I = X = 1).

xe = cfg.xe;  T = numel(Pn);  dt = cfg.dt;  Pcap = cfg.nuc.Pcap;
I = ones(1, T + 1);  X = ones(1, T + 1);
for t = 1:T
    pmax = min(1, 1 - xe.k * (X(t) - 1));
    p = min(Pn(t) / Pcap, pmax);
    Pn(t) = p * Pcap;
    rhs = @(~, y) [xe.lamI * (p - y(1));
                   (xe.lamX + xe.beta) * (xe.fd * p + (1 - xe.fd) * y(1)) - (xe.lamX + xe.beta * p) * y(2)];
    [~, y] = ode45(rhs, [0 dt], [I(t); X(t)]);
    I(t+1) = y(end, 1);  X(t+1) = y(end, 2);
end
end
