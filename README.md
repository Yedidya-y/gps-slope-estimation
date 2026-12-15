# Estimating road slope from noisy GPS altitude

How accurately, and how quickly, can a bike computer estimate road slope from GPS altitude? This project compares three filters on two rides where the true slope is known. The chosen filter is meant for the [ESP32 Smart Bike Computer](https://github.com/Yedidya-y/Bike_Computer_V1).

**Status:** work in progress. The route and speed of one ride are real, but the GPS noise is simulated in both.

**Design requirement:** the displayed slope should lag the road by about 5 seconds.

## The problem

Slope is the derivative of altitude, and differentiation amplifies noise. Stronger filtering removes more noise but makes the estimate react later.

![Simulated altitude and unfiltered slope](results/1_problem.png)

![Spectrum of slope and noise](results/2_spectrum.png)

## Rides

- **Synthetic:** constant speed and a few constant slopes.
- **Recorded:** 26.9 km of a real ride, with its real speed. The recorded altitude, smoothed over about 100 m, is defined as the true altitude, and simulated GPS noise is added to it.

![Recorded ride](results/3_recorded_ride.png)

## Method

| Estimator | Tuning value |
| --- | --- |
| Moving average, then difference | Window length |
| Second-order Butterworth low-pass, then difference | Cutoff frequency |
| Kalman filter with altitude and slope as states | Expected rate of slope change |

- Slope is climb divided by distance. Both pass through the same filter, so a change of speed does not distort the ratio.
- Every filter uses only past and present samples, as it must on the ESP32.
- All filters see the same 200 noise realizations.
- **Error** is the RMS difference from the true slope, including the effect of delay.
- **Delay** is the group delay at zero frequency, at the median speed of the ride.

## Results

![Error against delay](results/4_tradeoff.png)

![Part of the recorded ride, at similar delay](results/5_examples.png)

All values are in [results/results.csv](results/results.csv).

## Assumptions

- Distance travelled is known without error. On the bike it would come from the wheel sensor.
- The reference slope of the recorded ride is realistic, but it is not a survey of the road.
- GPS altitude noise is white noise plus a slow first-order Gauss-Markov drift. **The noise values in `config.m` are assumed, not measured.**
- The Kalman filter treats all measurement noise as white, which is not true for the drift.

## Running it

Requires MATLAB (developed on R2025b). No toolboxes are needed.

```matlab
runtests('tests')    % checks against analytical results
run_experiment       % writes the table and figures to results/
```

All parameters are in `config.m`. To use another ride, convert its GPX file with `tools/anonymizeGpx.m`. It keeps only time, distance and relative altitude, and trims both ends. The GPX file itself should stay out of the repository.

## Measuring real GPS noise

`recorder/` contains a small Java program for recording the altitude of a phone that stands still:

1. Connect the phone by USB and turn on USB tethering.
2. Run `recorder/start_recorder.ps1` and open the address it prints in the phone's browser. The browser warns about the temporary certificate.
3. Record for an hour under open sky, then run `analyze_recording('data/stationary/recording_....csv')`.

The phone sends only altitude and accuracy, not its position. The recorder and the analysis have been tested with simulated data so far.

## Next steps

- [ ] Record the GPS module standing still and measure its real noise
- [ ] Choose a filter and tuning, and explain the choice
- [ ] Test with altitude recorded by the GPS module on a ride
- [ ] Implement the chosen filter on the ESP32

## License

[MIT](LICENSE)
