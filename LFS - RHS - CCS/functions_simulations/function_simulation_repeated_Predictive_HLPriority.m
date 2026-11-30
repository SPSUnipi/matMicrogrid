function [ avg_totalNPC, std_totalNPC, CoE, total_NPC, CF, Cost, costs_oem, inSiteFuelPrice, pInverter, pDiesel, dieselCommit, pBattery, Ebatt, fuelConsumption, levelTank, CurtLoad_LoPty, CurtLoad_HiPty, ...
        CurtRen, refueling_hour_requested, refueling_hour_occurred, PVProduction, load_data_LoPty, load_data_HiPty, battery_rainflow, ...
        batteryRainFlowTurningPoints, battery_n_cycles, battery_deepth_cycles, cyclesMap ] = ...
        function_simulation_repeated_Predictive_HLPriority(do_predictive, discount_rate, project_lifetime, step_size, ...
        nStepsForecast, load_forecast_LoPty, load_forecast_HiPty, PVProduction_pu_forecast, nHoursUpdate, ...
        load_data_LoPty, load_data_HiPty, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
        PV_size, PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu, renewable_curtail_cost, ...
        battery_size, battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
        DCDC_size, DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
        inverter_size, inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
        generator_size, generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
        tank_size, tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, seedsPDF, ...
        showUpdates, cplex_options, timeout, timeout_cost)
    
    if (exist('showUpdates', 'var') < 1)
        showUpdates = 0;
    end
    if (exist('cplex_options', 'var') < 1)
        cplex_options = cplexoptimset('cplex');
    end
    if (exist('timeout', 'var') < 1)
        timeout = +inf;
    end
    if (exist('timeout_cost', 'var') < 1)
        timeout_cost = +inf;
    end
    
    timeRep = tic;
    
    nCycles = size(load_data_LoPty,1);
    
    total_NPC = cell(nCycles, 1);
    CoE = cell(nCycles, 1);
    CF = cell(nCycles, 1);
    Cost = cell(nCycles, 1);
    pInverter = cell(nCycles, 1);
    pDiesel = cell(nCycles, 1);
    dieselCommit = cell(nCycles, 1);
    pBattery = cell(nCycles, 1);
    Ebatt = cell(nCycles, 1);
    fuelConsumption = cell(nCycles, 1);
    levelTank = cell(nCycles, 1);
    CurtLoad_LoPty = cell(nCycles, 1);
    CurtLoad_HiPty = cell(nCycles, 1);
    CurtRen = cell(nCycles, 1);
    refueling_hour_requested = cell(nCycles, 1);
    refueling_hour_occurred = cell(nCycles, 1);
    battery_rainflow = cell(nCycles, 1);
    batteryRainFlowTurningPoints = cell(nCycles, 1);
    battery_n_cycles = cell(nCycles, 1);
    battery_deepth_cycles = cell(nCycles, 1);
    cyclesMap = cell(nCycles, 1);
    costs_oem = cell(nCycles, 1);
    inSiteFuelPrice = cell(nCycles, 1);
    
    PVProduction = cell(nCycles, 1);
    
    for s_id=1:nCycles
        rng(seedsPDF{s_id});
    
        [ total_NPC{s_id}, CoE{s_id}, CF{s_id}, Cost{s_id}, costs_oem{s_id}, inSiteFuelPrice{s_id}, pInverter{s_id}, pDiesel{s_id}, dieselCommit{s_id}, ...
            pBattery{s_id}, Ebatt{s_id}, fuelConsumption{s_id}, levelTank{s_id}, CurtLoad_LoPty{s_id}, CurtLoad_HiPty{s_id}, ...
            CurtRen{s_id}, refueling_hour_requested{s_id}, refueling_hour_occurred{s_id}, PVProduction{s_id}, ~, ~, battery_rainflow{s_id}, ...
            batteryRainFlowTurningPoints{s_id}, battery_n_cycles{s_id}, battery_deepth_cycles{s_id}, cyclesMap{s_id} ] = ...
            ...
            function_simulateYearCost_Predictive_HLPriority(do_predictive, discount_rate, project_lifetime, step_size, ...
                nStepsForecast, load_forecast_LoPty{s_id}, load_forecast_HiPty{s_id}, PVProduction_pu_forecast{s_id}, nHoursUpdate, ...
                load_data_LoPty{s_id}, load_data_HiPty{s_id}, load_curtailment_cost_LoPty, load_curtailment_cost_HiPty, ...
                PV_size, PV_lifetime, PV_capital_cost, PV_maintenance_cost, PVProduction_pu{s_id}, renewable_curtail_cost, ...
                battery_size, battery_lifetime, battery_capital_cost, battery_maintenance_cost, battery_max_SOC, battery_min_SOC, battery_max_C, battery_efficiency, battery_initial_SOC, SOC_intervals, squilibrium_cost, ...
                DCDC_size, DCDC_lifetime, DCDC_capital_cost, DCDC_maintenance_cost, DCDC_efficiency, ...
                inverter_size, inverter_lifetime, inverter_capital_cost, inverter_maintenance_cost, inverter_efficiency, ...
                generator_size, generator_lifetime, generator_capital_cost, fuel_consumption_function, fuel_cost_function, diesel_maintenance_cost, ...
                tank_size, tank_lifetime, tank_capital_cost, tank_maintenance_cost, tank_initial_level, level_procurement_signal, tank_procurement_volume, tank_procurement_pdf, ...
                showUpdates, cplex_options, timeout, timeRep, timeout_cost);
            
            
        if toc(timeRep) > timeout
            break;
        end
    end
    
    timeProva = toc(timeRep);
    
    if toc(timeRep) > timeout
        avg_totalNPC = timeout_cost/1000;
        std_totalNPC = 0;
        
        if showUpdates
            fprintf('\nTIMEOUT ELAPSED: time %.2f, PV  %.2f, battery %.2f, DCDC %.2f, inverter %.2f, diesel %.2f, tank %.2f\n\n', timeProva/60, PV_size, battery_size, DCDC_size, inverter_size, generator_size, tank_size);
        end
    else
        avg_totalNPC = mean(cell2mat(total_NPC))/1000;
        std_totalNPC = std(cell2mat(total_NPC)/1000)/sqrt(nCycles);

        if showUpdates
            fprintf('time %.2f, fval %.2f, PV  %.2f, battery %.2f, DCDC %.2f, inverter %.2f, diesel %.2f, tank %.2f\n', timeProva/60, avg_totalNPC, PV_size, battery_size, DCDC_size, inverter_size, generator_size, tank_size);
        end
    end
    
    %fprintf('Time for a cycle: %.2f\n', toc(timeRep));

end

