function analyze_recording(logFile)
%ANALYZE_RECORDING Measure GPS altitude noise from a phone left standing still.
%   analyze_recording('recording_....csv')
%   Prints a quality check. If the recording is long enough it also fits the
%   noise model and saves a figure. config.m is not changed automatically.

root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root, 'src'));
cfg = config();
T = cfg.sampleTime_s;

%% Quality check
rec = readRecording(logFile);
step_s = diff(rec.time_s);
change_m = abs(diff(rec.altitude_m));
duration_s = rec.time_s(end);
fprintf('Duration            %.1f min, %d samples\n', duration_s / 60, numel(rec.time_s));
fprintf('Time between samples  median %.2f s, longest gap %.1f s\n', median(step_s), max(step_s));
fprintf('Altitude            std %.2f m, range %.1f m\n', std(rec.altitude_m), max(rec.altitude_m) - min(rec.altitude_m));
fprintf('Samples identical to the previous one  %.0f %%\n', 100 * mean(change_m == 0));

if duration_s < cfg.recording.minDuration_s
    fprintf('Too short to estimate the noise: at least %.0f min are needed.\n', cfg.recording.minDuration_s / 60);
    return
end
assert(max(step_s) <= cfg.recording.maxGap_s, "The recording has a gap of %.0f s", max(step_s));

%% Noise model
time_s = (0:T:duration_s)';
altitude_m = interp1(rec.time_s, rec.altitude_m, time_s, 'nearest');
[noise, lags_s, measured_m2, fitted_m2] = estimateNoise(altitude_m, T, cfg.recording.maxLag_s);

% Uncertainty: simulate recordings of this length with the fitted noise, refit.
stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);
simulated_m = simulateGpsNoise(numel(time_s), cfg.recording.numRefits, T, noise, stream);
names = string(fieldnames(noise))';
refits = zeros(cfg.recording.numRefits, numel(names));
for i = 1:cfg.recording.numRefits
    refits(i, :) = cell2mat(struct2cell(estimateNoise(simulated_m(:, i), T, cfg.recording.maxLag_s)))';
end
refits = sort(refits);
range = refits(round([0.05, 0.95] * cfg.recording.numRefits), :);
fprintf('\nFitted noise, with the 5-95%% range of refits:\n');
for i = 1:numel(names)
    fprintf('  %-20s %6.2f   (%.2f to %.2f)\n', names(i), noise.(names(i)), range(1, i), range(2, i));
end

%% Figure
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 640]);
tl = tiledlayout(f, 2, 1, 'TileSpacing', 'compact');
ax1 = nexttile(tl);
plot(ax1, time_s / 60, altitude_m - mean(altitude_m), 'Color', '#257de0', 'LineWidth', 1);
title(ax1, 'Altitude of a phone standing still'); xlabel(ax1, 'Time [min]'); ylabel(ax1, 'Deviation from mean [m]');
xlim(ax1, [0, time_s(end) / 60]);
ax2 = nexttile(tl);
loglog(ax2, lags_s, sqrt(measured_m2), 'o', 'Color', '#257de0', 'MarkerFaceColor', '#257de0', 'MarkerSize', 5); hold(ax2, 'on');
loglog(ax2, lags_s, sqrt(fitted_m2), 'Color', '#191919', 'LineWidth', 2);
legend(ax2, ["Measured", "Fitted model"], 'Location', 'northwest', 'Box', 'off');
title(ax2, 'Typical altitude change over a time interval'); xlabel(ax2, 'Interval [s]'); ylabel(ax2, 'RMS change [m]');
for ax = [ax1, ax2]
    set(ax, 'FontName', 'Segoe UI', 'FontSize', 11, 'Box', 'off', 'XColor', '#666666', 'YColor', '#666666', ...
        'YGrid', 'on', 'GridColor', '#e7e7e7', 'GridAlpha', 1, 'YMinorGrid', 'off', 'TickDir', 'out', 'TitleHorizontalAlignment', 'left');
    ax.Title.Color = '#191919';
end
outFile = fullfile(root, 'results', '6_phone_noise.png');
exportgraphics(f, outFile, 'Resolution', 150);
close(f);
fprintf('\nFigure saved to results/6_phone_noise.png\n');
end
