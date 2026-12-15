function [b, a] = butterworthLowpass(cutoff_Hz, sampleRate_Hz)
%BUTTERWORTHLOWPASS Second-order digital Butterworth low-pass filter.
%   Analog prototype H(s) = 1 / (s^2 + sqrt(2)*s + 1), mapped with the bilinear
%   transform s = (1/K)*(1 - z^-1)/(1 + z^-1). K = tan(pi*fc/fs) pre-warps the
%   cutoff, so the -3 dB point is exactly at cutoff_Hz.

assert(cutoff_Hz > 0 && cutoff_Hz < sampleRate_Hz / 2, "Cutoff must be below Nyquist");

K = tan(pi * cutoff_Hz / sampleRate_Hz);
a0 = 1 + sqrt(2) * K + K^2;
b = K^2 * [1, 2, 1] / a0;
a = [a0, 2 * (K^2 - 1), 1 - sqrt(2) * K + K^2] / a0;
end
