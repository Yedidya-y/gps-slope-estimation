function map = learnSlopeMap(distance_m, altitude_m, grid_m, window_m)
%LEARNSLOPEMAP Slope along a route, learned from earlier rides on it.
%   distance_m, altitude_m   measured position along the route and altitude,
%                            one column per ride
%   grid_m                   positions of the map, evenly spaced column
%   window_m                 length of the Gaussian smoothing window
%   The map is computed after the ride, so the smoothing uses the road on both
%   sides of every point and adds no delay. Averaging the rides reduces the part
%   of the GPS error that differs from ride to ride.
%   During the next ride the slope is read by position:
%       interp1(map.distance_m, map.slope, distance_m)

step_m = grid_m(2) - grid_m(1);
assert(all(abs(diff(grid_m) - step_m) < 1e-6), "The grid must be evenly spaced");
assert(isequal(size(distance_m), size(altitude_m)), "Every altitude needs a position");

numRides = size(altitude_m, 2);
onGrid_m = zeros(numel(grid_m), numRides);
for j = 1:numRides
    % Position noise can point backwards; keep the first sample of every new position.
    [position_m, first] = unique(cummax(distance_m(:, j)));
    inside_m = min(max(grid_m, position_m(1)), position_m(end));
    onGrid_m(:, j) = interp1(position_m, altitude_m(first, j), inside_m);
end
map.distance_m = grid_m;
samples = 2 * round(window_m / step_m / 2) + 1;            % odd, so the window is centred
map.slope = gradient(smoothdata(mean(onGrid_m, 2), 'gaussian', samples), step_m);
end