function tests = slopeTest
%SLOPETEST Checks against known analytical results. Run with: runtests('tests')
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
root = fileparts(fileparts(mfilename('fullpath')));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'src')));
testCase.TestData.cfg = config();
end

function testButterworthMatchesPublishedCoefficients(testCase)
% Second order, cutoff at 0.1 of Nyquist: the standard butter(2, 0.1) values.
[b, a] = butterworthLowpass(0.05, 1);
verifyEqual(testCase, b, [0.02008337, 0.04016673, 0.02008337], 'AbsTol', 1e-8);
verifyEqual(testCase, a, [1, -1.56101808, 0.64135154], 'AbsTol', 1e-8);
end

function testButterworthIsHalfPowerAtCutoff(testCase)
for fc = [0.01, 0.05, 0.2]
    [b, a] = butterworthLowpass(fc, 1);
    z = exp(-1i * 2 * pi * fc * (0:2));
    verifyEqual(testCase, abs(sum(b .* z) / sum(a .* z))^2, 0.5, 'AbsTol', 1e-10);
    verifyEqual(testCase, sum(b) / sum(a), 1, 'AbsTol', 1e-10);
end
end

function testConstantSlopeIsRecovered(testCase)
cfg = testCase.TestData.cfg;
altitude_m = cfg.speed_mps * 0.06 * (0:1000)';
methods = ["raw", "average", "butterworth", "kalman"];
tunings = {[], 10, 0.05, 0.003};
for m = 1:numel(methods)
    s = estimateSlope(methods(m), tunings{m}, altitude_m, cfg.speed_mps * (0:1000)', 1, cfg);
    verifyEqual(testCase, s(end), 0.06, 'AbsTol', 1e-6, methods(m));
end
end

function testConstantSlopeIsRecoveredAtChangingSpeed(testCase)
cfg = testCase.TestData.cfg;
t = (0:2000)';
distance_m = 8 * t - 5 * 50 * cos(t / 50);                 % speed between 3 and 13 m/s
methods = ["raw", "average", "butterworth", "kalman"];
tunings = {[], 10, 0.05, 0.01};
for m = 1:numel(methods)
    s = estimateSlope(methods(m), tunings{m}, 0.06 * distance_m, distance_m, 1, cfg);
    verifyEqual(testCase, s(1000:end), 0.06 * ones(1002, 1), 'AbsTol', 1e-6, methods(m));
end
end

function testLoadRideRecoversSlopeAndRemovesStops(testCase)
% 5% climb at 4 m/s, a point every 3 s, with a 300 s stop in the middle.
cfg = testCase.TestData.cfg;
time_s = (0:3:900)';
distance_m = 4 * time_s;
time_s(151:end) = time_s(151:end) + 300;
altitude_m = 0.05 * distance_m;
file = [tempname, '.csv'];
cleanup = onCleanup(@() delete(file));
writetable(table(time_s, distance_m, altitude_m), file);
ride = loadRide(file, cfg.recorded, 1);
verifyEqual(testCase, ride.time_s(end), 900, 'AbsTol', 1);
middle = ride.distance_m > 200 & ride.distance_m < 3400;
verifyEqual(testCase, ride.slope(middle), 0.05 * ones(nnz(middle), 1), 'AbsTol', 1e-6);
end

function testPublishedRideHasNoLocation(testCase)
file = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'data', testCase.TestData.cfg.recorded.file);
raw = readtable(file);
verifyEqual(testCase, raw.Properties.VariableNames, {'time_s', 'distance_m', 'altitude_m'});
verifyEqual(testCase, raw{1, :}, [0, 0, 0]);
end

function testMovingAverageDelayMatchesTheory(testCase)
% (N-1)/2 samples from the average plus 1/2 sample from the difference.
cfg = testCase.TestData.cfg;
for N = [1, 2, 9, 30]
    verifyEqual(testCase, measureDelay("average", N, cfg.speed_mps, 1, cfg), N / 2, 'AbsTol', 1e-6);
end
end

function testButterworthDelayMatchesTheory(testCase)
% Bilinear transform of the prototype: sqrt(2)/(2K) samples, plus 1/2 sample.
cfg = testCase.TestData.cfg;
for fc = [0.01, 0.05]
    expected = sqrt(2) / (2 * tan(pi * fc)) + 0.5;
    verifyEqual(testCase, measureDelay("butterworth", fc, cfg.speed_mps, 1, cfg), expected, 'AbsTol', 1e-4);
end
end

function testKalmanGainSatisfiesSteadyState(testCase)
% Compares with gains from a separately written Riccati iteration.
cfg = testCase.TestData.cfg;
v = cfg.speed_mps; q = 0.003; R = cfg.kalman.measurementStd_m^2;
F = [1, v; 0, 1]; Q = q^2 * [v^2 / 3, v / 2; v / 2, 1];
P = eye(2);
for k = 1:20000
    M = F * P * F' + Q;
    P = M - M(:, 1) * M(1, :) / (M(1, 1) + R);
end
K = M(:, 1) / (M(1, 1) + R);
% Settled on slope = c*t the innovation e is constant, so per 1 s step:
%   slope:     K2*e = c
%   altitude:  v*c*(k - 1/2) = v*c*(k - 1 - lag) + K1*e
% which gives lag = K1/(v*K2) - 1/2.
expected = K(1) / (v * K(2)) - 0.5;
verifyEqual(testCase, measureDelay("kalman", q, v, 1, cfg), expected, 'AbsTol', 1e-3);
end

function testNoiseHasRequestedStatistics(testCase)
% Variance is constant from the first sample, and changes follow noiseChange.
for smoothingTime_s = [0, 5]
    noise = struct('std_m', 2, 'correlationTime_s', 60, 'smoothingTime_s', smoothingTime_s);
    n = simulateGpsNoise(200, 40000, 1, noise, RandStream('mt19937ar', 'Seed', 7));
    verifyEqual(testCase, mean(n(1, :).^2), 4, 'RelTol', 0.05);
    verifyEqual(testCase, mean(n(end, :).^2), 4, 'RelTol', 0.05);
    for lag = [1, 5, 60]
        verifyEqual(testCase, mean((n(1 + lag, :) - n(1, :)).^2), noiseChange(noise, lag, 1), 'RelTol', 0.05);
    end
end
end

function testNoiseWithoutSmoothingIsExponential(testCase)
noise = struct('std_m', 2, 'correlationTime_s', 60, 'smoothingTime_s', 0);
lags = [1, 10, 100];
verifyEqual(testCase, noiseChange(noise, lags, 1), 8 * (1 - exp(-lags / 60)), 'RelTol', 1e-10);
end

function testNoiseFitRecoversKnownValues(testCase)
cfg = testCase.TestData.cfg;
true_ = struct('std_m', 2.5, 'correlationTime_s', 80, 'smoothingTime_s', 4);
stats.change_m2 = noiseChange(true_, cfg.walk.lags_s, 1);
stats.noiseStd_m = true_.std_m;
fit = fitNoise(stats, cfg.walk.lags_s, 1);
verifyEqual(testCase, cell2mat(struct2cell(fit)), cell2mat(struct2cell(true_)), 'RelTol', 0.01);
end

function testRevisitsCancelTheRoad(testCase)
% Out-and-back walk over a hilly road: the statistics must show only the noise.
cfg = testCase.TestData.cfg;
t = (0:1229)';
position_m = 1.33 * min(t, 1229 - t);
road_m = 8 * sin(position_m / 120) + 3 * sin(position_m / 35);
noise = struct('std_m', 2, 'correlationTime_s', 60, 'smoothingTime_s', 5);
n = simulateGpsNoise(numel(t), 200, 1, noise, RandStream('mt19937ar', 'Seed', 2));
lags = [1, 5, 20];
change = zeros(200, 3);
variance = zeros(200, 1);
for i = 1:200
    track = struct('time_s', t, 'x_m', position_m, 'y_m', 0 * t, 'altitude_m', road_m + n(:, i));
    s = revisitStatistics(track, cfg.walk, lags);
    change(i, :) = s.change_m2;
    variance(i) = s.noiseStd_m^2;
end
verifyEqual(testCase, mean(change), noiseChange(noise, lags, 1), 'RelTol', 0.1);
verifyEqual(testCase, mean(variance), noise.std_m^2, 'RelTol', 0.2);
end

function testNmeaReader(testCase)
% Passes midnight, repeats one sentence, and has a line without a fix.
file = [tempname, '.txt'];
cleanup = onCleanup(@() delete(file));
writelines(["# header", ...
    "NMEA,$GPGGA,235958.00,,,,,0,00,,,M,,M,,*66,1", ...
    "NMEA,$GPGGA,235959.00,0000.0000,N,00000.0000,E,1,12,0.8,206.1,M,18.0,M,,*5B,2", ...
    "NMEA,$GPGGA,235959.00,0000.0000,N,00000.0000,E,1,12,0.8,206.1,M,18.0,M,,*5B,2", ...
    "NMEA,$GPRMC,235959.00,A,0000.0,N,00000.0,E,0.0,,121226,,,A*5B,2", ...
    "NMEA,$GPGGA,000001.00,0000.0060,N,00000.0120,W,1,12,0.8,206.5,M,18.0,M,,*5B,3"], file);
track = readNmeaTrack(file, 0, 5);
verifyEqual(testCase, track.time_s, [0; 1; 2], 'AbsTol', 1e-9);
verifyEqual(testCase, track.altitude_m, [206.1; 206.3; 206.5], 'AbsTol', 1e-9);
verifyEqual(testCase, track.y_m(end), 1e-4 * pi / 180 * 6371000, 'AbsTol', 1e-6);
verifyEqual(testCase, track.x_m(end), -2e-4 * pi / 180 * 6371000, 'AbsTol', 1e-6);
end

function testSlopeMapRecoversConstantSlope(testCase)
% Changing speed, a stop, and positions that step backwards must not bend the map.
distance_m = [5 * (0:400)'; 2000 * ones(60, 1); 2000 + 9 * (1:200)'];
distance_m(100) = distance_m(98);
map = learnSlopeMap(distance_m, 0.06 * distance_m, (0:2:3800)', 200);
middle = map.distance_m > 200 & map.distance_m < 3600;
verifyEqual(testCase, map.slope(middle), 0.06 * ones(nnz(middle), 1), 'AbsTol', 1e-9);
end

function testSlopeMapHasNoDelay(testCase)
% On a symmetric hill the learned slope must be zero exactly at the top.
distance_m = (0:4000)';
map = learnSlopeMap(distance_m, 50 * exp(-((distance_m - 2000) / 400).^2), (0:2:4000)', 400);
verifyEqual(testCase, interp1(map.distance_m, map.slope, 2000), 0, 'AbsTol', 1e-9);
end

function testSlopeMapErrorFallsWithMoreRides(testCase)
% Independent rides on a flat road: the error must fall with the square root.
cfg = testCase.TestData.cfg;
stream = RandStream('mt19937ar', 'Seed', 3);
distance_m = cfg.speed_mps * (0:3000)';
grid_m = (0:2:distance_m(end))';
variance = zeros(200, 2); counts = [1, 4];
for c = 1:2
    for i = 1:200
        n = simulateGpsNoise(numel(distance_m), counts(c), 1, cfg.noise, stream);
        map = learnSlopeMap(repmat(distance_m, 1, counts(c)), n, grid_m, 400);
        variance(i, c) = mean(map.slope.^2);
    end
end
verifyEqual(testCase, sqrt(mean(variance(:, 1)) / mean(variance(:, 2))), 2, 'RelTol', 0.05);
end

function testRepeatErrorsMatchAddedNoise(testCase)
% Twelve rides on a known road. Without noise only the smoothing differences are
% left. Noise added to the rides must raise the error by its own known size.
cfg = testCase.TestData.cfg;
cfg.repeats.numDraws = 2;
stream = RandStream('mt19937ar', 'Seed', 4);
route_m = (0:5:6000)';
road_m = 20 * sin(route_m / 300);
noise = struct('std_m', 1, 'correlationTime_s', 60, 'smoothingTime_s', 5);
n = simulateGpsNoise(numel(route_m), 12, 1, noise, stream);
for k = 12:-1:1
    quiet(k) = struct('ride', k, 'ridden_m', route_m, 'route_m', route_m, 'altitude_m', road_m);
    noisy(k) = quiet(k); noisy(k).altitude_m = road_m + n(:, k);
end
rmse = @(s, c) sqrt(sum(s, 1) / sum(c));
[s, c] = repeatErrors(quiet, 10, cfg); without = rmse(s, c);
[s, c] = repeatErrors(noisy, 10, cfg); with = rmse(s, c);
verifyEqual(testCase, without(1), 20 / 300 / sqrt(2), 'RelTol', 0.1);      % sine slope
verifyLessThan(testCase, without(3:end - 1), 0.005);
added = estimateSlope("average", 10, n, route_m, 1, cfg);
expected = sqrt(mean(added(30:end, :).^2, 'all'));
verifyEqual(testCase, sqrt(with(2)^2 - without(2)^2), expected, 'RelTol', 0.15);
end

function testRepeatedRidesHaveNoLocation(testCase)
file = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'data', 'repeat_rides.csv');
raw = readtable(file);
verifyEqual(testCase, raw.Properties.VariableNames, {'ride', 'section', 'time_s', 'ridden_m', 'route_m', 'altitude_m'});
verifyGreaterThanOrEqual(testCase, min(raw{:, {'time_s', 'ridden_m', 'route_m'}}, [], 'all'), 0);
end

function testRideAltitudeMatchesSlopes(testCase)
cfg = testCase.TestData.cfg;
ride = simulateRide(cfg.rideSegments, cfg.speed_mps, cfg.sampleTime_s);
climb = sum(cfg.rideSegments(:, 1) .* cfg.rideSegments(:, 2)) / 100 * cfg.speed_mps;
verifyEqual(testCase, ride.altitude_m(end), climb, 'AbsTol', 1e-9);
verifyEqual(testCase, diff(ride.altitude_m) / cfg.speed_mps, ride.slope(1:end-1), 'AbsTol', 1e-12);
end
