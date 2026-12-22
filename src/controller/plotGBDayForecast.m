function plotGBDayForecast(date,f,observed,folder,basis)
%PLOTGBDAYFORECAST Report figures from the fitted model and optional holdout.

x = (0:47)'/2;
blue = [23 100 138]/255;
rust = [171 83 39]/255;
green = [52 133 95]/255;
ink = [36 54 75]/255;
label = "Fitted calendar forecast";
if basis=="dayahead", label="Calibrated day-ahead forecast"; end
[fig,layout] = canvas(4,label + " | " + date);
ax = panel(layout,'National Demand');
band(ax,x,f.NDP10MW,f.NDP90MW,blue);
lineMW(ax,x,f.NDMW,blue,'-');
legendKey(ax,{'Historical P10–P90','Fitted profile'});
ax = panel(layout,'Transmission-connected wind');
band(ax,x,f.TxWindP10MW,f.TxWindP90MW,blue);
lineMW(ax,x,f.TxWindMW,blue,'-');
ax = panel(layout,'Embedded generation');
band(ax,x,f.EmbeddedWindP10MW,f.EmbeddedWindP90MW,green);
band(ax,x,f.EmbeddedSolarP10MW,f.EmbeddedSolarP90MW,rust);
lineMW(ax,x,f.EmbeddedWindMW,green,'-');
lineMW(ax,x,f.EmbeddedSolarMW,rust,'-');
legendKey(ax,{'Wind P10–P90','PV P10–P90','Wind fitted','PV fitted'});
ax = panel(layout,'Nuclear available output proxy');
band(ax,x,f.NuclearP10MW,f.NuclearP90MW,blue);
lineMW(ax,x,f.NuclearMW,blue,'-');
xlabel(ax,'Local hour');
saveFigure(fig,folder,'01_fitted_demand_and_generation');

[fig,layout] = canvas(4,"Modeled gas operation | " + date);
ax = panel(layout,'CCGT');
band(ax,x,f.CCGTAvailableP10MW,f.CCGTAvailableP90MW,blue);
lineMW(ax,x,f.CCGTAvailableMW,blue,'--');
lineMW(ax,x,f.CCGTDispatchMW,rust,'-');
legendKey(ax,{'Historical availability P10–P90','Fitted available MW','Controller dispatch'});
ax = panel(layout,'OCGT');
band(ax,x,f.OCGTAvailableP10MW,f.OCGTAvailableP90MW,blue);
lineMW(ax,x,f.OCGTAvailableMW,blue,'--');
lineMW(ax,x,f.OCGTDispatchMW,rust,'-');
ax = panel(layout,'Fitted number of BMUs with positive PN');
stairs(ax,[x;24],[f.CCGTExpectedOnlineBMUs;f.CCGTExpectedOnlineBMUs(end)], ...
    'Color',blue,'LineWidth',1.65);
stairs(ax,[x;24],[f.OCGTExpectedOnlineBMUs;f.OCGTExpectedOnlineBMUs(end)], ...
    'Color',rust,'LineWidth',1.65);
ylabel(ax,'Expected BMUs');
legendKey(ax,{'CCGT','OCGT'});
ax = panel(layout,'Balance and unused gas capacity');
lineMW(ax,x,f.GasRequirementMW,ink,'--');
lineMW(ax,x,f.CCGTDispatchMW+f.OCGTDispatchMW,rust,'-');
lineMW(ax,x,f.GasHeadroomMW,green,'-');
lineMW(ax,x,f.ModelShortfallMW,blue,':');
legendKey(ax,{'Net load for gas','Gas dispatched','Unused gas capacity','Modeled shortfall'});
xlabel(ax,'Local hour');
saveFigure(fig,folder,'02_fitted_fleet_and_dispatch');

if ~isempty(observed)
    predictions = [f.NDMW,f.TxWindMW,f.EmbeddedWindMW,f.EmbeddedSolarMW,f.NuclearMW, ...
        f.CCGTDispatchMW+f.OCGTDispatchMW];
    actuals = [observed{:,2:6},observed.CCGTMW+observed.OCGTMW];
    [fig,layout] = canvas(3,"Held-out comparison | " + date,2);
    labels = { 'National Demand','Transmission-connected wind','Embedded wind', ...
        'Embedded solar','Nuclear daily output proxy','Gas dispatch versus generation'};
    for k = 1:numel(labels)
        ax = panel(layout,labels{k});
        lineMW(ax,x,predictions(:,k),blue,'--');
        lineMW(ax,x,actuals(:,k),rust,'-');
        if k==1, legendKey(ax,{'Model','Held-out outturn'}); end
        if k>4, xlabel(ax,'Local hour'); end
    end
    saveFigure(fig,folder,'03_held_out_comparison');
end
end

function [fig,layout] = canvas(rows,name,columns)
if nargin<3, columns=1; end
fig = figure('Visible','off','Color','white','Position',[70 70 1090 185*rows+85]);
layout = tiledlayout(fig,rows,columns,'TileSpacing','compact','Padding','compact');
title(layout,name,'FontName','DejaVu Sans','FontSize',16,'Color','#24364B');
end

function ax = panel(layout,name)
ax = nexttile(layout);
ax.Color = 'white'; ax.XColor = '#324256'; ax.YColor = '#324256';
ax.FontName = 'DejaVu Sans'; ax.FontSize = 10; ax.GridAlpha = .18;
hold(ax,'on'); grid(ax,'on'); box(ax,'off');
xlim(ax,[0 24]); xticks(ax,0:4:24);
ylabel(ax,'Power (GW)'); title(ax,name,'Color','#24364B');
end

function band(ax,x,lower,upper,color)
x = [x;24];
lo = [lower;lower(end)]/1000; hi = [upper;upper(end)]/1000;
[xs,lo] = stairs(x,lo);
[~,hi] = stairs(x,hi);
fill(ax,[xs;flipud(xs)],[lo;flipud(hi)],color,'FaceAlpha',.19,'EdgeColor','none');
end

function lineMW(ax,x,y,color,style)
stairs(ax,[x;24],[y;y(end)]/1000,'Color',color,'LineStyle',style,'LineWidth',1.65);
end

function legendKey(ax,labels)
legend(ax,labels,'Location','best','Box','off','Color','white','TextColor','#24364B','FontSize',9);
end

function saveFigure(fig,folder,name)
exportgraphics(fig,fullfile(folder,name+".pdf"),'ContentType','vector','BackgroundColor','white');
exportgraphics(fig,fullfile(folder,name+".png"),'Resolution',180,'BackgroundColor','white');
close(fig);
end
