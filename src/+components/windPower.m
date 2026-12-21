function powerMW = windPower(referenceMW, errorFraction, rho, nScenarios)
% Aggregate wind model: observed profile plus correlated fractional error.
% The error fraction is an assumption until wind forecast data are available.
powerMW = components.correlatedRenewablePower(referenceMW, ...
    errorFraction, rho, nScenarios);
end
