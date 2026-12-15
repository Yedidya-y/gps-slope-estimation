function ride = loadRide(csvFile, recorded, sampleTime_s)
%LOADRIDE Reference altitude and slope from a recorded ride, evenly sampled.
%   The recorded altitude is smoothed over distance and then DEFINED as the
%   true altitude. It is a realistic road profile, not a survey of the road.

raw = readtable(csvFile);
assert(all(diff(raw.time_s) > 0) && all(diff(raw.distance_m) > 0), "Time and distance must increase");

% Remove stops: a long gap is replaced by the time needed at the median speed.
step_s = diff(raw.time_s);
step_m = diff(raw.distance_m);
stopped = step_s > recorded.pauseGap_s;
step_s(stopped) = step_m(stopped) / median(step_m ./ step_s);
time_s = [0; cumsum(step_s)];

% Smooth over distance, forwards and backwards, so the reference has no delay.
grid_m = (0:raw.distance_m(end))';
gridAltitude_m = smoothdata(interp1(raw.distance_m, raw.altitude_m, grid_m), ...
    'gaussian', recorded.referenceWindow_m);
gridSlope = gradient(gridAltitude_m, 1);

ride.time_s     = (0:sampleTime_s:time_s(end))';
ride.distance_m = min(interp1(time_s, raw.distance_m, ride.time_s), grid_m(end));
ride.altitude_m = interp1(grid_m, gridAltitude_m, ride.distance_m);
ride.slope      = interp1(grid_m, gridSlope, ride.distance_m);
assert(~any(isnan([ride.altitude_m; ride.slope])));
end
