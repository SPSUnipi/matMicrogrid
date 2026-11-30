function [extraterrestrialIrradiance, cosIncidenceAngle, Gextra] = getHourlyIrradiance(hour, day, latitude, longitude, timeZone, surfaceSlope, surfaceAzimuth)
    %angles in degrees
    %hour from 0 to 23
    
    latAngle = latitude*2*pi/360;
    slopeAngle = surfaceSlope*2*pi/360;
    surfaceAzimuthAngle = surfaceAzimuth*2*pi/360;
    
    Gsc = 1367; %Costante solare extraterrestre (W/m^2)

    B = (day-1)*2*pi/365;
    
    %correzione sull'ora solare rispetto a quella terrestre (in minuti)
    E = 229.2*(0.000075 + 0.001868*cos(B) - 0.032077*sin(B)-0.014615 * cos(2*B) - 0.04089*sin(2*B));
    
    solarAngle = (hour+E/60 - 4*(timeZone-longitude)/60)/24*2*pi-pi;

    Gextra = Gsc*(1.000110+ 0.034221*cos(B) + 0.001280*sin(B) + 0.000719*cos(2*B) +0.000077*sin(2*B)); %Calcolo dell'irradianza extraterrestre secondo Spencer (1971) e citato da Iqbal 1983
    %Gsc*(1+0.033*cos(360*day/365));
    
    declinationAngle = (0.006918-0.399912*cos(B) + 0.070257 * sin(B) ...
        -0.006758*cos(2*B) + 0.000907*sin(2*B) - 0.002697*cos(3*B)+0.00148*sin (3*B)); %Calcolo della declinazione secondo Spencer (1971) e citato da Iqbal 1983 in radianti
    %23.45*sin(360*(284+day)/365); %Calcolo della declinazione secondo Cooper (1969)
    
    cosIncidenceAngle = sin(declinationAngle)*sin(latAngle)*cos(slopeAngle) - sin(declinationAngle)*cos(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle) ...
        +cos(declinationAngle)*cos(latAngle)*cos(slopeAngle)*cos(solarAngle) + cos(declinationAngle)*sin(latAngle)*sin(slopeAngle)*cos(surfaceAzimuthAngle)*cos(solarAngle) ...
        + cos (declinationAngle)*sin(slopeAngle)*sin(surfaceAzimuthAngle)*sin(solarAngle);
    
    extraterrestrialIrradiance = Gextra * cosIncidenceAngle;
    
    if extraterrestrialIrradiance < 0
        extraterrestrialIrradiance = 0;
    end
end

