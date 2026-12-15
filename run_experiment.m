%RUN_EXPERIMENT Compare slope estimators on rides with known slope.
%   Ride 1 is synthetic, with constant slopes and speed. Ride 2 uses the route
%   and speed of a recorded ride. Both get the same simulated GPS noise model.
%   Writes a results table and figures to the results folder.

root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'src'));
outDir = fullfile(root, 'results');
if ~isfolder(outDir), mkdir(outDir); end

cfg = config();
T = cfg.sampleTime_s;

%% Rides
rides = {simulateRide(cfg.rideSegments, cfg.speed_mps, T), ...
         loadRide(fullfile(root, 'data', cfg.recorded.file), cfg.recorded, T)};
rideNames  = ["synthetic", "recorded"];
rideTitles = ["Synthetic ride", "Recorded ride"];

methods = ["average", "butterworth", "kalman"];
labels  = ["Moving average", "Butterworth", "Kalman"];
tunings = {cfg.movingAverage.window_samples, cfg.butterworth.cutoff_Hz, cfg.kalman.slopeWalk_perSqrtS};

%% Sweep every estimator over its tuning range, on the same noise
rows = {};
for n = 1:numel(rides)
    ride = rides{n};
    stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);
    ride.noise_m = simulateGpsNoise(numel(ride.time_s), cfg.numTrials, T, cfg.noise, stream);
    ride.measured_m = ride.altitude_m + ride.noise_m;
    rides{n} = ride;

    speed_mps = [0; diff(ride.distance_m)] / T;
    medianSpeed_mps = median(speed_mps);
    evaluated = ride.time_s >= cfg.evaluationStart_s & speed_mps >= cfg.minSpeed_mps;
    rmsePerTrial = @(estimate) 100 * sqrt(mean((estimate(evaluated, :) - ride.slope(evaluated)).^2, 1));

    for m = 1:numel(methods)
        for tuning = tunings{m}
            rmse = rmsePerTrial(estimateSlope(methods(m), tuning, ride.measured_m, ride.distance_m, T, cfg));
            delay_s = measureDelay(methods(m), tuning, medianSpeed_mps, T, cfg);
            rows(end + 1, :) = {rideNames(n), methods(m), tuning, delay_s, mean(rmse), std(rmse)}; %#ok<SAGROW>
        end
    end
    rmse = rmsePerTrial(estimateSlope("raw", [], ride.measured_m, ride.distance_m, T, cfg));
    rows(end + 1, :) = {rideNames(n), "raw", NaN, measureDelay("raw", [], medianSpeed_mps, T, cfg), mean(rmse), std(rmse)}; %#ok<SAGROW>
end

results = cell2table(rows, 'VariableNames', ...
    {'ride', 'method', 'tuning', 'delay_s', 'rmse_mean_percent', 'rmse_std_percent'});
writetable(results, fullfile(outDir, 'results.csv'));

record = struct('matlab', version, 'config', cfg);
writelines(jsonencode(record, 'PrettyPrint', true), fullfile(outDir, 'config_used.json'));

%% Error at the required delay, over the uncertainty of the measured noise
% Every row of walk_noise_refits.csv is a set of noise values that fits the walk.
cases = readtable(fullfile(root, 'data', 'walk_noise_refits.csv'));
ride = rides{2};
speed_mps = [0; diff(ride.distance_m)] / T;
evaluated = ride.time_s >= cfg.evaluationStart_s & speed_mps >= cfg.minSpeed_mps;
requirement = table();
for m = 1:numel(methods)
    r = results(results.ride == "recorded" & results.method == methods(m), :);
    [~, i] = min(abs(r.delay_s - cfg.requiredDelay_s));
    stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);      % same noise for every estimator
    rmse = zeros(height(cases), 1);
    for c = 1:height(cases)
        noise_m = simulateGpsNoise(numel(ride.time_s), cfg.noiseCaseTrials, T, table2struct(cases(c, :)), stream);
        estimate = estimateSlope(methods(m), r.tuning(i), ride.altitude_m + noise_m, ride.distance_m, T, cfg);
        rmse(c) = mean(100 * sqrt(mean((estimate(evaluated, :) - ride.slope(evaluated)).^2, 1)));
    end
    rmse = sort(rmse);
    requirement(m, :) = table(methods(m), r.tuning(i), r.delay_s(i), r.rmse_mean_percent(i), ...
        rmse(round(0.05 * end)), rmse(round(0.95 * end)), ...
        'VariableNames', {'method', 'tuning', 'delay_s', 'rmse_percent', 'rmse_low_percent', 'rmse_high_percent'});
end
writetable(requirement, fullfile(outDir, 'requirement.csv'));

%% Figures
style.colors = ["#257de0", "#f47230", "#00b894"];   % one fixed color per estimator
style.ink = "#191919"; style.muted = "#666666"; style.light = "#c2c2c2"; style.grid = "#e7e7e7";
plotProblem(rides{1}, cfg, style, fullfile(outDir, '1_problem.png'));
plotSpectrum(rides{1}, cfg, style, fullfile(outDir, '2_spectrum.png'));
plotRecordedRide(rides{2}, cfg, style, fullfile(outDir, '3_recorded_ride.png'));
plotTradeoff(results, rideNames, rideTitles, methods, labels, style, fullfile(outDir, '4_tradeoff.png'));
plotExamples(results(results.ride == "recorded", :), methods, labels, rides{2}, cfg, style, fullfile(outDir, '5_examples.png'));

%% Summary
for n = 1:numel(rides)
    r = results(results.ride == rideNames(n) & results.method == "raw", :);
    fprintf('%s\n  Raw difference   RMSE %.1f %% slope\n', rideTitles(n), r.rmse_mean_percent);
    for m = 1:numel(methods)
        r = results(results.ride == rideNames(n) & results.method == methods(m), :);
        [~, i] = min(r.rmse_mean_percent);
        atEdge = ""; if i == 1 || i == height(r), atEdge = "  (edge of sweep)"; end
        fprintf('  %-15s  lowest RMSE %.2f %% (std %.2f) at tuning %.4g, delay %.1f s%s\n', ...
            labels(m), r.rmse_mean_percent(i), r.rmse_std_percent(i), r.tuning(i), r.delay_s(i), atEdge);
    end
end

fprintf('Recorded ride, at the required delay of %.0f s (5-95%% range from the noise measurement):\n', cfg.requiredDelay_s);
disp(requirement);

%% ---- Plot functions -------------------------------------------------------
function plotProblem(ride, cfg, style, file)
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 620]);
tl = tiledlayout(f, 2, 1, 'TileSpacing', 'compact');
ax = nexttile(tl);
plot(ax, ride.time_s, ride.measured_m(:, 1), 'Color', style.colors(1), 'LineWidth', 1.2); hold(ax, 'on');
plot(ax, ride.time_s, ride.altitude_m, 'Color', style.ink, 'LineWidth', 2);
legend(ax, ["Simulated GPS", "True"], 'Location', 'northwest', 'Box', 'off');
ylabel(ax, 'Altitude [m]'); title(ax, 'Altitude'); xlim(ax, ride.time_s([1, end])); format_(ax, style);
ax = nexttile(tl);
raw = estimateSlope("raw", [], ride.measured_m(:, 1), ride.distance_m, cfg.sampleTime_s, cfg);
plot(ax, ride.time_s, 100 * raw, 'Color', style.colors(1), 'LineWidth', 1); hold(ax, 'on');
stairs(ax, ride.time_s, 100 * ride.slope, 'Color', style.ink, 'LineWidth', 2);
ylabel(ax, 'Slope [%]'); xlabel(ax, 'Time [s]'); title(ax, 'Slope from unfiltered differences');
xlim(ax, ride.time_s([1, end])); format_(ax, style);
save_(f, file);
end

function plotSpectrum(ride, cfg, style, file)
% One-sided power spectral density of the slope signal and of the noise after
% differentiation, for the constant-speed ride. The noise is averaged over all
% trials; the ride is one signal.
T = cfg.sampleTime_s;
N = numel(ride.time_s) - 1;
freq_Hz = (0:floor(N / 2))' / (N * T);
n = (0:N - 1)';
hann = 0.5 - 0.5 * cos(2 * pi * n / N);
psd = @(x) oneSided(abs(fft((x - mean(x, 1)) .* hann)).^2 * T / sum(hann.^2), numel(freq_Hz), N);
toSlope = 100 / (cfg.speed_mps * T);
signal = psd(diff(ride.altitude_m) * toSlope);
noise  = mean(psd(diff(ride.noise_m, 1, 1) * toSlope), 2);

f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 460]);
ax = axes(f);
loglog(ax, freq_Hz(2:end-1), signal(2:end-1), 'Color', style.ink, 'LineWidth', 2); hold(ax, 'on');
loglog(ax, freq_Hz(2:end-1), noise(2:end-1), 'Color', style.colors(1), 'LineWidth', 2);
legend(ax, ["True slope", "GPS noise after differentiation"], 'Location', 'southwest', 'Box', 'off');
xlabel(ax, 'Frequency [Hz]'); ylabel(ax, 'Power density [(% slope)^2 / Hz]');
title(ax, 'Slope signal and noise by frequency, synthetic ride');
xlim(ax, [freq_Hz(2), freq_Hz(end)]); ylim(ax, [1e-2, 1e4]); format_(ax, style);
save_(f, file);
end

function p = oneSided(p, numBins, N)
p = p(1:numBins, :);
last = numBins - (mod(N, 2) == 0);      % the Nyquist bin is not doubled
p(2:last, :) = 2 * p(2:last, :);
end

function plotRecordedRide(ride, cfg, style, file)
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 760]);
tl = tiledlayout(f, 3, 1, 'TileSpacing', 'compact');
km = ride.distance_m / 1000;
speed_mps = [0; diff(ride.distance_m)] / cfg.sampleTime_s;
data   = {ride.altitude_m - ride.altitude_m(1), 100 * ride.slope, speed_mps};
names  = ["Altitude relative to start", "Reference slope", "Speed"];
yNames = ["[m]", "[%]", "[m/s]"];
for i = 1:3
    ax = nexttile(tl);
    plot(ax, km, data{i}, 'Color', style.ink, 'LineWidth', 1.5);
    title(ax, names(i)); ylabel(ax, yNames(i)); xlim(ax, km([1, end])); format_(ax, style);
end
xlabel(ax, 'Distance [km]');
save_(f, file);
end

function plotTradeoff(results, rideNames, rideTitles, methods, labels, style, file)
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 1100 480]);
tl = tiledlayout(f, 1, numel(rideNames), 'TileSpacing', 'compact');
markers = ["o", "s", "^"];
for n = 1:numel(rideNames)
    ax = nexttile(tl); hold(ax, 'on');
    for m = 1:numel(methods)
        r = results(results.ride == rideNames(n) & results.method == methods(m), :);
        plot(ax, r.delay_s, r.rmse_mean_percent, '-', 'Marker', markers(m), 'MarkerSize', 5, ...
            'LineWidth', 2, 'Color', style.colors(m), 'MarkerFaceColor', style.colors(m));
    end
    title(ax, rideTitles(n)); xlabel(ax, 'Delay [s]');
    xlim(ax, [0, 60]); ylim(ax, [0, 10]); format_(ax, style);
    if n == 1
        ylabel(ax, 'RMS slope error [% slope]');
    else
        legend(ax, labels, 'Location', 'northeast', 'Box', 'off');
    end
end
save_(f, file);
end

function plotExamples(results, methods, labels, ride, cfg, style, file)
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 800]);
tl = tiledlayout(f, numel(methods), 1, 'TileSpacing', 'compact');
for m = 1:numel(methods)
    r = results(results.method == methods(m), :);
    [~, i] = min(abs(r.delay_s - cfg.requiredDelay_s));
    estimate = estimateSlope(methods(m), r.tuning(i), ride.measured_m(:, 1), ride.distance_m, cfg.sampleTime_s, cfg);
    ax = nexttile(tl);
    plot(ax, ride.time_s, 100 * ride.slope, 'Color', style.ink, 'LineWidth', 2); hold(ax, 'on');
    plot(ax, ride.time_s, 100 * estimate, 'Color', style.colors(m), 'LineWidth', 1.5);
    legend(ax, ["Reference", "Estimate"], 'Location', 'southwest', 'Box', 'off', 'Orientation', 'horizontal');
    ylabel(ax, 'Slope [%]'); xlim(ax, cfg.exampleWindow_s); ylim(ax, [-25, 25]); format_(ax, style);
    title(ax, sprintf('%s, tuning %.3g, delay %.1f s', labels(m), r.tuning(i), r.delay_s(i)));
end
xlabel(ax, 'Time [s]');
save_(f, file);
end

function format_(ax, style)
set(ax, 'FontName', 'Segoe UI', 'FontSize', 11, 'Box', 'off', 'XColor', style.muted, 'YColor', style.muted, ...
    'XGrid', 'off', 'YGrid', 'on', 'GridColor', style.grid, 'GridAlpha', 1, 'TickDir', 'out', ...
    'XMinorGrid', 'off', 'YMinorGrid', 'off');
ax.Title.Color = style.ink; ax.Title.FontWeight = 'bold'; ax.TitleHorizontalAlignment = 'left';
end

function save_(f, file)
exportgraphics(f, file, 'Resolution', 150);
close(f);
end
