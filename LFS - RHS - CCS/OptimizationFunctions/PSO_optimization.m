function [x,fval,exitflag,output, PSO_history] = PSO_optimization(optFun, nvars, lower_bound, upper_bound, options, optionalStr)

    if exist('optionalStr', 'var') < 1
        optionalStr = '';
    end
    
    options = optimoptions(options, 'PlotFcn',  @function_output_PSO);
    
    %definition of the shared values in order to store the optimal points
    PSO_history.bestfval = [];
    PSO_history.bestx = [];
    PSO_history.swarm = [];
    PSO_history.swarmfvals = [];
    PSO_history.stalliterations = [];
    PSO_history.timeElapsed = [];
    
    timeTickPSO = tic;
    [x,fval,exitflag,output] = particleswarm(optFun,nvars,lower_bound,upper_bound,options);

    function stop = function_output_PSO(optimValues,state)
        stop = false;
        
        padval = 1;

        switch state
            case 'init'
                plotBest = plot(optimValues.iteration,optimValues.bestfval, '.b');
                set(plotBest,'Tag','PSO_optimal_evolution');
                xlabel('Iteration','interp','none');
                ylabel('Function value','interp','none')
                title(sprintf('Best Function Value: %g',optimValues.bestfval),'interp','none');
                text(get(plotBest, 'parent'), optimValues.iteration, optimValues.bestfval, num2str(optimValues.bestfval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');

                figure('name', 'Plot of the best configuration among scenarios');
                plotBestConfiguration = bar([0 1], [optimValues.bestx; optimValues.bestx]);
                set(plotBestConfiguration,'Tag','PSO_best_configurations');
                for i = 1:max(size(plotBestConfiguration))
                    plotBestConfiguration(i).XData = plotBestConfiguration(i).XData(1);
                    plotBestConfiguration(i).YData = plotBestConfiguration(i).YData(1);
                    text(get(plotBestConfiguration(i), 'parent'), optimValues.iteration + [plotBestConfiguration(i).XOffset]', plotBestConfiguration(i).YData + padval, cellstr(num2str(plotBestConfiguration(i).YData(1), '%.1f')), 'rotation', 90, 'horiz', 'left');
                end

                xlabel('Iteration','interp','none');
                ylabel('Size (kW or kWh)','interp','none')
                legend('PV (kW)', 'Battery (kWh)', 'DCDC converter (kW)', 'Inverter (kW)', 'Diesel (kw)', 'Tank (l)');

                figure('name', 'Plot of the function value of the swarm');
                plotSwarmVals = plot(optimValues.iteration,optimValues.swarmfvals, '.b');
                set(plotSwarmVals,'Tag','PSO_best_solutions');
                xlabel('Iteration','interp','none');
                ylabel('Function value','interp','none')

                PSO_history.bestfval = optimValues.bestfval;
                PSO_history.bestx = optimValues.bestx;
                PSO_history.swarm = optimValues.swarm;
                PSO_history.swarmfvals = optimValues.swarmfvals;
                % Concatenate current search direction with 
                % searchdir.
                PSO_history.stalliterations = optimValues.stalliterations;
                PSO_history.timeElapsed = toc(timeTickPSO)/60;
                
                fprintf('Iteration\tDate and time\tElapsed time\tIteration time\tBest f(x)\tMean f(x)\tStall iterations\tIn tolerance iterations\n')
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-9.2f\t%-16d\t%-23d\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), PSO_history.timeElapsed(end), PSO_history.timeElapsed(end), optimValues.bestfval, mean(optimValues.swarmfvals), optimValues.stalliterations, 1);
                
            case 'iter'
                plotBest = findobj(get(0,'Children'),'Tag','PSO_optimal_evolution');
                newX = [get(plotBest,'Xdata') optimValues.iteration];
                newY = [get(plotBest,'Ydata') optimValues.bestfval];
                set(plotBest, 'Xdata', newX, 'Ydata',newY);
                if optimValues.stalliterations == 0
                    text(get(plotBest, 'parent'), optimValues.iteration, optimValues.bestfval, num2str(optimValues.bestfval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');
                end
                set(get(get(plotBest, 'parent'),'Title'),'String',sprintf('Best Function Value: %g',optimValues.bestfval));

                plotBestConfiguration = findobj(get(0,'Children'),'Tag','PSO_best_configurations');
                XData_bar = get(plotBestConfiguration,'Xdata');
                YData_bar = get(plotBestConfiguration,'Ydata');

                for i = 1:size(XData_bar, 1)
                    set(plotBestConfiguration(i), 'XData', [XData_bar{i} optimValues.iteration], 'YData', [YData_bar{i} optimValues.bestx(size(optimValues.bestx, 2) - i + 1)]);
                    if optimValues.stalliterations == 0
                        text(get(plotBestConfiguration(i), 'parent'), optimValues.iteration + [plotBestConfiguration(i).XOffset]', optimValues.bestx(size(optimValues.bestx, 2) - i + 1) + padval, cellstr(num2str(optimValues.bestx(size(optimValues.bestx, 2) - i + 1), '%.1f')), 'rotation', 90, 'horiz', 'left');
                    end
                end

                plotSwarmVals = findobj(get(0,'Children'),'Tag','PSO_best_solutions');
                
                XData = get(plotSwarmVals,'Xdata');
                YData = get(plotSwarmVals,'Ydata');
                newX = [XData{1} optimValues.iteration];

                for i = 1:size(XData, 1)
                    set(plotSwarmVals(i), 'XData', newX, 'YData', [YData{i} optimValues.swarmfvals(i)]);
                end

                % Concatenate current point and objective function
                % value with history. x must be a row vector.
                PSO_history.bestfval = [PSO_history.bestfval; optimValues.bestfval];
                PSO_history.bestx = [PSO_history.bestx; optimValues.bestx];
                PSO_history.swarm = [PSO_history.swarm; optimValues.swarm];
                PSO_history.swarmfvals = [PSO_history.swarmfvals; optimValues.swarmfvals];
                PSO_history.stalliterations = [PSO_history.stalliterations; optimValues.stalliterations];
                PSO_history.timeElapsed = [PSO_history.timeElapsed; toc(timeTickPSO)/60];
                
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-9.2f\t%-16d\t%-23d\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), PSO_history.timeElapsed(end), PSO_history.timeElapsed(end) - PSO_history.timeElapsed(end-1), optimValues.bestfval, mean(optimValues.swarmfvals), optimValues.stalliterations, sum(PSO_history.bestfval < optimValues.bestfval*(1+options.FunctionTolerance)));
        
            case 'done'
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-9.2f\t%-16d\t%-23d\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), PSO_history.timeElapsed(end), PSO_history.timeElapsed(end) - PSO_history.timeElapsed(end-1), optimValues.bestfval, mean(optimValues.swarmfvals), optimValues.stalliterations, sum(PSO_history.bestfval < optimValues.bestfval*(1+options.FunctionTolerance)));
            otherwise
                fprintf('else\n');
        end
        save(sprintf('currentHistory%s.mat', optionalStr));
    end
end

