function plotGBMeasuredStateReplay(state,t,folder)
%PLOTGBMEASUREDSTATEREPLAY Export report figures as vector PDF and PNG.

x = (0:47)'/2;
date = string(datetime(state.date,'InputFormat','yyyy-MM-dd','Format','dd MMM yyyy'));
blue = "#17648A";
orange = "#AB5327";
green = "#34855F";
ink = "#24364B";

[fig,layout] = canvas(3, 760);
ax = panel(layout);
lines(ax,x,[t.NDForecastMW,t.NDOutturnMW]/1000,[blue,orange],["--","-"]);
panelTitle(ax,'National Demand'); ylabel(ax,'Power (GW)');
key(ax,{'Day-ahead forecast','Outturn'});
ax = panel(layout);
lines(ax,x,[t.TransmissionWindForecastMW,t.TransmissionWindOutturnMW]/1000,[blue,orange],["--","-"]);
panelTitle(ax,'Transmission-connected wind'); ylabel(ax,'Power (GW)');
key(ax,{'Day-ahead forecast','Outturn'});
ax = panel(layout);
lines(ax,x,[t.EmbeddedWindOutturnMW,t.EmbeddedSolarOutturnMW]/1000,[green,orange],["-","-"]);
panelTitle(ax,'Estimated embedded generation'); ylabel(ax,'Power (GW)');
key(ax,{'Wind','Solar PV'}); xlabel(ax,'UTC hour');
heading(layout,"GB demand and renewable generation | " + date);
export(fig,folder,'01_demand_and_renewables');

[fig,layout] = canvas(3, 760);
for label = ["CCGT","OCGT","NUCLEAR"]
    % Hold the reporting cohort constant and use the same BMUs for all lines.
    selected = state.roster.Fuel==label & all(isfinite(state.melMeanMW) ...
        & isfinite(state.pnMeanMW) & isfinite(state.meteredMW),2);
    mw = [sum(state.melMeanMW(selected,:),1)',sum(state.pnMeanMW(selected,:),1)', ...
        sum(state.meteredMW(selected,:),1)'];
    ax = panel(layout);
    lines(ax,x,mw/1000,[blue,ink,orange],["-","--","-"]);
    panelTitle(ax,sprintf('%s   |   %d matched BMUs',label,nnz(selected)));
    ylabel(ax,'Power (GW)');
    if label == "CCGT", key(ax,{'Mean declared MEL','Mean notified PN','Metered output'}); end
end
xlabel(ax,'UTC hour');
heading(layout,"Declared capacity, schedule and output | " + date);
export(fig,folder,'02_fleet_capacity_and_output');

[fig,layout] = canvas(1, 515);
ax = nexttile(layout);
known = isfinite(state.melStartKnownMW) & isfinite(state.pnStartMW);
code = zeros(size(known));
code(known) = 1;
code(known & state.melStartKnownMW>0) = 2;
code(known & state.melStartKnownMW>0 & state.pnStartMW>0) = 3;
[~, order] = sortrows(state.roster,{'Fuel','BMU'});
map = code(order,:);
imagesc(ax,x+.25,1:numel(order),map);
colormap(ax,[.86 .87 .89; .24 .31 .39; .94 .74 .41; .12 .44 .60]);
clim(ax,[-.5 3.5]);
ax.XTick = 0:4:24;
ax.XLim = [0 24];
ax.XTickLabel = {'00:00','04:00','08:00','12:00','16:00','20:00','24:00'};
ax.FontName = 'DejaVu Sans';
ax.FontSize = 10;
ax.Color = 'white'; ax.XColor = ink; ax.YColor = ink;
fuel = state.roster.Fuel(order);
borders = [0; find(fuel(1:end-1) ~= fuel(2:end)); numel(order)];
ax.YTick = (borders(1:end-1)+borders(2:end)+1)/2;
ax.YTickLabel = cellstr(fuel(borders(1:end-1)+1));
hold(ax,'on');
for y = borders(2:end-1)', yline(ax,y+.5,'w','LineWidth',1.5); end
cb = colorbar(ax);
cb.Ticks = 0:3;
cb.TickLabels = {'Missing MEL or PN','Zero MEL','MEL > 0, no export PN','Positive MEL and PN'};
cb.FontSize = 10;
cb.Color = ink;
xlabel(ax,'UTC time'); ylabel(ax,'BMUs grouped by fuel');
heading(layout,"Unit state at settlement-period start | " + date);
export(fig,folder,'03_bmu_state_map');

[fig,layout] = canvas(3, 790);
ax = panel(layout);
lines(ax,x,[t.BalancingNeedMW,t.NowcastNeedMW]/1000,[ink,orange],["-","--"]);
yline(ax,0,'Color',[.5 .54 .59]);
panelTitle(ax,'Net forecast error used for balancing'); ylabel(ax,'Power (GW)');
key(ax,{'Realized error','Nowcast from previous period'});
ax = panel(layout);
lines(ax,x,[t.GasHeadroomMW,t.ReachableFourMW,t.ActivationFourMW]/1000,[blue,green,orange],["--","-","-"]);
panelTitle(ax,'Upward reserve from covered online gas units'); ylabel(ax,'Power (GW)');
key(ax,{'Declared headroom with ramp data','Reachable within interval','Rolling dispatch activation'});
ax = panel(layout);
lines(ax,x,[t.ResidualFourMW,t.BeyondReachableFourMW]/1000,[orange,blue],["-","--"]);
panelTitle(ax,'Residual upward need'); ylabel(ax,'Power (GW)');
key(ax,{'After simulated activation','Above modeled reachable capacity'});
xlabel(ax,'UTC hour');
heading(layout,"Historical-state balancing replay | " + date);
export(fig,folder,'04_balancing_and_reserve');
end

function [fig,layout] = canvas(rows,height)
fig = figure('Visible','off','Color','white','Position',[80 80 1090 height]);
layout = tiledlayout(fig,rows,1,'TileSpacing','compact','Padding','compact');
end

function ax = panel(layout)
ax = nexttile(layout);
ax.Color = 'white'; ax.XColor = '#324256'; ax.YColor = '#324256';
ax.FontName = 'DejaVu Sans'; ax.FontSize = 10;
ax.Box = 'off'; ax.GridAlpha = .18;
hold(ax,'on'); grid(ax,'on');
xlim(ax,[0 24]); xticks(ax,0:4:24);
end

function lines(ax,x,data,colors,styles)
for k = 1:size(data,2)
    stairs(ax,[x;24],[data(:,k);data(end,k)],'Color',colors(k), ...
        'LineStyle',styles(k),'LineWidth',1.75);
end
end

function key(ax,labels)
legend(ax,labels,'Location','best','Box','off','Color','white','TextColor','#24364B', ...
    'FontSize',9,'FontName','DejaVu Sans');
end

function panelTitle(ax,value)
title(ax,value,'Color','#24364B');
end

function heading(layout,value)
title(layout,value,'Color','#24364B','FontSize',16,'FontName','DejaVu Sans');
end

function export(fig,folder,name)
exportgraphics(fig,fullfile(folder,name+".pdf"),'ContentType','vector','BackgroundColor','white');
exportgraphics(fig,fullfile(folder,name+".png"),'Resolution',180,'BackgroundColor','white');
close(fig);
end
