function [averageMW, nextDeltaMW] = thermalStep(scheduledMW, ...
    neededDeltaMW, previousDeltaMW, reserveMW, cfg)
% Aggregate gas fleet. Only the unplanned adjustment follows an ODE:
% tau * d(deltaP)/dt = request - deltaP.
% The exact average output over one half-hour enters energy balance.
requestMW = min(reserveMW, max(-scheduledMW, neededDeltaMW));
decay = exp(-cfg.dt/cfg.gasTauHours);
averageFactor = (cfg.gasTauHours/cfg.dt)*(1-decay);
averageDeltaMW = requestMW + ...
    (previousDeltaMW-requestMW)*averageFactor;
nextDeltaMW = requestMW + (previousDeltaMW-requestMW)*decay;
averageMW = scheduledMW + averageDeltaMW;
end
