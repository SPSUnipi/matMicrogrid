function [x,fval,decade, ICA_history] = ICA_optimization(optFun, nvars, lower_bound, upper_bound, options, optionalStr)

    if exist('optionalStr', 'var') < 1
        optionalStr = '';
    end
    
    %options = optimoptions(options, 'PlotFcn',  @function_output_ICA);
    if exist('options', 'var') < 1
        options = struct();
    end
    if ~isfield(options, 'DisplayParams')
        options.DisplayParams = struct();
    end
    if ~isfield(options.DisplayParams, 'PlotFcn')
        options.DisplayParams.PlotFcn = @function_output_ICA;
    end
    
    %definition of the shared values in order to store the optimal points
    ICA_history.bestfval = [];
    ICA_history.bestx = [];
    ICA_history.ImperialistsColoniesCosts = []; %Each row is an iteration
    ICA_history.ImperialistsNumber = []; %Each row is an iteration
    ICA_history.stalliterations = [];
    ICA_history.timeElapsed = [];
    
    timeTickICA = tic;
    [x,fval,decade] = ImperialistCompetitiveAlgorithm(optFun,nvars,lower_bound,upper_bound,options);

    function stop = function_output_ICA(Decade, Empires, params)
        stop = false;
        
        padval = 1;

        if Decade == 0
            [it_fval, id] = min([Empires.ImperialistCost]);
            figure('name', 'Plot of the optimization cost function among scenarios');
            plotBest = plot(Decade, it_fval, '.b');
            set(plotBest,'Tag','ICA_optimal_evolution');
            xlabel('Iteration','interp','none');
            ylabel('Function value','interp','none')
            title(sprintf('Best Function Value: %.2f',it_fval),'interp','none');
            text(get(plotBest, 'parent'), Decade, it_fval, num2str(it_fval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');

            figure('name', 'Plot of the best configuration among scenarios');
            plotBestConfiguration = bar([0 1], [Empires(id).ImperialistPosition; Empires(id).ImperialistPosition]);
            set(plotBestConfiguration,'Tag','ICA_best_configurations');
            for i = 1:max(size(plotBestConfiguration))
                plotBestConfiguration(i).XData = plotBestConfiguration(i).XData(1);
                plotBestConfiguration(i).YData = plotBestConfiguration(i).YData(1);
                text(get(plotBestConfiguration(i), 'parent'), Decade + [plotBestConfiguration(i).XOffset]', plotBestConfiguration(i).YData + padval, cellstr(num2str(plotBestConfiguration(i).YData(1), '%.1f')), 'rotation', 90, 'horiz', 'left');
            end

            xlabel('Iteration','interp','none');
            ylabel('Size (kW or kWh)','interp','none')
            legend('PV (kW)', 'Battery (kWh)', 'DCDC converter (kW)', 'Inverter (kW)', 'Diesel (kw)', 'Tank (l)');
            
            Imperialists = [];
            Colonies = [];
            
            imperialistsNumber = numel(Empires);
            for i = 1:imperialistsNumber
                Imperialists = [Imperialists; Empires(i).ImperialistCost];
                Colonies = [Colonies; Empires(i).ColoniesCost];
            end
            ImperialistsColonies = [Imperialists; Colonies];

            figure('name', 'Plot of the function value of the swarm');
            plotImperialistsColonies = plot(Decade,ImperialistsColonies, '.b');
            set(plotImperialistsColonies,'Tag','ICA_costs_solutions');
            xlabel('Iteration','interp','none');
            ylabel('Function value','interp','none')
            
            ICA_history.bestfval = it_fval;
            ICA_history.bestx = Empires(id).ImperialistPosition;
            ICA_history.ImperialistsColoniesCosts = [Imperialists; Colonies]'; %Each row is an iteration
            ICA_history.ImperialistsNumber = imperialistsNumber; %Each row is an iteration
            ICA_history.stalliterations = 1;
            ICA_history.timeElapsed = toc(timeTickICA)/60;

            fprintf('Iteration\tDate and time\tElapsed time\tIteration time\tBest f(x)\tMean f(x)\tIn tolerance iterations\n')
            fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-9.2f\t%-16d\t%-23d\n', Decade, datetime('now', 'Format', 'd-MM HH:mm'), ICA_history.timeElapsed(end), ICA_history.timeElapsed(end), it_fval, mean(ICA_history.ImperialistsColoniesCosts), 1);
        else
            [it_fval, id] = min([Empires.ImperialistCost]);

            plotBest = findobj(get(0,'Children'),'Tag','ICA_optimal_evolution');
            newX = [get(plotBest,'Xdata') Decade];
            newY = [get(plotBest,'Ydata') it_fval];
            set(plotBest, 'Xdata', newX, 'Ydata',newY);
            if any(Empires(id).ImperialistPosition ~= ICA_history.bestx(end, :))
                text(get(plotBest, 'parent'), Decade, it_fval, num2str(it_fval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');
            end
            set(get(get(plotBest, 'parent'),'Title'),'String',sprintf('Best Function Value: %g',it_fval));

            plotBestConfiguration = findobj(get(0,'Children'),'Tag','ICA_best_configurations');
            XData_bar = get(plotBestConfiguration,'Xdata');
            YData_bar = get(plotBestConfiguration,'Ydata');

            for i = 1:size(XData_bar, 1)
                set(plotBestConfiguration(i), 'XData', [XData_bar{i} Decade], 'YData', [YData_bar{i} Empires(id).ImperialistPosition(size(Empires(id).ImperialistPosition, 2) - i + 1)]);
                 if any(Empires(id).ImperialistPosition ~= ICA_history.bestx(end, :))
                    text(get(plotBestConfiguration(i), 'parent'), Decade + [plotBestConfiguration(i).XOffset]', Empires(id).ImperialistPosition(size(Empires(id).ImperialistPosition, 2) - i + 1) + padval, cellstr(num2str( Empires(id).ImperialistPosition(size(Empires(id).ImperialistPosition, 2) - i + 1), '%.1f')), 'rotation', 90, 'horiz', 'left');
                 end
            end

            plotImperialistsColonies = findobj(get(0,'Children'),'Tag','ICA_costs_solutions');
            Imperialists = [];
            Colonies = [];
            
            imperialistsNumber = numel(Empires);
            for i = 1:imperialistsNumber
                Imperialists = [Imperialists; Empires(i).ImperialistCost];
                Colonies = [Colonies; Empires(i).ColoniesCost];
            end
            ImperialistsColonies = [Imperialists; Colonies];

            XData = get(plotImperialistsColonies,'Xdata');
            YData = get(plotImperialistsColonies,'Ydata');
            newX = [XData{1} Decade];

            for i = 1:size(XData, 1)
                set(plotImperialistsColonies(i), 'XData', newX, 'YData', [YData{i} ImperialistsColonies(i)]);
            end

            % Concatenate current point and objective function
            % value with history. x must be a row vector.
            ICA_history.bestfval = [ICA_history.bestfval; it_fval];
            ICA_history.bestx = [ICA_history.bestx; Empires(id).ImperialistPosition];
            ICA_history.ImperialistsColoniesCosts = [ICA_history.ImperialistsColoniesCosts; [Imperialists; Colonies]']; %Each row is an iteration
            ICA_history.ImperialistsNumber = [ICA_history.ImperialistsNumber; numel(Empires)]; %Each row is an iteration
            ICA_history.stalliterations = [ICA_history.stalliterations; sum(ICA_history.bestfval < it_fval*(1+params.AlgorithmParams.tolerance))];
            ICA_history.timeElapsed = [ICA_history.timeElapsed; toc(timeTickICA)/60];

            fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-9.2f\t%-16d\t%-23d\n', Decade, datetime('now', 'Format', 'd-MM HH:mm'), ICA_history.timeElapsed(end), ICA_history.timeElapsed(end) - ICA_history.timeElapsed(end-1), it_fval, mean(ImperialistsColonies), ICA_history.stalliterations(end));
        end
        drawnow;
        pause(0.01);
        save(sprintf('currentHistory%s.mat', optionalStr));
    end
end

