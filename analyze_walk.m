function analyze_walk(logFile)
%ANALYZE_WALK Measure GPS altitude noise from a walk that passes places twice.
%   analyze_walk('gnss_log_....txt')     GPSTest log with NMEA output
%   Saves the statistics without any position, and a figure. The fitted values
%   are printed; copying them to config.m is a deliberate, separate step.

root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root, 'src'));
cfg = config();
T = 1;                                  % readNmeaTrack returns one sample per second
lags_s = cfg.walk.lags_s;

track = readNmeaTrack(logFile, cfg.walk.skip_s, cfg.walk.maxGap_s);
stats = revisitStatistics(track, cfg.walk, lags_s);
noise = fitNoise(stats, lags_s, T);

% Uncertainty: put simulated noise on the same walk and repeat the analysis.
stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);
simulated_m = simulateGpsNoise(numel(track.time_s), cfg.walk.numRefits, T, noise, stream);
names = string(fieldnames(noise))';
refits = zeros(cfg.walk.numRefits, numel(names));
for i = 1:cfg.walk.numRefits
    simulatedTrack = track;
    simulatedTrack.altitude_m = simulated_m(:, i);
    refits(i, :) = cell2mat(struct2cell(fitNoise(revisitStatistics(simulatedTrack, cfg.walk, lags_s), lags_s, T)))';
end
writetable(array2table(refits, 'VariableNames', names), fullfile(root, 'data', 'walk_noise_refits.csv'));
refits = sort(refits);
range = refits(round([0.05, 0.95] * cfg.walk.numRefits), :);

fprintf('%.1f min, %d revisited points, noise std from revisits alone %.2f m\n', ...
    (track.time_s(end) - track.time_s(1)) / 60, stats.numRevisits, stats.noiseStd_m);
fprintf('Fitted noise, with the 5-95%% range of refits:\n');
for i = 1:numel(names)
    fprintf('  %-18s %6.2f   (%.2f to %.2f)\n', names(i), noise.(names(i)), range(1, i), range(2, i));
end

valid = ~isnan(stats.change_m2);
lag_s = lags_s(valid)'; rms_change_m = sqrt(stats.change_m2(valid))'; num_pairs = stats.numPairs(valid)';
writetable(table(lag_s, rms_change_m, num_pairs), fullfile(root, 'data', 'walk_noise.csv'));

f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 900 460]);
ax = axes(f);
assumed = struct('std_m', 2, 'correlationTime_s', 60, 'smoothingTime_s', 0);
loglog(ax, lag_s, rms_change_m, 'o', 'Color', '#257de0', 'MarkerFaceColor', '#257de0', 'MarkerSize', 6); hold(ax, 'on');
fine_s = logspace(0, log10(lag_s(end)), 100);
loglog(ax, fine_s, sqrt(noiseChange(noise, fine_s, T)), 'Color', '#191919', 'LineWidth', 2);
loglog(ax, fine_s, sqrt(noiseChange(assumed, fine_s, T) + 2 * 0.5^2), '--', 'Color', '#666666', 'LineWidth', 2);
legend(ax, ["Measured", "Fitted model", "First assumption"], 'Location', 'northwest', 'Box', 'off');
title(ax, 'GPS altitude error: typical change over a time interval');
xlabel(ax, 'Interval [s]'); ylabel(ax, 'RMS change [m]'); xlim(ax, [1, lag_s(end)]);
set(ax, 'FontName', 'Segoe UI', 'FontSize', 11, 'Box', 'off', 'XColor', '#666666', 'YColor', '#666666', ...
    'YGrid', 'on', 'GridColor', '#e7e7e7', 'GridAlpha', 1, 'YMinorGrid', 'off', 'TickDir', 'out', 'TitleHorizontalAlignment', 'left');
ax.Title.Color = '#191919';
exportgraphics(f, fullfile(root, 'results', '6_measured_noise.png'), 'Resolution', 150);
close(f);
end