function powerMW = solarPower(referenceMW, errorFraction, rho, nScenarios)
% Aggregate solar PV model: observed diurnal profile plus correlated error.
% Zero reference power stays zero at night. The fraction is an assumption.
powerMW = components.correlatedRenewablePower(referenceMW, ...
    errorFraction, rho, nScenarios);
end
