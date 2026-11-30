function [ yearTiltedIrradiance, yearGlobalIrradiance, yearDiffuseIrradiance, yearBeamIrradiance, fraction_diffuse, kt_hourly, Kt_daily, Kt_monthly ] = ...
    function_getYearTiltedIrradiance(monthly_kt_values, latitude, longitude, timeZone, surfaceSlope, surfaceAzimuth)
% Function description
% the function computes the hourly irradiance value for a year based on the Graham model.
% monthly_kt_values are the average monthly kt values (a vector of 12 elements)
% latitude and longitude of the site
% timeZone is the timezone of the site
% surfaceSlope and surfaceAzimuth are respectively the tilt and azimuth of the surface


    [ yearGlobalIrradiance, kt_hourly, Kt_daily, Kt_monthly ] = generateYearIrradiance(monthly_kt_values);
    
    nHours = size(yearGlobalIrradiance,1);
    yearTiltedIrradiance = zeros(size(yearGlobalIrradiance));
    yearDiffuseIrradiance = zeros(size(yearGlobalIrradiance));
    yearBeamIrradiance = zeros(size(yearGlobalIrradiance));
    fraction_diffuse = zeros(size(yearGlobalIrradiance));
    
    rohg = 0.4;%albedo
    d_previous = 0;
    
    for i=1:nHours
        
        if yearGlobalIrradiance(i) > 0
        
            %Erbs Model (1982)
            if kt_hourly(i) <= 0.22
                fraction_diffuse(i) = 1 -0.09*kt_hourly(i);
            elseif kt_hourly(i) <= 0.8
                fraction_diffuse(i) = 0.9511 -0.1604*kt_hourly(i)+4.388*kt_hourly(i)^2-16.638*kt_hourly(i)^3+12.336*kt_hourly(i)^4;
            else
                fraction_diffuse(i) = 0.165;
            end

            d=floor(i/24)+1;
            h = i - 24*(d-1);
            
            if d > d_previous
                d_previous = d;
                [extraterrestrialIrradiance, cosIncidenceAngleHorizEq, cosIncidenceAngleTiltedEq, cosIncidenceAngleTilted, cosIncidenceAngleHoriz, Gextra, sunrise_angle, sunset_angle] = getHourlyExtraterrestrialIrradiance(h, d, latitude, longitude, timeZone, surfaceAzimuth, surfaceSlope);
            else
                [extraterrestrialIrradiance, cosIncidenceAngleHorizEq, cosIncidenceAngleTiltedEq, cosIncidenceAngleTilted, cosIncidenceAngleHoriz, Gextra, sunrise_angle, sunset_angle] = getHourlyExtraterrestrialIrradiance(h, d, latitude, longitude, timeZone, surfaceAzimuth, surfaceSlope, sunrise_angle, sunset_angle);
            end

            if extraterrestrialIrradiance > 0
                yearGlobalIrradiance(i) = yearGlobalIrradiance(i);%extraterrestrialIrradiance;

                yearDiffuseIrradiance(i) = fraction_diffuse(i)*yearGlobalIrradiance(i);
                yearBeamIrradiance(i) = yearGlobalIrradiance(i) - yearDiffuseIrradiance(i);

                Ai = min(yearBeamIrradiance(i)/extraterrestrialIrradiance, 1); %anisotropic index

                f = sqrt(yearBeamIrradiance(i)/yearGlobalIrradiance(i)); %final factor for the horizon brightening

                if (cosIncidenceAngleTiltedEq ==0) && (cosIncidenceAngleHorizEq ==0)
                    Rb=1;
                else
                    Rb = cosIncidenceAngleTiltedEq/cosIncidenceAngleHorizEq;
                end
                
                Rb = min(Rb, 1);

                yearTiltedIrradiance(i) = (yearBeamIrradiance(i) + yearDiffuseIrradiance(i)*Ai)*Rb + yearDiffuseIrradiance(i)*(1-Ai)*(1+cos(surfaceSlope/180*pi))/2*(1+f*sin(surfaceSlope/180*pi/2)^3)+yearGlobalIrradiance(i)*rohg*(1-cos(surfaceSlope/180*pi))/2;
            end
        
        end
        
    end
    

end

