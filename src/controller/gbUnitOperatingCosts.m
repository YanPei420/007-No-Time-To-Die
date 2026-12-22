function costs = gbUnitOperatingCosts()
%GBUNITOPERATINGCOSTS Representative variable costs for the December 2025 case.
% All gas inputs are on a gross calorific value basis. See the outage report
% for sources, the nuclear assumption and the scope of the cost account.

technology = ["CCGT"; "OCGT"; "Nuclear"];
gasPrice = [31; 31; NaN];                         % GBP/MWh thermal, Q4 2025
efficiency = [0.602; 0.389; NaN] * 0.90;           % LHV to GCV
etsPrice = [48; 48; NaN];                         % GBP/tCO2, 2025 average
emissions = [0.183; 0.183; NaN];                   % tCO2/MWh thermal
cps = [3.31; 3.31; NaN];                          % GBP/MWh thermal
fuel = gasPrice ./ efficiency;
fuel(3) = 8.46;
carbon = (etsPrice .* emissions + cps) ./ efficiency;
carbon(3) = 0;
variableOM = [4.44; 4.76; 2.62];

costs = table(technology, gasPrice, efficiency, etsPrice, emissions, cps, ...
    fuel, carbon, variableOM, fuel + carbon + variableOM, ...
    'VariableNames', {'Technology','GasGBPPerMWhThermal','NetEfficiencyGCV', ...
    'UKETSGBPPerTonne','CO2TonnesPerMWhThermal','CPSGBPPerMWhThermal', ...
    'FuelGBPPerMWh','CarbonGBPPerMWh','VariableOMGBPPerMWh','TotalGBPPerMWh'});
end
