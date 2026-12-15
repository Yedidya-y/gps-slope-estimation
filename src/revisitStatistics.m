function stats = revisitStatistics(track, revisit, lags_s)
%REVISITSTATISTICS Altitude noise from places that were passed twice.
%   At a revisited place the road altitude is the same, so the difference d
%   between the two measured altitudes contains only noise:
%       d(i) = n(second pass) - n(first pass)
%   For passes far apart in time, with noise variance s^2 and mean squared
%   noise change D(L) over a lag L:
%       mean(d^2) = 2*s^2,     mean((d(i+L) - d(i))^2) = 2*D(L)
%   The noise offset between passes is kept, so the mean of d is not removed.
%   track: time_s (1 s steps), x_m, y_m, altitude_m. Lags are in whole seconds.

assert(all(abs(diff(track.time_s) - 1) < 1e-9), "Track must be sampled every second");
n = numel(track.time_s);
d = nan(n, 1);          % altitude difference to the later pass
partner = nan(n, 1);    % (fractional) index of the later pass

stepX = diff(track.x_m); stepY = diff(track.y_m);
stepLength2 = stepX.^2 + stepY.^2;
for i = 1:n
    j = (i + round(revisit.minSeparation_s) : n - 1)';
    if isempty(j), continue, end
    % Closest point on each later path segment
    along = ((track.x_m(i) - track.x_m(j)) .* stepX(j) + (track.y_m(i) - track.y_m(j)) .* stepY(j)) ./ max(stepLength2(j), eps);
    along = min(max(along, 0), 1);
    gap2 = (track.x_m(j) + along .* stepX(j) - track.x_m(i)).^2 + (track.y_m(j) + along .* stepY(j) - track.y_m(i)).^2;
    [smallest, k] = min(gap2);
    if sqrt(smallest) > revisit.radius_m, continue, end
    partner(i) = j(k) + along(k);
    d(i) = track.altitude_m(j(k)) + along(k) * diff(track.altitude_m(j(k) + [0, 1])) - track.altitude_m(i);
end
matched = ~isnan(d);
assert(any(matched), "No place was passed twice");

stats.numRevisits = nnz(matched);
stats.noiseStd_m = sqrt(mean(d(matched).^2) / 2);
stats.change_m2 = nan(size(lags_s));
stats.numPairs = zeros(size(lags_s));
for m = 1:numel(lags_s)
    L = lags_s(m);
    first = (1:n - L)';
    % Both passes must cover the same stretch at a similar pace.
    partnerStep = abs(partner(first + L) - partner(first));
    usable = partnerStep >= L / revisit.paceRatio & partnerStep <= L * revisit.paceRatio;
    stats.numPairs(m) = nnz(usable);
    if stats.numPairs(m) >= revisit.minPairs
        stats.change_m2(m) = mean((d(first(usable) + L) - d(first(usable))).^2) / 2;
    end
end
end
