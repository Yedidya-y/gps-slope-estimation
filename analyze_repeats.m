function analyze_repeats()
%ANALYZE_REPEATS Test the moving average and the slope map on real repeated rides.
%   Uses data/repeat_rides.csv and the tuning chosen by run_experiment, which is
%   not adjusted to these rides. Writes results/repeat_rides.csv and figure 8.

root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root, 'src'));
cfg = config();
resultsDir = fullfile(root, 'results');
requirement = readtable(fullfile(resultsDir, 'requirement.csv'), 'TextType', 'string');
simulatedAverage = requirement(requirement.method == "average", :);
simulatedMap = readtable(fullfile(resultsDir, 'slope_map.csv'));

sections = loadRepeats(fullfile(root, 'data', 'repeat_rides.csv'), cfg.recorded.pauseGap_s, cfg.sampleTime_s);
[sumSquares, count, example] = repeatErrors(sections, simulatedAverage.tuning, cfg);
tested = count > 0;
sumSquares = sumSquares(tested, :); count = count(tested);
pooled = @(rows) 100 * sqrt(sum(sumSquares(rows, :), 1) / sum(count(rows)));

% Uncertainty: which rides happen to be in the data (resampled with replacement).
stream = RandStream('mt19937ar', 'Seed', cfg.randomSeed);
resampled = zeros(cfg.repeats.numResamples, size(sumSquares, 2));
for i = 1:cfg.repeats.numResamples
    resampled(i, :) = pooled(randi(stream, numel(count), numel(count), 1));
end
resampled = sort(resampled);

method = ["always zero"; "moving average"; "slope map, earlier rides: " + string(cfg.repeats.numRides'); "moving average, simulated GPS noise alone"];
rmse_percent = pooled(1:numel(count))';
rmse_low_percent  = resampled(round(0.05 * end), :)';
rmse_high_percent = resampled(round(0.95 * end), :)';
summary = table(method, rmse_percent, rmse_low_percent, rmse_high_percent);
writetable(summary, fullfile(resultsDir, 'repeat_rides.csv'));
fprintf('%d rides tested, %.1f hours of riding evaluated\n', numel(count), sum(count) / cfg.repeats.numDraws * cfg.sampleTime_s / 3600);
disp(summary);
fprintf('Error of single rides: moving average %.1f to %.1f %%, map after one ride %.1f to %.1f %%\n', ...
    100 * sqrt([min(sumSquares(:, 2) ./ count), max(sumSquares(:, 2) ./ count), min(sumSquares(:, 3) ./ count), max(sumSquares(:, 3) ./ count)]));

%% Figure
ink = "#191919"; muted = "#666666"; average = "#257de0"; map = "#b4532a";
f = figure('Visible', 'off', 'Color', 'w', 'Position', [0 0 1100 480]);
tl = tiledlayout(f, 1, 5, 'TileSpacing', 'compact');
ax = nexttile(tl, [1 2]); hold(ax, 'on');
shown = ismember(simulatedMap.earlier_rides, cfg.repeats.numRides);
simulated = [simulatedAverage{:, ["rmse_percent", "rmse_low_percent", "rmse_high_percent"]}; ...
    simulatedMap{shown, ["rmse_percent", "rmse_low_percent", "rmse_high_percent"]}];
measured = summary{2:end - 1, ["rmse_percent", "rmse_low_percent", "rmse_high_percent"]};
x = (0:size(measured, 1) - 1)';
errorbar(ax, x - 0.12, simulated(:, 1), simulated(:, 1) - simulated(:, 2), simulated(:, 3) - simulated(:, 1), ...
    'o', 'Color', '#9a9a9a', 'MarkerFaceColor', 'w', 'MarkerSize', 8, 'LineWidth', 2);
errorbar(ax, x + 0.12, measured(:, 1), measured(:, 1) - measured(:, 2), measured(:, 3) - measured(:, 1), ...
    'o', 'Color', ink, 'MarkerFaceColor', ink, 'MarkerSize', 8, 'LineWidth', 2);
legend(ax, ["GPS altitude, simulated", "Watch altitude, real rides"], 'Location', 'northeast', 'Box', 'off');
xticks(ax, x); xticklabels(ax, ["No map", string(cfg.repeats.numRides)]); xtickangle(ax, 0);
xlim(ax, [-0.5, x(end) + 0.5]); ylim(ax, [0, 5]);
xlabel(ax, 'Earlier rides on the route'); ylabel(ax, 'RMS slope error [% slope]');
title(ax, 'Error, with 5-95% range'); format_(ax, ink, muted);

ax = nexttile(tl, [1 3]); hold(ax, 'on');
km = example.route_m / 1000;
plot(ax, km, 100 * example.average, 'Color', average, 'LineWidth', 1.2);
plot(ax, km, 100 * example.map, 'Color', map, 'LineWidth', 2.2);
plot(ax, km, 100 * example.reference, 'Color', ink, 'LineWidth', 2);
legend(ax, ["Moving average", "Map after one ride", "Reference"], 'Location', 'southwest', 'Box', 'off', 'Orientation', 'horizontal');
xlim(ax, cfg.repeats.exampleRoute_m / 1000); ylim(ax, [-5, 15]);
xlabel(ax, 'Distance along the route [km]'); ylabel(ax, 'Slope [%]');
title(ax, 'Part of a real ride'); format_(ax, ink, muted);
exportgraphics(f, fullfile(resultsDir, '8_repeat_rides.png'), 'Resolution', 150);
close(f);
end

function format_(ax, ink, muted)
set(ax, 'FontName', 'Segoe UI', 'FontSize', 11, 'Box', 'off', 'XColor', muted, 'YColor', muted, ...
    'XGrid', 'off', 'YGrid', 'on', 'GridColor', '#e7e7e7', 'GridAlpha', 1, 'TickDir', 'out');
ax.Title.Color = ink; ax.Title.FontWeight = 'bold'; ax.TitleHorizontalAlignment = 'left';
end