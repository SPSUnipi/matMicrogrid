function [ yearIrradiance, kt_hourly, Kt_daily, Kt_monthly ] = generateYearIrradiance(monthly_values)

    load('GrahamModel.mat');
    load('data.mat');

    yearIrradiance = zeros(365*24,1);
    Kt_daily = zeros(365, 1);
    kt_hourly = zeros(365*24,1);
    Kt_monthly = zeros(12, 1);
    
    selectedNHours = size(selectHoursInterval, 2);
    
    nGroups = size(groupsMax, 2);
    
    ARMAmodelMonthly = arima('AR', modelMonthlyArima{end,1}.AR{:}, 'Variance', modelMonthlyArima{end,1}.Variance, 'Distribution', 'Gaussian', 'Constant', 0);
    
    Y0 = 0;
    
    for m=1:12
        nDays = 30;
        if m == 12
            nDays = 35;
        end
        
        data = simulate(ARMAmodelMonthly, nDays, 'Y0', Y0); % these data are gaussianised, they must be translated into real kt using the antitransformation
        Y0 = data(end);
        
        indexDist = 0; %this index identifies the probability density function of daily kt according to the monthly value
        for i=1:nGroups
            if groupsMax(i) > monthly_values(m)
                indexDist = i;
                break;
            end
        end
        
        data_uniformized = 1/2*(1+erf(data/sqrt(2)));
        
        real_data = interp1(monthlyGroups{indexDist, 3}(:, 2), monthlyGroups{indexDist, 3}(:, 1), data_uniformized);
        
        Kt_daily((m-1)*30+(1:nDays), 1) = real_data;
        
    end
    
    nDistributionDaily = size(groupsDailyMax, 2);

    for d=1:365
        
        indexDay = 0;
        for i = 1:nDistributionDaily
            if groupsDailyMax(i) > Kt_daily(d, 1)
                indexDay = i;
                break;
            end
        end
        
        lambda = Kt_daily(d, 1) + x_coeff(1)*Kt_daily(d, 1)^3*(1-Kt_daily(d, 1));
        epsilon = x_coeff(2)*(1-Kt_daily(d, 1));
        kappa = x_coeff(3)*(1-Kt_daily(d, 1))/Kt_daily(d, 1);

        aplha_gaussianised_kt = simulate(modelHourlyARMA, selectedNHours);
        
        for h = 1:selectedNHours
            if h == 1
                [extraterrestrialIrradiance, cosAzimuth, ~, ~, cosAzimuth_Other, Gextra, sunrise_angle, sunset_angle] = getHourlyExtraterrestrialIrradiance(selectHoursInterval(h), d, latitude, longitude, time_zone, 0, 0);
            else
                [extraterrestrialIrradiance, cosAzimuth, ~, ~, cosAzimuth_Other, Gextra, sunrise_angle, sunset_angle] = getHourlyExtraterrestrialIrradiance(selectHoursInterval(h), d, latitude, longitude, time_zone, 0, 0, sunrise_angle, sunset_angle);
            end
            
            if cosAzimuth > 0

                kt_expected = lambda + epsilon * exp( -kappa /cosAzimuth);


                alpha_uniformized_kt = 1/2*(1 + erf(aplha_gaussianised_kt(h)/sqrt(2)));
                real_aplha_kt = interp1(clusteredHourlyDataDailyBased{indexDay, 7}(:, 2), clusteredHourlyDataDailyBased{indexDay, 7}(:, 1), alpha_uniformized_kt);

                real_kt = kt_expected + real_aplha_kt;
                if real_kt > 1
                    real_kt = 1;
                elseif real_kt < 0
                    real_kt = 0;
                end

                kt_hourly((d-1)*24 + selectHoursInterval(h), 1) = real_kt;


                yearIrradiance((d-1)*24 + selectHoursInterval(h), 1) = extraterrestrialIrradiance .*real_kt; %gloHoriz_Extraterrestrial((d-1)*24 + selectHoursInterval(h), 1) .* real_kt;
            end
        
        end

    end
    
    for m=1:12
        nDays = 30;
        if m == 12
            nDays = 35;
        end
        
        Kt_monthly(m) = sum(yearIrradiance((m-1)*30*24 + (1:1:(nDays*24)), 1))/sum(gloHoriz_Extraterrestrial((m-1)*30*24 + (1:1:(nDays*24)), 1));
        
    end

end

