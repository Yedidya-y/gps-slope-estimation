function ride = simulateRide(segments, speed_mps, sampleTime_s)
%SIMULATERIDE Noise-free altitude and slope for a ride with known slopes.
%   Slope is the ratio of climb to distance travelled (0.06 = 6%). Road
%   distance is used for horizontal distance, an error below 0.5% at 10% slope.

duration_s = segments(:, 1);
slope      = segments(:, 2) / 100;

breakTime_s     = [0; cumsum(duration_s)];
breakAltitude_m = [0; cumsum(duration_s .* speed_mps .* slope)];

ride.time_s     = (0:sampleTime_s:breakTime_s(end))';
ride.distance_m = speed_mps * ride.time_s;
ride.altitude_m = interp1(breakTime_s, breakAltitude_m, ride.time_s);  % exact: altitude is piecewise linear
ride.slope      = interp1(breakTime_s, [slope; slope(end)], ride.time_s, 'previous');
assert(~any(isnan(ride.altitude_m)) && ~any(isnan(ride.slope)));
end
