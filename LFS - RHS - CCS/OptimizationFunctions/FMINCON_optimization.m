function [x,fval,exitflag,output, FMINCON_history] = FMINCON_optimization(optFun, x0, lower_bound, upper_bound, options, optionalStr)

    if exist('optionalStr', 'var') < 1
        optionalStr = '';
    end
    if isempty(x0)
        x0 = lower_bound;
    end
    if exist('options', 'var')
        options = optimoptions(options, 'PlotFcn',  @function_output_FMINCON);...{@optimplotx, @optimplotfval,@optimplotfirstorderopt});%
    else
        options = optimoptions('fmincon', 'PlotFcn', @function_output_FMINCON);
    end
    
    %definition of the shared values in order to store the optimal points
    FMINCON_history.fval = [];
    FMINCON_history.x = [];
    FMINCON_history.funccount = [];
    FMINCON_history.gradient = [];
    FMINCON_history.timeElapsed = [];
    
    timeTickPSO = tic;
    [x,fval,exitflag,output] = fmincon(optFun,x0, [], [], [], [],lower_bound,upper_bound, [], options);

    function stop = function_output_FMINCON(x, optimValues, state)
        stop = false;
        
        padval = 1;

        switch state
            case 'init'
                plotBest = plot(optimValues.iteration,optimValues.fval, '.b');
                set(plotBest,'Tag','FMINCON_optimal_evolution');
                xlabel('Iteration','interp','none');
                ylabel('Function value','interp','none')
                title(sprintf('Best Function Value: %g',optimValues.fval),'interp','none');
                text(get(plotBest, 'parent'), optimValues.iteration, optimValues.fval, num2str(optimValues.fval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');

                figure('name', 'Plot of the best configuration among scenarios');
                plotBestConfiguration = bar([0 1], [x; x]);
                set(plotBestConfiguration,'Tag','FMINCON_best_configurations');
                for i = 1:max(size(plotBestConfiguration))
                    plotBestConfiguration(i).XData = plotBestConfiguration(i).XData(1);
                    plotBestConfiguration(i).YData = plotBestConfiguration(i).YData(1);
                    text(get(plotBestConfiguration(i), 'parent'), optimValues.iteration + [plotBestConfiguration(i).XOffset]', plotBestConfiguration(i).YData + padval, cellstr(num2str(plotBestConfiguration(i).YData(1), '%.1f')), 'rotation', 90, 'horiz', 'left');
                end

                xlabel('Iteration','interp','none');
                ylabel('Size (kW or kWh)','interp','none')
                legend('PV (kW)', 'Battery (kWh)', 'DCDC converter (kW)', 'Inverter (kW)', 'Diesel (kw)', 'Tank (l)');

                FMINCON_history.fval = optimValues.fval;
                FMINCON_history.x = x;
                FMINCON_history.funccount = optimValues.funccount;
                FMINCON_history.gradient = optimValues.gradient;
                FMINCON_history.timeElapsed = toc(timeTickPSO)/60;
                figure(plotBest.Parent.Parent);
                fprintf('Iteration\tDate and time\tElapsed time\tIteration time\tBest f(x)\tGradient norm\n')
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-13.2f\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), FMINCON_history.timeElapsed(end), FMINCON_history.timeElapsed(end), optimValues.fval, norm(optimValues.gradient));
                
            case 'iter'
                plotBest = findobj(get(0,'Children'),'Tag','FMINCON_optimal_evolution');
                newX = [get(plotBest,'Xdata') optimValues.iteration];
                newY = [get(plotBest,'Ydata') optimValues.fval];
                set(plotBest, 'Xdata', newX, 'Ydata',newY);
                if any(FMINCON_history.x ~= x)
                    text(get(plotBest, 'parent'), optimValues.iteration, optimValues.fval, num2str(optimValues.fval, '%.1f'), 'HorizontalAlignment', 'Center', 'VerticalAlignment', 'Bottom');
                end
                set(get(get(plotBest, 'parent'),'Title'),'String',sprintf('Best Function Value: %g',optimValues.fval));

                plotBestConfiguration = findobj(get(0,'Children'),'Tag','FMINCON_best_configurations');
                XData_bar = get(plotBestConfiguration,'Xdata');
                YData_bar = get(plotBestConfiguration,'Ydata');

                for i = 1:size(XData_bar, 1)
                    set(plotBestConfiguration(i), 'XData', [XData_bar{i} optimValues.iteration], 'YData', [YData_bar{i} x(size(x, 2) - i + 1)]);
                    if any(FMINCON_history.x ~= x)
                        text(get(plotBestConfiguration(i), 'parent'), optimValues.iteration + [plotBestConfiguration(i).XOffset]', x(size(x, 2) - i + 1) + padval, cellstr(num2str(x(size(x, 2) - i + 1), '%.1f')), 'rotation', 90, 'horiz', 'left');
                    end
                end

                % Concatenate current point and objective function
                % value with history. x must be a row vector.
                FMINCON_history.fval = [FMINCON_history.fval; optimValues.fval];
                FMINCON_history.x = [FMINCON_history.x; x];
                FMINCON_history.funccount = [FMINCON_history.funccount; optimValues.funccount];
                FMINCON_history.gradient = [FMINCON_history.gradient; optimValues.gradient];
                FMINCON_history.timeElapsed = [FMINCON_history.timeElapsed; toc(timeTickPSO)/60];
                figure(plotBest.Parent.Parent);
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-13.2f\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), FMINCON_history.timeElapsed(end), FMINCON_history.timeElapsed(end) - FMINCON_history.timeElapsed(end-1), optimValues.fval, norm(optimValues.gradient));
        
            case 'done'
                fprintf('%-9d\t%-13s\t%-12.2f\t%-14.2f\t%-9.2f\t%-13.2f\n', optimValues.iteration, datetime('now', 'Format', 'd-MM HH:mm'), FMINCON_history.timeElapsed(end), FMINCON_history.timeElapsed(end) - FMINCON_history.timeElapsed(end-1), optimValues.fval, norm(optimValues.gradient));
            otherwise
                fprintf('else\n');
        end
        save(sprintf('currentHistory%s.mat', optionalStr));
    end
end

