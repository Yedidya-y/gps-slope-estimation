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
cfg = testCase.TestData.cfg;
stream = RandStream('mt19937ar', 'Seed', 7);
n = simulateGpsNoise(400, 20000, 1, cfg.noise, stream);
variance = cfg.noise.whiteStd_m^2 + cfg.noise.driftStd_m^2;
verifyEqual(testCase, mean(n(1, :).^2), variance, 'RelTol', 0.05);      % no start-up transient
verifyEqual(testCase, mean(n(end, :).^2), variance, 'RelTol', 0.05);
lag = 60;
expected = cfg.noise.driftStd_m^2 * exp(-lag / cfg.noise.driftTimeConstant_s);
verifyEqual(testCase, mean(n(300, :) .* n(300 - lag, :)), expected, 'RelTol', 0.1);
end

function testNoiseFitRecoversKnownValues(testCase)
cfg = testCase.TestData.cfg;
stream = RandStream('mt19937ar', 'Seed', 3);
fit = estimateNoise(simulateGpsNoise(200000, 1, 1, cfg.noise, stream), 1, cfg.recording.maxLag_s);
verifyEqual(testCase, fit.whiteStd_m, cfg.noise.whiteStd_m, 'RelTol', 0.05);
verifyEqual(testCase, fit.driftStd_m, cfg.noise.driftStd_m, 'RelTol', 0.05);
verifyEqual(testCase, fit.driftTimeConstant_s, cfg.noise.driftTimeConstant_s, 'RelTol', 0.1);
end

function testNmeaReader(testCase)
% Passes midnight, repeats one sentence, and has a line without a fix.
file = [tempname, '.txt'];
cleanup = onCleanup(@() delete(file));
writelines(["# header", ...
    "NMEA,$GPGGA,235958.00,,,,,0,00,,,M,,M,,*66,1", ...
    "NMEA,$GPGGA,235959.00,0000.0,N,00000.0,E,1,12,0.8,206.1,M,18.0,M,,*5B,2", ...
    "NMEA,$GPGGA,235959.00,0000.0,N,00000.0,E,1,12,0.8,206.1,M,18.0,M,,*5B,2", ...
    "NMEA,$GPRMC,235959.00,A,0000.0,N,00000.0,E,0.0,,121226,,,A*5B,2", ...
    "NMEA,$GPGGA,000000.00,0000.0,N,00000.0,E,1,12,0.8,206.4,M,18.0,M,,*5B,3"], file);
rec = readNmeaAltitude(file);
verifyEqual(testCase, rec.time_s, [0; 1], 'AbsTol', 1e-9);
verifyEqual(testCase, rec.altitude_m, [206.1; 206.4], 'AbsTol', 1e-9);
end

function testRideAltitudeMatchesSlopes(testCase)
cfg = testCase.TestData.cfg;
ride = simulateRide(cfg.rideSegments, cfg.speed_mps, cfg.sampleTime_s);
climb = sum(cfg.rideSegments(:, 1) .* cfg.rideSegments(:, 2)) / 100 * cfg.speed_mps;
verifyEqual(testCase, ride.altitude_m(end), climb, 'AbsTol', 1e-9);
verifyEqual(testCase, diff(ride.altitude_m) / cfg.speed_mps, ride.slope(1:end-1), 'AbsTol', 1e-12);
end
