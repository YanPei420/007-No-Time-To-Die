function sc = generateBalancingScenarios(day, fit, cfg)
% Assemble separate demand, wind and solar uncertainty models.
rng(cfg.seed);
N = cfg.nScenarios;
sc.demandErrorMW = components.demandError(fit, cfg);
windMW = components.windPower(day.windMW, cfg.windErrorFraction, ...
    cfg.renewableErrorRho, N);
solarMW = components.solarPower(day.solarMW, cfg.solarErrorFraction, ...
    cfg.renewableErrorRho, N);
sc.windErrorMW = windMW - day.windMW;
sc.solarErrorMW = solarMW - day.solarMW;
end
