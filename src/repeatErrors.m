function [sumSquares, count, example] = repeatErrors(sections, averageWindow, cfg)
%REPEATERRORS Slope error on real repeated rides, without knowing the true slope.
%   Every ride is tested once. Of the other rides that passed the same place, a
%   random few are the "earlier rides" that build the map, and all the rest are
%   averaged into the reference. The tested ride is in neither of them, so the
%   difference from the reference contains the errors of both.
%   An error that repeats on every ride is in the reference too, and not seen.
%
%   sumSquares, count   per tested ride (rows). Columns of sumSquares:
%                       always zero, moving average, map for every cfg.repeats.numRides,
%                       and the moving average of simulated GPS noise alone, at the
%                       same speeds. It leaves out the delay, so it is a lower bound
%                       for the error that GPS altitude would give on these rides.
%   example             slopes along the route for cfg.repeats.exampleRide

T = cfg.sampleTime_s;
numRides = max([sections.ride]);
counts = cfg.repeats.numRides;
grid_m = (0:cfg.map.grid_m:max(arrayfun(@(s) s.route_m(end), sections)))';

fine   = nan(numel(grid_m), numRides);       % reference smoothing
coarse = nan(numel(grid_m), numRides);       % map smoothing
for s = sections
    for target = ["fine", "coarse"]
        if target == "fine", window_m = cfg.recorded.referenceWindow_m; else, window_m = cfg.map.chosenWindow_m; end
        inside = grid_m >= s.route_m(1) + window_m / 2 & grid_m <= s.route_m(end) - window_m / 2;
        if ~any(inside), continue; end
        map = learnSlopeMap(s.route_m, s.altitude_m, grid_m, window_m);
        if target == "fine", fine(inside, s.ride) = map.slope(inside); else, coarse(inside, s.ride) = map.slope(inside); end
    end
end
usable = ~isnan(fine) & ~isnan(coarse);

stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);
noiseStream = RandStream('mt19937ar', 'Seed', cfg.randomSeed + 1);
sumSquares = zeros(numRides, 3 + numel(counts));
count = zeros(numRides, 1);
example = struct('route_m', [], 'average', [], 'map', [], 'reference', []);
for k = 1:numRides
    for draw = 1:cfg.repeats.numDraws
        others = setdiff(1:numRides, k);
        others = others(randperm(stream, numel(others)));
        here = usable(:, others);
        order = cumsum(here, 2);
        reference = meanWhere(fine(:, others), here & order > max(counts));
        reference(order(:, end) < max(counts) + cfg.repeats.minReferenceRides) = NaN;
        learned = zeros(numel(grid_m), numel(counts));
        for c = 1:numel(counts)
            learned(:, c) = meanWhere(coarse(:, others), here & order <= counts(c));
        end
        for s = sections([sections.ride] == k)
            average = estimateSlope("average", averageWindow, s.altitude_m, s.ridden_m, T, cfg);
            speed_mps = [0; diff(s.ridden_m)] / T;
            at = @(x) interp1(grid_m, x, s.route_m);
            truth = at(reference);
            evaluated = (0:numel(truth) - 1)' * T >= cfg.evaluationStart_s & speed_mps >= cfg.minSpeed_mps & ~isnan(truth);
            gps_m = simulateGpsNoise(numel(truth), 1, T, cfg.noise, noiseStream);
            gps = estimateSlope("average", averageWindow, gps_m, s.ridden_m, T, cfg);
            estimates = [zeros(size(truth)), average, at(learned), truth + gps];
            sumSquares(k, :) = sumSquares(k, :) + sum((estimates(evaluated, :) - truth(evaluated)).^2, 1);
            count(k) = count(k) + nnz(evaluated);
            if k == cfg.repeats.exampleRide && draw == 1
                estimates(~evaluated, :) = NaN; truth(~evaluated) = NaN;
                example.route_m = [example.route_m; s.route_m; NaN];
                example.average = [example.average; estimates(:, 2); NaN];
                example.map = [example.map; estimates(:, 3); NaN];
                example.reference = [example.reference; truth; NaN];
            end
        end
    end
end
end

function m = meanWhere(x, use)
x(~use) = 0;
m = sum(x, 2) ./ sum(use, 2);      % NaN where no ride is used
end