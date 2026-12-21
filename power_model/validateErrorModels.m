function S = validateErrorModels(cfg)
%VALIDATEERRORMODELS Compare two AR(1) fits and two innovation laws on Q4.
% Run separately from main. Only this entry point writes validation tables.
if nargin < 1, cfg = config(); end
previous = rng;
cleanup = onCleanup(@() rng(previous));
[data,solar,audit] = loadValidationData(cfg);
train = subset(data,data.date < 20251001);
test = subset(data,data.date >= 20251001);
assert(~isempty(train.date) && ~isempty(test.date) && max(train.date)<min(test.date), ...
    'Expected disjoint training and Q4 validation dates.');
assert(cfg.dt==0.5 && cfg.T==48,'Expected 48 half-hours.');
out = fullfile(fileparts(mfilename('fullpath')),'data','error_validation');
n = 500;
methods = {'intercept','sample'};
laws = {'normal','t'};
S.audit = audit;
S.trainingDays = numel(train.date);
S.validationDays = numel(test.date);
S.pathsPerDay = n;
S.pathsPerVariant = n*S.validationDays;
settings = struct('trainingDates',train.date,'validationDates',test.date, ...
    'pathsPerDay',n,'seeds',1000+(1:S.validationDays),'generator','twister', ...
    'windMW',cfg.wind.cap,'solarMW',cfg.solar.cap,'dtHours',cfg.dt, ...
    'daylightThreshold',0.1,'matlabVersion',version);
settings.methods = methods;
settings.innovations = laws;

% Scenario construction receives only forecasts, dates and training estimates.
fc = forecasts(test.D_fc,test.Wcf_fc,test.Vcf_fc,cfg);
envelope = max(train.Vcf_act,[],1)*cfg.solar.cap;
settings.trainingSolarEnvelopeMW = envelope;
obs = errors(test,cfg);
fitObs = errors(train,cfg);
light = solarShape(test.Vcf_fc)>0.1;
R = headers();
R = history(R,train,fitObs,cfg,'training');
R = history(R,test,obs,cfg,'validation');
R = denominators(R,data,solar,cfg.dt);
trainLight = solarShape(train.Vcf_fc)>0.1;
R = score(R,fitObs,trainLight,train.date,'observed','none','training');
R = correlations(R,fitObs,trainLight,'observed','none','training');
R = score(R,obs,light,test.date,'observed','none','historical');
R = quarterlyPersistence(R,data,cfg);
R = correlations(R,obs,light,'observed','none','historical');

for m = 1:numel(methods)
    method = methods{m};
    F = fitAllErrors(train,cfg,method);
    assert(all(isfinite(F.Sigma),'all') && ...
        norm(F.L*F.L'-F.Sigma,'fro') < 1e-8,'Invalid correlation factor.');
    R = fitted(R,F,obs,test,method);
    for j = 1:numel(laws)
        law = laws{j};
        [latent,physical,innov,clips] = simulate(fc,envelope,F,cfg,n,law);
        mask = repelem(light,n,1);

        % Check that every simulated path uses its source day's mask.
        sourceDay = floor((0:size(mask,1)-1)'/n) + 1;
        assert(isequal(mask,light(sourceDay,:)), ...
            'Simulated daylight masks do not match historical day order.');
        R = score(R,latent,mask,test.date,method,law,'latent');
        R = score(R,physical,mask,test.date,method,law,'physical');
        R = correlations(R,innov,mask,method,law,'innovations');
        R = correlations(R,latent,mask,method,law,'latent');
        R = correlations(R,physical,mask,method,law,'physical');
        R = calibration(R,obs,physical,fc,light,test.date,n,method,law);
        for k = 2:3
            % Each historical day contributes n consecutive simulated paths.
            % Use the daylight mask in the same row order as simulate().
            active = validPeriods(mask,k);
            clipped = clips{k};

            assert(isequal(size(clipped),size(active), ...
                size(physical{k}),size(latent{k})), ...
                'Clipping arrays have incompatible dimensions for %s.', ...
                label(k));

            assert(nnz(active) == n*nnz(validPeriods(light,k)), ...
                'Incorrect number of active simulated periods for %s.', ...
                label(k));

            assert(any(active(:)), ...
                'No active simulated periods for %s.',label(k));

            R.clipping_statistics(end+1,:) = {method,law,label(k), ...
                numel(clipped),nnz(clipped),nnz(active), ...
                nnz(clipped & active), ...
                mean(abs(physical{k}(active)-latent{k}(active)))};
        end
        clear latent physical innov clips
    end
end

% Save full precision tables before drawing any figure.
names = fieldnames(R);
for i = 1:numel(names)
    rows = R.(names{i});
    T = cell2table(rows(2:end,:),'VariableNames',rows(1,:));
    writetable(T,fullfile(out,[names{i} '.csv']));
end
S.validationMetrics = table2struct(cell2table(R.distribution_comparison(2:end,:), ...
    'VariableNames',R.distribution_comparison(1,:)));
writeJSON(fullfile(out,'experiment_settings.json'),settings);
writeJSON(fullfile(out,'validation_summary.json'),S);
fprintf('%d fitting days, %d historical validation days, %d paths per day per variant.\n', ...
    S.trainingDays,S.validationDays,n);
plotErrorValidation(out);
end

function R = headers()
stats = {'count','meanMW','sdMW','maeMW','rmseMW','medianMW','p95AbsMW', ...
    'p99AbsMW','minMW','maxMW','skewness','excessKurtosis'};
id = {'method','noise','stage','source'};
R.historical_error_statistics = [{'split','source','scope','forecastMeanMW', ...
    'forecastSDMW','outturnMeanMW','outturnSDMW'},stats];
R.historical_period_statistics = {'split','source','period','count','biasMW','maeMW'};
R.historical_monthly_statistics = {'split','source','month','count','biasMW','maeMW'};
R.fitted_parameters = {'method','source','observations','pairs','a','b','c','mu', ...
    'lambda','sigma','stationarySD','kurtosis','nu','effectiveNu'};
R.estimator_comparison = {'method','source','trainingMean','mu','a','b', ...
    'oneStepPairs','oneStepBiasMW','oneStepMAEMW','oneStepRMSEMW'};
R.residual_qq = {'method','source','probability','residual','gaussian','student'};
R.distribution_comparison = [id,stats];
R.distribution_bins = [id,{'lowerMW','upperMW','count','probability'}];
R.error_quantiles = [id,{'probability','errorMW'}];
R.autocorrelation = [id,{'lag','hours','pairs','rho'}];
R.quarterly_autocorrelation = {'quarter','source','days','lag','hours','pairs','rho'};
R.correlation_matrices = {'method','noise','stage','first','second','pairs','rho'};
R.net_error_statistics = [id,{'day','paths','meanDailyMaxMW','meanDailyMinMW'}];
R.reserve_exceedance = [id,{'reserveMW','probability','count'}];
R.interval_coverage = {'method','noise','source','nominal','coverage','meanWidthMW','count'};
R.daily_validation_statistics = {'method','noise','source','day','count','biasMW', ...
    'maeMW','simulatedMeanMW','coverage90','width90MW'};
R.solar_capacity_comparison = {'day','period','actualCapacity','forecastCapacity', ...
    'separate','commonForecast','commonActual','effect','daylight'};
R.solar_capacity_fits = {'definition','method','pairs','a','b','mu','lambda','sigma','nu'};
R.solar_capacity_statistics = [{'definition','month'},stats];
R.clipping_statistics = {'method','noise','source','allCount','allClipped', ...
    'activeCount','activeClipped','activeMeanChangeMW'};
R.scenario_examples = {'method','noise','source','day','period','forecastMW', ...
    'outturnMW','lowerMW','medianMW','upperMW'};
end

function sub = subset(data,keep)
fields = fieldnames(data);
for i = 1:numel(fields)
    sub.(fields{i}) = data.(fields{i})(keep,:);
end
end

function name = label(k)
names = {'Demand','Wind','Solar','Net'};
name = names{k};
end

function m = validPeriods(light,k)
if k==3, m=light; else, m=true(size(light)); end
end

function fc = forecasts(D,W,V,cfg)
fc = {D,W*cfg.wind.cap,V*cfg.solar.cap};
fc{4} = fc{1}-fc{2}-fc{3};
end

function e = errors(data,cfg)
e = {data.D_act-data.D_fc,(data.Wcf_act-data.Wcf_fc)*cfg.wind.cap, ...
    (data.Vcf_act-data.Vcf_fc)*cfg.solar.cap};
e{4} = e{1}-e{2}-e{3};
end

function row = stats(x)
x = x(:);
assert(~isempty(x) && all(isfinite(x)),'Missing or non-finite errors.');
u = x-mean(x);
v = mean(u.^2);
skew = NaN; kurt = NaN;
if v>0
    skew = mean(u.^3)/v^1.5;
    kurt = mean(u.^4)/v^2-3;
end
q = myQuantile(abs(x),[0.95 0.99]);
row = {numel(x),mean(x),std(x),mean(abs(x)),sqrt(mean(x.^2)), ...
    median(x),q(1),q(2),min(x),max(x),skew,kurt};
end

function R = history(R,data,E,cfg,split)
fc = forecasts(data.D_fc,data.Wcf_fc,data.Vcf_fc,cfg);
month = mod(floor(data.date/100),100);
for index = 1:5
    k = min(index,4);
    if index==5, k=3; end
    % Solar has separate daylight and all-period summaries.
    mask = validPeriods(solarShape(data.Vcf_fc)>0.1,k);
    scope = 'all';
    if index==3, scope = 'daylight'; end
    if index==5, mask(:) = true; end
    x = E{k}; f = fc{k}(mask); a = f+x(mask);
    R.historical_error_statistics(end+1,:) = [{split,label(k),scope, ...
        mean(f),std(f),mean(a),std(a)},stats(x(mask))];
    if index==5, continue; end
    for t = 1:48
        e = x(mask(:,t),t);
        R.historical_period_statistics(end+1,:) = {split,label(k),t,numel(e), ...
            mean(e),mean(abs(e))};
    end
    for m = unique(month)'
        e = x(mask & month==m);
        R.historical_monthly_statistics(end+1,:) = {split,label(k),m,numel(e), ...
            mean(e),mean(abs(e))};
    end
end
end

function R = denominators(R,data,s,dt)
light = solarShape(data.Vcf_fc)>0.1;
month = mod(floor(data.date/100),100);
date = repmat(data.date,1,48);
period = repmat(1:48,numel(data.date),1);
values = [date(:),period(:),s.actualCapacity(:),s.forecastCapacity(:), ...
    s.separate(:),s.commonForecast(:),s.commonActual(:),s.effect(:),light(:)];
R.solar_capacity_comparison = [R.solar_capacity_comparison; num2cell(sortrows(values,[1 2]))];
for name = {'separate','commonForecast','commonActual','effect'}
    x = s.(name{1});
    if ~strcmp(name{1},'effect')
        train = data.date<20251001;
        g = solarShape(data.Vcf_fc(train,:));
        for method = {'intercept','sample'}
            fit = fitOU(x(train,:)./max(g,0.1),g>0.1,dt,method{1});
            R.solar_capacity_fits(end+1,:) = {name{1},method{1},fit.n,fit.a, ...
                fit.b,fit.mu,fit.lambda,fit.sigma,fit.nu};
        end
    end
    for m = unique(month)'
        R.solar_capacity_statistics(end+1,:) = [{name{1},m},stats(x(light & month==m))];
    end
end
end

function R = fitted(R,F,obs,test,method)
fits = {F.D,F.W,F.V};
training = {F.eD,F.eW,F.eVn};
g = solarShape(test.Vcf_fc);
residuals = cell(1,3);
for k = 1:3
    f = fits{k};
    ref = training{k}(validPeriods(F.day,k));
    nu = round(f.nu);
    if nu>=100, nu=Inf; else, nu=max(5,nu); end
    R.fitted_parameters(end+1,:) = {method,label(k),numel(ref),f.n, ...
        f.a,f.b,f.c,f.mu,f.lambda,f.sigma,f.sd,f.kurt,f.nu,nu};

    % One-step prediction is a separate retrospective diagnostic. Never
    % pass previous observed errors into the day-ahead scenario generator.
    x = obs{k};
    valid = validPeriods(g>0.1,k);
    if k==3, x=x./max(g,0.1); end
    pair = valid(:,1:end-1) & valid(:,2:end);
    delta = x(:,2:end) - (f.c+f.a*x(:,1:end-1));
    if k==3, delta=delta.*g(:,2:end); end
    d = delta(pair);
    R.estimator_comparison(end+1,:) = {method,label(k),mean(ref),f.mu,f.a,f.b, ...
        numel(d),mean(d),mean(abs(d)),sqrt(mean(d.^2))};
    residuals{k} = f.xi;

    % Invert the two-sided t tail with the regularised incomplete beta.
    z = sort(f.xi(isfinite(f.xi)));
    p = ((1:numel(z))'-0.5)/numel(z);
    gaussian = sqrt(2)*erfinv(2*p-1);
    student = gaussian;
    if isfinite(nu)
        u = betaincinv(2*min(p,1-p),nu/2,0.5);
        student = sign(p-0.5).*sqrt((nu-2)*(1-u)./u);
    end
    rows = [repmat({method,label(k)},numel(p),1),num2cell([p z gaussian student])];
    R.residual_qq = [R.residual_qq; rows];
    for lag = 0:12
        R.autocorrelation(end+1,:) = {method,'none','theory',label(k), ...
            lag,lag/2,0,f.a^lag};
    end
end
R = correlations(R,residuals,F.day,method,'none','trainingResiduals');
end

function [latent,physical,innov,clips] = simulate(fc,envelope,F,cfg,n,law)
days = size(fc{1},1);
latent = repmat({zeros(days*n,48)},1,4);
physical = latent;
innov = latent(1:3);
clips = {[],false(days*n,48),false(days*n,48)};
for d = 1:days
    forecast.D = fc{1}(d,:);
    forecast.W = fc{2}(d,:);
    forecast.V = fc{3}(d,:);
    forecast.g = solarShape(forecast.V);
    forecast.Wcap = cfg.wind.cap;
    forecast.Vclear = max(envelope,forecast.V);
    [sc,diag] = genScenarios(forecast,F,n,1000+d,law);
    rows = (d-1)*n+(1:n);
    raw = {diag.rawDemandError,diag.rawWindError,diag.rawSolarError};
    for k = 1:3
        latent{k}(rows,:) = raw{k};
        innov{k}(rows,:) = diag.innovations(:,:,k);
    end
    clips{2}(rows,:) = diag.windClipped;
    clips{3}(rows,:) = diag.solarClipped;
    physical{1}(rows,:) = sc.D-forecast.D;
    physical{2}(rows,:) = sc.W-forecast.W;
    physical{3}(rows,:) = sc.V-forecast.V;
    physical{4}(rows,:) = sc.N-fc{4}(d,:);
    assert(all(sc.W>=0 & sc.W<=forecast.Wcap & sc.V>=0 ...
        & sc.V<=forecast.Vclear,'all'),'Generation limit violated.');
    assert(all(diag.rawSolarError==diag.solarState.*forecast.g,'all'), ...
        'Incorrect daylight scaling.');
end
latent{4} = latent{1}-latent{2}-latent{3};
assert(max(abs(physical{4}-(physical{1}-physical{2}-physical{3})),[],'all') ...
    < 1e-8,'Net error identity failed.');
end

function [rho,n] = correlation(x,y,valid)
valid = valid & isfinite(x) & isfinite(y);
n = nnz(valid);
rho = NaN;
if n>=2 && std(x(valid))>0 && std(y(valid))>0
    C = corrcoef(x(valid),y(valid));
    rho = C(1,2);
end
end

function R = correlations(R,E,light,method,law,stage)
for i = 1:3
    for j = i:3
        valid = validPeriods(light,j);
        if strcmp(stage,'innovations')
            % The first draw sets the initial state. Compare only updates.
            valid(:,1) = false;
            if j==3, valid(:,2:end)=valid(:,2:end) & light(:,1:end-1); end
        end
        [rho,n] = correlation(E{i},E{j},valid);
        R.correlation_matrices(end+1,:) = {method,law,stage,label(i),label(j),n,rho};
    end
end
end

function R = quarterlyPersistence(R,data,cfg)
% Observed errors only. Quarterly summaries never enter fitting or simulation.
quarter = ceil(mod(floor(data.date/100),100)/3);
for q = 1:4
    part = subset(data,quarter==q);
    E = errors(part,cfg);
    light = solarShape(part.Vcf_fc)>0.1;
    for k = 1:4
        x = E{k};
        mask = validPeriods(light,k);
        for lag = 0:12
            ok = mask(:,1:end-lag) & mask(:,1+lag:end);
            [rho,n] = correlation(x(:,1:end-lag),x(:,1+lag:end),ok);
            R.quarterly_autocorrelation(end+1,:) = {q,label(k),numel(part.date), ...
                lag,lag*cfg.dt,n,rho};
        end
    end
end
end

function R = score(R,E,light,dates,method,law,stage)
for k = 1:4
    id = {method,law,stage,label(k)};
    mask = validPeriods(light,k);
    x = E{k};
    e = x(mask);
    R.distribution_comparison(end+1,:) = [id,stats(e)];
    edges = [-Inf -12000:250:12000 Inf];
    counts = histcounts(e,edges);
    for j = 1:numel(counts)
        R.distribution_bins(end+1,:) = [id,{edges(j),edges(j+1), ...
            counts(j),counts(j)/numel(e)}];
    end
    p = [0.001 0.01 0.05 0.1 0.5 0.9 0.95 0.99 0.999];
    q = myQuantile(e,p);
    for j = 1:numel(p)
        R.error_quantiles(end+1,:) = [id,{p(j),q(j)}];
    end
    for lag = 0:12
        ok = mask(:,1:end-lag) & mask(:,1+lag:end);
        [rho,n] = correlation(x(:,1:end-lag),x(:,1+lag:end),ok);
        R.autocorrelation(end+1,:) = [id,{lag,lag/2,n,rho}];
    end
end
% Final source is net demand. Keep each historical date as its own block.
paths = size(x,1)/numel(dates);
for d = 1:numel(dates)
    day = x((d-1)*paths+(1:paths),:);
    R.net_error_statistics(end+1,:) = [id,{dates(d),paths, ...
        mean(max(day,[],2)),mean(min(day,[],2))}];
end
for r = 0:1000:14000
    R.reserve_exceedance(end+1,:) = [id,{r,mean(e>r),numel(e)}];
end
end

function R = calibration(R,obs,sim,fc,light,dates,n,method,law)
levels = [0.50 0.80 0.90 0.95];
[~,examples] = unique(floor(dates/100),'first');
for k = 1:4
    active = validPeriods(light,k);
    hits = zeros(size(levels));
    widths = zeros(size(levels));
    for d = 1:numel(dates)
        paths = sort(sim{k}((d-1)*n+(1:n),:),1);
        x = obs{k}(d,:);
        mask = active(d,:);
        for j = 1:numel(levels)
            p = (1-levels(j))/2;
            lo = columnQuantile(paths,p);
            hi = columnQuantile(paths,1-p);
            inside = x>=lo & x<=hi;
            width = hi-lo;
            hits(j) = hits(j)+nnz(inside & mask);
            widths(j) = widths(j)+sum(width(mask));
            if levels(j)==0.90
                R.daily_validation_statistics(end+1,:) = {method,law,label(k),dates(d), ...
                    nnz(mask),mean(x(mask)),mean(abs(x(mask))),mean(paths(:,mask),'all'), ...
                    mean(inside(mask)),mean(width(mask))};
                if ismember(d,examples)
                    f = fc{k}(d,:);
                    values = [(1:48)' f' (f+x)' (f+lo)' (f+columnQuantile(paths,0.5))' (f+hi)'];
                    rows = [repmat({method,law,label(k),dates(d)},48,1), num2cell(values)];
                    R.scenario_examples = [R.scenario_examples; rows];
                end
            end
        end
    end
    count = nnz(active);
    for j = 1:numel(levels)
        R.interval_coverage(end+1,:) = {method,law,label(k),levels(j), ...
            hits(j)/count,widths(j)/count,count};
    end
end
end

function q = columnQuantile(sorted,p)
pos = 1+(size(sorted,1)-1)*p;
lo = floor(pos);
q = sorted(lo,:)+(pos-lo)*(sorted(ceil(pos),:)-sorted(lo,:));
end

function writeJSON(file,value)
fid = fopen(file,'w');
assert(fid>=0,'Cannot open %s.',file);
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'%s\n',jsonencode(value));
end
