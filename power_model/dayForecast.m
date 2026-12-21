function fc = dayForecast(data, iDay, cfg)
% DAYFORECAST  The day-ahead forecast for one study day, in MW of the modelled system.
%
% fc.D, fc.W, fc.V   forecast demand, wind, solar (1 x 48, MW)
% fc.N               forecast net demand = D - W - V
% fc.g               solar shape g(t) (0 at night, 1 at the forecast peak)
% fc.Vclear          clear-sky solar cap: the highest solar seen at that
%                    half-hour in the same month of data (MW)
% fc.act             the actual outturn that day (for plots only)

fc.date = data.date(iDay);
fc.D = data.D_fc(iDay, :);
fc.W = data.Wcf_fc(iDay, :) * cfg.wind.cap;
fc.V = data.Vcf_fc(iDay, :) * cfg.solar.cap;
fc.N = fc.D - fc.W - fc.V;
fc.g = solarShape(data.Vcf_fc(iDay, :));
fc.Wcap = cfg.wind.cap;

month = floor(mod(data.date, 10000) / 100);
same  = month == month(iDay);
fc.Vclear = max(max(data.Vcf_act(same, :), [], 1) * cfg.solar.cap, fc.V);

fc.act.D = data.D_act(iDay, :);
fc.act.W = data.Wcf_act(iDay, :) * cfg.wind.cap;
fc.act.V = data.Vcf_act(iDay, :) * cfg.solar.cap;
end
