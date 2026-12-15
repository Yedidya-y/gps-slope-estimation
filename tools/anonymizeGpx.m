function anonymizeGpx(gpxFile, csvFile, trim_m)
%ANONYMIZEGPX Convert a GPX ride to time, distance and altitude only.
%   Removes trim_m metres from each end, all coordinates, the date, and the
%   absolute altitude. Keep the GPX file itself out of the repository.
%
%   anonymizeGpx('ride.gpx', 'data/ride.csv', 1500)

text = fileread(gpxFile);
points = regexp(text, '<trkpt[^>]*>.*?</trkpt>', 'match');
field = @(pattern) string(cellfun(@(p) regexp(p, pattern, 'tokens', 'once'), points'));   % errors if missing
lat = deg2rad(double(field('lat="([^"]+)"')));
lon = deg2rad(double(field('lon="([^"]+)"')));
altitude_m = double(field('<ele>([^<]+)</ele>'));
time = datetime(field('<time>([^<]+)</time>'), 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss''Z''', 'TimeZone', 'UTC');
assert(~any(isnan([lat; lon; altitude_m])) && ~any(isnat(time)), "Unreadable values in the GPX file");

% Great-circle (haversine) distance between consecutive points
earthRadius_m = 6371000;
h = sin(diff(lat) / 2).^2 + cos(lat(1:end-1)) .* cos(lat(2:end)) .* sin(diff(lon) / 2).^2;
distance_m = [0; cumsum(2 * earthRadius_m * asin(sqrt(h)))];

keep = distance_m >= trim_m & distance_m <= distance_m(end) - trim_m;
assert(nnz(keep) > 100, "Too little of the ride is left after trimming");
time_s = seconds(time(keep) - time(find(keep, 1)));
distance_m = round(distance_m(keep) - distance_m(find(keep, 1)), 2);
altitude_m = round(altitude_m(keep) - altitude_m(find(keep, 1)), 1);
assert(all(diff(time_s) > 0), "Time must increase");

writetable(table(time_s, distance_m, altitude_m), csvFile);
end
