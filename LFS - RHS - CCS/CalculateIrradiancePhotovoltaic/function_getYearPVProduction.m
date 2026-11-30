function [ PVProduction, moduleTemperature, ambientTemperature, yearTiltedIrradiance, yearGlobalIrradiance, yearDiffuseIrradiance, yearBeamIrradiance, fraction_diffuse, ...
    kt_hourly, Kt_daily, Kt_monthly ] = function_getYearPVProduction(PV_capacity, std_profiles_ambient_temperatures, derating_factor, derating_temperature_slope, T_noct, ...
    efficiency_mppt, monthly_irradiance_values, latitude, longitude, timeZone, surfaceSlope, surfaceAzimuth)
%function_getYearPVProduction(PV_capacity, std_profiles_ambient_temperatures, derating_factor, derating_temperature_slope, T_noct, efficiency_mppt, monthly_irradiance_values, latitude, longitude, timeZone, surfaceSlope, surfaceAzimuth) computes the PV production of a plant.
%   The available irradiance on the PV surface is computed using function_getYearTiltedIrradiance.
%   The direct, diffuse and albedo irradiance are evaluated according to the HDKR model described in the Solar Engineering of Thermal Process.
%   Finally, the PV production is computed by the model described in the same book.
%
%   The parameters of the model are quite easy to be understood:
%
%   PV_capacity is the nominal power of the PV plant
%   std_profiles_ambient_temperatures are a matrix (12x24) of the hourly ambient temperature profiles that are linearly combined in order to define the hourly temperatures for the year.
%   derating_factor is the derating factor of the PV plant
%   derating_temperature_slope is the coefficient of efficiency loss due to the increasing temperature (negative)
%   T_noct is the normal operating cell temperature
%   efficiency_mppt is the maximum efficiency of the module (%)
%	monthly_kt_values are the average monthly kt values (a vector of 12 elements)
%	latitude and longitude of the site
%	timeZone is the timezone of the site
%   surfaceSlope and surfaceAzimuth are respectively the tilt and azimuth of the surface

    Gstc=1000; %irradiance W/m^2 in standard condition
    Tstc=25; %temperature in standard test condition (°C)
    Ta_noct = 25; %normal operating ambient temperature
    talpha = 0.9; %product between the trasmissivity and absorbance for the panel. According to the book Solar Engineering of thermal process pg 758 can be approximated with 0.9

    efficiency_mppt = efficiency_mppt/100;
    
    Tstc = Tstc +273.16;
    Ta_noct = Ta_noct + 273.16;
    T_noct = T_noct + 273.16;
    derating_temperature_slope=derating_temperature_slope/100;
    %get irradiance at the speified latitude and longitude with the specified azimuth and slope
    [ yearTiltedIrradiance, yearGlobalIrradiance, yearDiffuseIrradiance, yearBeamIrradiance, fraction_diffuse, kt_hourly, Kt_daily, Kt_monthly ] = function_getYearTiltedIrradiance(monthly_irradiance_values, latitude, longitude, timeZone, surfaceSlope, surfaceAzimuth);
    
    PVProduction = zeros(size(yearTiltedIrradiance));
    moduleTemperature = zeros(size(yearTiltedIrradiance));
    ambientTemperature= zeros(size(yearTiltedIrradiance));
    
    for m=1:12
        if m < 12
            nDays = 30;
        else
            nDays = 35;
        end
        
        previousM = m-1;
        if previousM <= 0
            previousM = 12;
        end
        nextM = m+1;
        if nextM > 12
            nextM = 1;
        end
        
        for d= 1:nDays
            
            %interpolate linearly the temperature profile between months
            if d <= nDays/2
                ambientTemperature((m-1)*30*24 + (d-1)*24 + (1:24),1) = (1-(nDays/2+d)/nDays)*std_profiles_ambient_temperatures(previousM,:) + (nDays/2+d)/nDays*std_profiles_ambient_temperatures(m,:) +273.16;
            else
                ambientTemperature((m-1)*30*24 + (d-1)*24 + (1:24),1) = (1-(d-nDays/2)/nDays)*std_profiles_ambient_temperatures(m,:) + (d-nDays/2)/nDays*std_profiles_ambient_temperatures(nextM,:) + 273.16;
            end
            
            for h=1:24
                
                h_year = (m-1)*30*24 + (d-1)*24 + h;
                
                moduleTemperature(h_year, 1) = (ambientTemperature(h_year, 1) + (T_noct - Ta_noct)*(yearTiltedIrradiance(h_year, 1)/Gstc)*(1-efficiency_mppt*(1-derating_temperature_slope*Tstc)/talpha)) ...
                    / (1+ (T_noct - Ta_noct)*(yearTiltedIrradiance(h_year, 1)/Gstc)*(derating_temperature_slope*efficiency_mppt/talpha));
                
                PVProduction(h_year, 1) = PV_capacity*derating_factor*yearTiltedIrradiance(h_year, 1)/Gstc*(1+derating_temperature_slope*(moduleTemperature(h_year, 1)-Tstc));
                
            end
        end
    end

    ambientTemperature = ambientTemperature -273.16;
    moduleTemperature = moduleTemperature -273.16;

end

