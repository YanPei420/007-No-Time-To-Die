function errorMW = demandError(fit, cfg)
% Demand model: forecast error = half-hour mean + OU/AR(1) residual.
N = cfg.nScenarios; T = cfg.periods;
residual = zeros(N,T);
residual(:,1) = fit.initialStdMW*randn(N,1);
for t = 2:T
    residual(:,t) = fit.rho*residual(:,t-1) ...
        + fit.innovationStdMW*randn(N,1);
end
errorMW = residual + fit.periodMeanMW;
end
