function results = runDispatchSensitivity(outDir)
%RUNDISPATCHSENSITIVITY Four one-factor experiments using the shared model.
% Run from this folder. Results are written only after baseline checks pass.
here = fileparts(mfilename('fullpath'));
if nargin == 0, outDir = fullfile(here,'results'); end
if ~isfolder(outDir), mkdir(outDir); end
root = fileparts(fileparts(here));
model = fullfile(root,'power_model');
oldPath = path; oldRng = rng;
restore = onCleanup(@() restoreSession(oldPath,oldRng)); %#ok<NASGU>
addpath(model);
cfg = config();
assert(cfg.seedSearch ~= cfg.seedEval && strcmp(cfg.noise,'normal'));
data = prepareDispatchInputs(fullfile(root,'data'));
fit = fitAllErrors(data,cfg,cfg.meanMethod);
ref = readtable(fullfile(model,'data','sensitivity','sensitivity_results_seed1.csv'));
acf = readtable(fullfile(model,'data','error_validation','quarterly_autocorrelation.csv'));
rho = acf.rho(strcmp(acf.source,'Wind') & acf.hours==6);
assert(numel(rho)==4 && all(rho>0 & rho<1));
dates = [20250109 20250525];
assert(numel(data.date)==362 && all(ismember(dates,data.date)));
labels = ["baseline","long_storage","end_credit","wind_low","wind_high","gas_fast","gas_slow"];
targets = [repmat(fit.W.a^12,1,3), min(rho),max(rho),repmat(fit.W.a^12,1,2)];
taus = cfg.gas.tau * [1 1 1 1 1 0.5 2];
results = table();
for date = dates
    fc = dayForecast(data,find(data.date==date),cfg);
    baseline = cell(1,2);
    for i = 1:numel(labels)
        fprintf('%d: %s\n',date,labels(i));
        c = cfg; c.gas.tau = taus(i);
        f = fit;
        if i==4 || i==5
            % Target latent six-hour correlation, keeping marginal SD fixed.
            f.W.a = targets(i)^(1/12);
            f.W.b = f.W.sd * sqrt(1-f.W.a^2);
            assert(abs(f.W.b/sqrt(1-f.W.a^2)-fit.W.sd) < 1e-8);
        end
        if i==2, c.grid.dur = [cfg.grid.dur 10 12 16 24]; end
        useCredit = i==3;
        search = genScenarios(fc,f,c.Nsearch,c.seedSearch,c.noise);
        evalSet = genScenarios(fc,f,c.Neval,c.seedEval,c.noise);
        if i==1
            [winners,creditWinners] = selectPlans(fc,search,c);
            baseWinners = winners;
        elseif i==2
            % Old durations have exactly the baseline scores.
            extra = c; extra.grid.dur = setdiff(c.grid.dur,cfg.grid.dur);
            candidates = selectPlans(fc,search,extra);
            winners = baseWinners;
            for k=1:2
                if candidates(k).score < winners(k).score, winners(k)=candidates(k); end
                assert(winners(k).score <= baseWinners(k).score);
            end
        elseif i==3
            winners = creditWinners;
        else
            winners = selectPlans(fc,search,c);
        end
        for k=1:2
            strategy = "S"+string(k+2);
            th = winners(k).theta;
            [m,credit,ending] = evaluate(fc,th,evalSet,c,useCredit);
            if i==1
                idx = ref.date==date & strcmp(ref.strategy,strategy) & ...
                    strcmp(ref.selectedUnder,'B1') & strcmp(ref.evaluatedUnder,'B1');
                assert(nnz(idx)==1 && abs(m.Jmean/1000-ref.costMeanKGBP(idx))<1e-5 ...
                    && abs(m.EENS-ref.EENSMWhPerDay(idx))<1e-5, ...
                    'Baseline differs from the checked-in Gaussian results.');
                baseline{k}=m;
            end
            frozen = evaluate(fc,baseWinners(k).theta,evalSet,c,useCredit);
            diff = m.cost - baseline{k}.cost;
            gain = frozen.cost - m.cost;
            row = table(date,strategy,labels(i),targets(i),c.gas.tau*60,max(c.grid.dur), ...
                useCredit,th.R,th.Pb,th.Emax,th.Emax/max(th.Pb,1),th.alpha,th.qc,th.qd, ...
                winners(k).score/1000,m.Jmean/1000,m.Jci/1000,m.LOLP,m.LOLPci,m.EENS,m.EENSci, ...
                m.Curt,ending,credit/1000,mean(diff)/1000,halfWidth(diff)/1000, ...
                frozen.Jmean/1000,frozen.EENS,mean(gain)/1000,halfWidth(gain)/1000, ...
                'VariableNames',{'date','strategy','experiment','latentWindRho6h','gasTauMinutes', ...
                'maxDurationHours','creditEnabled','reserveMW','powerMW','energyMWh','durationHours', ...
                'nuclearMinFraction','chargeQuantile','dischargeQuantile','searchCostKGBP', ...
                'costKGBP','costCI95','LOLP','LOLPCI95','EENSMWh','EENSCI95','curtailedMWh', ...
                'endMinusStartMWh','creditKGBP','deltaCostKGBP','deltaCI95','fixedCostKGBP', ...
                'fixedEENSMWh','reselectionSavingKGBP','reselectionCI95'});
            results = [results;row]; %#ok<AGROW>
        end
    end
end
assert(height(results)==28 && all(isfinite(results.costKGBP)));
writetable(results,fullfile(outDir,'results.csv'));
fprintf('Completed %d comparisons, including the four baseline checks.\n',height(results));
end

function [best,credited] = selectPlans(fc,sc,c)
% The fixed-nuclear search is the alpha=1 slice of the flexible search.
% Score both terminal conventions on the same dispatch during the first pass.
best = repmat(struct('score',Inf,'theta',[]),1,2);
credited = best;
for alpha = c.grid.alpha
    for R = c.grid.R
        for P = c.grid.Pb
            durations = c.grid.dur; qs = c.grid.q;
            if P==0, durations=0; qs=[0 1]; end
            for h = durations
                for q = qs'
                    th = struct('R',R,'Pb',P,'Emax',P*h,'qc',q(1),'qd',q(2),'alpha',alpha);
                    plan = makePlan(fc,th,c);
                    out = simulateDay(plan,sc,c);
                    J = costOfDay(out,plan,c);
                    value = mean(J);
                    if nargout>1, net = mean(J-terminalCredit(out,plan,c)); end
                    for k = (1+(alpha<1)):2
                        if value < best(k).score
                            best(k) = struct('score',value,'theta',th);
                        end
                        if nargout>1 && net < credited(k).score
                            credited(k) = struct('score',net,'theta',th);
                        end
                    end
                end
            end
        end
    end
end
end

function [m,avgCredit,ending] = evaluate(fc,theta,sc,c,enabled)
plan = makePlan(fc,theta,c);
out = simulateDay(plan,sc,c);
credit = enabled * terminalCredit(out,plan,c);
J = costOfDay(out,plan,c) - credit;
m = metrics(out,J,c);
avgCredit = mean(credit);
ending = mean(out.E(:,end)-plan.E0);
assert(all(credit>=0) && all(credit(out.E(:,end)<=plan.E0)==0));
assert(all(out.E(:)>=plan.Emin-1e-6 & out.E(:)<=plan.Emax+1e-6));
end

function credit = terminalCredit(out,plan,c)
% Only deliverable incremental energy can displace future off-peak gas.
credit = max(0,out.E(:,end)-plan.E0) * c.batt.etaD * c.cost.gasOff;
end

function h = halfWidth(x)
h = 1.96*std(x)/sqrt(numel(x));
end

function restoreSession(oldPath,oldRng)
path(oldPath);
rng(oldRng);
end
