function track = readNmeaTrack(logFile, skip_s, maxGap_s)
%READNMEATRACK Position and altitude from the NMEA lines of a GPSTest log.
%   Returns metres relative to the first point, sampled every second. Gaps up to
%   maxGap_s are filled linearly; a longer gap is an error.
%   skip_s: seconds to drop at the start, while the receiver converges.

lines = regexp(fileread(logFile), '\$\w\wGGA,([^*\r\n]*)\*', 'tokens');
assert(~isempty(lines), "No GGA sentences found. Is NMEA file output switched on in GPSTest?");
lines = vertcat(lines{:});

values = nan(numel(lines), 4);      % time, latitude, longitude, altitude
for i = 1:numel(lines)
    % 1 time hhmmss, 2-3 latitude, 4-5 longitude, 6 fix quality, 9 altitude
    f = strsplit(lines{i}, ',', 'CollapseDelimiters', false);
    if numel(f) < 9 || isempty(f{6}) || f{6} == '0' || isempty(f{9}), continue, end   % no fix
    t = f{1};
    values(i, 1) = 3600 * str2double(t(1:2)) + 60 * str2double(t(3:4)) + str2double(t(5:end));
    values(i, 2) = degrees(f{2}, 2) * (1 - 2 * (f{3} == 'S'));
    values(i, 3) = degrees(f{4}, 3) * (1 - 2 * (f{5} == 'W'));
    values(i, 4) = str2double(f{9});
end
values = values(~any(isnan(values), 2), :);
assert(size(values, 1) > 1, "The recording has no position fix");

time_s = values(:, 1) + 86400 * cumsum([0; diff(values(:, 1)) < -43200]);   % past midnight UTC
isNew = [true; diff(time_s) > 0];                                           % repeated sentences
time_s = time_s(isNew) - time_s(1);
values = values(isNew, :);
keep = time_s >= skip_s;
time_s = time_s(keep);
values = values(keep, :);
assert(all(diff(time_s) > 0) && max(diff(time_s)) <= maxGap_s, "The recording has a gap that is too long");

earthRadius_m = 6371000;
x_m = deg2rad(values(:, 3) - values(1, 3)) * earthRadius_m * cosd(values(1, 2));
y_m = deg2rad(values(:, 2) - values(1, 2)) * earthRadius_m;
track.time_s = (ceil(time_s(1)):floor(time_s(end)))';
track.x_m = interp1(time_s, x_m, track.time_s);
track.y_m = interp1(time_s, y_m, track.time_s);
track.altitude_m = interp1(time_s, values(:, 4), track.time_s);
end

function d = degrees(text, numDegreeDigits)     % dddmm.mmmm to degrees
d = str2double(text(1:numDegreeDigits)) + str2double(text(numDegreeDigits+1:end)) / 60;
end